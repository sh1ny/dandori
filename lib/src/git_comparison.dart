import 'dart:convert';
import 'dart:io';

import 'configuration.dart';

final RegExp _gitObjectIdPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');

String _normalizeDirPath(String path, {required bool isWindows}) {
  var p = Directory(path).absolute.path.replaceAll('\\', '/');
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return isWindows ? p.toLowerCase() : p;
}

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
/// to or inside [projectRoot] so a repository-local `git.exe` can never run.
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
  final cwdNorm = _normalizeDirPath(
    currentDir ?? Directory.current.path,
    isWindows: win,
  );
  final rootNorm = _normalizeDirPath(projectRoot, isWindows: win);
  final candidates = win ? const ['git.exe'] : const ['git'];

  for (final rawEntry in pathVar.split(sep)) {
    final entry = rawEntry.trim().replaceAll('"', '');
    if (entry.isEmpty || !_isAbsolutePath(entry, isWindows: win)) continue;
    final norm = _normalizeDirPath(entry, isWindows: win);
    if (norm == cwdNorm || norm == rootNorm || norm.startsWith('$rootNorm/')) {
      continue;
    }
    for (final name in candidates) {
      final full = entry.endsWith(Platform.pathSeparator) || entry.endsWith('/')
          ? '$entry$name'
          : '$entry${Platform.pathSeparator}$name';
      if (FileSystemEntity.typeSync(full, followLinks: true) ==
          FileSystemEntityType.file) {
        return File(full).absolute.path;
      }
    }
  }
  throw const FormatException(
    'Could not resolve git executable from PATH outside the workspace.',
  );
}

Map<String, String> _sanitizedGitEnvironment() {
  final env = <String, String>{};
  for (final entry in Platform.environment.entries) {
    if (entry.key.toUpperCase().startsWith('GIT_')) continue;
    env[entry.key] = entry.value;
  }
  env['GIT_NO_REPLACE_OBJECTS'] = '1';
  return env;
}

/// Read-only local Git [ComparisonSource] that inspects committed objects
/// directly without touching the working tree or running diff drivers/filters.
class LocalGitComparisonSource implements ComparisonSource {
  LocalGitComparisonSource(this.root);

  final String root;
  String? _gitExecutable;
  bool _verifiedTopLevel = false;
  final Map<String, int> _blobSizes = <String, int>{};

  void _requireObjectId(String id, String label) {
    if (!_gitObjectIdPattern.hasMatch(id)) {
      throw FormatException('Invalid Git $label "$id".');
    }
  }

  String _executable() => _gitExecutable ??= resolveGitExecutable(root);

  Future<ProcessResult> _runGitBytes(List<String> args) => Process.run(
    _executable(),
    ['--no-replace-objects', '-c', 'core.quotepath=false', ...args],
    workingDirectory: root,
    environment: _sanitizedGitEnvironment(),
    includeParentEnvironment: false,
    stdoutEncoding: null,
    stderrEncoding: utf8,
  );

  Future<String> _runGitText(List<String> args) async {
    final res = await _runGitBytes(args);
    if (res.exitCode != 0) {
      throw FormatException(
        'Git command "${args.join(' ')}" failed (${res.exitCode}): ${res.stderr.toString().trim()}',
      );
    }
    return utf8.decode(res.stdout as List<int>).trim();
  }

  Future<void> _ensureTopLevelRoot() async {
    if (_verifiedTopLevel) return;
    final prefix = await _runGitText(['rev-parse', '--show-prefix']);
    if (prefix.isNotEmpty) {
      throw FormatException(
        'Dandori root "$root" is at repository subdirectory "$prefix"; code review requires the repository top level.',
      );
    }
    _verifiedTopLevel = true;
  }

  @override
  Future<String> head() async {
    await _ensureTopLevelRoot();
    final sha = await _runGitText(['rev-parse', '--verify', 'HEAD']);
    _requireObjectId(sha, 'HEAD commit');
    return sha;
  }

  @override
  Future<List<String>> parents(String commit) async {
    await _ensureTopLevelRoot();
    _requireObjectId(commit, 'commit');
    final isShallow = await _runGitText([
      'rev-parse',
      '--is-shallow-repository',
    ]);
    final line = await _runGitText([
      'rev-list',
      '--parents',
      '-n',
      '1',
      commit,
    ]);
    final parts = line
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty || parts.first != commit) {
      throw FormatException('Unknown commit "$commit".');
    }
    final result = parts.sublist(1);
    for (final p in result) {
      _requireObjectId(p, 'parent commit');
    }
    if (isShallow == 'true') {
      if (result.isEmpty) {
        throw FormatException(
          'Cannot prove "$commit" is a root commit in a shallow repository.',
        );
      }
      final rawCommit = await _runGitText(['cat-file', 'commit', commit]);
      final headerParents = <String>[];
      for (final headerLine in rawCommit.split('\n')) {
        if (headerLine.isEmpty) break;
        if (headerLine.startsWith('parent ')) {
          headerParents.add(headerLine.substring('parent '.length).trim());
        }
      }
      var same = headerParents.length == result.length;
      for (var i = 0; same && i < result.length; i++) {
        if (headerParents[i] != result[i]) same = false;
      }
      if (!same) {
        throw FormatException(
          'Parent history for "$commit" is incomplete in a shallow repository.',
        );
      }
    }
    return List<String>.unmodifiable(result);
  }

  @override
  Future<bool> isAncestor(String ancestor, String descendant) async {
    await _ensureTopLevelRoot();
    _requireObjectId(ancestor, 'ancestor commit');
    _requireObjectId(descendant, 'descendant commit');
    final res = await _runGitBytes([
      'merge-base',
      '--is-ancestor',
      ancestor,
      descendant,
    ]);
    if (res.exitCode == 0) return true;
    if (res.exitCode == 1) return false;
    throw FormatException(
      'Git ancestry check failed for "$ancestor" -> "$descendant": ${res.stderr.toString().trim()}',
    );
  }

  @override
  Future<Map<String, TreeEntry>> tree(String commit) async {
    await _ensureTopLevelRoot();
    _requireObjectId(commit, 'commit');
    final res = await _runGitBytes([
      'ls-tree',
      '-r',
      '-l',
      '-z',
      '--full-tree',
      commit,
    ]);
    if (res.exitCode != 0) {
      throw FormatException(
        'Git tree read failed for "$commit": ${res.stderr.toString().trim()}',
      );
    }
    final bytes = res.stdout as List<int>;
    final entries = <String, TreeEntry>{};
    var start = 0;
    for (var i = 0; i < bytes.length; i++) {
      if (bytes[i] != 0) continue;
      if (i > start) {
        final record = utf8.decode(bytes.sublist(start, i));
        final tab = record.indexOf('\t');
        if (tab <= 0) {
          throw FormatException('Malformed ls-tree record "$record".');
        }
        final header = record.substring(0, tab).trim().split(RegExp(r'\s+'));
        if (header.length != 4) {
          throw FormatException(
            'Malformed ls-tree header "${record.substring(0, tab)}".',
          );
        }
        final mode = header[0];
        final object = header[2];
        final sizeText = header[3];
        if (sizeText != '-') {
          final parsedSize = int.tryParse(sizeText);
          if (parsedSize != null && parsedSize >= 0) {
            _blobSizes[object] = parsedSize;
          }
        }
        final path = record.substring(tab + 1);
        entries[path] = (mode: mode, object: object);
      }
      start = i + 1;
    }
    return Map<String, TreeEntry>.unmodifiable(entries);
  }

  @override
  Future<int> blobSize(String object) async {
    await _ensureTopLevelRoot();
    _requireObjectId(object, 'blob object');
    final cached = _blobSizes[object];
    if (cached != null) return cached;
    final text = await _runGitText(['cat-file', '-s', object]);
    final parsed = int.tryParse(text);
    if (parsed == null || parsed < 0) {
      throw FormatException('Invalid Git blob size "$text" for "$object".');
    }
    _blobSizes[object] = parsed;
    return parsed;
  }

  @override
  Future<List<int>> blob(String object) async {
    await _ensureTopLevelRoot();
    _requireObjectId(object, 'blob object');
    final res = await _runGitBytes(['cat-file', 'blob', object]);
    if (res.exitCode != 0) {
      throw FormatException(
        'Git blob read failed for "$object": ${res.stderr.toString().trim()}',
      );
    }
    return List<int>.unmodifiable(res.stdout as List<int>);
  }
}
