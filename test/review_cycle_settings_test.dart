import 'support/planning.dart';

void main() {
  test('each cycle defaults to three without a step override', () async {
    final s = Project(await loadWorkflow(), [proposal()]);
    await resubmit(s);
    expect(history(s.item(planId)).last['roundLimit'], 3);
    final c = await Scene.open();
    await c.submit();
    expect((c.submission['policy'] as Fields)['roundLimit'], 3);
  });

  test('step limits win above and below independent cycle limits', () async {
    final patch = layer('''
  - {op: set, path: reviewCycles.plan.rounds, value: 1}
  - {op: set, path: reviewCycles.code.rounds, value: 4}
  - {op: set, path: "steps[id=plan-v3-review].roundLimit", value: 2}
  - {op: set, path: "steps[id=story-review].roundLimit", value: 1}''');
    final s = Project(await loadWorkflow(patches: [patch]), [proposal()]);
    await resubmit(s);
    await verdict(s, request: true, findings: [finding()]);
    await resubmit(s);
    await verdict(s, decisions: [decision('1.1', 'resolved')]);
    await s.write('revise', planId, agent: author);
    refused(
      await s.write('submit', planId, agent: author, code: 1),
      'review.round_limit',
    );
    final c = await Scene.open(patches: [patch]);
    await c.submit();
    await c.verdict(request: true, findings: [issue()]);
    expect(c.status, 'handoff');
    final change = await proposalScene(patches: [patch]);
    expect(change.events.last['roundLimit'], 1);
  });

  test('a code-only patch leaves the plan budget unchanged', () async {
    final patch = layer(
      '  - {op: set, path: reviewCycles.code.rounds, value: 5}',
    );
    final s = Project(await loadWorkflow(patches: [patch]), [proposal()]);
    await resubmit(s);
    expect(history(s.item(planId)).last['roundLimit'], 3);
    final c = await Scene.open(patches: [patch]);
    await c.submit();
    expect((c.submission['policy'] as Fields)['roundLimit'], 5);
  });

  for (final cycle in ['plan', 'code']) {
    test('$cycle rounds must be positive integers', () async {
      Future<ConfiguredWorkflow> load(String value) => loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: reviewCycles.$cycle.rounds, value: $value}',
          ),
        ],
      );
      await load('2');
      for (final bad in ['0', '-1', 'true', '"2"', 'null']) {
        await expectLater(load(bad), throwsFormatException);
      }
    });
  }
}
