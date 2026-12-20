import 'package:dandori/src/guarded_commit.dart';

import 'planning.dart';
export 'planning.dart';

class ReadView implements Store, Snapshot {
  ReadView(this.inner);
  final Store inner;
  late Snapshot current;
  int denied = 0;
  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) => inner.locked((s) {
    current = s;
    return use(this);
  });
  @override
  Stored? get(String id) => current.get(id);
  @override
  Iterable<Stored> list() => current.list();
  Never _reject() {
    denied++;
    throw StateError('Command tried to publish outside the guard');
  }

  @override
  Future<Stored> create(Item item) async => _reject();
  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async =>
      _reject();
}

/// The ordinary path exercises the same inputs before the new seam exists.
/// The split path detects even a bypass that independently checks drift.
class Probe implements ConfiguredWorkflow {
  Probe(this.configured, this.split, this.routes, this.setDrift);
  final ConfiguredWorkflow configured;
  final bool split;
  final Set<String> routes;
  final void Function(bool) setDrift;
  @override
  DocumentCodec get codec => configured.codec;
  @override
  Future<Result> run(
    List<String> arguments, {
    required Store store,
    required DateTime Function() now,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
  }) async {
    final memory = store as Memory;
    final view = ReadView(store);
    final target = split
        ? guardedCommands(configured, publicationStore: store)
        : configured;
    Future<Result> invoke() => target.run(
      arguments,
      store: split ? view : store,
      now: now,
      terminal: terminal,
      readText: readText,
    );
    final before = memory.writes;
    final original = memory.rows.toList();
    setDrift(true);
    try {
      final refused = await invoke();
      expect(refused.code, 1, reason: '$arguments ${refused.out}');
      expect(
        refused.out,
        contains('workflow.configuration_changed'),
        reason: '$arguments',
      );
      expect(memory.rows, original);
      expect(memory.writes, before);
    } finally {
      setDrift(false);
    }
    final result = await invoke();
    expect(result.code, 0, reason: '$arguments ${result.out} ${result.err}');
    expect(view.denied, 0);
    final output = data(result);
    final row = memory.get(output['id'] as String)!;
    expect(output['revision'], row.revision);
    expect(output['status'], row.item.fields['status']);
    final event = history(row.item).last;
    final release = event['release'] as Fields?;
    expect(
      memory.writes - before,
      1 + (release == null ? 0 : rows(release, 'children').length),
    );
    routes.add('${row.item.fields['kind']}:${arguments.first}');
    return result;
  }
}

Future<Probe> probe(
  bool split,
  Set<String> routes, {
  Trees? git,
  List<WorkflowSource> patches = const [],
}) async {
  var drift = false;
  final runner = await loadWorkflow(
    comparison: git,
    patches: patches,
    rereadSources: () async => [
      ...patches,
      if (drift) source('extra', 'late.yaml'),
    ],
  );
  return Probe(runner, split, routes, (value) => drift = value);
}

Future<Result> command(
  ConfiguredWorkflow runner,
  Store store,
  Session terminal,
  List<String> args, {
  String text = '',
  bool split = false,
  bool json = true,
}) async {
  final view = ReadView(store);
  final result =
      await (split ? guardedCommands(runner, publicationStore: store) : runner)
          .run(
            [...args, if (json) '--json'],
            store: split ? view : store,
            now: () => terminal.now,
            terminal: terminal,
            readText: (_) async => utf8.encode(text),
          );
  expect(view.denied, 0);
  return result;
}

List<String> edit(Stored row) => [
  'replace',
  idOf(row.item),
  '--section',
  'Notes',
  '--revision',
  row.revision,
  '--person',
  owner,
  '--text-file',
  '-',
];
List<String> publish(Scene c, {bool accept = false}) => [
  accept ? 'accept' : 'pass',
  c.id,
  '--person',
  owner,
  '--revision',
  c.s.revision(c.id),
  if (!accept) ...['--agent', reviewer, '--review', 'r/1', '--text-file', '-'],
];
String payload(Scene c) => jsonEncode(report(c.s, id: c.id));
