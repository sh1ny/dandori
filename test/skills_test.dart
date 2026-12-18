import 'dart:convert';

import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:test/test.dart';

import '../tool/install_dev_skills.dart';

void main() {
  const source = 'https://github.com/dart-lang/skills';
  const pin = '0123456789abcdef0123456789abcdef01234567';
  const name = 'dart-add-unit-test';
  late Directory root;
  late List<Directory> copies;
  late List<Directory> fetched;

  void manifest(List<String> names) {
    root.childDirectory('tool').childFile('dev-skills.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode({'source': source, 'commit': pin, 'skills': names}),
      );
  }

  setUp(() {
    root = MemoryFileSystem().directory('/repo')..createSync();
    copies = [
      for (final folder in ['.agents', '.claude'])
        root.childDirectory(folder).childDirectory('skills'),
    ];
    fetched = [];
    manifest([name]);
  });

  Future<void> install({String revision = pin, bool link = false}) =>
      installSkills(
        root: root,
        checkout: (url, commit, dir) async {
          expect(url, source);
          expect(commit, pin);
          fetched.add(dir);
          dir.createSync(recursive: true);
          dir.childFile('LICENSE').writeAsStringSync('fixture license');
          for (final entry in [name, 'unselected']) {
            final skill = dir.childDirectory('skills').childDirectory(entry)
              ..createSync(recursive: true);
            skill.childFile('SKILL.md').writeAsStringSync('fixture');
            skill.childFile('asset.bin').writeAsBytesSync([0, 255]);
            if (link) skill.childLink('escape').createSync(root.path);
          }
          return revision;
        },
      );

  final rejected = throwsA(
    anyOf(
      isA<FormatException>(),
      isA<StateError>(),
      isA<FileSystemException>(),
    ),
  );

  test('both agents receive only the selected directory and license, then work offline', () async {
    for (final dest in copies) {
      dest.childFile('unrelated')
        ..createSync(recursive: true)
        ..writeAsStringSync('keep');
    }
    await install();
    await install();
    expect(fetched, hasLength(1));
    expect(fetched.single.existsSync(), isFalse);
    for (final dest in copies) {
      expect(dest.childFile('unrelated').readAsStringSync(), 'keep');
      expect(dest.childDirectory('unselected').existsSync(), isFalse);
      expect(
        dest.childDirectory(name).childFile('asset.bin').readAsBytesSync(),
        [0, 255],
      );
      expect(
        dest.childDirectory(name).childFile('SKILL.md').existsSync(),
        isTrue,
      );
      expect(
        dest.childFile('LICENSE').readAsBytesSync(),
        utf8.encode('fixture license'),
      );
    }
  });

  test('a local edit is preserved instead of silently overwritten', () async {
    await install();
    final edited = copies.last.childDirectory(name).childFile('asset.bin');
    edited.writeAsBytesSync([1]);
    await expectLater(install(), rejected);
    expect(edited.readAsBytesSync(), [1]);
  });

  for (final fault in ['missing', 'traversal', 'commit', 'link']) {
    test('reject $fault without publishing a partial install', () async {
      if (fault == 'missing') manifest([name, 'absent']);
      if (fault == 'traversal') manifest([name, '../tool']);
      await expectLater(
        install(
          revision: fault == 'commit' ? '0' * 40 : pin,
          link: fault == 'link',
        ),
        rejected,
      );
      for (final dest in copies) {
        expect(dest.childDirectory(name).existsSync(), isFalse);
      }
      for (final dir in fetched) {
        expect(dir.existsSync(), isFalse);
      }
    });
  }
}
