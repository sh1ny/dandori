import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'session.dart';

export 'dart:convert';
export 'dart:io';

export 'session.dart';

Future<Directory> sandbox() async {
  final root = await Directory.systemTemp.createTemp('dandori café ');
  addTearDown(() => root.delete(recursive: true));
  return root;
}

File record(Directory root, [String id = planId]) {
  final plansDir = Directory.fromUri(root.uri.resolve('.dandori/plans'));
  if (plansDir.existsSync()) {
    final matches = <File>[];
    for (final entity in plansDir.listSync(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File || !entity.path.endsWith('.md')) continue;
      if (_readFrontmatterId(entity) == id) {
        matches.add(entity);
      }
    }
    if (matches.length > 1) {
      throw StateError(
        'Duplicate record files for "$id": ${matches.map((f) => f.path).join(', ')}',
      );
    }
    if (matches.length == 1) {
      return matches.single;
    }
  }
  return File.fromUri(root.uri.resolve('.dandori/plans/$id/plan.md'));
}

String? _readFrontmatterId(File file) {
  try {
    final text = utf8.decode(file.readAsBytesSync(), allowMalformed: false);
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    if (lines.isEmpty || lines.first != '---') return null;
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line == '---') break;
      if (line.startsWith('id:')) {
        var value = line.substring(3).trim();
        if (value.length >= 2 &&
            ((value.startsWith('"') && value.endsWith('"')) ||
                (value.startsWith("'") && value.endsWith("'")))) {
          value = value.substring(1, value.length - 1);
        }
        return value;
      }
    }
  } on Object {
    return null;
  }
  return null;
}

Future<File> seed(Directory root, Item item) async {
  final file = record(root, idOf(item));
  await file.parent.create(recursive: true);
  return file.writeAsBytes(utf8.encode(document(item)));
}

Future<Result> cli(
  Directory cwd,
  List<String> args, {
  List<int> input = const [],
  int code = 0,
}) async {
  final lib = await Isolate.resolvePackageUri(
    Uri.parse('package:dandori/dandori.dart'),
  );
  final entry = lib!.resolve('../bin/dandori.dart').toFilePath();
  final child = await Process.start(
    Platform.resolvedExecutable,
    [entry, ...args],
    workingDirectory: cwd.absolute.path,
    environment: {
      for (final key in [
        'SystemRoot',
        'TEMP',
        'TMP',
        'TMPDIR',
        'HOME',
        'USERPROFILE',
        'LANG',
        'LC_ALL',
      ])
        if (Platform.environment[key] case final value?) key: value,
    },
    includeParentEnvironment: false,
  );
  final output = child.stdout.transform(utf8.decoder).join();
  final errors = child.stderr.transform(utf8.decoder).join();
  try {
    if (input.isNotEmpty) child.stdin.add(input);
    await child.stdin.close();
  } finally {
    await child.exitCode;
  }
  final result = (
    code: await child.exitCode,
    out: await output,
    err: await errors,
  );
  expect(result.code, code, reason: '$args: ${result.err} ${result.out}');
  return result;
}
