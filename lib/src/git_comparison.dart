/// Read-only local Git [ComparisonSource] and internal Git process execution.
///
/// Portions of this file are adapted from Specwright
/// (https://github.com/sh1ny/specwright) at revision
/// `fbb3cc40009c6c4138b27ed4ac26282551a0cc62`:
/// - `cli/lib/src/vcs/probe.dart` (`resolvePath`, `_samePath`, `gitRoot`)
/// - `cli/lib/src/vcs/git_backend.dart` (verified HEAD lookup and bounded reads)
///
/// Local changes: direct sanitized `Process.start` without shell, physical
/// top-level worktree verification, local-only transport denial, object-type
/// and shallow-history guards, and delegation to Dandori's `gitObjectReader`.
///
/// ---
/// MIT License
///
/// Copyright (c) 2026 Nikolay Bochev
///
/// Permission is hereby granted, free of charge, to any person obtaining a copy
/// of this software and associated documentation files (the "Software"), to deal
/// in the Software without restriction, including without limitation the rights
/// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
/// copies of the Software, and to permit persons to whom the Software is
/// furnished to do so, subject to the following conditions:
///
/// The above copyright notice and this permission notice shall be included in all
/// copies or substantial portions of the Software.
///
/// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
/// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
/// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
/// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
/// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
/// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
/// SOFTWARE.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'configuration.dart';
import 'git_transport.dart';

/// Resolves a physical directory path by following symlinks when the directory
/// exists, or returning the absolute path otherwise.
///
/// Adapted from Specwright `cli/lib/src/vcs/probe.dart` (`resolvePath`).
String resolvePhysicalDirectoryPath(String path) {
  try {
    return Directory(path).resolveSymbolicLinksSync();
  } on FileSystemException {
    return Directory(path).absolute.path;
  }
}

String _normalizeDirPath(String path, {required bool isWindows}) {
  var p = path.replaceAll('\\', '/');
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return isWindows ? p.toLowerCase() : p;
}

bool _isSameOrInside(String candidate, String base) =>
    candidate == base || candidate.startsWith('$base/');

bool _isAbsolutePath(String path, {required bool isWindows}) {
  if (isWindows) {
    if (path.length >= 3 &&
        ((path.codeUnitAt(0) >= 0x41 && path.codeUnitAt(0) <= 0x5A) ||
            (path.codeUnitAt(0) >= 0x61 && path.codeUnitAt(0) <= 0x7A)) &&
        path.codeUnitAt(1) == 0x3A &&
        (path.codeUnitAt(2) == 0x5C || path.codeUnitAt(2) == 0x2F)) {
      return true;
    }
    return path.startsWith(r'\\') || path.startsWith('//');
  }
  return path.startsWith('/');
}

/// Resolves `git` to an absolute executable path from `PATH`, skipping empty
/// or relative entries, the current working directory, and any directory equal
/// to or inside [projectRoot] (comparing both logical and physical paths,
/// including Windows case and links) so a repository-local `git` can never run.
String resolveGitExecutable(
  String projectRoot, {
  String? pathEnv,
  String? currentDir,
  bool? isWindows,
}) {
  final win = isWindows ?? Platform.isWindows;
  final pathVar =
      pathEnv ?? Platform.environment['PATH'] ?? Platform.environment['Path'];
  if (pathVar == null || pathVar.trim().isEmpty) {
    throw const FormatException(
      'Cannot locate git executable: PATH is not set.',
    );
  }
  final sep = win ? ';' : ':';
  final cwd = currentDir ?? Directory.current.path;
  final cwdLogical = _normalizeDirPath(
    Directory(cwd).absolute.path,
    isWindows: win,
  );
  final cwdPhysical = _normalizeDirPath(
    resolvePhysicalDirectoryPath(cwd),
    isWindows: win,
  );
  final rootLogical = _normalizeDirPath(
    Directory(projectRoot).absolute.path,
    isWindows: win,
  );
  final rootPhysical = _normalizeDirPath(
    resolvePhysicalDirectoryPath(projectRoot),
    isWindows: win,
  );
  final candidates = win ? const ['git.exe'] : const ['git'];

  bool isDisallowedDir(String dirNorm) =>
      dirNorm == cwdLogical ||
      dirNorm == cwdPhysical ||
      _isSameOrInside(dirNorm, rootLogical) ||
      _isSameOrInside(dirNorm, rootPhysical);

  for (final rawEntry in pathVar.split(sep)) {
    final entry = rawEntry.trim().replaceAll('"', '');
    if (entry.isEmpty || !_isAbsolutePath(entry, isWindows: win)) continue;
    final entryLogical = _normalizeDirPath(
      Directory(entry).absolute.path,
      isWindows: win,
    );
    final entryPhysical = _normalizeDirPath(
      resolvePhysicalDirectoryPath(entry),
      isWindows: win,
    );
    if (isDisallowedDir(entryLogical) || isDisallowedDir(entryPhysical)) {
      continue;
    }
    for (final name in candidates) {
      final full = entry.endsWith(Platform.pathSeparator) || entry.endsWith('/')
          ? '$entry$name'
          : '$entry${Platform.pathSeparator}$name';
      if (FileSystemEntity.typeSync(full, followLinks: true) !=
          FileSystemEntityType.file) {
        continue;
      }
      final file = File(full).absolute;
      String resolvedFilePath;
      try {
        resolvedFilePath = file.resolveSymbolicLinksSync();
      } on FileSystemException {
        resolvedFilePath = file.path;
      }
      final parentLogical = _normalizeDirPath(file.parent.path, isWindows: win);
      final parentPhysical = _normalizeDirPath(
        File(resolvedFilePath).parent.path,
        isWindows: win,
      );
      if (isDisallowedDir(parentLogical) || isDisallowedDir(parentPhysical)) {
        continue;
      }
      return file.path;
    }
  }
  throw const FormatException(
    'Could not resolve git executable from PATH outside the workspace.',
  );
}

/// Builds a sanitized child environment for Git subprocesses with all inherited
/// `GIT_*` overrides stripped and interactive prompts / optional locks /
/// replace-objects disabled.
Map<String, String> sanitizedGitEnvironment({
  Map<String, String>? baseEnvironment,
  Map<String, String> overrides = const {},
}) {
  final sourceEnv = baseEnvironment ?? Platform.environment;
  final env = <String, String>{};
  for (final entry in sourceEnv.entries) {
    if (entry.key.toUpperCase().startsWith('GIT_')) continue;
    env[entry.key] = entry.value;
  }
  env['GIT_NO_REPLACE_OBJECTS'] = '1';
  env['GIT_OPTIONAL_LOCKS'] = '0';
  env['GIT_TERMINAL_PROMPT'] = '0';
  env['GCM_INTERACTIVE'] = 'never';
  env.addAll(overrides);
  return env;
}

Future<({List<int> bytes, Object? error})> _drainStream(
  Stream<List<int>> stream,
) async {
  final builder = BytesBuilder(copy: false);
  final completer = Completer<({List<int> bytes, Object? error})>();
  stream.listen(
    builder.add,
    onError: (Object err, StackTrace _) {
      if (!completer.isCompleted) {
        completer.complete((bytes: builder.takeBytes(), error: err));
      }
    },
    onDone: () {
      if (!completer.isCompleted) {
        completer.complete((bytes: builder.takeBytes(), error: null));
      }
    },
    cancelOnError: true,
  );
  return completer.future;
}

/// Launches [executable] directly (never through a shell), drains both stdout
/// and stderr concurrently, and awaits child exit.
Future<GitReadResult> runGitProcess({
  required String executable,
  required List<String> arguments,
  required String workingDirectory,
  required Map<String, String> environment,
}) async {
  final Process process;
  try {
    process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
      includeParentEnvironment: false,
      runInShell: false,
    );
  } on ProcessException catch (error) {
    return (
      stdout: const <int>[],
      stderr: const <int>[],
      exitCode: -1,
      streamError: error,
    );
  }
  // Close stdin immediately so Git never blocks awaiting input.
  try {
    await process.stdin.close();
  } catch (_) {}

  final stdoutFuture = _drainStream(process.stdout);
  final stderrFuture = _drainStream(process.stderr);
  final codeFuture = process.exitCode;

  final out = await stdoutFuture;
  final err = await stderrFuture;
  final code = await codeFuture;

  return (
    stdout: out.bytes,
    stderr: err.bytes,
    exitCode: code,
    streamError: out.error ?? err.error,
  );
}

const List<String> _readOnlyGitFlags = <String>[
  '--no-replace-objects',
  '--no-optional-locks',
  '-c',
  'core.quotepath=false',
  '-c',
  'core.fsmonitor=false',
  '-c',
  'diff.external=',
  '-c',
  'protocol.allow=never',
  '-c',
  'submodule.recurse=false',
];

/// Read-only local Git [ComparisonSource] that inspects committed objects
/// directly through [gitObjectReader] without touching the working tree,
/// index, refs, or remotes.
class LocalGitComparisonSource implements ComparisonSource {
  LocalGitComparisonSource(this.root);

  final String root;
  String? _gitExecutable;
  ComparisonSource? _reader;

  String _executable() => _gitExecutable ??= resolveGitExecutable(root);

  Future<GitReadResult> _runReadOnly(List<String> args) => runGitProcess(
    executable: _executable(),
    arguments: [..._readOnlyGitFlags, ...args],
    workingDirectory: root,
    environment: sanitizedGitEnvironment(),
  );

  String _requireCleanSingleLine(GitReadResult result, String label) {
    if (result.exitCode != 0 ||
        result.stderr.isNotEmpty ||
        result.streamError != null) {
      final err = formatDiagnosticBytes(result.stderr);
      throw FormatException(
        '$label failed (exit ${result.exitCode})${err.isEmpty ? '' : ': $err'}',
      );
    }
    final text = decodeStrictUtf8(result.stdout, label);
    final normalized = text.endsWith('\n')
        ? text.substring(0, text.length - 1)
        : text;
    if (normalized.contains('\n')) {
      throw FormatException('$label returned multiple lines.');
    }
    return normalized;
  }

  Future<ComparisonSource> _readyReader() async {
    final existing = _reader;
    if (existing != null) return existing;

    final dirType = FileSystemEntity.typeSync(root, followLinks: true);
    if (dirType != FileSystemEntityType.directory) {
      throw FormatException(
        'Git repository root "${escapeControlCharacters(root)}" does not exist.',
      );
    }

    // Verify non-bare worktree whose physical top level matches [root].
    final probe = await _runReadOnly([
      'rev-parse',
      '--is-bare-repository',
      '--is-inside-work-tree',
      '--show-toplevel',
      '--show-prefix',
    ]);
    if (probe.exitCode != 0 ||
        probe.stderr.isNotEmpty ||
        probe.streamError != null) {
      final err = formatDiagnosticBytes(probe.stderr);
      throw FormatException(
        'Not a valid Git worktree at "${escapeControlCharacters(root)}"'
        '${err.isEmpty ? '' : ': $err'}',
      );
    }
    final probeText = decodeStrictUtf8(probe.stdout, 'repository probe');
    final lines = probeText.endsWith('\n')
        ? probeText.substring(0, probeText.length - 1).split('\n')
        : probeText.split('\n');
    if (lines.length < 3 || lines.length > 4) {
      throw const FormatException('Unexpected git rev-parse probe output.');
    }
    if (lines[0] != 'false' || lines[1] != 'true') {
      throw FormatException(
        'Dandori requires a non-bare Git worktree at "${escapeControlCharacters(root)}".',
      );
    }
    final prefix = lines.length == 4 ? lines[3] : '';
    if (prefix.isNotEmpty) {
      throw FormatException(
        'Dandori root "${escapeControlCharacters(root)}" is at repository subdirectory "${escapeControlCharacters(prefix)}"; expected repository top level.',
      );
    }
    final expectedPhysical = _normalizeDirPath(
      resolvePhysicalDirectoryPath(root),
      isWindows: Platform.isWindows,
    );
    final actualPhysical = _normalizeDirPath(
      resolvePhysicalDirectoryPath(lines[2]),
      isWindows: Platform.isWindows,
    );
    if (expectedPhysical != actualPhysical) {
      throw FormatException(
        'Dandori root "${escapeControlCharacters(root)}" does not match physical Git worktree top level "${escapeControlCharacters(lines[2])}".',
      );
    }

    // Detect full object ID width (40 for SHA-1, 64 for SHA-256).
    final formatRes = await _runReadOnly(['rev-parse', '--show-object-format']);
    final objectFormat = _requireCleanSingleLine(
      formatRes,
      'git rev-parse --show-object-format',
    );
    final int objectWidth;
    if (objectFormat == 'sha1') {
      objectWidth = 40;
    } else if (objectFormat == 'sha256') {
      objectWidth = 64;
    } else {
      throw FormatException(
        'Unsupported Git object format "${escapeControlCharacters(objectFormat)}".',
      );
    }

    final created = gitObjectReader(_dispatchRead, objectWidth: objectWidth);
    _reader = created;
    return created;
  }

  Future<void> _requireObjectType(String id, String expectedType) async {
    final res = await _runReadOnly(['cat-file', '-t', '--', id]);
    final actualType = _requireCleanSingleLine(res, 'git cat-file -t $id');
    if (actualType != expectedType) {
      throw FormatException(
        'Git object "$id" has type "$actualType", expected "$expectedType".',
      );
    }
  }

  Future<bool> _isShallowRepository() async {
    final res = await _runReadOnly(['rev-parse', '--is-shallow-repository']);
    final answer = _requireCleanSingleLine(
      res,
      'git rev-parse --is-shallow-repository',
    );
    if (answer == 'true') return true;
    if (answer == 'false') return false;
    throw FormatException(
      'Unexpected --is-shallow-repository output "${escapeControlCharacters(answer)}".',
    );
  }

  Future<GitReadResult> _dispatchRead(
    String operation,
    List<String> objects,
  ) async {
    switch (operation) {
      case 'head':
        return _runReadOnly([
          'rev-parse',
          '--verify',
          '--quiet',
          'HEAD^{commit}',
        ]);
      case 'parents':
        final commit = objects.single;
        await _requireObjectType(commit, 'commit');
        final shallow = await _isShallowRepository();
        final res = await _runReadOnly([
          'rev-list',
          '--parents',
          '-n',
          '1',
          commit,
          '--',
        ]);
        if (shallow) {
          if (res.exitCode != 0 ||
              res.stderr.isNotEmpty ||
              res.streamError != null) {
            return res;
          }
          final line = _requireCleanSingleLine(res, 'git rev-list --parents');
          final parts = line.split(' ');
          final revListParents = parts.length > 1 ? parts.sublist(1) : const [];
          if (revListParents.isEmpty) {
            throw FormatException(
              'Cannot prove "$commit" is a root commit in a shallow repository.',
            );
          }
          final rawCommitRes = await _runReadOnly([
            'cat-file',
            'commit',
            commit,
          ]);
          if (rawCommitRes.exitCode != 0 ||
              rawCommitRes.stderr.isNotEmpty ||
              rawCommitRes.streamError != null) {
            throw FormatException(
              'Unable to verify commit headers for "$commit" in a shallow repository.',
            );
          }
          final rawCommit = decodeStrictUtf8(
            rawCommitRes.stdout,
            'commit object',
          );
          final headerParents = <String>[];
          for (final headerLine in rawCommit.split('\n')) {
            if (headerLine.isEmpty) break;
            if (headerLine.startsWith('parent ')) {
              headerParents.add(headerLine.substring('parent '.length).trim());
            }
          }
          var same = headerParents.length == revListParents.length;
          for (var i = 0; same && i < revListParents.length; i++) {
            if (headerParents[i] != revListParents[i]) same = false;
          }
          if (!same) {
            throw FormatException(
              'Parent history for "$commit" is incomplete in a shallow repository.',
            );
          }
        }
        return res;
      case 'ancestor':
        final ancestor = objects[0];
        final descendant = objects[1];
        await _requireObjectType(ancestor, 'commit');
        await _requireObjectType(descendant, 'commit');
        final shallow = await _isShallowRepository();
        final res = await _runReadOnly([
          'merge-base',
          '--is-ancestor',
          ancestor,
          descendant,
        ]);
        if (shallow && res.exitCode == 1 && res.stderr.isEmpty) {
          throw FormatException(
            'Cannot establish non-ancestry between "$ancestor" and "$descendant" in a shallow repository.',
          );
        }
        return res;
      case 'tree':
        final commit = objects.single;
        await _requireObjectType(commit, 'commit');
        return _runReadOnly([
          'ls-tree',
          '-r',
          '-l',
          '-z',
          '--full-tree',
          commit,
        ]);
      case 'size':
        final object = objects.single;
        await _requireObjectType(object, 'blob');
        return _runReadOnly(['cat-file', '-s', '--', object]);
      case 'blob':
        final object = objects.single;
        await _requireObjectType(object, 'blob');
        return _runReadOnly(['cat-file', 'blob', '--', object]);
      default:
        throw FormatException('Unknown Git read operation "$operation".');
    }
  }

  @override
  Future<String> head() async => (await _readyReader()).head();

  @override
  Future<List<String>> parents(String commit) async =>
      (await _readyReader()).parents(commit);

  @override
  Future<bool> isAncestor(String ancestor, String descendant) async =>
      (await _readyReader()).isAncestor(ancestor, descendant);

  @override
  Future<Map<String, TreeEntry>> tree(String commit) async =>
      (await _readyReader()).tree(commit);

  @override
  Future<int> blobSize(String object) async =>
      (await _readyReader()).blobSize(object);

  @override
  Future<List<int>> blob(String object) async =>
      (await _readyReader()).blob(object);
}
