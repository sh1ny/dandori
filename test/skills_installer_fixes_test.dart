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
  late int fetches;

  Future<void> install() => installSkills(
    root: root,
    checkout: (url, commit, dir) async {
      fetches++;
      dir.createSync(recursive: true);
      dir.childFile('LICENSE').writeAsStringSync('fixture license');
      final skill = dir.childDirectory('skills').childDirectory(name)
        ..createSync(recursive: true);
      skill.childFile('SKILL.md').writeAsStringSync('fixture');
      skill.childFile('asset.bin').writeAsBytesSync([0, 255]);
      return pin;
    },
  );

  setUp(() {
    root = MemoryFileSystem().directory('/repo')..createSync();
    copies = [
      for (final folder in ['.agents', '.claude'])
        root.childDirectory(folder).childDirectory('skills'),
    ];
    fetches = 0;
    root.childDirectory('tool').childFile('dev-skills.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode({
          'source': source,
          'commit': pin,
          'skills': [name],
        }),
      );
  });

  test('restores a deleted stamped file on re-install', () async {
    await install();
    final asset = copies.first.childDirectory(name).childFile('asset.bin');
    asset.deleteSync();
    await install();
    expect(fetches, 2);
    expect(asset.readAsBytesSync(), [0, 255]);
  });

  test('recovers cleanly from an interrupted install marker', () async {
    final dest = copies.first..createSync(recursive: true);
    dest.childFile('.dev-skills-installing').writeAsStringSync('installing\n');
    dest.childDirectory(name).childFile('SKILL.md')
      ..createSync(recursive: true)
      ..writeAsStringSync('partial');
    await install();
    expect(
      dest.childDirectory(name).childFile('SKILL.md').readAsStringSync(),
      'fixture',
    );
    expect(dest.childFile('.dev-skills-installing').existsSync(), isFalse);
  });

  test('refuses an untracked root LICENSE without a stamp', () async {
    final dest = copies.first..createSync(recursive: true);
    final license = dest.childFile('LICENSE')..writeAsStringSync('local');
    await expectLater(
      install(),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(contains('LICENSE'), contains('Delete')),
        ),
      ),
    );
    expect(license.readAsStringSync(), 'local');
  });

  test('refuses symlinked destination or parent directory', () async {
    final outside = root.fileSystem.directory('/outside')..createSync();
    root.childLink('.agents').createSync(outside.path);
    await expectLater(install(), throwsA(isA<FileSystemException>()));

    root.childLink('.agents').deleteSync();
    root.childDirectory('.claude').createSync();
    root.childDirectory('.claude').childLink('skills').createSync(outside.path);
    await expectLater(install(), throwsA(isA<FileSystemException>()));
  });

  test(
    'refuses to overwrite a user-owned skill added in a newer manifest',
    () async {
      await install();
      const secondSkill = 'dart-run-static-analysis';
      final userSkill = copies.first.childDirectory(secondSkill)
        ..createSync(recursive: true);
      userSkill.childFile('SKILL.md').writeAsStringSync('user custom skill');

      root
          .childDirectory('tool')
          .childFile('dev-skills.json')
          .writeAsStringSync(
            jsonEncode({
              'source': source,
              'commit': pin,
              'skills': [name, secondSkill],
            }),
          );

      await expectLater(install(), throwsA(isA<StateError>()));
      expect(
        userSkill.childFile('SKILL.md').readAsStringSync(),
        'user custom skill',
      );
    },
  );

  test(
    'interrupted install recovery removes skills dropped from prior stamp',
    () async {
      await install();
      const replacementSkill = 'dart-run-static-analysis';
      final dest = copies.first;
      dest
          .childFile('.dev-skills-installing')
          .writeAsStringSync('installing\n');

      root
          .childDirectory('tool')
          .childFile('dev-skills.json')
          .writeAsStringSync(
            jsonEncode({
              'source': source,
              'commit': pin,
              'skills': [replacementSkill],
            }),
          );

      await installSkills(
        root: root,
        checkout: (url, commit, dir) async {
          dir.createSync(recursive: true);
          dir.childFile('LICENSE').writeAsStringSync('fixture license');
          final skill =
              dir.childDirectory('skills').childDirectory(replacementSkill)
                ..createSync(recursive: true);
          skill.childFile('SKILL.md').writeAsStringSync('replacement');
          return pin;
        },
      );

      expect(dest.childDirectory(name).existsSync(), isFalse);
      expect(
        dest
            .childDirectory(replacementSkill)
            .childFile('SKILL.md')
            .readAsStringSync(),
        'replacement',
      );
      expect(dest.childFile('.dev-skills-installing').existsSync(), isFalse);
    },
  );
}
