import 'support/session.dart';

void main() {
  test(
    'next skips blocked and waiting tasks and never claims the result',
    () async {
      final s = Session([
        plan(),
        work(storyId, status: 'blocked'),
        work(first, parent: storyId),
        work(second, depends: [first]),
        work(third, assignee: 'sam', refs: ['$planId#db']),
      ]);
      final next = data(await s.run(['next', '--plan', '12345678']));
      expect(next['id'], third);
      expect(next['context'], data(await s.run(['show', third]))['context']);
      expect(next['context'].toString(), contains('Keep the receipt.'));
      expect(next['next'].toString(), contains('start'));
      expect(next['next'].toString(), contains(s.revision(third)));
      expect(data(await s.run(['next', '--person', owner]))['item'], isNull);
      expect(s.store.writes, 0);
      for (final id in [first, second, third]) {
        await s.write('start', id, code: 1);
      }
      await s.write('start', third, person: 'sam', agent: 'helper');
      expect(s.item(third).fields['status'], 'active');
      await s.write('start', third, person: 'sam', code: 1);
    },
  );

  test(
    'tree order wins among ready tasks and dependencies unlock on finish',
    () async {
      final s = Session([
        plan(),
        work(third, parent: storyId),
        work(storyId),
        work(first),
        work(second, depends: [third]),
      ]);
      expect(data(await s.run(['next']))['id'], third);
      await s.write('start', third);
      await s.write('start', second, code: 1);
      await s.write('finish', third, reason: 'Receipt saved');
      await s.write('start', second);
      expect(s.item(second).fields['status'], 'active');
      expect(data(await s.run(['next']))['id'], first);
    },
  );

  for (final state in ['open', 'active']) {
    test('restore $state after a block and Notes edit', () async {
      final s = Session([plan(), work(first, status: state)]);
      await s.write('block', first, code: 2);
      await s.write('block', first, reason: 'Awaiting input', agent: 'helper');
      expect(history(s.item(first)).last['reason'], 'Awaiting input');
      await s.write(
        'replace',
        first,
        args: ['--section', 'Notes'],
        text: 'Input arrived',
      );
      await s.write('finish', first, reason: 'Early', code: 1);
      await s.write('resume', first);
      expect(s.item(first).fields['status'], state);
      expect(s.item(first).sections['Notes'], 'Input arrived');
    });
  }

  test('block ancestor prevents resume and finish until cleared', () async {
    final s = Session([
      plan(),
      work(storyId),
      work(first, parent: storyId, status: 'active'),
    ]);
    await s.write('block', storyId, reason: 'Hold');
    await s.write('finish', first, reason: 'Premature', code: 1);
    await s.write('block', first, reason: 'Hold task');
    await s.write('resume', first, code: 1);
    await s.write('resume', storyId);
    await s.write('resume', first);
    expect(s.item(first).fields['status'], 'active');
  });

  test('each parent needs its own decision and evidence', () async {
    final s = Session([
      plan(),
      work(epicId),
      work(storyId, parent: epicId, assignee: 'sam'),
      work(first, parent: storyId, status: 'active'),
      work(second, parent: storyId, status: 'dropped'),
    ]);
    await s.write('finish', storyId, person: 'sam', reason: 'Early', code: 1);
    await s.write('finish', first, code: 2);
    await s.write('finish', first, reason: 'Checked scan');
    for (final (id, person) in [
      (storyId, 'sam'),
      (epicId, owner),
      (planId, owner),
    ]) {
      final result = data(await s.run(['next']));
      expect(result['item'], isNull);
      final parent = (result['parents'] as List).single as Fields;
      expect(parent['id'], id);
      expect(parent['person'], person);
      expect(parent['prerequisite'], isNull);
      for (final token in ['finish', id, person, s.revision(id), '--reason']) {
        expect(parent['command'], contains(token));
      }
      final plain = await s.run(['next'], json: false);
      expect(plain.out, contains(parent['command'] as String));
      expect(s.item(id).fields['status'], id == planId ? 'accepted' : 'open');
      if (id == planId)
        await s.write(
          'finish',
          id,
          agent: author,
          reason: 'Not owner',
          code: 1,
        );
      await s.write('finish', id, person: person, reason: 'Criteria met');
      expect(s.item(id).fields['status'], 'done');
      expect(history(s.item(id)).last['reason'], 'Criteria met');
    }
    expect(data(await s.run(['next']))['parents'], isEmpty);
  });

  test(
    'report all waiting parents even when finish is not yet possible',
    () async {
      final s = Session([
        plan(),
        work(epicId, status: 'blocked'),
        work(storyId),
        work(first, parent: epicId, status: 'done'),
        work(second, parent: storyId, status: 'dropped'),
      ]);
      final parents = (data(await s.run(['next']))['parents'] as List)
          .cast<Fields>();
      expect(parents.map((p) => p['id']), [epicId, storyId]);
      for (final p in parents) {
        expect(p['prerequisite'], isNotEmpty);
        await s.write(
          'finish',
          p['id'] as String,
          reason: 'Premature',
          code: 1,
        );
      }
      await Session([plan()]).write('finish', planId, reason: 'Empty', code: 1);
    },
  );

  for (final status in ['draft', 'review', 'passed', 'accepted']) {
    test(
      'owner can drop a $status proposal and preserve existing locks',
      () async {
        final item = plan(status: status);
        final s = Session([item]);
        await s.write('drop', planId, reason: 'Canceled');
        expect(s.item(planId).fields['status'], 'dropped');
        expect(s.item(planId).fields['locks'], item.fields['locks']);
        await s.write('drop', planId, reason: 'Again', code: 1);
      },
    );
  }

  test(
    'dropping blocked and active work closes it without finishing it',
    () async {
      final s = Session([
        plan(),
        work(first, status: 'blocked'),
        work(second, status: 'active'),
      ]);
      for (final id in [first, second]) {
        await s.write('drop', id, reason: 'Canceled');
        expect(s.item(id).fields['status'], 'dropped');
        await s.write('start', id, code: 1);
      }
      await s.write('finish', planId, reason: 'All dropped', code: 1);
    },
  );

  test('only an owner can drop and must close dependants first', () async {
    final s = Session([
      plan(),
      work(first),
      work(second, depends: [first]),
    ]);
    await s.write('drop', first, reason: 'Dependency', code: 1);
    await s.write('drop', planId, reason: 'Live children', code: 1);
    await s.write(
      'drop',
      second,
      agent: author,
      reason: 'No authority',
      code: 1,
    );
    for (final id in [second, first, planId]) {
      await s.write('drop', id, reason: 'Obsolete');
      expect(s.item(id).fields['status'], 'dropped');
    }
  });
}
