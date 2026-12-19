import 'support/session.dart';

void main() {
  test('filtered list revisions authorize exactly one current write', () async {
    final s = Session([plan(), work(second), work(first)]);
    final rows =
        (data(await s.run(['list', '--kind', 'task']))['items'] as List)
            .cast<Fields>();
    expect(rows.map((r) => r['id']), [first, second]);
    for (final row in rows) {
      expect(row['revision'], s.revision(row['id'] as String));
    }
    final rev = rows.first['revision'] as String;
    await s.write('start', first, rev: rev);
    await s.write('finish', first, reason: 'Seen', rev: rev, code: 1);
  });

  test('plain next gives lookup addresses, not inherited prose', () async {
    final s = Session([
      plan(),
      work(storyId, refs: ['$planId#db', '$planId#api']),
      work(first, parent: storyId, refs: ['$planId#db', '$planId#retry']),
    ]);
    final plain = (await s.run(['next'], json: false)).out;
    expect(plain, contains('The scan is visible.'));
    expect(plain, contains('Receipt for story'));
    expect(plain, contains('show'));
    expect(
      plain,
      stringContainsInOrder(['$planId#db', '$planId#api', '$planId#retry']),
    );
    expect('$planId#db'.allMatches(plain), hasLength(1));
    final full = [
      await s.run(['next']),
      await s.run(['show', first], json: false),
    ];
    for (final body in [
      'Keep the receipt.',
      'Send the request.',
      'Retry only on conflict.',
    ]) {
      expect(plain, isNot(contains(body)));
      for (final result in full) {
        expect(result.out, contains(body));
      }
    }
  });

  test(
    'assignee and owner guidance distinguish direct and delegated action',
    () async {
      final s = Session([plan(), work(first, assignee: 'sam')]);
      for (final args in [
        ['next'],
        ['show', first],
      ]) {
        final text = (await s.run(args, json: false)).out;
        expect(text, contains('--person sam'));
        expect(text, contains('--agent'));
        expect(text, contains(s.revision(first)));
      }
      await s.write('start', first, person: 'sam', agent: author);
      await s.write('finish', first, person: 'sam', reason: 'Seen');
      for (final args in [
        ['next'],
        ['show', planId],
      ]) {
        final text = (await s.run(args, json: false)).out.toLowerCase();
        expect(text, contains('owner'));
        expect(text, contains('--person $owner'));
        expect(text, contains('--agent'));
        expect(text, isNot(contains('[--agent')));
        expect(text, isNot(contains('confirm at a terminal')));
      }
    },
  );

  test('help never offers an agent to a direct person or owner', () async {
    final lines = (await Session().run([
      '--help',
    ], json: false)).out.split('\n');
    for (final command in ['import', 'accept', 'drop', 'finish']) {
      final entries = lines.where(
        (line) =>
            line.trimLeft().startsWith('$command ') &&
            (command != 'finish' || line.contains('actor: owner')),
      );
      expect(entries, isNotEmpty);
      for (final line in entries) {
        expect(line, isNot(contains('[--agent')));
      }
    }
    expect(
      lines.firstWhere((line) => line.trimLeft().startsWith('start ')),
      contains('--agent'),
    );
  });
}
