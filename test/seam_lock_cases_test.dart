@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/discovery.dart' show waitingTargetTransitionOf;
import 'package:dandori/src/modules/default/shipped_modules.dart'
    show shippedDefaultModule;
import 'package:dandori/src/test_lock.dart' show testLockStateOf;

import 'support/planning.dart';
import 'support/seam_lock_counts.dart';
import 'support/seam_lock_output.dart';

GraphSnapshot _graph(Scene c, [Map<String, Fields> changes = const {}]) =>
    analyzeGraph([
      for (final row in c.s.store.rows)
        saved(change(row.item, fields: changes[idOf(row.item)] ?? const {})),
    ], c.s.runner.codec);

Future<void> _workflow(Scene c, List<(String, String)> inserts) async {
  var text = utf8.decode(bundledWorkflowBytes).replaceAll('\r\n', '\n');
  for (final (anchor, added) in inserts) {
    expect(anchor.allMatches(text), hasLength(1), reason: anchor);
    text = text.replaceFirst(anchor, '$anchor$added');
  }
  c.s.runner = await loadWorkflow(
    project: source(text, 'default.yaml'),
    comparison: c.git,
  );
}

void main() {
  test('a grant with a purpose still needs the lock setting', () async {
    final text = '${chapter}modules: [default]\n'.replaceFirst(
      'command: submit',
      '''command: submit
    approvalPurpose: test-replacement
    approvals: [{id: terminal, provider: terminal}]
    guards: [{id: grant, name: testLockGrant}]''',
    );
    await expectLater(
      loadWorkflow(project: source(text)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'refusal',
          allOf(
            contains('[test_lock.invalid_binding]'),
            contains('transitions[id=submit-chapter]'),
            contains('kinds[id=chapter].formats[id=chapter-v1]'),
          ),
        ),
      ),
    );
  });

  for (final (label, limit, patches) in [
    ('the workflow', '\n          maxFiles: 0', <WorkflowSource>[]),
    (
      'a patch',
      '',
      [
        layer(
          '  - {op: set, path: "kinds[id=chapter].formats[id=chapter-v1]'
          '.testLock.maxFiles", value: 0}',
        ),
      ],
    ),
  ]) {
    test('a bad limit is reported on its own line in $label', () async {
      final text = '${chapter}modules: [default]\n'
          .replaceFirst('initial: writing', '''initial: writing
        testLock:
          directory: test
          marker: PENDING$limit''')
          .replaceFirst('command: submit', '''command: submit
    guards: [{id: seal, name: testLockManifest}]''');
      final file = patches.isEmpty ? 'fiction.yaml' : 'team.yaml';
      final expected = patches.isEmpty
          ? text.split('\n').indexWhere((l) => l.contains('maxFiles')) + 1
          : 4;
      await expectLater(
        loadWorkflow(project: source(text), patches: patches),
        throwsA(
          isA<FormatException>().having(
            (e) =>
                RegExp(r'\w+\.yaml:\d+')
                    .allMatches(e.message)
                    .map((m) => m[0])
                    .toSet(),
            'locations',
            {'$file:$expected'},
          ),
        ),
      );
    });
  }

  test('an error that names no declared key keeps the setting line', () async {
    final text =
        '${chapter}modules: [cycles, default]\n'
        'reviewCycles:\n'
        '  plan: {rounds: 0}\n'
        '  "": {rounds: 2}\n';
    final line =
        text.split('\n').indexWhere((l) => l.contains('rounds: 0')) + 1;
    await expectLater(
      loadWorkflow(project: source(text)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'refusal',
          startsWith('[cycles.invalid_rounds] fiction.yaml:$line: '),
        ),
      ),
    );
  });

  test(
    'an unsealed unit outside the lock sources is not told to lock',
    () async {
      final c = await lockScene(child: false);
      await _workflow(c, [
        (
          '\nsteps:\n',
          '  - {id: story-v3-parked, formatRef: story-v3, status: parked}\n',
        ),
        (
          '\ntransitions:\n',
          '''
  - id: story-v3-park
    command: park
    actor: author
    suggest: false
    edges: [{id: park-open, from: story-v3-open, to: story-v3-parked}]
''',
        ),
      ]);
      String? target() => waitingTargetTransitionOf(_graph(c), storyId)?.action;
      expect(target(), 'lock-tests');
      await c.s.write('park', storyId, agent: author);
      expect(c.status, 'parked');
      expect(target(), isNull);
    },
  );

  test('a leaf whose own format locks tests is no waiting parent', () async {
    final c = await lockScene();
    await _workflow(c, [
      (
        '\n        initial: task-v2-open',
        '\n        testLock: {directory: test, marker: PENDING}',
      ),
      (
        '\ntransitions:\n',
        '''
  - id: task-v2-lock
    command: lock-task
    actor: author
    suggest: false
    requiredFields: [report]
    guards: [{id: seal, name: testLockManifest}]
    edges: [{id: seal-open, from: task-v2-open, to: task-v2-open, loop: test-locks}]
''',
      ),
    ]);
    expect(waitingTargetTransitionOf(_graph(c), first), isNull);
    final next = data(await c.s.run(['next']));
    expect(rows(next, 'parents').map((p) => p['id']), [storyId]);
  });

  test(
    'lock errors follow earlier graph errors and precede status errors',
    () async {
      final c = await lockScene();
      checkout(c, other, {spec: assertion});
      await lockFiles(c);
      await c.s.write('start', first, agent: 'maker');
      final sibling = await c.s.create(work(storyId), parent: epicId);
      final graph = _graph(c, {
        first: {
          'parent': sibling,
          'depends': [second],
        },
      });
      expect(graph.diagnostics.map((e) => (e.rule, e.location)), [
        ('graph.missing_dependency', first),
        ('test_lock.invalid_task', storyId),
        ('test_lock.ancestor_unlocked', first),
      ]);
    },
  );

  test('a stored retirement needs a suite and the direct child', () async {
    final c = await lockScene();
    checkout(c, other, {spec: assertion, helper: correction});
    await lockFiles(
      c,
      input: manifest(
        other,
        files: [
          {'path': helper},
          {'path': spec},
        ],
      ),
    );
    await c.s.write('drop', first, reason: 'Removed');
    await c.complete();
    checkout(c, candidate, {helper: correction}, parent: other);
    await c.submit();
    final sibling = await c.s.create(work(storyId), parent: epicId);
    List<Diagnostic> retirements(GraphSnapshot graph) => [
      for (final e
          in shippedDefaultModule
              .internalChecks['testLockManifest']!
              .graphInvariant!(graph))
        if (e.rule == 'test_lock.invalid_retirement') e,
    ];
    expect(_graph(c).diagnostics, isEmpty);
    final moved = _graph(c, {
      first: {'parent': sibling},
    });
    expect(
      retirements(moved).single.reason,
      allOf(contains(spec), contains(first)),
    );

    // Only the helper's path is wrong here: its task was introduced, dropped
    // and is still the direct child.
    final graph = _graph(c);
    final state = testLockStateOf(graph, storyId)!;
    state.retiredProofClaims.add((position: 9, path: helper, task: first));
    expect(retirements(graph).single.reason, contains(helper));
  });
}
