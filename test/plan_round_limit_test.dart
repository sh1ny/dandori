import 'support/planning.dart';

Future<ConfiguredWorkflow> _workflow(int rounds) => loadWorkflow(
  patches: [
    layer('  - {op: set, path: reviewCycles.plan.rounds, value: $rounds}'),
  ],
);

Future<void> _exhausted(Project s) async {
  refused(
    await s.write('submit', planId, agent: author, code: 1),
    'review.round_limit',
  );
  await s.run(['check']);
}

void main() {
  test(
    'withdrawal and bad reports spend nothing; the final pass counts',
    () async {
      final s = Project(await _workflow(2), [proposal()]);
      await resubmit(s);
      await s.write('withdraw', planId, agent: author);
      s.runner = await _workflow(1);
      await resubmit(s);
      await verdict(s, input: '{}', code: 1);
      await verdict(s, preview: true);
      await verdict(s, request: true, findings: [finding()]);
      await resubmit(s);
      expect((await packet(s))['round'], 2);
      await verdict(s, decisions: [decision('1.1', 'resolved')]);
      expect(s.item(planId).fields['status'], 'passed');
      final reopened = Project(await _workflow(5), [s.item(planId)]);
      await reopened.run(['check']);
      await reopened.write('revise', planId, agent: author);
      await _exhausted(reopened);
    },
  );

  test('a last request survives a higher limit before the verdict', () async {
    final s = Project(await _workflow(1), [proposal()]);
    await resubmit(s);
    final reopened = Project(await _workflow(4), [s.item(planId)]);
    await verdict(reopened, request: true, findings: [finding()]);
    expect(reopened.item(planId).fields['status'], 'draft');
    await _exhausted(reopened);
    await reopened.write('drop', planId, reason: 'Replan');
  });

  test('an old submit without a round setting means three', () async {
    final s = Project(await loadWorkflow(), [reviewPlan()]);
    for (var round = 1; round <= 3; round++) {
      if (round > 1) await resubmit(s);
      await verdict(s);
      await s.write('revise', planId, agent: author);
    }
    await _exhausted(s);
  });

  test('legacy review ignores a lower current limit', () async {
    final s = Project(await _workflow(1), [reviewPlan()]);
    await verdict(s, request: true, findings: [finding()]);
    await resubmit(s);
    await verdict(s, request: true, decisions: [decision('1.1', 'open')]);
    await resubmit(s);
    await verdict(s, decisions: [decision('1.1', 'resolved')]);
    await s.write('revise', planId, agent: author);
    await _exhausted(s);
  });

  test('a pinned history cannot exceed its recorded budget', () async {
    final s = Project(await loadWorkflow(), [proposal()]);
    await resubmit(s);
    await verdict(s);
    await s.write('revise', planId, agent: author);
    await resubmit(s);
    await verdict(s);
    await s.run(['check']);
    expect(history(s.item(planId))[1]['roundLimit'], 3);
    for (final bad in [0, '3', 1]) {
      await s.invalidHistory(planId, (events) => events[1]['roundLimit'] = bad);
    }
  });
}
