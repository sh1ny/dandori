/// Public contracts for the local workflow and its storage adapters.
library;

import 'src/codec.dart';
import 'src/engine.dart';
import 'src/integrity.dart';
import 'src/workflow.dart';

export 'src/codec.dart' show DocumentCodec, MarkdownCodec;
export 'src/workflow.dart' show Workflow, defaultWorkflow;

typedef Fields = Map<String, Object?>;
typedef Item = ({Fields fields, String title, Map<String, String> sections});
typedef Stored = ({Item item, String revision, List<String> changed});
typedef Result = ({int code, String out, String err});

abstract interface class Terminal {
  bool get interactive;
  Future<String?> confirm(String prompt);
}

abstract interface class Store {
  Future<T> locked<T>(Future<T> Function(Snapshot) use);
}

abstract interface class Snapshot {
  Iterable<Stored> list();
  Stored? get(String id);
  Future<Stored> create(Item item);
  Future<Stored> replace(String id, String expectedRevision, Item item);
}

const DocumentCodec _defaultCodec = MarkdownCodec(
  workflow: defaultWorkflow,
  validateRecord: assertRecordIntegrity,
);
const DandoriEngine _defaultEngine = DandoriEngine(codec: _defaultCodec);

/// Bodies exclude their heading and separator lines. Invalid input throws
/// FormatException. Only otherwise valid draft body edits may be recovered.
Stored decodeMarkdown(String text, {bool allowDraftEdits = false}) =>
    _defaultCodec.decode(text, allowDraftEdits: allowDraftEdits);

String encodeMarkdown(Item item) => _defaultCodec.encode(item);

Store markdownStore(String root) => throw UnimplementedError();

/// A shell-free invocation. The host resolves --root before opening the store.
Future<Result> runDandori(
  List<String> arguments, {
  required Store store,
  required DateTime Function() now,
  required Terminal terminal,
  required Future<List<int>> Function(String path) readText,
}) => _defaultEngine.run(
  arguments,
  store: store,
  now: now,
  terminal: terminal,
  readText: readText,
);
