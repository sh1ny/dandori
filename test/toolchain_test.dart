import 'dart:io';

import 'package:test/test.dart';

import '../tool/test_target.dart';

void main() {
  List<String> local(List<String> args) =>
      testArguments(args, all: false, ci: null);

  test('one target reaches the runner without shell expansion', () {
    for (final args in [
      ['test/one file_test.dart'],
      ['--name', r'a $(literal) "quoted"'],
      ['--tags', 'unit'],
      ['--tags', 'pending'],
    ]) {
      expect(local(args), args);
    }
  });

  test('an empty or broad local invocation cannot launch the whole suite', () {
    for (final args in <List<String>>[
      [],
      [''],
      ['.'],
      ['test/'],
      ['test'],
      ['--name'],
      ['--name', '  '],
      ['--tags', ''],
      ['--help'],
      ['--reporter', 'expanded'],
      ['test/a_test.dart', 'test/b_test.dart'],
      ['--name', 'one', '--tags', 'unit'],
    ]) {
      expect(() => local(args), throwsFormatException, reason: '$args');
    }
    expect(
      () => testArguments([], all: false, ci: 'true'),
      throwsFormatException,
    );
  });

  test('only the CI task may omit the selector', () {
    for (final value in [null, '', 'false', '1']) {
      expect(
        () => testArguments([], all: true, ci: value),
        throwsFormatException,
      );
    }
    expect(testArguments([], all: true, ci: 'true'), [
      '--exclude-tags',
      'pending',
    ]);
  });

  test('CI uses the pinned runtime and checks out records as LF', () async {
    expect(Platform.version.split(' ').first, '3.14.3');
    final result = await Process.run('git', [
      'check-attr',
      'text',
      'eol',
      '--',
      '.dandori/plans/example/plan.md',
    ], workingDirectory: Directory.current.absolute.path);
    expect(result.exitCode, 0, reason: result.stderr.toString());
    expect(result.stdout, contains('text: set'));
    expect(result.stdout, contains('eol: lf'));
  }, skip: Platform.environment['CI'] != 'true');
}
