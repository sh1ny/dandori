@Tags(['pending'])
library;

import 'support/planning.dart';
import 'support/rejections.dart';

void main() {
  test(
    'one combined review protects proposal locks and requires matched CI',
    () async {
      final c = await released(
        input: brief(bullets: ['simple | Scan.', 'simple | Print.']),
      );
      final locks = c.s.item(c.id).fields['locks'];
      expect(locks, contains('Work'));
      checkout(c, other, {spec: assertion});
      problem(
        await c.s.write('start', idOf(children(c).first), code: 1),
        'lock-tests',
      );
      await lockFiles(c);
      refused(await c.submit(code: 1), 'graph.live_child');
      for (final scope in ['Scan.', 'Print.']) {
        final id =
            data(await c.s.run(['next', '--plan', c.id]))['id'] as String;
        expect(c.s.item(id).sections['Work'], scope);
        await c.s.write('start', id, agent: 'maker');
        await c.s.write('finish', id, agent: 'maker', reason: 'Read.');
      }
      for (final json in [true, false]) {
        final out = await c.s.run(['next', '--plan', c.id], json: json);
        expect(out.out, contains('submit-code'));
        expect(out.out, contains(c.s.revision(c.id)));
      }
      checkout(c, fix, {spec: correction});
      problem(await c.submit(code: 1), spec);
      checkout(c, candidate, {spec: assertion});
      await c.submit();
      expect(rows(await c.packet(), 'reviewers').map((r) => r['id']), core);
      final packet = jsonEncode(await c.packet('correctness'));
      for (final text in [
        'A clerk repeats a scan.',
        'Keep the original receipt.',
        'Parcel clerks',
      ]) {
        expect(packet, contains(text));
      }
      for (final actor in ['builder', 'maker']) {
        final report = c.envelope();
        rows(report, 'reports').single['agent'] = actor;
        refused(
          await c.verdict(input: report, agent: actor, code: 1),
          'code_review.excluded_actor',
        );
      }
      refused(await c.finish(code: 1), 'states.transition');
      await c.verdict();
      refused(
        await c.finish(input: {...c.evidence(), 'pass': 3}, code: 1),
        'code_review.stale_pass',
      );
      refused(
        await c.finish(
          input: {...c.evidence(), 'conclusion': 'failure'},
          code: 1,
        ),
        'code_review.ci_not_success',
      );
      c.git.add(head, {file: 'unreviewed', spec: assertion}, [candidate]);
      refused(
        await c.finish(input: {...c.evidence(), 'tested': head}, code: 1),
        'code_review.tested_mismatch',
      );
      await c.finish();
      expect(c.status, 'done');
      expect(c.s.item(c.id).fields['locks'], locks);
      await reopen(c);
    },
  );
  test(
    'three requests require handoff and preserve the original open blocker',
    () async {
      final c = await ready();
      await reject(c, 3);
      expect(c.status, 'handoff');
      await reopen(c);
      refused(await c.submit(code: 1), 'states.transition');
      await c.release();
      refused(await c.submit(code: 1), 'code_review.wrong_implementer');
      c.implementer = 'replacement';
      await c.submit();
      expect((await c.packet())['round'], 4);
      refused(await c.verdict(code: 1), 'code_review.missing_decisions');
      await c.verdict(decisions: [decision('1.correctness.1', 'resolved')]);
      await c.finish();
      expect(c.status, 'done');
    },
  );
  test(
    'all dropped work cannot ship or convey a pass to a successor',
    () async {
      final c = await released();
      await lockFiles(c, input: manifest(candidate, files: []));
      await c.s.write(
        'drop',
        idOf(children(c).single),
        reason: 'Needs a migration.',
      );
      refused(await c.submit(code: 1), 'graph.no_done_child');
      final id = await c.s.create(proposal());
      await c.s.write('drop', c.id, reason: 'Continue under $id');
      expect(c.status, 'dropped');
      expect(c.s.item(id).fields['status'], 'draft');
      refused(
        await rejectCreate(c.s, taskBody(), parent: id),
        'states.parent_state',
      );
      await reopen(c);
    },
  );
}
