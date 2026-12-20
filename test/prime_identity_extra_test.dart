@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/cli.dart' show runCli;
import 'package:dandori/src/preference.dart';

import 'support/prime_host.dart';

void main() {
  test('preference validation, idempotency, and missing config home', () async {
    final root = await sandbox();
    final configHome = await Directory.fromUri(root.uri.resolve('cfg/'))
        .create();
    final project = await Directory.fromUri(root.uri.resolve('proj/')).create();

    Future<Result> runWithConfig(
      List<String> args, {
      String? Function()? configDir,
      int code = 0,
    }) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final actual = await runCli(
        args,
        workingDirectory: project,
        resolveConfigDir: configDir ?? () => configHome.path,
        outSink: out,
        errSink: err,
        now: () => DateTime.utc(2028, 2, 29),
      );
      final result = (code: actual, out: out.toString(), err: err.toString());
      expect(actual, code, reason: '$args: $result');
      return result;
    }

    // Missing config home: prime asks with warning, preference writes refuse.
    final noHome = data(
      await runWithConfig(['prime', '--json'], configDir: () => null),
    );
    expect(noHome['person'], isNull);
    expect(noHome['personSource'], 'ask');
    expect(noHome['warnings'], isNotEmpty);
    await runWithConfig(
      ['setup', '--default-person', owner, '--json'],
      configDir: () => null,
      code: 1,
    );
    await runWithConfig(
      ['setup', '--clear-person', '--json'],
      configDir: () => null,
      code: 1,
    );

    // Invalid person names rejected with usage error 2.
    for (final bad in [
      '',
      '   ',
      ' alice',
      'alice ',
      'a\nb',
      'a\x00b',
      'a' * (personNameMaxScalars + 1),
    ]) {
      await runWithConfig(['prime', '--person', bad, '--json'], code: 2);
      await runWithConfig([
        'setup',
        '--default-person',
        bad,
        '--json',
      ], code: 2);
    }

    // Mutually exclusive / project-coupled / duplicate flags -> code 2.
    for (final badArgs in [
      ['setup', '--default-person', owner, '--clear-person', '--json'],
      ['setup', '--default-person', owner, '--root', project.path, '--json'],
      ['setup', '--clear-person', '--agent', 'codex', '--json'],
      ['prime', '--person', owner, '--person', owner, '--json'],
      ['prime', '--json', '--json'],
      ['prime', 'extra-positional', '--json'],
      ['prime', '--dry-run', '--json'],
    ]) {
      await runWithConfig(badArgs, code: 2);
    }

    // Idempotent clear when absent creates no directory.
    final clearAbsent = data(
      await runWithConfig(['setup', '--clear-person', '--json']),
    );
    expect(clearAbsent['operation'], 'unchanged');
    expect(
      Directory.fromUri(configHome.uri.resolve('dandori/')).existsSync(),
      isFalse,
    );

    // Set, then idempotent set.
    final created = data(
      await runWithConfig(['setup', '--default-person', owner, '--json']),
    );
    expect(created['operation'], 'create');
    final unchanged = data(
      await runWithConfig(['setup', '--default-person', owner, '--json']),
    );
    expect(unchanged['operation'], 'unchanged');

    // Unknown field in person.json is rejected without overwriting.
    final prefFile = at(configHome, 'dandori/person.json');
    const unknownFieldJson = '{"version":1,"person":"alice","extra":true}\n';
    await prefFile.writeAsString(unknownFieldJson);
    await runWithConfig(['prime', '--json'], code: 1);
    await runWithConfig(['setup', '--clear-person', '--json'], code: 1);
    expect(await prefFile.readAsString(), unknownFieldJson);
  });

  test('restricted actions include hidden owner transitions and help lists prime and setup', () async {
    final root = await sandbox();
    final globalHelp = await cli(root, ['--help']);
    expect(globalHelp.out, contains('prime'));
    expect(globalHelp.out, contains('setup'));

    final setupHelp = await cli(root, ['setup', '--help']);
    expect(setupHelp.out, contains('--default-person'));
    expect(setupHelp.out, contains('--clear-person'));

    final info = data(await host(root, ['prime', '--person', owner]));
    final restricted = (info['restrictedActions'] as List).cast<Fields>();
    expect(
      restricted.any((r) => r['command'] == 'accept' && r['terminal'] == true),
      isTrue,
    );
    expect(
      restricted.any(
        (r) => r['command'] == 'approve-test' && r['allowsAgent'] == false,
      ),
      isTrue,
    );
  });
}
