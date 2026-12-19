import 'support/legacy_formats.dart';
import 'support/native.dart';
import 'support/review_round.dart';

void main() {
  test('only new plans switch formats and Risk cannot be omitted', () async {
    final s = await legacyProject();
    final draft = reviewPlan(status: 'draft');
    await s.create(draft, text: body(plan(status: 'draft')), code: 1);
    await s.create(
      draft,
      text: body(draft).replaceFirst('Users: Parcel clerks', 'Users: '),
      code: 1,
    );
    expect(s.store.writes, 0);
    final id = await s.create(draft);
    expect(s.item(id).fields['format'], 2);
    expect(s.item(id).sections.keys, orderedEquals(draft.sections.keys));
    await s.write('submit', id, agent: author);
    await s.write(
      'pass',
      id,
      agent: reviewer,
      args: ['--review', 'ok/1'],
      text: jsonEncode(report(s, id: id)),
    );
    s.answer = 'accept $id';
    final result = await s.write('accept', id);
    expect(data(result)['advice'], isEmpty);
    final task = await s.create(work(first), parent: id);
    expect(s.item(task).fields['format'], 1);
    expect(data(await s.run(['next', '--plan', id]))['id'], task);
  });

  test(
    'file and pipe reports survive lock contention and fresh CLI processes',
    () async {
      final root = await sandbox();
      final item = reviewPlan();
      final file = await seed(root, item);
      final initial = await file.readAsBytes();
      final literal = finding(effect: r'Crème "$(never-run)" `ticket`');
      final request = jsonEncode(report(Session([item]), findings: [literal]));
      final input = File.fromUri(root.uri.resolve('review café.json'));
      await input.writeAsBytes(utf8.encode(request));
      final args = [
        'request',
        planId,
        '--person',
        owner,
        '--agent',
        reviewer,
        '--reason',
        'Check scan',
        '--revision',
        digest(document(item)),
        '--text-file',
        input.path,
        '--json',
      ];
      await markdownStore(root.path).locked((_) async {
        await cli(root, args, code: 3);
      });
      expect(await file.readAsBytes(), initial);
      await cli(root, args);
      final draft = decodeMarkdown(await file.readAsString());
      expect(draft.item.fields['status'], 'draft');
      await cli(root, [
        'submit',
        planId,
        '--person',
        owner,
        '--agent',
        author,
        '--revision',
        draft.revision,
      ]);
      final p = data(await cli(root, ['review', planId, '--json']));
      expect(p['round'], 2);
      expect(p['diff'], isEmpty);
      expect(
        jsonEncode(p['findings']),
        contains(jsonEncode(literal['effect'])),
      );
      final pass = {
        for (final key in ['id', 'submit', 'revision', 'round']) key: p[key],
        'findings': [],
        'decisions': [decision('1.1', 'resolved')],
      };
      await cli(root, [
        'pass',
        planId,
        '--person',
        owner,
        '--agent',
        reviewer,
        '--review',
        'review/2',
        '--text-file',
        '-',
        '--revision',
        p['revision'] as String,
      ], input: utf8.encode(jsonEncode(pass)));
      expect(
        decodeMarkdown(await file.readAsString()).item.fields['status'],
        'passed',
      );
      await cli(root, ['check']);
    },
  );
}
