@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/modules/default/shipped_modules.dart';

import '../tool/ci_suites.dart';
import 'support/seam_lock_counts.dart';
import 'support/seam_lock_output.dart';
import 'support/seam_press.dart';

GraphSnapshot _graph(Scene c, Iterable<Item> items) =>
    analyzeGraph(items.map((item) => saved(item)), c.s.runner.codec);
List<Item> _items(Scene c) => [for (final row in c.s.store.rows) row.item];

Future<Scene> _abandon({String path = spec, bool introduced = true}) async {
  final c = await lockScene();
  if (!introduced) c.git.add(base, {file: original, path: assertion}, []);
  checkout(c, other, {path: assertion});
  await lockFiles(
    c,
    input: manifest(
      other,
      files: [
        {'path': path},
      ],
    ),
  );
  await c.s.write('drop', first, reason: 'Removed');
  await c.complete();
  checkout(c, candidate, {}, parent: other);
  return c;
}

Future<void> _close(Scene c) async {
  await c.submit();
  await c.verdict();
  await c.finish();
  await reopen(c);
}

void main() {
  test('a graph check bound only on a nonprimary version runs once', () async {
    var calls = 0;
    final probe = InternalWorkflowModule(
      id: 'probe',
      internalChecks: {
        'historyCheck': observe(
          whole: (g) {
            calls++;
            return [];
          },
        ),
      },
    );
    final text = chapter
        .replaceFirst(
          'id: publishing',
          'id: publishing\nformatVersion: 2\nmodules: [probe]',
        )
        .replaceFirst('createFormat: 1', 'createFormat: 2')
        .replaceFirst('steps:\n', '''      - id: chapter-v2
        format: 2
        initial: composing
        sections: [{id: story, name: Story, shape: prose}]
steps:
  - {id: composing, formatRef: chapter-v2, status: composing}
  - {id: issued, formatRef: chapter-v2, status: issued, terminal: true}
''')
        .replaceFirst(
          'command: submit',
          'command: submit\n    guards: [{id: history, name: historyCheck}]',
        )
        .replaceFirst('loops:\n', '''  - id: issue
    command: issue
    actor: author
    edges: [{id: done, from: composing, to: issued}]
loops:
''');
    final runner = await loadWorkflow(project: source(text), modules: [probe]);
    expect(runner.codec.workflow.kinds['chapter']!.formatId, 'chapter-v2');
    final graph = analyzeGraph([], runner.codec);
    expect(graph.diagnostics, isEmpty);
    expect(calls, 1);
  });

  test(
    'retirement uses the sealed directory during verification and replay',
    () async {
      final c = await _abandon();
      final patch = layer(
        '  - {op: set, path: "kinds[id=story].formats[id=story-v3].testLock.directory", value: checks}',
      );
      await reopen(c, patches: [patch]);
      await c.submit();
      expect((c.submission['testLock'] as Fields)['retired'], [
        {'path': spec, 'task': first},
      ]);
      await reopen(c, patches: [patch]);
    },
  );
  for (final assigned in [true, false]) {
    test(
      'closed CI claims distinguish missing bytes from missing provenance, assigned=$assigned',
      () async {
        final c = await lockScene(child: assigned);
        checkout(c, other, {spec: assertion});
        await lockFiles(c);
        final t = assigned ? first : await c.s.task(c.id);
        await c.s.write('start', t);
        await c.s.write('finish', t, reason: 'Done');
        const stable = 'test/independent_test.dart';
        checkout(c, head, {stable: correction});
        Future<SuiteSelection> select() => selectSuites(
          store: c.s.store,
          codec: c.s.runner.codec,
          source: c.git,
          checkout: head,
          discovered: [stable],
        );
        final missing = throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'claim',
            allOf([
              contains(spec),
              contains(storyId),
              if (assigned) contains(t),
            ]),
          ),
        );
        await expectLater(select(), missing);
        checkout(c, candidate, {spec: assertion});
        await _close(c);
        if (assigned) {
          final selection = await select();
          expect(selection.run, [stable]);
          expect(selection.retired, isEmpty);
        } else {
          await expectLater(select(), missing);
        }
      },
    );
  }
  test('only the shipped manifest registration owns graphInvariant', () {
    final entries = shippedDefaultModule.internalChecks.entries;
    expect(
      [
        for (final e in entries)
          if ((e.value as dynamic).graphInvariant != null) e.key,
      ],
      ['testLockManifest'],
    );
  });
  test('bound registrations run in binding order once each, before sorted status checks', () async {
    final calls = <String>[];
    final snapshots = <GraphSnapshot>[];
    RegisteredCheck counter(String id) => observe(
      whole: (g) {
        calls.add(id);
        snapshots.add(g);
        return [];
      },
      invariant: true,
      snapshot: (ctx) {
        calls.add('$id:${ctx.id}');
        snapshots.add(ctx.graph);
        return null;
      },
    );
    final reader = InternalWorkflowModule(
      id: 'probe',
      internalChecks: {
        for (final name in ['unused', 'third', 'second', 'first'])
          name: counter(name),
      },
    );
    final doc = chapter
        .replaceFirst(
          'command: submit',
          'command: submit\n    guards: [{id: b, name: second}, {id: a, name: first}, {id: bb, name: second}]',
        )
        .replaceFirst(
          'command: return',
          'command: return\n    guards: [{id: c, name: third}, {id: a, name: first}]',
        );
    final runner = await loadWorkflow(
      project: source('${doc}modules: [probe]\n'),
      modules: [reader],
    );
    final p = Project(runner);
    for (var i = 0; i < 2; i++) {
      await p.run(createChapter(), text: chapterBody);
    }
    final ids = p.store.rows.map((r) => idOf(r.item)).toList()..sort();
    for (final rows in [p.store.rows.reversed, <Stored>[]]) {
      calls.clear();
      snapshots.clear();
      final graph = analyzeGraph(rows, runner.codec);
      expect(graph.diagnostics, isEmpty);
      expect(calls, [
        'second',
        'first',
        'third',
        if (rows.isNotEmpty)
          for (final id in ids) ...['third:$id', 'first:$id'],
      ]);
      expect(snapshots.every((s) => identical(s, snapshots.first)), isTrue);
    }
  });
  test('an installed registration without a transition binding has zero graph work', () async {
    var calls = 0;
    final m = InternalWorkflowModule(
      id: 'unused',
      internalChecks: {
        'testLockManifest': observe(
          whole: (graph) {
            calls++;
            return [];
          },
        ),
      },
    );
    final p = Project(
      await loadWorkflow(
        project: source('${chapter}modules: [unused]\n'),
        modules: [m],
      ),
    );
    await p.run(createChapter(), text: chapterBody);
    await p.run(['check']);
    expect(calls, 0);
  });
  test('two versions binding one registration do one global collection, not one per unit', () async {
    final c = await lockScene();
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    final sibling = await c.s.create(work(storyId), parent: epicId);
    await c.s.task(sibling);
    await lockFiles(Scene(c.s, c.git, sibling));
    final calls = Counts()..bind(c);
    final before = c.git.calls;
    await c.s.run(['check']);
    expect(c.git.calls, before);
    expect(calls.whole, hasLength(1));
    expect(calls.folds, 4);
    // One ownership lookup in the collector, one in the direct-child check.
    expect(calls.lookups, {storyId: 2, sibling: 2});
  });
  test('late invalid direct children are sorted by unit then manifest path, independently of storage order', () async {
    final c = await lockScene();
    checkout(c, other, {spec: assertion, helper: correction});
    final sibling = await c.s.create(work(storyId), parent: epicId);
    final second = await c.s.task(sibling);
    for (final (id, t) in [(storyId, first), (sibling, second)]) {
      final x = Scene(c.s, c.git, id);
      c.git.current = other;
      await lockFiles(
        x,
        input: manifest(
          other,
          files: [
            {'path': spec},
            {'path': helper},
          ],
        ),
      );
      checkout(c, candidate, {spec: assertion, helper: correction});
      await c.s.write('start', t, agent: 'maker');
      await c.s.write('finish', t, agent: 'maker', reason: 'Printed');
      await x.submit();
      await x.verdict();
      await x.finish();
    }
    await reopen(c);
    final before = c.git.calls;
    final invalid = [
      for (final item in _items(c))
        if (idOf(item) == first || idOf(item) == second)
          change(
            item,
            fields: {'parent': idOf(item) == first ? sibling : storyId},
          )
        else
          item,
    ];
    for (final order in [invalid, invalid.reversed]) {
      final graph = _graph(c, order);
      final errors = graph.diagnostics
          .where((e) => e.rule == 'test_lock.invalid_task')
          .toList();
      final ids = [storyId, sibling]..sort();
      expect(errors.map((e) => e.location), [
        for (final id in ids) ...[id, id],
      ]);
      for (final (i, e) in errors.indexed) {
        expect(e.field, 'history');
        expect(e.reason, contains(i.isEven ? helper : spec));
        expect(e.reason, contains(e.location == storyId ? first : second));
        expect(e.repair, isNotEmpty);
      }
    }
    expect(c.git.calls, before);
  });
  test('an upgrade still names its original direct child after leaving the source status', () async {
    final c = await lockScene(child: false);
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    final t = await c.s.task(c.id);
    final s = c.s;
    await s.write(
      'upgrade-lock',
      c.id,
      agent: author,
      text: jsonEncode({
        'commit': other,
        'manifestDigest': (c.events[1]['report'] as Fields)['manifestDigest'],
        'files': [
          {'path': spec, 'task': t},
        ],
      }),
    );
    await s.write('start', t);
    await s.write('finish', t, reason: 'Verified');
    checkout(c, candidate, {spec: assertion});
    await _close(c);
    final graph = _graph(c, _items(c).where((i) => idOf(i) != t));
    final e = graph.diagnostics.singleWhere(
      (e) => e.rule == 'test_lock.invalid_task',
    );
    expect(e.location, c.id);
    expect(e.reason, allOf(contains(t), contains(spec)));
  });
  for (final state in [
    'open',
    'done',
    'unassigned',
    'pre-existing',
    'dropped',
  ]) {
    test(
      'a closed retirement sees a $state claim from outside its subtree',
      () async {
        final c = await _abandon();
        await _close(c);
        final s = c.s;
        final sibling = await s.create(work(storyId), parent: epicId);
        final otherUnit = Scene(s, c.git, sibling);
        final t = state == 'unassigned' ? null : await s.task(sibling);
        if (state == 'pre-existing')
          c.git.add(base, {file: original, spec: assertion}, []);
        c.git.current = other;
        // Produce the second history independently. Combining snapshots models
        // two branches without first committing an invalid graph through a CLI.
        final branch = Project(s.runner, [
          for (final i in _items(c))
            if ([planId, epicId, sibling, t].contains(idOf(i))) i,
        ]);
        final x = Scene(branch, c.git, otherUnit.id);
        await lockFiles(x);
        if (state == 'done') {
          await branch.write('start', t!);
          await branch.write('finish', t, reason: 'Done');
          checkout(x, candidate, {spec: assertion});
          await _close(x);
        }
        if (state == 'pre-existing' || state == 'dropped') {
          await branch.write('drop', t!, reason: 'Removed');
        }
        final combined = [
          for (final i in _items(c))
            if (idOf(i) != sibling && idOf(i) != t) i,
          for (final i in _items(x))
            if ([sibling, t].contains(idOf(i))) i,
        ];
        final before = c.git.calls;
        final graph = _graph(c, combined.reversed);
        expect(c.git.calls, before);
        if (state == 'dropped') {
          expect(graph.diagnostics, isEmpty);
        } else {
          final errors = graph.diagnostics
              .where((e) => e.rule == 'test_lock.invalid_retirement')
              .toList();
          expect(errors.map((e) => e.location), [storyId, storyId, storyId]);
          for (final e in errors) {
            expect(e.field, 'history');
            expect(e.reason, contains(spec));
            expect(e.repair, isNotEmpty);
          }
        }
      },
    );
  }
  for (final (path, existing, alias) in [
    (helper, false, false),
    (spec, true, false),
    (spec, false, true),
  ]) {
    test(
      'missing $path cannot retire with existing=$existing alias=$alias',
      () async {
        final c = await _abandon(path: path, introduced: !existing);
        if (alias)
          checkout(c, candidate, {
            'test/Parcel_test.dart': assertion,
          }, parent: other);
        refused(await c.submit(code: 1), 'test_lock.file_missing');
        await reopen(c);
      },
    );
  }
  test('a finished child cannot retire a missing suite; dropped evidence still binds task and path in CI', () async {
    final finished = await lockScene();
    checkout(finished, other, {spec: assertion});
    await lockFiles(finished);
    await finished.s.write('start', first);
    await finished.s.write('finish', first, reason: 'Done');
    checkout(finished, candidate, {}, parent: other);
    refused(await finished.submit(code: 1), 'test_lock.file_missing');
    final c = await _abandon();
    const stable = 'test/stable_test.dart';
    checkout(c, candidate, {stable: assertion}, parent: other);
    final selection = await selectSuites(
      store: c.s.store,
      codec: c.s.runner.codec,
      source: c.git,
      checkout: candidate,
      discovered: [stable],
    );
    expect(selection.retired[spec], contains(first));
    await c.submit();
    final proof = c.submission['testLock'] as Fields;
    expect(proof['retired'], [
      {'path': spec, 'task': first},
    ]);
    await reopen(c);
  });
}
