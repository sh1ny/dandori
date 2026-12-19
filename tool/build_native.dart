import 'dart:io';

Future<void> main(List<String> args) async {
  final targets = args.isEmpty ? const ['dandori'] : args;
  final suffix = Platform.isWindows ? '.exe' : '';
  final buildDir = Directory('build');
  if (!buildDir.existsSync()) {
    buildDir.createSync(recursive: true);
  }

  if (targets.contains('dandori')) {
    final check = await Process.run(Platform.resolvedExecutable, [
      'run',
      'tool/bundle_default_workflow.dart',
      '--check',
    ]);
    if (check.stdout.toString().isNotEmpty) {
      stdout.write(check.stdout);
    }
    if (check.stderr.toString().isNotEmpty) {
      stderr.write(check.stderr);
    }
    if (check.exitCode != 0) {
      exitCode = check.exitCode;
      return;
    }
  }

  for (final target in targets) {
    final entry = switch (target) {
      'dandori' => 'bin/dandori.dart',
      'editorial' => 'test/fixtures/editorial.dart',
      _ => throw ArgumentError('Unknown native build target "$target".'),
    };
    final outputPath = 'build/$target$suffix';
    final result = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      entry,
      '-o',
      outputPath,
    ]);
    if (result.stdout.toString().isNotEmpty) {
      stdout.write(result.stdout);
    }
    if (result.stderr.toString().isNotEmpty) {
      stderr.write(result.stderr);
    }
    if (result.exitCode != 0) {
      exitCode = result.exitCode;
      return;
    }
  }
}
