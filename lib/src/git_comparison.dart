import 'dart:convert';
import 'dart:io';

import 'configuration.dart';

final RegExp _gitObjectIdPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');

/// Read-only local Git [ComparisonSource] that inspects committed objects
/// directly without touching the working tree or running diff drivers/filters.
class LocalGitComparisonSource implements ComparisonSource {
  LocalGitComparisonSource(this.root);

  final String root;

  void _requireObjectId(String id, String label) {
    if (!_gitObjectIdPattern.hasMatch(id)) {
      throw FormatException('Invalid Git $label "$id".');
    }
  }

  Future<ProcessResult> _runGitBytes(List<String> args) => Process.run(
    'git',
    ['-c', 'core.quotepath=false', ...args],
    workingDirectory: root,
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

  @override
  Future<String> head() async {
    final sha = await _runGitText(['rev-parse', '--verify', 'HEAD']);
    _requireObjectId(sha, 'HEAD commit');
    return sha;
  }

  @override
  Future<List<String>> parents(String commit) async {
    _requireObjectId(commit, 'commit');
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
    return List<String>.unmodifiable(result);
  }

  @override
  Future<bool> isAncestor(String ancestor, String descendant) async {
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
    _requireObjectId(commit, 'commit');
    final res = await _runGitBytes(['ls-tree', '-r', '-z', commit]);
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
        final header = record.substring(0, tab).split(' ');
        if (header.length != 3) {
          throw FormatException(
            'Malformed ls-tree header "${record.substring(0, tab)}".',
          );
        }
        final mode = header[0];
        final object = header[2];
        final path = record.substring(tab + 1);
        entries[path] = (mode: mode, object: object);
      }
      start = i + 1;
    }
    return Map<String, TreeEntry>.unmodifiable(entries);
  }

  @override
  Future<List<int>> blob(String object) async {
    _requireObjectId(object, 'blob');
    final res = await _runGitBytes(['cat-file', 'blob', object]);
    if (res.exitCode != 0) {
      throw FormatException(
        'Git blob read failed for "$object": ${res.stderr.toString().trim()}',
      );
    }
    return List<int>.unmodifiable(res.stdout as List<int>);
  }
}
