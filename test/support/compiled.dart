import 'dart:isolate';

import 'native.dart';

export 'native.dart';

Future<File> executable(String name) async {
  final package = await Isolate.resolvePackageUri(
    Uri.parse('package:dandori/dandori.dart'),
  );
  final file = File.fromUri(
    package!.resolve('../build/$name${Platform.isWindows ? '.exe' : ''}'),
  );
  expect(
    await file.exists(),
    isTrue,
    reason: 'Build the native $name fixture before these cases.',
  );
  return file;
}

Future<Result> standalone(
  Directory cwd,
  List<String> args, {
  String input = '',
  int code = 0,
}) async {
  final binary = await executable('dandori');
  final process = await Process.start(
    binary.absolute.path,
    args,
    workingDirectory: cwd.absolute.path,
    includeParentEnvironment: false,
    environment: {
      for (final key in [
        'SystemRoot',
        'TEMP',
        'TMP',
        'TMPDIR',
        'HOME',
        'USERPROFILE',
        'LANG',
      ])
        if (Platform.environment[key] case final value?) key: value,
      'DANDORI_TEST_PRIVATE': 'must not reach the child plugin',
    },
  );
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr.transform(utf8.decoder).join();
  try {
    if (input.isNotEmpty) process.stdin.add(utf8.encode(input));
    await process.stdin.close();
  } finally {
    await process.exitCode;
  }
  final result = (code: await process.exitCode, out: await out, err: await err);
  expect(result.code, code, reason: '$args: ${result.err} ${result.out}');
  return result;
}

Future<File> configure(Directory root, String text) async {
  final file = File.fromUri(root.uri.resolve('.dandori/workflow.yaml'));
  await file.parent.create(recursive: true);
  return file.writeAsString(text);
}
