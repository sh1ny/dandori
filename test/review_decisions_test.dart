import 'support/review_round.dart';

void main() {
  for (final (side, n, severity, blocks) in [
    ('new', 4, 'major', false),
    ('new', 4, 'critical', true),
    ('new', 3, 'major', true),
    ('old', 4, 'major', true),
    ('new', 3, 'moderate', false),
  ]) {
    test('$side line $n at $severity respects changed scope', () async {
      final s = Session([
        change(
          reviewPlan(),
          text: {'What': 'Keep this line\nDelete this line'},
        ),
      ]);
      await verdict(s);
      await s.write('revise', planId, agent: author);
      await resubmit(s, {'What': 'Inserted line\nKeep this line'});
      final issues = [
        finding(
          severity: severity,
          at: citation(side: side, line: n),
        ),
      ];
      await verdict(
        s,
        findings: [finding(at: citation(side: 'old', line: 3))],
        request: true,
        code: 1,
      );
      await verdict(
        s,
        findings: [finding(at: citation(side: 'old', line: 3))],
        code: 1,
      );
      await verdict(s, request: !blocks, findings: issues, code: 1);
      await verdict(s, request: blocks, findings: issues);
      expect(s.item(planId).fields['status'], blocks ? 'draft' : 'passed');
    });
  }

  test(
    'a blocker can stay open across an empty diff but cannot disappear',
    () async {
      final s = Session([reviewPlan()]);
      await verdict(
        s,
        request: true,
        findings: [
          finding(),
          finding(severity: 'moderate'),
          finding(effect: 'The label is lost.'),
        ],
      );
      await resubmit(s);
      expect((await packet(s))['diff'], isEmpty);
      final open = decision('1.1', 'open');
      final fixed = decision('1.3', 'resolved');
      for (final decisions in <List<Fields>>[
        [open],
        [open, fixed, fixed],
        [open, fixed, decision('1.2', 'open')],
        [open, fixed, decision('9.9', 'open')],
        [open, decision('1.3', 'ignored')],
        [
          open,
          {...fixed, 'reason': ' '},
        ],
        [
          open,
          {...fixed, 'id': 1},
        ],
      ]) {
        await verdict(s, request: true, decisions: decisions, code: 1);
      }
      await verdict(s, decisions: [open, fixed], code: 1);
      await verdict(
        s,
        request: true,
        decisions: [open, fixed],
        agent: 'different-reviewer',
      );
      await resubmit(s);
      final p = await packet(s);
      expect(rows(p, 'findings').map((e) => e['id']), ['1.1', '1.2', '1.3']);
      expect(jsonEncode(p), contains(fixed['reason']));
      expect(jsonEncode(p), contains(open['reason']));
      final done = decision('1.1', 'resolved');
      await verdict(s, decisions: [done, fixed], code: 1);
      await verdict(s, decisions: [done]);
      expect(s.item(planId).fields['status'], 'passed');
    },
  );

  test('earlier issues sort by number rather than string', () async {
    final s = Session([reviewPlan()]);
    await verdict(
      s,
      request: true,
      findings: [
        finding(),
        for (var i = 2; i <= 11; i++)
          finding(severity: 'suggestion', effect: 'Add example $i.'),
      ],
    );
    await resubmit(s);
    expect(rows(await packet(s), 'findings').map((e) => e['id']), [
      for (var i = 1; i <= 11; i++) '1.$i',
    ]);
  });
}
