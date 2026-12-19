@Tags(['pending'])
@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';
import '../tool/test_target.dart';
import 'support/compiled.dart';

void main() {
  test(
    'the CI selector is unfiltered again after all planner locks are released',
    () {
      expect(testArguments([], all: true, ci: 'true'), isEmpty);
      expect(
        () => testArguments([], all: true, ci: null),
        throwsFormatException,
      );
      expect(
        () => testArguments([], all: false, ci: null),
        throwsFormatException,
      );
    },
  );
  test(
    'package and native defaults create both formats beside a legacy plan',
    () async {
      final root = await sandbox();
      await seed(root, plan());
      for (final native in [true, false]) {
        Future<Result> run(
          List<String> args, {
          String input = '',
          int code = 0,
        }) => native
            ? standalone(root, [...args, '--json'], input: input, code: code)
            : cli(
                root,
                [...args, '--json'],
                input: utf8.encode(input),
                code: code,
              );
        for (final item in [brief(), work(storyId)]) {
          final kind = item.fields['kind'] as String;
          final result = await run([
            'create',
            '--kind',
            kind,
            '--person',
            owner,
            '--agent',
            author,
            '--summary',
            'Check parcel',
            '--text-file',
            '-',
            if (kind == 'story') ...['--parent', planId],
          ], input: body(item));
          final id = data(result)['id'] as String;
          final file = kind == 'story'
              ? File.fromUri(record(root).parent.uri.resolve('stories/$id.md'))
              : record(root, id);
          final stored = decodeMarkdown(await file.readAsString());
          expect(stored.item.fields['format'], kind == 'story' ? 3 : 1);
          expect(stored.item.fields['kind'], kind);
          expect(body(stored.item), body(item));
          expect(data(await run(['show', id]))['revision'], stored.revision);
        }
        await run(['check']);
      }
      final book = Book(await compileBook());
      await book.run(createChapter());
      await book.move('submit', agent: author);
      await book.move('publish');
      expect(book.item.fields['status'], 'published');
    },
  );
}
