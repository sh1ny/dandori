import 'support/publishing.dart';

void main() {
  test('an empty profile runs ordinary transitions without reserving default names', () async {
    final book = Book(await compileBook(yaml: '${chapter}modules: []\n'));
    await book.run(createChapter());
    await book.move('submit', agent: author);
    expect(book.item.fields['status'], 'checking');
    await book.run(['check']);
    for (final name in [
      'reviewVerdict',
      'codeReviewSubmit',
      'proposalPolicy',
      'testLockManifest',
      'noBlockingQuestions',
    ]) {
      final guarded = chapter.replaceFirst(
        '    command: submit',
        '    command: submit\n    guards: [{id: probe, name: $name}]',
      );
      await expectLater(
        compileBook(yaml: '${guarded}modules: []\n'),
        throwsFormatException,
      );
    }
  });
  test('selection is closed, unique and immutable across patches', () async {
    for (final value in [
      '[unknown]',
      '[default, default]',
      'default',
      'null',
      '[../script]',
    ]) {
      await expectLater(
        compileBook(yaml: '${chapter}modules: $value\n'),
        throwsFormatException,
      );
    }
    await expectLater(
      compileBook(
        yaml: '${chapter}modules: []\n',
        patches: [layer('  - {op: set, path: modules, value: [default]}')],
      ),
      throwsFormatException,
    );
  });
  test(
    'open questions grammar is selected, never implicit for core only',
    () async {
      final yaml = chapter.replaceFirst('shape: prose', 'shape: openQuestions');
      final body = chapterBody.replaceFirst(
        'Leave town.',
        '- [nonblocking] Which desk?',
      );
      for (final selection in ['', 'modules: [default]\n']) {
        final b = Book(await compileBook(yaml: '$yaml$selection'));
        await b.run(createChapter(), text: body);
        expect(b.item.sections['Story'], '- [nonblocking] Which desk?');
      }
      await expectLater(
        compileBook(yaml: '${yaml}modules: []\n'),
        throwsFormatException,
      );
    },
  );
}
