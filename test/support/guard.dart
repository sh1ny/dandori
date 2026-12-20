import 'dart:async';

import 'package:dandori/src/guarded_commit.dart';
import 'package:dandori/src/store.dart'
    show StorageException, StaleRevisionException;

import 'editorial.dart' show EditorialHost, description, grants;

import 'planning.dart';
export 'planning.dart';

class ReadView implements Store, Snapshot {
  ReadView(this.inner);
  final Store inner;
  late Snapshot current;
  int denied = 0;
  int entries = 0;
  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) => inner.locked((s) {
    entries++;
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
    Future<Result> invoke() async {
      final entries = view.entries;
      final result = await target.run(
        arguments,
        store: split ? view : store,
        now: now,
        terminal: terminal,
        readText: readText,
      );
      if (split) {
        expect(
          view.entries,
          greaterThan(entries),
          reason: 'Read view bypassed: $arguments',
        );
        expect(view.denied, 0);
      }
      return result;
    }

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
  String Function(String prefix)? nextId,
}) async {
  final view = ReadView(store);
  final result =
      await (split
              ? guardedCommands(runner, publicationStore: store, nextId: nextId)
              : runner)
          .run(
            [...args, if (json) '--json'],
            store: split ? view : store,
            now: () => terminal.now,
            terminal: terminal,
            readText: (_) async => utf8.encode(text),
          );
  if (split)
    expect(view.entries, greaterThan(0), reason: 'Read view bypassed: $args');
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

class GuardApproval extends EditorialHost {
  bool changed = false;
  final args = [
    '--approval-channel',
    'orca-item',
    '--approval-ref',
    'item/554',
  ];

  Future<Project> open() async {
    final patch = layer(
      '''  - {op: append, path: providers, value: {id: editorial}}
  - {op: append, path: "transitions[id=plan-v2-accept].approvals", value: {id: orca-item, provider: editorial.answer}}''',
    );
    response = (request) => request['method'] == 'describe'
        ? {
            ...description(),
            'approvals': [
              {'name': 'answer'},
            ],
          }
        : {
            'subject': request['subject'],
            'channel': 'orca-item',
            'reference': 'item/554',
            'approved': true,
            'owner': owner,
            'decisionId': 'decision-${calls.length}',
          };
    final runner = await loadWorkflow(
      patches: [patch],
      plugins: grants,
      host: this,
      rereadSources: () async => [
        changed ? source('changed', patch.name) : patch,
      ],
    );
    final s = Project(runner, [reviewPlan()]);
    locked = () => s.store.held;
    await verdict(s);
    s.interactive = false;
    return s;
  }
}

Future<Set<String>> immediate(bool split) async {
  final routes = <String>{};
  final runner = await probe(split, routes);
  final s = Project(runner, [plan(), work(epicId)]);
  final root = await s.create(proposal());
  await s.write(
    'replace',
    root,
    agent: author,
    args: ['--section', 'Notes'],
    text: 'Keep this',
  );
  expect(s.item(root).sections['Notes'], 'Keep this');
  final edited = Project(runner);
  edited.store.rows.add(
    saved(change(plan(status: 'draft'), text: {'Why': 'New goal'}), ['Why']),
  );
  await edited.write('import', planId, reason: 'Correct goal');
  expect(edited.store.rows.single.changed, isEmpty);
  expect(history(edited.item(planId)).last['sections'], ['Why']);
  for (final action in ['submit', 'withdraw', 'submit']) {
    await s.write(action, root, agent: author);
  }
  await s.write(
    'request',
    root,
    agent: reviewer,
    reason: 'Fix',
    text: jsonEncode(report(s, id: root, findings: [finding()])),
  );
  final review = Project(runner, [reviewPlan()]);
  await verdict(review);
  await review.write('revise', planId, agent: author);
  await review.write('drop', planId, reason: 'Cancelled');
  final e = await s.create(work(epicId), parent: planId);
  final unit = await s.create(work(storyId), parent: e);
  final leaf = await s.task(planId);
  for (final id in [leaf, unit, e]) {
    await s.write('block', id, reason: 'Wait');
    await s.write('resume', id);
  }
  await s.write('start', leaf);
  await s.write('finish', leaf, reason: 'Done');
  await s.write('drop', unit, reason: 'Stopped');
  await s.write('drop', e, reason: 'Stopped');
  final t = await s.task(planId);
  await s.write('drop', t, reason: 'Stopped');
  final closing = Project(runner, [
    plan(),
    work(epicId),
    work(first, parent: epicId, status: 'done'),
  ]);
  final hint =
      data(await closing.write('finish', epicId, reason: 'Done'))['parent']
          as Fields;
  expect(hint['id'], planId);
  expect(hint['revision'], closing.revision(planId));
  await closing.write('finish', planId, reason: 'Done');
  final proposalProject = Project(runner);
  final id = await proposalProject.create(brief(hit: 'components'));
  final c = Scene(proposalProject, Trees(), id);
  await c.s.write('submit', id, agent: author);
  await c.s.write('withdraw', id, agent: author);
  await c.s.write('submit', id, agent: author);
  await releaseWork(c);
  expect(c.status, 'passed');
  expect(children(c), isEmpty);
  await c.s.write('revise', id, agent: author);
  await c.s.write('drop', id, reason: 'Stopped');
  final retry = await c.s.create(brief());
  await c.s.write('submit', retry, agent: author);
  await c.s.write(
    'request',
    retry,
    agent: reviewer,
    reason: 'Fix',
    text: jsonEncode(
      report(
        c.s,
        id: retry,
        findings: [finding(at: citation(unit: 'Scenario'))],
      ),
    ),
  );
  final low = await c.s.create(brief());
  await c.s.write('submit', low, agent: author);
  final direct = Scene(c.s, c.git, low);
  await releaseWork(direct);
  expect(children(direct).single.fields['parent'], low);
  await c.s.write('block', low, reason: 'Waiting');
  await c.s.write('resume', low);
  return routes;
}

Fields receiptOf(Item root) =>
    history(root).lastWhere((e) => e.containsKey('release'))['release']
        as Fields;
Item altered(Item root, void Function(Fields) mutate) {
  final copy = change(
    root,
    fields: {'history': jsonDecode(jsonEncode(history(root)))},
  );
  mutate(receiptOf(copy));
  return copy;
}

// A nontransactional reference adapter. Each publication mutates the only copy.
class Writer implements Store {
  Writer(Iterable<Item> initial)
    : records = {for (final item in initial) idOf(item): saved(item)};
  final Map<String, Stored> records;
  Future<void> _tail = Future.value();
  int _epoch = 0;
  final attempts = <String>[];
  int? disconnect;
  bool persisted = false;
  Completer<void>? lost;
  Completer<void>? settled;
  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) async {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    await previous;
    try {
      return await use(_Session(this, ++_epoch));
    } finally {
      _epoch++;
      done.complete();
    }
  }
}

class _Session implements Snapshot {
  _Session(this.writer, this.epoch);
  final Writer writer;
  final int epoch;
  @override
  Stored? get(String id) => writer.records[id];
  @override
  Iterable<Stored> list() => writer.records.values;
  @override
  Future<Stored> create(Item item) => _publish(idOf(item), null, item);
  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) =>
      _publish(id, expectedRevision, item);
  Future<Stored> _publish(String id, String? expected, Item item) async {
    if (epoch != writer._epoch)
      throw StorageException('Stale session', location: id);
    if (expected == null && get(id) != null)
      throw StorageException('Occupied', location: id);
    if (get(id)?.revision != expected)
      throw StaleRevisionException('Stale revision', location: id);
    writer.attempts.add(id);
    if (writer.attempts.length == writer.disconnect) {
      if (writer.persisted) writer.records[id] = saved(item);
      writer.lost!.complete();
      await writer.settled!.future;
      throw StorageException('Lost reply', location: id);
    }
    return writer.records[id] = saved(item);
  }
}

void writerContract(Store Function() open) {
  test('exclusive handoff keeps the winner and rejects both older write capabilities', () async {
    final db = open();
    final ready = Completer<Snapshot>();
    final release = Completer<void>();
    final log = <String>[];
    final holder = db.locked((s) async {
      final saved = await s.create(plan(status: 'draft'));
      expect(s.get(planId)!.revision, saved.revision);
      log.add('created');
      ready.complete(s);
      await release.future;
      log.add('closed');
    });
    final late = await ready.future;
    final successor = db.locked((s) async {
      log.add('next');
      final before = s.get(planId)!;
      await expectLater(
        late.create(work(first)),
        throwsA(isA<StorageException>()),
      );
      await expectLater(
        late.replace(planId, before.revision, plan()),
        throwsA(isA<StorageException>()),
      );
      await expectLater(s.create(plan()), throwsA(isA<StorageException>()));
      final winner = await s.replace(planId, before.revision, plan());
      await expectLater(
        s.replace(planId, before.revision, plan(status: 'done')),
        throwsA(isA<StaleRevisionException>()),
      );
      expect(s.list().single.revision, winner.revision);
    });
    release.complete();
    await Future.wait([holder, successor]);
    expect(log, ['created', 'closed', 'next']);
    await db.locked((s) async {
      expect(s.list().single.item.fields['status'], 'accepted');
    });
  });
}
