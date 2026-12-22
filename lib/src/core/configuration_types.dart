/// Neutral workflow configuration, handler, plugin, and comparison types.
library;

import 'dart:async';

import '../codec.dart';
import '../types.dart';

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
