library;

import 'support/planning.dart';

void main() {
  for (final (lockedLines, codeLines, expectedRank, expectedRule) in [
    (300, 60, 2, 'size-medium'),
    (350, 60, 3, 'size-high'),
  ]) {
    test(
      'story locked test lines ($lockedLines) plus code ($codeLines) still fire $expectedRule',
      () async {
        final s = await story();
        checkout(s, candidate, {
          spec: 'check();\n' * lockedLines,
          'lib/work.dart': 'call();\n' * codeLines,
        }, code: original);
        await lockFiles(s);
        await s.complete();
        await s.submit();
        final sub = s.submission;
        expect(sub['changedLines'], lockedLines + codeLines);
        expect(sub['rawChangedLines'], lockedLines + codeLines);
        expect(sub['rank'], expectedRank);
        expect(
          rows(sub, 'signals').map((r) => r['rule']),
          contains(expectedRule),
        );
      },
    );
  }

  test('late code acceptance shows proposal level, raise signals and counts, and replays locks and level', () async {
    final c = await ready(
      test: 'check();\n' * 120,
      extra: {'lib/scan.dart': 'call();\n' * 100},
      code: original,
    );
    await c.submit();
    expect(c.status, 'awaiting-code-acceptance');

    c.s.answer = 'accept ${c.id}';
    final accepted = await c.s.write('accept', c.id);
    final prompt = c.s.prompts.single;
    expect(prompt, contains('Proposal pass level: low'));
    expect(prompt, contains('100 counted (220 raw)'));
    expect(prompt, contains('size-medium'));
    expect(prompt, contains('medium'));

    final binding = data(accepted)['codeAcceptance'] as Fields;
    expect(binding['proposalLevel'], 'low');
    expect(binding['proposalRank'], 1);
    expect(binding['level'], 'medium');
    expect(binding['changedLines'], 100);
    expect(binding['rawChangedLines'], 220);
    expect(
      rows(binding, 'signals').map((r) => r['rule']),
      contains('size-medium'),
    );

    // Tampering with bound level or locks must fail offline replay.
    await c.s.invalidHistory(c.id, (events) {
      final ev = Map<String, Object?>.from(events.last);
      final acc = Map<String, Object?>.from(ev['acceptance'] as Fields);
      acc['level'] = 'low';
      ev['acceptance'] = acc;
      events[events.length - 1] = ev;
    });
    await c.s.invalidHistory(c.id, (events) {
      final ev = Map<String, Object?>.from(events.last);
      final acc = Map<String, Object?>.from(ev['acceptance'] as Fields);
      acc['locks'] = <String, Object?>{};
      ev['acceptance'] = acc;
      events[events.length - 1] = ev;
    });
  });
}
