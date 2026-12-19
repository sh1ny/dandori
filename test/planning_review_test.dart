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
      await lockFiles(c);
      await c.submit(code: 1);
      await completeGenerated(c);
      for (final json in [true, false]) {
        final out = await c.s.run(['next', '--plan', c.id], json: json);
        expect(out.out, contains('submit-code'));
        expect(out.out, contains(c.s.revision(c.id)));
      }
      checkout(c, fix, {spec: correction});
      await c.submit(code: 1);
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
        await c.verdict(input: report, agent: actor, code: 1);
      }
      await c.finish(code: 1);
      await c.verdict();
      await c.finish(input: {...c.evidence(), 'pass': 3}, code: 1);
      await c.finish(
        input: {...c.evidence(), 'conclusion': 'failure'},
        code: 1,
      );
      c.git.add(head, {file: changed, spec: correction}, [candidate]);
      await c.finish(input: {...c.evidence(), 'tested': head}, code: 1);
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
      await c.submit(code: 1);
      await c.release();
      await c.submit(code: 1);
      c.implementer = 'replacement';
      await c.submit();
      expect((await c.packet())['round'], 4);
      await c.verdict(code: 1);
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
      await c.submit(code: 1);
      final id = await c.s.create(proposal());
      await c.s.write('drop', c.id, reason: 'Continue under $id');
      expect(c.status, 'dropped');
      expect(c.s.item(id).fields['status'], 'draft');
      await c.s.task(id, code: 1);
      await reopen(c);
    },
  );
}
