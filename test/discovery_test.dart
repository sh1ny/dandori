import 'support/session.dart';

void main() {
  late Session s;
  setUp(() {
    s = Session([
      work(
        second,
        parent: storyId,
        depends: [first],
        refs: ['$planId#retry', '$planId#api'],
        title: 'Collect scans',
      ),
      plan(id: otherPlan, title: 'Another project'),
      work(storyId, parent: epicId, refs: ['$planId#db', '$planId#api']),
      work(third, parent: storyId, title: 'Sibling title'),
      work(first, title: 'Prerequisite'),
      plan(),
      work(epicId, refs: ['$planId#api']),
    ]);
  });

  Future<List<Fields>> list(List<String> args) async =>
      (data(await s.run(['list', ...args]))['items'] as List).cast<Fields>();

  test(
    'tree order precedes filtering, and rows contain usable identities',
    () async {
      final rows = await list([]);
      expect(rows.map((e) => e['id']), [
        planId,
        epicId,
        storyId,
        second,
        third,
        first,
        otherPlan,
      ]);
      expect(rows.first['parent'], isNull);
      expect(rows[3], containsPair('parent', storyId));
      expect(rows[3], containsPair('kind', 'task'));
      expect(rows[3], containsPair('status', 'open'));
      expect(rows[3], containsPair('title', 'Collect scans'));
      final plain = await s.run(['list'], json: false);
      expect(
        plain.out,
        stringContainsInOrder([
          planId,
          epicId,
          storyId,
          second,
          third,
          first,
          otherPlan,
        ]),
      );
      expect(plain.out, contains('Collect scans'));
    },
  );

  test('AND filters use complete words from both title and summary', () async {
    final rows = await list([
      '--plan',
      'p-123456789',
      '--kind',
      'task',
      '--status',
      'open',
      '--match',
      'RECEIPT, sCaNs',
    ]);
    expect(rows.map((r) => r['id']), [second]);
    for (final filter in [
      ['--match', 'scan'],
      ['--kind', 'epic', '--status', 'active'],
      ['--plan', otherPlan, '--kind', 'task'],
    ]) {
      expect(await list(filter), isEmpty);
    }
    await s.run(['list', '--match', '...'], code: 2);
  });

  test('prefixes are global even for a filtered lookup', () async {
    await s.run(['show', '4444444'], code: 2);
    await s.run(['show', 'ffffffff'], code: 1);
    for (final json in [true, false]) {
      final bad = await s.run(
        ['list', '--plan', '12345678', '--match', 'Another'],
        json: json,
        code: 1,
      );
      expect(
        json ? bad.out : bad.err,
        stringContainsInOrder([planId, otherPlan]),
      );
    }
    expect(data(await s.run(['show', '44444444']))['id'], first);
    final block = data(await s.run(['show', 'p-123456789#db']));
    expect(block['text'], contains('Keep the receipt.'));
    expect(block.toString(), isNot(contains('Send the request.')));
    await s.run(['show', '$planId#missing'], code: 1);
  });

  test(
    'handoff deduplicates in ancestor order and omits unrelated prose',
    () async {
      for (final json in [true, false]) {
        final result = await s.run(['show', second], json: json);
        final text = result.out;
        expect(
          text,
          stringContainsInOrder([
            'Send the request.',
            'Keep the receipt.',
            'Retry only on conflict.',
          ]),
        );
        expect('Send the request.'.allMatches(text), hasLength(1));
        for (final expected in [
          'The scan is visible.',
          'Track shipments',
          'Receipt for epic',
          'Receipt for story',
          'Sibling title',
          third,
          first,
          'Prerequisite',
        ]) {
          expect(text, contains(expected));
        }
        expect(text, isNot(contains('Unrelated detail.')));
        expect(text, isNot(contains('Find delayed parcels.')));
        if (json) expect(data(result)['revision'], s.revision(second));
      }
    },
  );
}
