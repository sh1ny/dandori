import 'dart:io';

import 'support/skill_pack.dart';

void main() {
  const name = 'example.json';
  const text = '"café"\n';
  final pin = {'name': name, 'sha256': digest(text)};
  final original = entry('crossing', '1.0.0', 'A');
  String declared(List<Fields> pins) => skillBook.replaceFirst(
    original,
    jsonEncode({...jsonDecode(original) as Fields, 'companions': pins}),
  );
  final valid = declared([pin]);
  final example = source('"café"\r\n', 'crossing/$name');
  Future<ConfiguredWorkflow> load(String yaml, List<WorkflowSource> files) =>
      loadWorkflow(
        project: source(yaml),
        resources: [...bookFiles(), ...files],
      );

  group('companion pins', () {
    test('a legacy main pin cannot authorize a new sibling', () async {
      await load(skillBook, []);
      await expectLater(
        load(skillBook, [example]),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message.toLowerCase(),
            'repair',
            allOf(
              contains('crossing'),
              contains(name),
              contains(digest(text)),
              contains('companions'),
              contains('version'),
            ),
          ),
        ),
      );
    });

    test('names and LF-normalized bytes must both match', () async {
      await load(valid, [example]);
      await load(valid, [source(text, example.name)]);
      for (final files in <List<WorkflowSource>>[
        [],
        [source(text.trim(), example.name)],
        [source(text, 'crossing/renamed.json')],
        [example, source(text, 'crossing/other.json')],
        [
          (name: example.name, bytes: [0xff]),
        ],
        [source('$text\x00', example.name)],
      ]) {
        await expectLater(load(valid, files), throwsFormatException);
      }
    });

    test('mismatches identify the changed file and how to repin', () async {
      await expectLater(
        load(valid, [source('changed\r\n', example.name)]),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message.toLowerCase(),
            'repair',
            allOf(
              contains(name),
              contains('companions'),
              contains('version'),
              contains(digest(text)),
              contains(digest('changed\n')),
            ),
          ),
        ),
      );
    });

    test('ambiguous and malformed declarations fail closed', () async {
      for (final pins in <List<Fields>>[
        [pin, pin],
        [
          pin,
          {...pin, 'name': 'Example.json'},
        ],
        [
          pin,
          {
            ...pin,
            'name': 'skill.md',
            'sha256': digest(resource('crossing', 'A')),
          },
        ],
        [
          {...pin, 'allow': true},
        ],
        [
          {...pin, 'name': '../$name'},
        ],
        [
          {...pin, 'sha256': digest(text).toUpperCase()},
        ],
      ]) {
        final names = pins.map((p) => p['name'] as String).toSet();
        final files = [
          for (final file in names)
            source(
              file == 'skill.md' ? resource('crossing', 'A') : text,
              'crossing/$file',
            ),
        ];
        await expectLater(
          load(declared(pins), files),
          pins.first['sha256'] == digest(text).toUpperCase()
              ? throwsA(
                  isA<FormatException>().having(
                    (e) => e.message,
                    'uppercase pin rejected before content comparison',
                    isNot(contains(digest(text))),
                  ),
                )
              : throwsFormatException,
          reason: '$pins',
        );
      }
    });
  }, skip: Platform.environment['CI'] != 'true');
}
