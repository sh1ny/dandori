import 'support/guard.dart';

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

void main() {
  test('the read view rejects both writes even with exclusion', () async {
    final db = Memory([plan()]);
    final view = ReadView(db);
    await view.locked((s) async {
      await expectLater(s.create(work(first)), throwsStateError);
      await expectLater(
        s.replace(planId, s.get(planId)!.revision, plan(status: 'done')),
        throwsStateError,
      );
    });
    expect(view.denied, 2);
    expect(db.writes, 0);
    expect(db.rows.single.item.fields['status'], 'accepted');
  });
  for (final split in [false, true]) {
    test(
      'immediate routes refuse drift and publish once, split=$split',
      () async {
        expect(
          await immediate(split),
          containsAll([
            'plan:import',
            'plan:replace',
            'change:pass',
            'task:start',
            'epic:finish',
            'story:drop',
          ]),
        );
      },
    );
  }
  test(
    'ordered sources are checked inside the same lock, never on a preview',
    () async {
      final layers = [
        formats(['plan']),
        v3,
      ];
      for (final fault in [
        'rename',
        'remove',
        'reorder',
        'content',
        'read',
        'none',
      ]) {
        final s = Session([plan(status: 'draft')]);
        var reads = 0;
        final runner = await loadWorkflow(
          patches: layers,
          rereadSources: () async {
            expect(s.store.held, isTrue);
            reads++;
            return switch (fault) {
              'rename' => [(name: 'new', bytes: layers.first.bytes), v3],
              'remove' => [v3],
              'reorder' => layers.reversed.toList(),
              'content' => [source('different', layers.first.name), v3],
              'read' => throw StateError('unreadable'),
              _ => layers,
            };
          },
        );
        final args = edit(s.store.rows.single);
        final preview = await command(runner, s.store, s, [
          ...args,
          '--dry-run',
        ], text: 'Updated');
        expect(data(preview)['preview'], true);
        expect(s.store.writes, 0);
        expect(reads, 0);
        final result = await command(runner, s.store, s, args, text: 'Updated');
        expect(reads, 1);
        if (fault == 'none') {
          expect(result.code, 0);
          expect(s.store.writes, 1);
        } else {
          refused(result, 'workflow.configuration_changed');
          expect(s.store.writes, 0);
        }
      }
    },
  );
  test(
    'stale replacement and unrelated unimported edits cannot write',
    () async {
      final s = Session([plan(status: 'draft')]);
      await s.write(
        'replace',
        planId,
        rev: '0' * 64,
        args: ['--section', 'Notes'],
        text: 'late',
        code: 1,
      );
      s.store.rows[0] = saved(s.item(planId), ['Why']);
      s.store.rows.add(saved(plan(id: otherPlan, status: 'draft'), ['Notes']));
      await s.write('import', planId, reason: 'One edit', code: 1);
      expect(s.store.writes, 0);
    },
  );
}
