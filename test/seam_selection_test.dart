import 'support/publishing.dart';

Matcher _located(
  String rule,
  String path, {
  String file = 'fiction.yaml',
  String? name,
}) => throwsA(
  isA<FormatException>()
      .having(
        (e) => e.message,
        'rule',
        matches(RegExp('\\b${RegExp.escape(rule)}\\b')),
      )
      .having(
        (e) => e.message.replaceAll(rule, ''),
        'source and path',
        allOf([
          contains(file),
          contains(path),
          if (name != null) contains(name),
        ]),
      ),
);

void main() {
  const names = [
    'reviewVerdict',
    'codeReviewSubmit',
    'proposalPolicy',
    'testLockManifest',
    'noBlockingQuestions',
  ];
  test('an empty profile runs ordinary transitions without reserving default names', () async {
    // These are external gate checks, not built-in guards. No cycle or
    // test-lock declaration is needed to exercise a reclaimed name.
    final calls = <String>[];
    final yaml =
        chapter.replaceFirst('to: checking}', 'to: checking, gates: [probe]}') +
        'modules: []\ngates:\n  - id: probe\n    checks:\n' +
        [
          for (final (i, name) in names.indexed)
            '      - {id: check-$i, name: $name}\n',
        ].join();
    final book = Book(
      await compileBook(
        yaml: yaml,
        handlers: [
          for (final name in names)
            (
              name: name,
              kind: 'check',
              params: <String, Object?>{},
              outputs: <String, Object?>{},
              invoke: (_, _) {
                calls.add(name);
                return <String, Object?>{'value': true};
              },
            ),
        ],
      ),
    );
    await book.run(createChapter());
    await book.move('submit', agent: author);
    expect(book.item.fields['status'], 'checking');
    expect(calls, names);
    await book.run(['check']);
    expect(calls, names);
  });
  for (final name in names) {
    test('an empty profile has no built-in guard $name', () async {
      final guarded = chapter.replaceFirst(
        '    command: submit',
        '    command: submit\n    guards: [{id: probe, name: $name}]',
      );
      await expectLater(
        compileBook(yaml: '${guarded}modules: []\n'),
        _located('modules.unknown_check', 'guards', name: name),
      );
    });
  }
  for (final (value, rule) in [
    ('[unknown]', 'modules.unknown'),
    ('[default, default]', 'modules.duplicate'),
    ('default', 'modules.type'),
    ('null', 'modules.type'),
    ('[../script]', 'modules.invalid_id'),
  ]) {
    test('selection rejects $value at the modules path', () async {
      await expectLater(
        compileBook(yaml: '${chapter}modules: $value\n'),
        _located(rule, 'modules'),
      );
    });
  }
  test('patches cannot change the base selection', () async {
    await expectLater(
      compileBook(
        yaml: '${chapter}modules: []\n',
        patches: [layer('  - {op: set, path: modules, value: [default]}')],
      ),
      _located('modules.immutable', 'modules', file: 'team.yaml'),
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
        _located('modules.unknown_shape', 'shape', name: 'openQuestions'),
      );
    },
  );
}
