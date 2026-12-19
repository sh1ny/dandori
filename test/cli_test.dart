import 'support/legacy_formats.dart';
import 'support/native.dart';
import 'support/review_round.dart' show reviewPlan, report;

void main() {
  test(
    'one proposal reaches completion through the public command interface',
    () async {
      final s = await legacyProject();
      final id = await s.create(reviewPlan(status: 'draft'));
      expect(s.item(id).fields['format'], 2);
      await s.write('submit', id, agent: author);
      await s.write(
        'pass',
        id,
        agent: reviewer,
        args: ['--review', 'case/1'],
        text: jsonEncode(report(s, id: id)),
      );
      s.answer = 'accept $id';
      await s.write('accept', id);
      final task = await s.create(work(first), parent: id);
      final next = data(await s.run(['next']));
      expect(next['id'], task);
      await s.write(
        'start',
        task,
        rev: next['revision'] as String,
        agent: author,
      );
      await s.write('finish', task, agent: author, reason: 'Receipt visible');
      expect(s.item(id).fields['status'], 'accepted');
      await s.write('finish', id, reason: 'Reviewed delivery');
      expect(s.item(id).fields['status'], 'done');
      expect(history(s.item(id)).map((e) => e['action']), [
        'create',
        'submit',
        'pass',
        'accept',
        'finish',
      ]);
      await s.run(['check']);
    },
  );

  test(
    'actual file and stdin preserve literal content and find the nearest root',
    () async {
      final root = await sandbox();
      final inner = await Directory.fromUri(root.uri.resolve('inner/'))
          .create();
      final cwd = await Directory.fromUri(inner.uri.resolve('nested/'))
          .create();
      await seed(root, plan(id: otherPlan, title: 'Outer'));
      const literal = r'''Crème `tick` "quotes"
$(never-run) $HOME''';
      final text = body(
        change(reviewPlan(status: 'draft'), text: {'Why': literal}),
      ).replaceAll('\n', '\r\n');
      final file = File.fromUri(root.uri.resolve('draft café.txt'));
      await file.writeAsBytes(utf8.encode(text));
      final legacy = await legacyPatchArgs(root);
      for (final path in [file.path, '-']) {
        final result = await cli(cwd, [
          ...legacy,
          'create',
          '--root',
          inner.path,
          '--kind',
          'plan',
          '--person',
          owner,
          '--summary',
          'Literal',
          '--text-file',
          path,
          '--json',
        ], input: path == '-' ? utf8.encode(text) : []);
        final id = data(result)['id'] as String;
        final raw = await record(inner, id).readAsString();
        expect(raw, isNot(contains('\r')));
        final created = decodeMarkdown(raw).item;
        expect(created.fields['format'], 2);
        expect(created.sections['Why'], literal);
        final plain = await cli(cwd, ['show', id]);
        final json = await cli(cwd, ['show', id, '--json']);
        expect(plain.out.replaceAll('\r\n', '\n'), contains(literal));
        expect(data(json)['text'], contains(literal));
        expect(plain.err, isEmpty);
      }
      expect((await cli(cwd, ['list'])).out, isNot(contains(otherPlan)));
    },
  );

  test(
    'piped confirmation cannot accept even when the answer is correct',
    () async {
      final root = await sandbox();
      final item = plan(status: 'passed');
      final file = await seed(root, item);
      final before = await file.readAsBytes();
      final result = await cli(
        root,
        [
          'accept',
          planId,
          '--person',
          owner,
          '--revision',
          digest(document(item)),
          '--json',
        ],
        input: utf8.encode('accept $planId\n'),
        code: 1,
      );
      expect(jsonDecode(result.out)['ok'], isFalse);
      expect(result.out.toLowerCase(), contains('terminal'));
      expect(await file.readAsBytes(), before);
    },
  );

  test(
    'usage and invalid UTF-8 use separate exit codes and error streams',
    () async {
      final root = await sandbox();
      await seed(root, plan());
      final usage = await cli(root, ['show'], code: 2);
      expect(usage.err, isNotEmpty);
      expect(usage.out, isEmpty);
      final bad = await cli(
        root,
        [
          'create',
          '--kind',
          'plan',
          '--person',
          owner,
          '--summary',
          'X',
          '--text-file',
          '-',
          '--json',
        ],
        input: [0xff],
        code: 1,
      );
      expect(jsonDecode(bad.out)['errors'], isNotEmpty);
      expect(bad.out.toLowerCase(), contains('utf'));
    },
  );
}
