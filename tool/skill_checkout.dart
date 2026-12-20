import 'package:dandori/dandori.dart';
import 'package:dandori/src/git_comparison.dart'
    show resolveGitExecutable, runGitProcess, sanitizedGitEnvironment;
import 'package:dandori/src/git_transport.dart' show formatDiagnosticBytes;
import 'package:file/file.dart';

final RegExp _commitPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');

/// Development-only Git adapter that fetches one pinned commit into a fresh,
/// empty private temporary directory without touching the project repository,
/// then verifies its checked-out HEAD through [gitComparison].
Future<String> checkoutSkills(
  String source,
  String commit,
  Directory directory,
) async {
  final trimmedSource = source.trim();
  if (trimmedSource.isEmpty) {
    throw StateError('Skill checkout source must be nonblank.');
  }
  final trimmedCommit = commit.trim();
  if (!_commitPattern.hasMatch(trimmedCommit)) {
    throw StateError('Invalid skill checkout commit "$commit".');
  }

  final fs = directory.fileSystem;
  final rawType = fs.typeSync(directory.path, followLinks: false);
  if (rawType == FileSystemEntityType.link) {
    throw StateError(
      'Skill checkout destination "${directory.path}" must not be a symbolic link.',
    );
  }
  if (rawType == FileSystemEntityType.notFound) {
    directory.createSync(recursive: true);
  } else if (rawType != FileSystemEntityType.directory) {
    throw StateError(
      'Skill checkout destination "${directory.path}" is not a directory.',
    );
  } else if (directory.listSync(followLinks: false).isNotEmpty) {
    throw StateError(
      'Skill checkout destination "${directory.path}" is not empty.',
    );
  }

  final targetPath = directory.absolute.path;
  final executable = resolveGitExecutable(targetPath);
  final environment = sanitizedGitEnvironment(
    overrides: <String, String>{
      'GIT_CEILING_DIRECTORIES': directory.absolute.parent.path,
    },
  );

  Future<void> runChecked(List<String> args) async {
    final result = await runGitProcess(
      executable: executable,
      arguments: [
        '--no-replace-objects',
        '--no-optional-locks',
        '-c',
        'core.autocrlf=false',
        '-c',
        'core.fsmonitor=false',
        '-c',
        'submodule.recurse=false',
        ...args,
      ],
      workingDirectory: targetPath,
      environment: environment,
    );
    if (result.exitCode != 0 || result.streamError != null) {
      final err = formatDiagnosticBytes(result.stderr);
      final detail = err.isNotEmpty
          ? err
          : (result.streamError?.toString() ?? 'exit ${result.exitCode}');
      throw StateError('git ${args.join(' ')} failed: $detail');
    }
  }

  await runChecked(['init', '--quiet']);
  await runChecked(['remote', 'add', 'origin', '--', trimmedSource]);

  const retryDelays = [Duration(seconds: 1), Duration(seconds: 4)];
  for (var attempt = 0; attempt <= retryDelays.length; attempt++) {
    try {
      await runChecked([
        'fetch',
        '--quiet',
        '--depth',
        '1',
        'origin',
        trimmedCommit,
      ]);
      break;
    } on StateError {
      if (attempt == retryDelays.length) rethrow;
    }
    await Future<void>.delayed(retryDelays[attempt]);
  }

  await runChecked(['checkout', '--quiet', '--detach', 'FETCH_HEAD']);

  final verifiedHead = (await gitComparison(targetPath).head()).trim();
  if (verifiedHead != trimmedCommit) {
    throw StateError(
      'Verified skill checkout HEAD "$verifiedHead" does not match pinned commit "$trimmedCommit".',
    );
  }
  return verifiedHead;
}
