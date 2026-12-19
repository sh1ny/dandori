@Tags(['pending'])
@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';
import 'support/compiled.dart';

void main() {
  final dual = chapter
      .replaceFirst('steps:\n', '''  - id: essay
    prefix: x
    root: true
    children: []
    createFormat: 1
    formats:
      - id: essay-v1
        format: 1
        initial: drafting
        sections:
          - {id: argument, name: Argument, shape: prose}
steps:
  - {id: drafting, formatRef: essay-v1, status: draft}
  - {id: distributed, formatRef: essay-v1, status: distributed, terminal: true}
''')
      .replaceFirst('transitions:\n', '''transitions:
  - id: distribute
    command: distribute
    actor: author
    edges:
      - {id: distribute-now, from: drafting, to: distributed}
''');
  const essay = '# Under snow\n\n## Argument\n\nStart indoors.\n';
  final create = [
    'create',
    '--kind',
    'essay',
    '--person',
    owner,
    '--agent',
    author,
    '--summary',
    'Snow',
    '--text-file',
    '-',
  ];
  test('two roots resolve by identifier, never first declared kind', () async {
    final s = Project(await compileBook(yaml: dual));
    final a =
        data(await s.run(createChapter(), text: chapterBody))['id'] as String;
    final b = data(await s.run(create, text: essay))['id'] as String;
    expect(a, startsWith('c-'));
    expect(b, startsWith('x-'));
    expect(() => s.runner.codec.workflow.rootKind, throwsStateError);
    expect((await compileBook()).codec.workflow.rootKind.name, 'chapter');
    for (final id in [a, b]) {
      final prefix = id.substring(0, 10);
      expect(data(await s.run(['show', prefix]))['id'], id);
      expect(
        rows(
          data(await s.run(['list', '--plan', prefix])),
          'items',
        ).map((r) => r['id']),
        [id],
      );
      expect(data(await s.run(['next', '--plan', prefix]))['item'], isNull);
    }
    await s.write('distribute', b, agent: author);
    expect(s.item(b).fields['status'], 'distributed');
    expect(s.item(a).fields['status'], 'draft');
    await s.run(['check']);
  });
  test('bad root sets fail before store access', () async {
    for (final yaml in [
      chapter.replaceFirst(
        'root: true',
        'root: false\n    directory: chapters',
      ),
      dual.replaceFirst('prefix: x', 'prefix: c'),
      dual.replaceFirst('children: []', 'children: [essay]'),
    ]) {
      await expectLater(compileBook(yaml: yaml), throwsA(invalidDefinition));
    }
  });
  test('native discovery checks the folder against the actual root', () async {
    final root = await sandbox();
    await configure(root, dual);
    final a =
        data(
              await standalone(root, [
                ...createChapter(),
                '--json',
              ], input: chapterBody),
            )['id']
            as String;
    final b =
        data(await standalone(root, [...create, '--json'], input: essay))['id']
            as String;
    expect(await record(root, b).readAsString(), contains('Under snow'));
    expect(
      (await standalone(root, ['list', '--plan', b])).out,
      isNot(contains(a)),
    );
    await standalone(root, ['check']);
    await record(
      root,
      b,
    ).parent.rename(record(root, 'c-${b.substring(2)}').parent.path);
    problem(
      await standalone(root, ['check', '--json'], code: 1),
      'c-${b.substring(2)}',
    );
  });
}
