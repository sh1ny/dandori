import 'dart:async';
import 'dart:io' show File;

import 'package:crypto/crypto.dart';

import 'codec.dart';
import 'core/checks.dart';
import 'core/modules.dart';
import 'default_workflow_bundle.dart';
import 'git_comparison.dart';
import 'integrity.dart';
import 'modules/default/shipped_modules.dart';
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
  List<({String name, String digest})> externalSourceDigests,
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
  List<WorkflowModule> modules = const [],
}) {
  if (patchDiskPaths.isNotEmpty && patchDiskPaths.length != patches.length) {
    throw ArgumentError(
      'patchDiskPaths length (${patchDiskPaths.length}) must match patches length (${patches.length}).',
    );
  }

  yaml_subset.YamlMapNode baseNode;
  final patchNodes = <yaml_subset.YamlMapNode>[];
  final layerBaseDirs = <String, String>{};
  final policySources = <({String name, String sha256})>[];
  final externalSourceDigests = <({String name, String digest})>[];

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
    final projectDigest = sha256.convert(projectCopy.bytes).toString();
    externalSourceDigests.add((name: projectCopy.name, digest: projectDigest));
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
      policySources.add((name: projectCopy.name, sha256: projectDigest));
      patchNodes.add(parsedProject);
    } else if (docType == 'workflow') {
      baseNode = parsedProject;
      policySources.add((name: projectCopy.name, sha256: projectDigest));
    } else {
      throw FormatException(
        '${projectCopy.name}:${typeNode?.line ?? parsedProject.line}: Expected document type "workflow" or "patch", got "$docType".',
      );
    }
    if (projectDiskPath != null) {
      layerBaseDirs[normalizeResourcePath(projectCopy.name)] = File(
        projectDiskPath,
      ).parent.path;
    }
  }

  for (var i = 0; i < patches.length; i++) {
    final patchCopy = copyWorkflowSource(patches[i]);
    final patchDigest = sha256.convert(patchCopy.bytes).toString();
    externalSourceDigests.add((name: patchCopy.name, digest: patchDigest));
    policySources.add((name: patchCopy.name, sha256: patchDigest));
    if (i < patchDiskPaths.length) {
      layerBaseDirs[normalizeResourcePath(patchCopy.name)] = File(
        patchDiskPaths[i],
      ).parent.path;
    }
    patchNodes.add(yaml_subset.parseWorkflowYamlNode(patchCopy));
  }

  final selectedModules = resolveModuleSelection(
    baseDocument: baseNode,
    catalog: [...shippedModuleCatalog, ...modules],
    defaultSelection: v1DefaultModuleIds,
  );
  final moduleWorkflowFields = {
    for (final m in selectedModules) ...m.workflowFields.keys,
  };

  yaml_subset.YamlMapNode effectiveNode = baseNode;
  AppliedPatchSummary? patchSummary;
  if (patchNodes.isNotEmpty) {
    patchSummary = applyPatchLayers(
      baseNode,
      patchNodes,
      moduleWorkflowFields: moduleWorkflowFields,
    );
    effectiveNode = patchSummary.document;
  }

  return (
    document: effectiveNode,
    layerBaseDirs: Map<String, String>.unmodifiable(layerBaseDirs),
    policySources: List<({String name, String sha256})>.unmodifiable(
      policySources,
    ),
    patchSummary: patchSummary,
    externalSourceDigests: List<({String name, String digest})>.unmodifiable(
      externalSourceDigests,
    ),
  );
}

Future<ConfiguredWorkflowRunner> loadComposedWorkflow(
  EffectiveWorkflow effective, {
  ComparisonSource? comparison,
  List<WorkflowSource> resources = const [],
  List<WorkflowHandler> handlers = const [],
  List<WorkflowModule> modules = const [],
  Map<String, String> plugins = const {},
  PluginHost? host,
  Future<List<WorkflowSource>> Function() Function(
    List<String> referencedResourcePaths,
  )?
  buildRereadSources,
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

  final ({
    Workflow workflow,
    CheckRegistry registry,
    List<String> referencedResourcePaths,
  })
  compiled;
  try {
    compiled = await compileWorkflowNodeAsync(
      effective.document,
      handlers: handlers,
      resources: resourceBytes,
      policySources: effective.policySources,
      modules: [...shippedModuleCatalog, ...modules],
      defaultSelection: v1DefaultModuleIds,
      resolveProviders: (providers) => resolveAndDescribePlugins(
        requiredProviders: providers,
        grants: plugins,
        host: host ?? const NativePluginHost(),
        projectRoot: projectRoot,
      ),
    );
  } on FormatException catch (error) {
    final patchSummary = effective.patchSummary;
    if (patchSummary?.lastLayerName != null) {
      throw FormatException(
        '${patchSummary!.lastLayerName}:${patchSummary.lastOperationLine} '
        '(operation [${patchSummary.lastOperationIndex}]): ${error.message}',
      );
    }
    rethrow;
  }

  final initialDigests = List<({String name, String digest})>.unmodifiable([
    ...effective.externalSourceDigests,
    for (final resPath in compiled.referencedResourcePaths)
      if (copiedResources[resPath] case final resSource?)
        (
          name: resSource.name,
          digest: sha256.convert(resSource.bytes).toString(),
        ),
  ]);

  final effectiveRereadSources = buildRereadSources?.call(
    List<String>.unmodifiable(compiled.referencedResourcePaths),
  );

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
    rereadSources: effectiveRereadSources,
    warnings: List<Fields>.unmodifiable(warnings),
  );
}

Future<ConfiguredWorkflow> loadWorkflow({
  WorkflowSource? project,
  ComparisonSource? comparison,
  List<WorkflowSource> resources = const [],
  List<WorkflowSource> patches = const [],
  List<WorkflowHandler> handlers = const [],
  List<WorkflowModule> modules = const [],
  Map<String, String> plugins = const {},
  PluginHost? host,
  Future<List<WorkflowSource>> Function()? rereadSources,
  String? projectRoot,
}) async {
  final effective = composeEffectiveWorkflow(
    project: project,
    patches: patches,
    modules: modules,
  );
  return loadComposedWorkflow(
    effective,
    comparison: comparison,
    resources: resources,
    handlers: handlers,
    modules: modules,
    plugins: plugins,
    host: host,
    buildRereadSources: rereadSources == null ? null : (_) => rereadSources,
    projectRoot: projectRoot,
  );
}
