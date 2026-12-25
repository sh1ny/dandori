@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/codec.dart' show validateSectionBody;
import 'package:dandori/src/triage.dart' show evaluateItemTriage;
import 'package:dandori/src/core/checks.dart' show buildRegistryForModules;

import 'support/seam_release_binding.dart' show limited;
import 'support/seam_release_settings.dart';

String _book([String settings = '']) =>
    chapter
        .replaceFirst(
          'initial: writing',
          'initial: writing\n        designProfile: standard$settings',
        )
        .replaceFirst(
          'name: Story, shape: prose}',
          '''name: Scenes, shape: ratedBulletList, ratingScale: complexity}
          - {id: design, name: Outline, shape: designBlocks}''',
        ) +
    profiles;
String _versions() =>
    _book('\n        minWork: 2')
        .replaceFirst('schema: 1', 'schema: 1\nformatVersion: 2')
        .replaceFirst('createFormat: 1', 'createFormat: 2')
        .replaceFirst('steps:\n', '''      - id: chapter-v2
        format: 2
        initial: composing
        maxWork: 1
        designProfile: standard
        sections:
          - {id: beats, name: Scenes, shape: ratedBulletList, ratingScale: complexity}
          - {id: design, name: Outline, shape: designBlocks}
steps:
  - {id: composing, formatRef: chapter-v2, status: composing}
  - {id: issued, formatRef: chapter-v2, status: issued, terminal: true}
''')
        .replaceFirst('loops:\n', '''  - id: issue
    command: issue
    actor: author
    edges: [{id: print-v2, from: composing, to: issued}]
loops:
''');
String _lines(int n) =>
    List.generate(n, (i) => '- simple | Scene $i.').join('\n');
String _body(int n) =>
    '# Crossing\n\n## Scenes\n\n${_lines(n)}\n\n## Outline\n\n${design()}\n\n## Notes\n\nNone.\n';
void _agree(DocumentCodec codec, int version, int count, bool valid) {
  final k = codec.workflow.resolveKind('chapter', version)!;
  final text = _lines(count);
  final item = (
    fields: <String, Object?>{'kind': 'chapter', 'format': version},
    title: 'Crossing',
    sections: {'Scenes': text, 'Outline': design()},
  );
  void section() =>
      validateSectionBody(k.ratedWorkSection!, text, codec, kindSpec: k);
  int? triage() => evaluateItemTriage(item, codec)?.ratedBullets.length;
  validateSectionBody(k.ratedWorkSection!, text, codec);
  if (valid) {
    section();
    expect(triage(), count);
  } else {
    expect(section, throwsFormatException);
    expect(triage, throwsFormatException);
  }
}

void main() {
  for (final key in ['minWork', 'maxWork']) {
    ownerCases(key, '1', bound: true);
    test(
      'red: $key checked on Dart global override (null is not absence)',
      () async {
        final r =
            await compileBook(yaml: _versions()) as ConfiguredWorkflowRunner;
        void validate(Fields v) =>
            r.registry.validateWorkflow(dartHost(r.codec.workflow, {key: v}));
        validate({});
        validate({v1Path: 2});
        for (final value in [null, true, 0, -1, '1']) {
          expect(
            () => validate({v1Path: value}),
            configError('modules.invalid_value', [v1Path, key]),
          );
        }
        expect(
          () => validate({'kinds[id=chapter].formats[id=lost]': 1}),
          configError('modules.invalid_value', [key]),
        );
      },
    );
    for (final bad in ['0', 'null', 'false']) {
      test(
        'red: $key $bad rejected locally before discovery',
        () => invalidBeforeDiscovery(_book('\n        $key: $bad'), [
          v1Path,
          key,
        ], code: bad == '0' ? 'modules.invalid_value' : 'modules.type'),
      );
    }
    test(
      'red: $key requires a rated section',
      () => invalidBeforeDiscovery(
        chapter.replaceFirst(
          'initial: writing',
          'initial: writing\n        $key: 1',
        ),
        [v1Path, key],
      ),
    );
    for (final old in ['', 'null', 'false']) {
      test(
        'red: set $key over ${old.isEmpty ? 'omission' : old} and keep last valid edit',
        () async {
          final r = await compileBook(
            yaml: _book(old == '' ? '' : '\n        $key: $old'),
            patches: [
              layer(
                [
                  for (final n in ['1', '2']) setting(v1Path, key, n),
                ].join('\n'),
              ),
            ],
          );
          final w = r.codec.workflow;
          for (final view in [w, withReadCommands(w, w.readCommands)]) {
            expect(view.extension('default', key, path: v1Path), 2);
            expect(view.extension('default', key), isNull);
          }
          _agree(r.codec, 1, 2, true);
          _agree(r.codec, 1, key == 'minWork' ? 1 : 3, false);
        },
      );
    }
  }
  test(
    'red: two selected executable policies conflict without shared fragments',
    () {
      final both = [limited('left'), limited('right')];
      expect(
        () => buildRegistryForModules(both),
        configError('modules.duplicate_owner'),
      );
    },
  );
  test('red: selected policy supplies bounds without a shipped key', () async {
    final r = await loadWorkflow(
      project: source('${_book()}modules: [press]\n'),
      modules: [limited('press')],
    );
    _agree(r.codec, 1, 1, true);
    _agree(r.codec, 1, 2, false);
  });
  test(
    'red: reversed bounds fail at the configured format',
    () => invalidBeforeDiscovery(
      _book('\n        minWork: 3\n        maxWork: 2'),
      [v1Path],
    ),
  );
  test(
    'red: removing the obsolete format cannot hide operation zero',
    () async {
      const path = 'kinds[id=chapter].formats[id=retired]';
      final text = _book().replaceFirst('    formats:\n', '''    formats:
      - {id: retired, format: 42, minWork: true}
''');
      const remove = '  - {op: remove, path: "$path"}';
      final fixed = await compileBook(yaml: text, patches: [layer(remove)]);
      _agree(fixed.codec, 1, 1, true);
      await expectLater(
        compileBook(
          yaml: text,
          patches: [layer('${setting(path, 'minWork', 'false')}\n$remove')],
        ),
        configError('modules.type', ['team.yaml:4', 'minWork']),
      );
    },
  );
  test(
    'red: an invalid intermediate edit is located even when overwritten',
    () async {
      await expectLater(
        compileBook(
          yaml: _book('\n        minWork: true'),
          patches: [
            layer(
              [
                for (final n in ['false', '1']) setting(v1Path, 'minWork', n),
              ].join('\n'),
            ),
          ],
        ),
        configError('modules.type', ['team.yaml:4', 'minWork']),
      );
    },
  );
  test('compat: old and current formats enforce opposite limits without production', () async {
    final r = await compileBook(yaml: _versions());
    for (final version in [1, 2]) {
      for (final n in [1, 2, 4]) {
        _agree(r.codec, version, n, version == 1 ? n >= 2 : n == 1);
      }
    }
  });
  test(
    'red: Dart override is the global version, not the create format',
    () async {
      final w = (await compileBook(yaml: _versions())).codec.workflow;
      final host = dartHost(w, {
        'minWork': {v1Path: 3},
        'maxWork': {v2Path: 2},
      });
      expect(host.kinds['chapter']!.formatId, 'chapter-v2');
      expect(host.resolveKind('chapter', 1)!.formatId, 'chapter-v1');
      final codec = MarkdownCodec(workflow: host);
      _agree(codec, 1, 2, false);
      _agree(codec, 1, 3, true);
      _agree(codec, 2, 2, true);
      _agree(codec, 2, 3, false);
    },
  );
  test(
    'compat: import rejects an out-of-range edit but accepts an in-range one',
    () async {
      final text =
          _book('\n        maxWork: 1').replaceFirst('        fields:', '''        import: {steps: [writing], actor: directPerson, requiredFields: [changed]}
        fields:''') +
          'evidenceFields: [{id: changed, kind: orderedSectionList}]\n';
      final b = Book(await compileBook(yaml: text));
      await b.run(createChapter(), text: _body(1));
      final original = b.item;
      final args = ['import', b.id, '--person', owner];
      b.s.store.rows[0] = saved(change(original, text: {'Scenes': _lines(2)}), [
        'Scenes',
      ]);
      final result = await b.run(args, code: 1);
      refused(result, 'record.format');
      b.s.store.rows[0] = saved(
        change(original, text: {'Scenes': '- simple | Changed.'}),
        ['Scenes'],
      );
      await b.run(args);
      expect(history(b.item).last['changed'], ['Scenes']);
    },
  );
  test('compat: ordinary patches cannot replace a container or introduce an unindexed scalar', () async {
    final p = layer(setting(v1Path, 'minWork', '1'));
    for (final value in ['[]', '{}']) {
      await expectLater(
        compileBook(yaml: _book('\n        minWork: $value'), patches: [p]),
        throwsFormatException,
      );
    }
    expect(
      () => composeEffectiveWorkflow(project: source(_book()), patches: [p]),
      throwsFormatException,
    );
  });
  test('compat: a bound alone guards creation and replacement', () async {
    final b = Book(
      await compileBook(
        yaml: _book('\n        maxWork: 1')
            .replaceFirst('        fields:', '''        editRules:
          - {id: revise, steps: [writing], actor: author, sections: [story]}
        fields:'''),
      ),
    );
    await b.run(createChapter(), text: _body(2), code: 1);
    await b.run(createChapter(), text: _body(1));
    final before = b.s.snapshot();
    await b.run(
      [
        'replace',
        b.id,
        '--section',
        'Scenes',
        '--revision',
        b.s.revision(b.id),
        '--person',
        owner,
        '--agent',
        author,
        '--text-file',
        '-',
      ],
      text: _lines(2),
      code: 1,
    );
    expect(b.s.snapshot(), before);
    await b.run(['check']);
  });
}
