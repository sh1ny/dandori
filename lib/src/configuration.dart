import 'dart:async';
import 'dart:io' show File;

import 'package:crypto/crypto.dart';

import 'checks.dart';
import 'codec.dart';
import 'default_workflow_bundle.dart';
import 'git_comparison.dart';
import 'integrity.dart';
import 'plugin_transport.dart';
import 'skills.dart';
import 'types.dart';
import 'workflow.dart';
import 'workflow_loader.dart';
import 'workflow_patches.dart';
import 'yaml_subset.dart' as yaml_subset;

typedef WorkflowSource = ({String name, List<int> bytes});

typedef TreeEntry = ({String mode, String object});

abstract interface class ComparisonSource {
  Future<String> head();
  Future<List<String>> parents(String commit);
  Future<bool> isAncestor(String ancestor, String descendant);
  Future<Map<String, TreeEntry>> tree(String commit);
  Future<int> blobSize(String object);
  Future<List<int>> blob(String object);
}

ComparisonSource gitComparison(String root) => LocalGitComparisonSource(root);

typedef WorkflowHandler = ({
  String name,
  String kind,
  Fields params,
  Fields outputs,
  FutureOr<Fields> Function(Fields params, Fields context) invoke,
});

abstract interface class PluginProcess {
  Stream<List<int>> get stdout;
  Stream<List<int>> get stderr;
  Future<void> send(List<int> bytes);
  Future<void> closeInput();
  void kill();
  Future<int> get exitCode;
}

abstract interface class PluginHost {
  Future<PluginProcess> start(
    String executable, {
    required String workingDirectory,
    required Map<String, String> environment,
  });

  /// Returns a cancellation callback for this call's deadline.
  void Function() deadline(Duration duration, void Function() expire);
}

abstract interface class ConfiguredWorkflow {
  DocumentCodec get codec;
  Future<Result> run(
    List<String> arguments, {
    required Store store,
    required DateTime Function() now,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
  });
}

Fields parseWorkflowYaml(WorkflowSource source) =>
    yaml_subset.parseWorkflowYaml(source);

List<int> get bundledWorkflowBytes =>
    List<int>.unmodifiable(bundledDefaultWorkflowBytes);

typedef EffectiveWorkflow = ({
  yaml_subset.YamlMapNode document,
  Map<String, String> layerBaseDirs,
  List<({String name, String sha256})> policySources,
  AppliedPatchSummary? patchSummary,
});

typedef WorkflowComposer = EffectiveWorkflow Function({
  WorkflowSource? project,
  String? projectDiskPath,
  List<WorkflowSource> patches,
  List<String> patchDiskPaths,
});

EffectiveWorkflow composeEffectiveWorkflow({
  WorkflowSource? project,
  String? projectDiskPath,
  List<WorkflowSource> patches = const [],
  List<String> patchDiskPaths = const [],
}) => throw UnimplementedError('composeEffectiveWorkflow');

Future<ConfiguredWorkflow> loadWorkflow({
  WorkflowSource? project,
  ComparisonSource? comparison,
  List<WorkflowSource> resources = const [],
  List<WorkflowSource> patches = const [],
  List<WorkflowHandler> handlers = const [],
  Map<String, String> plugins = const {},
  PluginHost? host,
  Future<List<WorkflowSource>> Function()? rereadSources,
  String? projectRoot,
}) async {
  final copiedResources = <String, WorkflowSource>{};
  for (final res in resources) {
    final copy = copyWorkflowSource(res);
    final normalizedName = normalizeResourcePath(copy.name);
    if (copiedResources.containsKey(normalizedName)) {
      throw FormatException('Duplicate workflow resource "$normalizedName".');
    }
    copiedResources[normalizedName] = (name: normalizedName, bytes: copy.bytes);
  }
  final resourceBytes = <String, List<int>>{
    for (final entry in copiedResources.entries) entry.key: entry.value.bytes,
  };
  yaml_subset.YamlMapNode baseNode;
  final patchNodes = <yaml_subset.YamlMapNode>[];

  final initialSources = <WorkflowSource>[];
  final policySources = <({String name, String sha256})>[];

  if (project == null) {
    baseNode = yaml_subset.parseWorkflowYamlNode((
      name: 'default.yaml',
      bytes: bundledDefaultWorkflowBytes,
    ));
    policySources.add((
      name: 'default.yaml',
      sha256: sha256.convert(bundledDefaultWorkflowBytes).toString(),
    ));
  } else {
    final projectCopy = copyWorkflowSource(project);
    initialSources.add(projectCopy);
    final parsedProject = yaml_subset.parseWorkflowYamlNode(projectCopy);
    final typeNode = parsedProject['type'];
    final docType = typeNode is yaml_subset.YamlScalarNode
        ? typeNode.value
        : null;
    if (docType == 'patch') {
      baseNode = yaml_subset.parseWorkflowYamlNode((
        name: 'default.yaml',
        bytes: bundledDefaultWorkflowBytes,
      ));
      policySources.add((
        name: 'default.yaml',
        sha256: sha256.convert(bundledDefaultWorkflowBytes).toString(),
      ));
      policySources.add((
        name: projectCopy.name,
        sha256: sha256.convert(projectCopy.bytes).toString(),
      ));
      patchNodes.add(parsedProject);
    } else if (docType == 'workflow') {
      baseNode = parsedProject;
      policySources.add((
        name: projectCopy.name,
        sha256: sha256.convert(projectCopy.bytes).toString(),
      ));
    } else {
      throw FormatException(
        '${projectCopy.name}:${typeNode?.line ?? parsedProject.line}: Expected document type "workflow" or "patch", got "$docType".',
      );
    }
  }

  for (final patchSource in patches) {
    final patchCopy = copyWorkflowSource(patchSource);
    initialSources.add(patchCopy);
    policySources.add((
      name: patchCopy.name,
      sha256: sha256.convert(patchCopy.bytes).toString(),
    ));
    patchNodes.add(yaml_subset.parseWorkflowYamlNode(patchCopy));
  }

  yaml_subset.YamlMapNode effectiveNode = baseNode;
  AppliedPatchSummary? patchSummary;
  if (patchNodes.isNotEmpty) {
    patchSummary = applyPatchLayers(baseNode, patchNodes);
    effectiveNode = patchSummary.document;
  }

  final ({
    Workflow workflow,
    CheckRegistry registry,
    List<String> referencedResourcePaths,
  })
  compiled;
  try {
    compiled = await compileWorkflowNodeAsync(
      effectiveNode,
      handlers: handlers,
      resources: resourceBytes,
      policySources: List<({String name, String sha256})>.unmodifiable(
        policySources,
      ),
      resolveProviders: (providers) => resolveAndDescribePlugins(
        requiredProviders: providers,
        grants: plugins,
        host: host ?? const NativePluginHost(),
        projectRoot: projectRoot,
      ),
    );
  } on FormatException catch (error) {
    if (patchSummary?.lastLayerName != null) {
      throw FormatException(
        '${patchSummary!.lastLayerName}:${patchSummary.lastOperationLine} '
        '(operation [${patchSummary.lastOperationIndex}]): ${error.message}',
      );
    }
    rethrow;
  }

  for (final resPath in compiled.referencedResourcePaths) {
    final resSource = copiedResources[resPath];
    if (resSource != null) {
      initialSources.add(resSource);
    }
  }

  final initialDigests = List<({String name, String digest})>.unmodifiable([
    for (final s in initialSources)
      (name: s.name, digest: sha256.convert(s.bytes).toString()),
  ]);

  final warnings = <Fields>[];
  if (projectRoot != null) {
    for (final providerId in compiled.workflow.providers) {
      final execPath = plugins[providerId];
      if (execPath != null && isPathWithinDirectory(execPath, projectRoot)) {
        final absolutePath = File(execPath).absolute.path;
        warnings.add({
          'rule': 'plugin.project_grant',
          'provider': providerId,
          'path': absolutePath,
          'reason':
              'Plugin "$providerId" executable "$absolutePath" is located inside project root "$projectRoot".',
        });
      }
    }
  }

  final codec = MarkdownCodec(
    workflow: compiled.workflow,
    validateRecord: assertRecordIntegrity,
  );
  return ConfiguredWorkflowRunner(
    codec: codec,
    registry: compiled.registry,
    comparison: comparison,
    initialSourceDigests: initialDigests,
    rereadSources: rereadSources,
    warnings: List<Fields>.unmodifiable(warnings),
  );
}
