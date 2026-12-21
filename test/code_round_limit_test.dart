import 'support/planning.dart';

WorkflowSource _limit(int rounds) =>
    layer('  - {op: set, path: reviewCycles.code.rounds, value: $rounds}');

void main() {
  test(
    'a change pins code separately and a final pass permits finish',
    () async {
      final c = await ready();
      await reopen(c, patches: [_limit(1)]);
      await c.submit();
      await c.withdraw();
      await reopen(c, patches: [_limit(4)]);
      await c.submit();
      expect(c.submission['batchRound'], 1);
      await c.verdict();
      await c.finish(preview: true);
      await c.withdraw(passed: true);
      expect(c.status, 'handoff');
      await c.submit(code: 1);
      await reopen(c);
      expect(c.status, 'handoff');
    },
  );

  test(
    'one verdict across all roles spends one round, even after reload',
    () async {
      final c = await Scene.open(hit: 'components', patches: [_limit(2)]);
      await c.submit();
      await c.restart(patches: [_limit(1)]);
      await c.verdict(roles: medium, request: true, findings: [issue()]);
      expect(c.status, 'fixing');
      await c.submit();
      await c.restart(patches: [_limit(4)]);
      await c.verdict(
        roles: medium,
        request: true,
        decisions: [decision('1.correctness.1', 'open')],
      );
      expect(c.status, 'handoff');
      await c.restart();
    },
  );

  test('only an owner swap opens a new batch, not a new lifetime', () async {
    final c = await Scene.open(patches: [_limit(1)]);
    await c.submit();
    await c.verdict(request: true, findings: [issue()]);
    expect(c.status, 'handoff');
    await c.restart(patches: [_limit(4)]);
    await c.submit(code: 1);
    await c.release(agent: author, code: 1);
    await c.release(next: c.implementer, code: 1);
    await c.release();
    await c.submit(code: 1);
    c.implementer = 'replacement';
    await c.submit();
    expect(c.submission['round'], 2);
    expect(c.submission['batchRound'], 1);
    await c.verdict(code: 1);
    await c.verdict(decisions: [decision('1.correctness.1', 'resolved')]);
    await c.withdraw(passed: true);
    expect(c.status, 'handoff');
  });

  for (final removePolicy in [false, true]) {
    test(
      'legacy code defaults to three, missing policy: $removePolicy',
      () async {
        final c = await Scene.open();
        await c.submit();
        final events = (jsonDecode(jsonEncode(c.events)) as List)
            .cast<Fields>();
        final report = events.last['report'] as Fields;
        if (removePolicy) {
          report.remove('policy');
        } else {
          (report['policy'] as Fields).remove('roundLimit');
        }
        final old = Project(c.s.runner, [
          for (final row in c.s.store.rows)
            if (idOf(row.item) == c.id)
              change(row.item, fields: {'history': events})
            else
              row.item,
        ]);
        final restored = Scene(old, c.git, c.id);
        await restored.restart(
          patches: [
            layer(
              '  - {op: set, path: "steps[id=story-review].roundLimit", value: 1}',
            ),
          ],
        );
        await restored.verdict(request: true, findings: [issue()]);
        expect(restored.status, 'fixing');
        for (var round = 2; round <= 3; round++) {
          await restored.submit();
          await restored.verdict(
            request: true,
            decisions: [decision('1.correctness.1', 'open')],
          );
          expect(restored.status, round == 3 ? 'handoff' : 'fixing');
        }
        await restored.restart();
      },
    );
  }

  test('replay rejects malformed limits and a forged batch number', () async {
    final c = await Scene.open();
    await c.submit();
    for (final bad in [0, '3', null]) {
      await c.s.invalidHistory(c.id, (events) {
        final report = events.last['report'] as Fields;
        (report['policy'] as Fields)['roundLimit'] = bad;
      });
    }
    await c.s.invalidHistory(c.id, (events) {
      (events.last['report'] as Fields)['batchRound'] = 3;
    });
  });
}
