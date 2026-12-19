import 'dart:async';

import 'codec.dart';
import 'default_workflow_bundle.dart';
import 'integrity.dart';
import 'types.dart';
import 'workflow_loader.dart';
import 'yaml_subset.dart' as yaml_subset;

typedef WorkflowSource = ({String name, List<int> bytes});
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

Future<ConfiguredWorkflow> loadWorkflow({
  WorkflowSource? project,
  List<WorkflowSource> patches = const [],
  List<WorkflowHandler> handlers = const [],
  Map<String, String> plugins = const {},
  PluginHost? host,
  Future<List<WorkflowSource>> Function()? rereadSources,
}) async {
  final source = project == null
      ? (name: 'default.yaml', bytes: bundledWorkflowBytes)
      : copyWorkflowSource(project);
  final node = yaml_subset.parseWorkflowYamlNode(source);
  final compiled = compileWorkflowNode(node, handlers: handlers);
  final codec = MarkdownCodec(
    workflow: compiled.workflow,
    validateRecord: assertRecordIntegrity,
  );
  return ConfiguredWorkflowRunner(
    codec: codec,
    registry: compiled.registry,
    rereadSources: rereadSources,
  );
}
