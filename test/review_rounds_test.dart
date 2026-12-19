import 'support/code_review.dart';

Future<void> reject(Scene c, int count) async {
  for (var i = 1; i <= count; i++) {
    await c.submit();
    await c.packet();
    await c.packet();
    await c.verdict(
      request: true,
      findings: i == 1 ? [issue()] : [],
      decisions: i == 1 ? [] : [decision('1.correctness.1', 'open')],
    );
  }
}

void main() {
  test(
    'third request commits, fourth needs owner handoff without losing blockers',
    () async {
      final c = await Scene.open();
      await reject(c, 3);
      expect(c.status, 'handoff');
      expect(
        c.events.where((e) => e['action'] == 'request-code'),
        hasLength(3),
      );
      await c.restart();
      await c.submit(code: 1);
      await c.release(next: 'builder', code: 1);
      await c.release(agent: author, code: 1);
      await c.release();
      await c.submit(code: 1);
      c.implementer = 'replacement';
      await c.submit();
      final p = await c.packet('correctness');
      expect(p['round'], 4);
      expect(p['batchRound'], 1);
      expect(jsonEncode(p['findings']), contains('1.correctness.1'));
      await c.verdict(code: 1);
      await c.verdict(decisions: [decision('1.correctness.1', 'resolved')]);
      await c.restart();
      await c.s.invalidHistory(
        c.id,
        (events) => events.removeWhere((e) => e['action'] == 'reassign-code'),
      );
    },
  );
  test('third pass is legal; revising it enters handoff', () async {
    final c = await Scene.open();
    await reject(c, 2);
    await c.submit();
    await c.withdraw();
    await c.submit();
    await c.verdict(decisions: [decision('1.correctness.1', 'resolved')]);
    expect(c.status, 'reviewed');
    await c.finish(preview: true);
    await c.withdraw(passed: true);
    expect(c.status, 'handoff');
    await c.submit(code: 1);
  });
  test('a person-only release policy need not swap implementers', () async {
    final patch = layer(
      '  - {op: set, path: "steps[id=story-review].roundLimit", value: 1}\n  - {op: set, path: "steps[id=story-review].release", value: owner-decision}',
    );
    final c = await Scene.open(patches: [patch]);
    await reject(c, 1);
    expect(c.status, 'decision');
    await c.submit(code: 1);
    await c.s.write(
      'authorize-code',
      c.id,
      reason: 'One more batch',
      agent: author,
      code: 1,
    );
    await c.s.write('authorize-code', c.id, reason: 'One more batch');
    await c.submit();
    expect((await c.packet())['batchRound'], 1);
  });
  test(
    'lifetime correction budget has no fallback and owner can still drop',
    () async {
      final patch = layer(
        '  - {op: set, path: "loops[id=code-returns].limit", value: 1}',
      );
      final c = await Scene.open(patches: [patch]);
      await c.submit();
      await c.withdraw();
      await c.restart(patches: [patch]);
      await c.submit();
      await c.withdraw(code: 1);
      expect(c.status, 'review');
      await c.s.write('drop', c.id, reason: 'Cancelled');
      expect(c.status, 'dropped');
    },
  );
}
