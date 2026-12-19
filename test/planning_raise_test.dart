@Tags(['pending'])
library;

import 'support/planning.dart';

void main() {
  for (final (n, rank, roles) in [
    (99, 1, core),
    (100, 2, medium),
    (399, 2, medium),
    (400, 3, high),
  ]) {
    test('$n counted lines plus 120 locked lines select rank $rank', () async {
      final text = 'check();\n' * 120;
      final c = await ready(
        test: text,
        extra: {'lib/scan.dart': 'call();\n' * n},
        code: original,
      );
      await c.submit();
      if (rank > 1) {
        expect(c.status, 'awaiting-code-acceptance');
        await reopen(c);
        refused(
          await c.s.run(['code-review', c.id], code: 1),
          'code_review.unavailable',
        );
        refused(await c.verdict(roles: roles, code: 1), 'states.transition');
        refused(await c.finish(code: 1), 'states.transition');
        c.s.answer = 'accept ${c.id}';
        refused(
          await c.s.write('accept', c.id, agent: 'maker', code: 1),
          'states.actor',
        );
        await c.s.write('accept', c.id);
        expect(c.s.prompts.single, contains(candidate));
        await c.s.invalidHistory(c.id, (events) => events.removeLast());
      } else {
        expect(c.s.prompts, isEmpty);
      }
      final packet = await c.packet('correctness');
      expect(packet['rank'], rank);
      expect(rows(await c.packet(), 'reviewers').map((r) => r['id']), roles);
      expect(jsonEncode(packet['diff']), contains('check();'));
      expect(jsonEncode(c.submission), contains(':${n + 120}'));
      expect(jsonEncode(c.submission), contains(':$n'));
      await c.verdict(roles: roles);
      await c.finish();
      expect(c.status, 'done');
    });
  }
  test(
    'withdraw before correction, retain raise debt and bind the new candidate',
    () async {
      final c = await ready(extra: {'test/extra.dart': 'line\n' * 100});
      await c.submit();
      expect(c.status, 'awaiting-code-acceptance');
      checkout(c, fix, {spec: correction});
      c.s.answer = 'approve-test ${c.id}';
      refused(await approve(c, assertion, fix, code: 1), 'states.transition');
      c.s.answer = 'accept ${c.id}';
      problem(
        await c.s.write('accept', c.id, code: 1),
        'does not match candidate',
      );
      await c.withdraw();
      await reopen(c);
      c.s.answer = 'approve-test ${c.id}';
      await approve(c, assertion, fix);
      await c.submit();
      expect(c.status, 'awaiting-code-acceptance');
      c.s.answer = 'accept ${c.id}';
      await c.s.write('accept', c.id);
      expect(c.s.prompts.last, contains(fix));
      expect((await c.packet())['rank'], 2);
      await c.withdraw();
      await c.submit();
      expect((await c.packet())['round'], 1);
    },
  );
  test(
    'locked sensitive paths keep non-size signals and require full design',
    () async {
      final c = await released();
      const path = 'test/auth/check.dart';
      checkout(c, candidate, {path: assertion});
      await lockFiles(
        c,
        input: manifest(
          candidate,
          files: [
            {'path': path},
          ],
        ),
      );
      await completeGenerated(c);
      refused(await c.submit(code: 1), 'code_review.supplement_required');
      await c.submit(extra: {'supplement': supplement});
      expect(c.status, 'awaiting-code-acceptance');
      c.s.answer = 'accept ${c.id}';
      await c.s.write('accept', c.id);
      expect((await c.packet())['rank'], 3);
    },
  );
  test(
    'accept once, keep the dropped floor and add roles on a later raise',
    () async {
      final c = await proposalScene(
        input: brief(bullets: ['involved | Print.', 'simple | Scan.']),
      );
      await releaseWork(c);
      c.s.answer = 'accept ${c.id}';
      await releaseWork(c, accept: true);
      await lockFiles(c, input: manifest(candidate, files: []));
      for (final t in children(c)) {
        if (t.fields['complexity'] == 'involved') {
          await c.s.write('drop', idOf(t), reason: 'Omit.');
        } else {
          await c.s.write('start', idOf(t));
          await c.s.write('finish', idOf(t), reason: 'Scan.');
        }
      }
      await c.submit();
      expect((await c.packet())['rank'], 2);
      await c.withdraw();
      checkout(c, fix, {'extra': 'x\n' * 400});
      await c.submit();
      expect((await c.packet())['rank'], 3);
      expect(c.s.prompts, hasLength(1));
    },
  );
}
