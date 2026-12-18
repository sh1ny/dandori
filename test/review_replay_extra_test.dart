import 'support/review_round.dart';

Future<Item> _roundTwoRequestFixture() async {
  final s = Session([
    change(reviewPlan(), text: {'What': 'Keep this line\nDelete this line'}),
  ]);
  await verdict(s);
  await s.write('revise', planId, agent: author);
  await resubmit(s, {'What': 'Inserted line\nKeep this line'});
  await verdict(
    s,
    request: true,
    findings: [finding(at: citation(side: 'new', line: 3))],
  );
  return s.item(planId);
}

Item _mutateHistory(Item item, void Function(List<Fields>) mutate) {
  final events = (jsonDecode(jsonEncode(history(item))) as List).cast<Fields>();
  mutate(events);
  return change(item, fields: {'history': events});
}

void main() {
  test('replay rejects a forged round-2 request citing an unchanged line at major severity', () async {
    final item = await _roundTwoRequestFixture();
    final forged = _mutateHistory(item, (h) {
      (h.last['report'] as Map)['findings'] = [
        finding(at: citation(side: 'new', line: 4)),
      ];
    });
    expect(() => decodeMarkdown(document(forged)), throwsFormatException);
  });

  test(
    'replay rejects a forged round-2 finding citing a non-deleted old line',
    () async {
      final item = await _roundTwoRequestFixture();
      final forged = _mutateHistory(item, (h) {
        (h.last['report'] as Map)['findings'] = [
          finding(at: citation(side: 'old', line: 3)),
        ];
      });
      expect(() => decodeMarkdown(document(forged)), throwsFormatException);
    },
  );

  test('replay rejects a UTF-8 BOM inside a stored snapshot title', () async {
    final item = await _roundTwoRequestFixture();
    final forged = _mutateHistory(item, (h) {
      ((h.last['report'] as Map)['snapshot'] as List)[0]['text'] =
          '\uFEFFParcel tracking';
    });
    expect(() => decodeMarkdown(document(forged)), throwsFormatException);
  });

  test('format 1 rejects an unexpected report field on pass', () {
    final legacy = plan(status: 'passed');
    final forged = _mutateHistory(legacy, (h) {
      h.last['report'] = <String, Object?>{};
    });
    expect(() => decodeMarkdown(document(forged)), throwsFormatException);
  });
}
