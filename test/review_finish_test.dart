@Tags(['pending'])
library;

import 'support/code_review.dart';

void main() {
  test(
    'live story stops epic; no shortcut past review or blocked ancestors',
    () async {
      final c = await Scene.open();
      await c.s.write(
        'finish',
        c.id,
        reason: 'tests pass',
        agent: 'builder',
        code: 1,
      );
      await c.s.write('finish', epicId, reason: 'done', code: 1);
      await c.s.write('block', epicId, reason: 'hold');
      await c.submit(code: 1);
      await c.s.write('resume', epicId);
      await c.submit();
      await c.finish(code: 1);
      await c.verdict();
      await c.s.write('block', epicId, reason: 'hold');
      await c.finish(code: 1);
      await c.s.write('resume', epicId);
      await c.finish();
      await c.s.write('finish', epicId, reason: 'done');
      expect(c.s.item(epicId).fields['status'], 'done');
    },
  );
  test(
    'require latest pass, valid link, complete run identity and success',
    () async {
      final c = await Scene.open();
      await c.submit();
      await c.verdict();
      final old = c.evidence();
      await c.withdraw(passed: true);
      await c.submit();
      await c.verdict();
      await c.finish(input: old, code: 1);
      for (final change in <Fields>[
        for (final status in ['pending', 'cancelled', 'failure'])
          {'conclusion': status},
        {'url': 'http://ci.example/run'},
        {'url': 'https://user:pw@ci.example/run'},
        {'url': 'https://ci.example'},
        {'candidate': base},
        {'attempt': 0},
        {'tested': other},
      ]) {
        await c.finish(input: {...c.evidence(), ...change}, code: 1);
      }
      for (final key in c.evidence().keys) {
        await c.finish(input: c.evidence()..remove(key), code: 1);
      }
      await c.finish(preview: true);
      expect(c.status, 'reviewed');
      await c.finish();
      expect(c.status, 'done');
      await c.s.invalidHistory(c.id, (events) => events.last.remove('report'));
    },
  );
  test('tested descendant and checkout each match the reviewed tree', () async {
    final c = await Scene.open();
    await c.submit();
    await c.verdict();
    final g = c.git;
    g.add(
      head,
      {file: changed, '.dandori/plans/p-1/plan.md': 'receipt'},
      [candidate],
    );
    g.add(other, {file: changed}, []);
    g.add(
      fix,
      {file: changed, '.dandori/workflow.yaml': 'different'},
      [candidate],
    );
    for (final bad in [other, fix]) {
      await c.finish(input: {...c.evidence(), 'tested': bad}, code: 1);
    }
    g.current = fix;
    await c.finish(code: 1);
    g.current = head;
    await c.finish(input: {...c.evidence(), 'tested': head});
    expect(c.status, 'done');
    expect(jsonEncode(c.events.last), contains(head));
    expect(jsonEncode(c.events.last), contains(candidate));
  });
  test('actual PR merge is distinct from the event head and the reviewed candidate', () async {
    final c = await Scene.open();
    await c.submit();
    await c.verdict();
    final g = c.git;
    g.add(
      head,
      {file: changed, '.dandori/plans/p-1/plan.md': 'H'},
      [candidate],
    );
    g.current = head;
    g.add(other, {file: original}, [base]);
    final evidence = {
      ...c.evidence(),
      'tested': merge,
      'checkout': 'pr-merge',
      'pr': 34,
      'head': head,
    };
    await c.finish(input: evidence, code: 1);
    g.add(merge, {file: changed}, [head, other]);
    await c.finish(input: evidence, code: 1);
    g.add(merge, {file: changed, 'base.txt': 'other'}, [other, head]);
    await c.finish(input: evidence, code: 1);
    g.add(merge, {file: changed}, [other, head]);
    await c.finish(input: {...evidence, 'tested': head}, code: 1);
    await c.finish(input: {...evidence, 'head': candidate}, code: 1);
    await c.finish(input: evidence);
    final receipt = jsonEncode(c.events.last);
    for (final fact in [candidate, head, merge, evidence['url']]) {
      expect(receipt, contains(fact));
    }
    g.trees.clear();
    g.links.clear();
    final calls = g.calls;
    await c.restart();
    expect(g.calls, calls);
  });
  test('a new committed tree requires withdrawal before verdict', () async {
    final c = await Scene.open();
    await c.submit();
    c.git.add(fix, {file: 'different'}, [candidate]);
    c.git.current = fix;
    await c.verdict(input: c.envelope(sha: candidate), code: 1);
    await c.withdraw();
    await c.submit();
    expect(c.submission['candidate'], fix);
  });
}
