import 'support/review_round.dart';

Fields line(String unit, int n, String text, {bool old = false}) => {
  ...citation(unit: unit, line: n, side: old ? 'old' : 'new'),
  'text': text,
};

void main() {
  test(
    'withdrawal and revision keep the last completed comparison baseline',
    () async {
      final s = Session([
        change(reviewPlan(), text: {'What': 'A\nB\nA\nunchanged tail'}),
      ]);
      await verdict(s);
      await s.write('revise', planId, agent: author);
      await resubmit(s, {'What': 'discard me'});
      await s.write('withdraw', planId, agent: author);
      await resubmit(s, {
        'What': 'B\r\nA\r\nB\r\nunchanged tail',
        'summary': 'Revised summary',
        'Notes': 'Private note',
      });
      final p = await packet(s);
      expect(p['round'], 2);
      expect(p['submit'], history(s.item(planId)).length);
      expect(p['diff'], [
        line('summary', 1, 'Track shipments', old: true),
        line('summary', 1, 'Revised summary'),
        line('What', 3, 'A', old: true),
        line('What', 5, 'B'),
      ]);
      final plain = (await s.run(['review', planId], json: false)).out;
      for (final view in [plain, jsonEncode(p)]) {
        for (final omitted in [
          'discard me',
          'Private note',
          'unchanged tail',
          'Keep the receipt.',
          'Users: Parcel clerks',
          'independent/42',
        ]) {
          expect(view, isNot(contains(omitted)));
        }
        expect(view, contains('Track shipments'));
        expect(view, contains('Revised summary'));
      }
      await verdict(s, agent: 'second-reader');
      await s.write('revise', planId, agent: author);
      await resubmit(s, {'Notes': 'More private notes'});
      final next = await packet(s);
      expect(next['round'], 3);
      expect(next['diff'], isEmpty);
    },
  );

  test('only block order changes on a move, added and removed blocks retain addresses', () async {
    final s = Session([reviewPlan()]);
    final blocks = designText.split(RegExp(r'\n\n(?=### )'));
    await verdict(s);
    await s.write('revise', planId, agent: author);
    await resubmit(s, {
      'Design': [
        blocks[1],
        blocks[0],
        blocks[2],
        '### [new] Added\n\nScan again.',
      ].join('\n\n'),
    });
    final changes = rows(await packet(s), 'diff');
    expect(changes.where((e) => e['unit'] == 'Design@order'), [
      line('Design@order', 1, 'api', old: true),
      line('Design@order', 2, 'api'),
      line('Design@order', 4, 'private', old: true),
      line('Design@order', 4, 'new'),
    ]);
    expect(changes.map((e) => e['unit']).toSet(), {
      'Design@order',
      'Design#new',
      'Design#private',
    });
    expect(
      changes,
      containsAllInOrder([
        line('Design#new', 1, '### [new] Added'),
        line('Design#new', 3, 'Scan again.'),
        line('Design#private', 1, '### [private] Extra', old: true),
        line('Design#private', 3, 'Unrelated detail.', old: true),
      ]),
    );
  });

  test('a removed line and its replacement use opposite sides', () async {
    final s = Session([reviewPlan()]);
    await verdict(s, request: true, findings: [finding()]);
    await resubmit(s, {'Design#db': 'Keep both scans.'});
    final p = await packet(s);
    expect(p['diff'], [
      line('Design#db', 3, 'Keep the receipt.', old: true),
      line('Design#db', 3, 'Keep both scans.'),
    ]);
    expect(jsonEncode(p['findings']), contains('Scan the same parcel twice.'));
    expect((await s.run(['review', planId], json: false)).out, contains('1.1'));
  });
}
