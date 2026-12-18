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
}
