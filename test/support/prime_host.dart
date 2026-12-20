import 'dart:isolate';

import 'package:dandori/src/cli.dart' show runCli;

import 'native.dart';

export 'native.dart';

File at(Directory root, String path) => File.fromUri(root.uri.resolve(path));

Future<Result> host(
  Directory root,
  List<String> args, {
  Store? store,
  int code = 0,
}) async {
  final output = StringBuffer();
  final errors = StringBuffer();
  final actual = await runCli(
    [...args, '--json'],
    workingDirectory: root,
    openStore: store == null ? null : (_) => store,
    outSink: output,
    errSink: errors,
    now: () => DateTime.utc(2028, 2, 29),
  );
  final result = (code: actual, out: output.toString(), err: errors.toString());
  expect(actual, code, reason: '$args: $result');
  expect((jsonDecode(result.out) as Fields)['ok'], code == 0);
  return result;
}

// Preference and hook reads require a real, isolated process environment.
Future<Result> isolated(
  Directory home,
  Directory cwd,
  List<String> args, {
  int code = 0,
}) async {
  final lib = await Isolate.resolvePackageUri(
    Uri.parse('package:dandori/dandori.dart'),
  );
  final entry = lib!.resolve('../bin/dandori.dart').toFilePath();
  final child = await Process.run(
    Platform.resolvedExecutable,
    [entry, ...args],
    workingDirectory: cwd.absolute.path,
    includeParentEnvironment: false,
    environment: {
      for (final name in [
        'SystemRoot',
        'TEMP',
        'TMP',
        'TMPDIR',
        'LANG',
        'LC_ALL',
      ])
        if (Platform.environment[name] case final value?) name: value,
      for (final name in ['HOME', 'APPDATA', 'XDG_CONFIG_HOME', 'USERPROFILE'])
        name: home.absolute.path,
    },
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  final result = (
    code: child.exitCode,
    out: child.stdout as String,
    err: child.stderr as String,
  );
  expect(result.code, code, reason: '$args: $result');
  return result;
}
