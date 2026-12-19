import 'dart:io';

/// Return the arguments after 'dart test', or throw a FormatException.
List<String> testArguments(
  List<String> targets, {
  required bool all,
  required String? ci,
}) {
  if (all) {
    if (ci != 'true') {
      throw const FormatException(
        'The full test suite may run only when CI=true.',
      );
    }
    if (targets.isNotEmpty) {
      throw FormatException(
        'test-all does not accept target arguments: ${targets.join(' ')}',
      );
    }
    return const ['--exclude-tags', 'pending'];
  }

  if (targets.isEmpty) {
    throw const FormatException(
      'Specify one Dart test file, --name <filter>, or --tags <tag>.',
    );
  }

  if (targets.length == 1) {
    final target = targets.single;
    if (_isSingleTestFile(target)) {
      return List<String>.unmodifiable(targets);
    }
    throw FormatException(
      'Expected one Dart test file, got "$target". '
      'Pass one .dart file, --name <filter>, or --tags <tag>.',
    );
  }

  if (targets.length == 2 &&
      (targets[0] == '--name' || targets[0] == '--tags')) {
    if (targets[1].trim().isEmpty) {
      throw FormatException('${targets[0]} requires a nonblank value.');
    }
    return List<String>.unmodifiable(targets);
  }

  throw const FormatException(
    'Pass exactly one Dart test file, --name <filter>, or --tags <tag>.',
  );
}

bool _isSingleTestFile(String value) {
  if (value.trim().isEmpty || value.startsWith('-')) {
    return false;
  }
  if (value.endsWith('/') || value.endsWith(r'\')) {
    return false;
  }
  if (!value.endsWith('.dart')) {
    return false;
  }
  final slash = value.lastIndexOf('/');
  final backslash = value.lastIndexOf(r'\');
  final separator = slash > backslash ? slash : backslash;
  final basename = separator == -1 ? value : value.substring(separator + 1);
  return basename.length > '.dart'.length;
}

Future<void> main(List<String> args) async {
  if (args.isEmpty || (args.first != 'local' && args.first != 'all')) {
    stderr.writeln('Usage: dart run tool/test_target.dart <local|all> [args]');
    exitCode = 2;
    return;
  }

  final all = args.first == 'all';
  final List<String> forwarded;
  try {
    forwarded = testArguments(
      args.sublist(1),
      all: all,
      ci: Platform.environment['CI'],
    );
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 2;
    return;
  }

  if (!all &&
      forwarded.length == 1 &&
      Directory(forwarded.single).existsSync()) {
    stderr.writeln(
      'Expected a Dart test file, got directory "${forwarded.single}".',
    );
    exitCode = 2;
    return;
  }

  final process = await Process.start(Platform.resolvedExecutable, [
    'test',
    ...forwarded,
  ], mode: ProcessStartMode.inheritStdio);
  exitCode = await process.exitCode;
}
