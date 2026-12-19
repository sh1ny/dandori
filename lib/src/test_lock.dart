/// Bounded test-manifest locking, exact pending-marker deletion, offline
/// replay verification, and snapshot readiness checks.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'checks.dart';
import 'configuration.dart';
import 'discovery.dart';
import 'graph.dart';
import 'integrity.dart';
import 'json_strict.dart';
import 'types.dart';
import 'workflow.dart';

const String testLockStateKey = 'testLock';
const String testLockManifestCheckName = 'testLockManifest';

final RegExp _commitShaPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');
final RegExp _sha256HexPattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _blobIdPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');
final RegExp _drivePrefixPattern = RegExp(r'^[A-Za-z]:');

const Set<String> _regularFileModes = {'100644', '100755'};
const Set<String> _lockInputKeys = {'commit', 'files', 'red', 'reason'};
const Set<String> _lockFileInputKeys = {'path', 'pendingLine'};
const Set<String> _manifestReportKeys = {
  'policy',
  'commit',
  'files',
  'red',
  'reason',
  'manifestDigest',
};
const Set<String> _manifestPolicyKeys = {
  'format',
  'directory',
  'marker',
  'maxFiles',
  'maxFileBytes',
  'maxTotalBytes',
};
const Set<String> _manifestFileKeys = {
  'path',
  'mode',
  'blob',
  'bytes',
  'sha256',
  'pendingLine',
  'strippedBytes',
  'strippedSha256',
};

/// Replay state tracked per item for test-lock manifests and replacement grants.
class TestLockReplayState {
  int? manifestPosition;
  Fields? manifest;
  String? manifestDigest;
}

TestLockReplayState _stateFor(Map<String, Object?> state) =>
    state.putIfAbsent(testLockStateKey, TestLockReplayState.new)
        as TestLockReplayState;

TestLockReplayState? testLockStateOf(GraphSnapshot graph, String id) {
  final replay = graph.replays[id];
  if (replay == null) return null;
  final raw = replay.state[testLockStateKey];
  return raw is TestLockReplayState ? raw : null;
}

/// Returns true when [id] has a sealed test-lock manifest in its history.
bool isTestLocked(GraphSnapshot graph, String id) =>
    testLockStateOf(graph, id)?.manifest != null;

/// Finds the transition on [kindSpec] that seals a test-lock manifest, if any.
TransitionSpec? findTestLockTransition(KindSpec kindSpec) {
  for (final transition in kindSpec.transitions.values) {
    if (transition.checks.contains(testLockManifestCheckName)) {
      return transition;
    }
  }
  return null;
}

/// Validates a configured test-lock directory (e.g. `test` or `test/unit`).
String? validateTestLockDirectory(String directory) {
  if (directory.isEmpty) return 'directory must not be empty.';
  if (directory.startsWith('/') || directory.endsWith('/')) {
    return 'directory "$directory" must not start or end with "/".';
  }
  if (directory.contains('\\')) {
    return 'directory "$directory" must not contain backslashes.';
  }
  if (_drivePrefixPattern.hasMatch(directory)) {
    return 'directory "$directory" must not include a drive prefix.';
  }
  for (final unit in directory.codeUnits) {
    if (unit < 0x20 || unit == 0x7F) {
      return 'directory "$directory" must not contain control characters.';
    }
  }
  for (final seg in directory.split('/')) {
    if (seg.isEmpty || seg == '.' || seg == '..') {
      return 'directory "$directory" contains an invalid path segment.';
    }
  }
  return null;
}

/// Validates a single locked file path against [directory].
/// Returns null when valid, or an error description naming [path].
String? validateTestLockPath(String path, String directory) {
  if (path.isEmpty) return 'Path must not be empty.';
  for (final unit in path.codeUnits) {
    if (unit < 0x20 || unit == 0x7F) {
      return 'Path "$path" contains control characters.';
    }
  }
  if (path.contains('\\')) {
    return 'Path "$path" must use forward slashes, not backslashes.';
  }
  if (path.startsWith('/') || path.endsWith('/')) {
    return 'Path "$path" must be a relative file path.';
  }
  if (_drivePrefixPattern.hasMatch(path)) {
    return 'Path "$path" must not include a drive prefix.';
  }
  final segments = path.split('/');
  for (final seg in segments) {
    if (seg.isEmpty || seg == '.' || seg == '..') {
      return 'Path "$path" contains an invalid path segment.';
    }
  }
  final prefix = '$directory/';
  if (!path.startsWith(prefix) || path.length <= prefix.length) {
    return 'Path "$path" must be under "$prefix".';
  }
  return null;
}

/// Validates a configured pending marker string.
String? validateTestLockMarker(String marker) {
  if (marker.isEmpty) return 'marker must not be empty.';
  for (final unit in marker.codeUnits) {
    if (unit < 0x20 || unit == 0x7F) {
      return 'marker must not contain newlines or control characters.';
    }
  }
  return null;
}

String _formatByteLimit(int bytes) {
  const mib = 1024 * 1024;
  if (bytes >= mib && bytes % mib == 0) {
    return '${bytes ~/ mib} MiB';
  }
  return '$bytes bytes';
}

String _sha256Bytes(List<int> bytes) => sha256.convert(bytes).toString();

bool _bytesEqualRange(
  List<int> haystack,
  int start,
  int end,
  List<int> needle,
) {
  if (end - start != needle.length) return false;
  for (var i = 0; i < needle.length; i++) {
    if (haystack[start + i] != needle[i]) return false;
  }
  return true;
}

/// Analyzes [bytes] for standalone exact [marker] lines and computes the exact
/// byte-preserving deletion when [pendingLine] is declared.
///
/// Returns either a diagnostic reason string (`error != null`) or the computed
/// stripped result (`strippedBytes` and `strippedSha256`, null when
/// [pendingLine] is null).
({int? strippedBytes, String? strippedSha256, String? error})
analyzePendingMarker({
  required String path,
  required List<int> bytes,
  required String marker,
  required int? pendingLine,
}) {
  // Limit marker check to valid UTF-8 text.
  try {
    utf8.decode(bytes, allowMalformed: false);
  } on FormatException {
    if (pendingLine != null) {
      return (
        strippedBytes: null,
        strippedSha256: null,
        error:
            'File "$path" is not valid UTF-8 text and cannot declare pendingLine $pendingLine.',
      );
    }
    return (strippedBytes: null, strippedSha256: null, error: null);
  }

  final markerBytes = utf8.encode(marker);
  final matches = <({int lineNumber, int start, int lineEnd})>[];

  var start = 0;
  var lineNumber = 0;
  while (start < bytes.length) {
    lineNumber++;
    var nl = start;
    while (nl < bytes.length && bytes[nl] != 0x0A) {
      nl++;
    }
    final int contentEnd;
    final int lineEnd;
    if (nl < bytes.length) {
      lineEnd = nl + 1;
      contentEnd = (nl > start && bytes[nl - 1] == 0x0D) ? nl - 1 : nl;
    } else {
      contentEnd = bytes.length;
      lineEnd = bytes.length;
    }
    if (_bytesEqualRange(bytes, start, contentEnd, markerBytes)) {
      matches.add((lineNumber: lineNumber, start: start, lineEnd: lineEnd));
    }
    start = lineEnd;
  }

  if (pendingLine == null) {
    if (matches.isNotEmpty) {
      return (
        strippedBytes: null,
        strippedSha256: null,
        error:
            'File "$path" contains an undeclared pending marker "$marker" at line ${matches.first.lineNumber}.',
      );
    }
    return (strippedBytes: null, strippedSha256: null, error: null);
  }

  if (matches.isEmpty) {
    return (
      strippedBytes: null,
      strippedSha256: null,
      error:
          'File "$path" does not contain standalone pending marker "$marker" at declared line $pendingLine.',
    );
  }
  if (matches.length > 1) {
    return (
      strippedBytes: null,
      strippedSha256: null,
      error:
          'File "$path" contains repeated pending marker "$marker" at lines ${matches.map((m) => m.lineNumber).join(', ')}.',
    );
  }
  final match = matches.single;
  if (match.lineNumber != pendingLine) {
    return (
      strippedBytes: null,
      strippedSha256: null,
      error:
          'File "$path" declared pendingLine $pendingLine, but marker "$marker" is at line ${match.lineNumber}.',
    );
  }

  final stripped = Uint8List(bytes.length - (match.lineEnd - match.start));
  var out = 0;
  for (var i = 0; i < match.start; i++) {
    stripped[out++] = bytes[i];
  }
  for (var i = match.lineEnd; i < bytes.length; i++) {
    stripped[out++] = bytes[i];
  }
  return (
    strippedBytes: stripped.length,
    strippedSha256: _sha256Bytes(stripped),
    error: null,
  );
}

Object? _canonicalize(Object? value) => switch (value) {
  Map<String, Object?>() => {
    for (final key in value.keys.toList()..sort())
      key: _canonicalize(value[key]),
  },
  List<Object?>() => [for (final item in value) _canonicalize(item)],
  _ => value,
};

String computeManifestDigest(Fields manifestWithoutDigest) =>
    _sha256Bytes(utf8.encode(jsonEncode(_canonicalize(manifestWithoutDigest))));

/// Snapshot check on the `lock-tests` transition itself: refuses a second lock.
Diagnostic? checkTestLockManifestSnapshot(SnapshotCheckContext ctx) {
  final kindSpec = ctx.graph.kindOf(ctx.id);
  if (kindSpec.testLock == null) {
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.unsupported',
      reason:
          'Format "${kindSpec.formatId ?? kindSpec.name}" does not declare a testLock policy.',
      repair: 'Use a format with a testLock policy.',
    );
  }
  final state = testLockStateOf(ctx.graph, ctx.id);
  if (state?.manifest != null) {
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.already_locked',
      reason:
          'Item "${ctx.id}" is already locked (manifest recorded at history event ${state!.manifestPosition}).',
      repair: 'Do not run "${ctx.action}" twice on the same item.',
    );
  }
  return null;
}

/// Async prepare hook for `lock-tests`: validates input JSON, reads Git HEAD,
/// tree, and exact blobs outside the store lock, checks limits and pending
/// markers, re-verifies HEAD, and produces the sealed manifest report.
Future<TransitionPrepareResult> prepareTestLockManifestAsync(
  TransitionAsyncPrepareContext ctx,
) async {
  TransitionPrepareResult fail(
    String rule,
    String reason, {
    String? field,
    String? repair,
  }) => (
    eventFields: const {},
    sectionEdits: const {},
    extraResultData: const {},
    diagnostics: [
      Diagnostic(
        location: ctx.id,
        field: field,
        rule: rule,
        reason: reason,
        repair:
            repair ??
            'Fix the manifest input and re-run "${ctx.transition.action}".',
      ),
    ],
  );

  final kindSpec = ctx.graph.kindOf(ctx.id);
  final policy = kindSpec.testLock;
  if (policy == null) {
    return fail(
      'test_lock.unsupported',
      'Format "${kindSpec.formatId ?? kindSpec.name}" does not declare a testLock policy.',
    );
  }

  final rawText = ctx.rawInput;
  if (rawText == null) {
    return fail(
      'test_lock.input_missing',
      'Transition "${ctx.transition.action}" requires a JSON manifest via --text-file.',
      field: 'report',
    );
  }

  final Object? decoded;
  try {
    decoded = strictJsonDecode(rawText);
  } on FormatException catch (e) {
    return fail(
      'test_lock.input_json',
      'Manifest JSON is invalid: ${e.message}',
      field: 'report',
    );
  }
  if (decoded is! Map<String, Object?>) {
    return fail(
      'test_lock.input_shape',
      'Manifest JSON must be an object.',
      field: 'report',
    );
  }

  // Reject unknown keys explicitly with the offending key in `field`.
  for (final key in decoded.keys) {
    if (!_lockInputKeys.contains(key)) {
      return fail(
        'test_lock.unknown_field',
        'Unknown manifest field "$key".',
        field: key,
      );
    }
  }

  final commit = decoded['commit'];
  if (commit is! String || !_commitShaPattern.hasMatch(commit)) {
    return fail(
      'test_lock.commit_invalid',
      'Field "commit" must be a full lowercase hexadecimal commit SHA.',
      field: 'commit',
    );
  }

  if (!decoded.containsKey('files') || decoded['files'] == null) {
    return fail(
      'test_lock.files_required',
      'Field "files" is required and must be a list (use [] with "reason" for an empty set).',
      field: 'files',
    );
  }
  final rawFiles = decoded['files'];
  if (rawFiles is! List<Object?>) {
    return fail(
      'test_lock.files_type',
      'Field "files" must be a JSON array.',
      field: 'files',
    );
  }

  String? redEvidence;
  String? emptyReason;
  if (rawFiles.isEmpty) {
    if (decoded.containsKey('red')) {
      return fail(
        'test_lock.unexpected_red',
        'Field "red" must not be provided when "files" is empty; supply "reason" instead.',
        field: 'red',
      );
    }
    final rawReason = decoded['reason'];
    if (rawReason is! String || rawReason.trim().isEmpty) {
      return fail(
        'test_lock.reason_required',
        'An empty "files" manifest requires a nonblank "reason".',
        field: 'reason',
      );
    }
    emptyReason = rawReason;
  } else {
    if (decoded.containsKey('reason')) {
      return fail(
        'test_lock.unexpected_reason',
        'Field "reason" is only allowed when "files" is empty; supply "red" instead.',
        field: 'reason',
      );
    }
    final rawRed = decoded['red'];
    if (rawRed is! String || rawRed.trim().isEmpty) {
      return fail(
        'test_lock.red_required',
        'A non-empty "files" manifest requires nonblank "red" failing-test evidence.',
        field: 'red',
      );
    }
    redEvidence = rawRed;
  }

  if (rawFiles.length > policy.maxFiles) {
    return fail(
      'test_lock.too_many_files',
      'Manifest lists ${rawFiles.length} files, exceeding the limit of ${policy.maxFiles} files.',
      field: 'files',
    );
  }

  final parsedEntries = <({String path, int? pendingLine})>[];
  final seenPaths = <String>{};
  for (var i = 0; i < rawFiles.length; i++) {
    final entry = rawFiles[i];
    if (entry is! Map<String, Object?>) {
      return fail(
        'test_lock.file_entry_shape',
        'Manifest files[$i] must be a JSON object.',
        field: 'files',
      );
    }
    for (final key in entry.keys) {
      if (!_lockFileInputKeys.contains(key)) {
        return fail(
          'test_lock.file_unknown_field',
          'Unknown field "$key" in manifest files[$i].',
          field: key,
        );
      }
    }
    final path = entry['path'];
    if (path is! String) {
      return fail(
        'test_lock.path_type',
        'Manifest files[$i].path must be a string.',
        field: 'files',
      );
    }
    final pathError = validateTestLockPath(path, policy.directory);
    if (pathError != null) {
      return fail('test_lock.path_invalid', pathError, field: 'files');
    }
    if (!seenPaths.add(path)) {
      return fail(
        'test_lock.duplicate_path',
        'Duplicate path "$path" in manifest files.',
        field: 'files',
      );
    }
    int? pendingLine;
    if (entry.containsKey('pendingLine')) {
      final rawLine = entry['pendingLine'];
      if (rawLine is! int || rawLine < 1) {
        return fail(
          'test_lock.pending_line_invalid',
          'Manifest entry "$path" pendingLine must be a positive integer.',
          field: 'pendingLine',
        );
      }
      pendingLine = rawLine;
    }
    parsedEntries.add((path: path, pendingLine: pendingLine));
  }

  final comparison = ctx.comparison;
  if (comparison == null) {
    return fail(
      'test_lock.comparison_unavailable',
      'Git comparison source is unavailable for "${ctx.transition.action}".',
    );
  }

  final String headBefore;
  try {
    headBefore = await comparison.head();
  } catch (e) {
    return fail(
      'test_lock.head_unavailable',
      'Unable to read Git HEAD: $e',
      field: 'commit',
    );
  }
  if (headBefore != commit) {
    return fail(
      'test_lock.commit_not_head',
      'Commit "$commit" does not match HEAD "$headBefore".',
      field: 'commit',
      repair:
          'If HEAD moved, re-run "${ctx.transition.action}" with current HEAD "$headBefore".',
    );
  }

  final Map<String, TreeEntry> tree;
  try {
    tree = await comparison.tree(commit);
  } catch (e) {
    return fail(
      'test_lock.commit_unreadable',
      'Unable to read Git tree for commit "$commit": $e',
      field: 'commit',
    );
  }

  // Sort entries lexicographically by exact path.
  parsedEntries.sort((a, b) => a.path.compareTo(b.path));

  // Verify every declared path exists in the commit tree and has a regular mode.
  final resolvedTreeEntries =
      <({String path, int? pendingLine, TreeEntry entry})>[];
  for (final item in parsedEntries) {
    final treeEntry = tree[item.path];
    if (treeEntry == null) {
      return fail(
        'test_lock.missing_file',
        'Path "${item.path}" does not exist in commit "$commit".',
        field: 'files',
      );
    }
    if (!_regularFileModes.contains(treeEntry.mode)) {
      return fail(
        'test_lock.non_regular_mode',
        'Path "${item.path}" has unsupported Git mode "${treeEntry.mode}"; only regular files (100644/100755) are allowed.',
        field: 'files',
      );
    }
    resolvedTreeEntries.add((
      path: item.path,
      pendingLine: item.pendingLine,
      entry: treeEntry,
    ));
  }

  // Read and hash each distinct blob once per command while enforcing per-file
  // and aggregate byte limits.
  final blobCache = <String, ({List<int> bytes, String sha256})>{};
  final manifestFiles = <Fields>[];
  var totalBytes = 0;

  for (final item in resolvedTreeEntries) {
    final objectId = item.entry.object;
    var cached = blobCache[objectId];
    if (cached == null) {
      final List<int> bytes;
      try {
        bytes = await comparison.blob(objectId);
      } catch (e) {
        return fail(
          'test_lock.blob_unreadable',
          'Unable to read blob "$objectId" for "${item.path}": $e',
          field: 'files',
        );
      }
      if (bytes.length > policy.maxFileBytes) {
        return fail(
          'test_lock.file_too_large',
          'File "${item.path}" is ${bytes.length} bytes, exceeding the per-file limit of ${_formatByteLimit(policy.maxFileBytes)}.',
          field: 'files',
        );
      }
      cached = (bytes: bytes, sha256: _sha256Bytes(bytes));
      blobCache[objectId] = cached;
    }

    if (cached.bytes.length > policy.maxFileBytes) {
      return fail(
        'test_lock.file_too_large',
        'File "${item.path}" is ${cached.bytes.length} bytes, exceeding the per-file limit of ${_formatByteLimit(policy.maxFileBytes)}.',
        field: 'files',
      );
    }
    totalBytes += cached.bytes.length;
    if (totalBytes > policy.maxTotalBytes) {
      return fail(
        'test_lock.total_too_large',
        'Manifest total size $totalBytes bytes exceeds the aggregate limit of ${_formatByteLimit(policy.maxTotalBytes)}.',
        field: 'files',
      );
    }

    final markerCheck = analyzePendingMarker(
      path: item.path,
      bytes: cached.bytes,
      marker: policy.marker,
      pendingLine: item.pendingLine,
    );
    if (markerCheck.error != null) {
      return fail(
        'test_lock.marker_invalid',
        markerCheck.error!,
        field: 'files',
      );
    }

    manifestFiles.add({
      'path': item.path,
      'mode': item.entry.mode,
      'blob': objectId,
      'bytes': cached.bytes.length,
      'sha256': cached.sha256,
      if (item.pendingLine != null) 'pendingLine': item.pendingLine,
      if (markerCheck.strippedBytes != null)
        'strippedBytes': markerCheck.strippedBytes,
      if (markerCheck.strippedSha256 != null)
        'strippedSha256': markerCheck.strippedSha256,
    });
  }

  // Re-check HEAD after reading Git objects so concurrent checkout movement
  // never publishes a stale receipt.
  final String headAfter;
  try {
    headAfter = await comparison.head();
  } catch (e) {
    return fail(
      'test_lock.head_unavailable',
      'Unable to re-read Git HEAD after reading blobs: $e',
      field: 'commit',
    );
  }
  if (headAfter != commit) {
    return fail(
      'test_lock.head_moved',
      'HEAD moved from "$commit" to "$headAfter" while reading locked test objects.',
      field: 'commit',
    );
  }

  final manifestBody = <String, Object?>{
    'policy': <String, Object?>{
      if (kindSpec.formatId != null) 'format': kindSpec.formatId,
      'directory': policy.directory,
      'marker': policy.marker,
      'maxFiles': policy.maxFiles,
      'maxFileBytes': policy.maxFileBytes,
      'maxTotalBytes': policy.maxTotalBytes,
    },
    'commit': commit,
    if (emptyReason != null) 'reason': emptyReason else 'red': redEvidence,
    'files': manifestFiles,
  };
  final manifestDigest = computeManifestDigest(manifestBody);
  final sealedManifest = <String, Object?>{
    ...manifestBody,
    'manifestDigest': manifestDigest,
  };

  final reportField = _structuredReportFieldName(
    ctx.graph.workflow,
    ctx.transition,
  );
  if (reportField == null) {
    return fail(
      'test_lock.missing_report_field',
      'Transition "${ctx.transition.action}" must declare a structuredJson evidence field.',
    );
  }

  return (
    eventFields: <String, Object?>{reportField: sealedManifest},
    sectionEdits: const <String, String>{},
    extraResultData: <String, Object?>{'manifestDigest': manifestDigest},
    diagnostics: const <Diagnostic>[],
  );
}

String? _structuredReportFieldName(
  Workflow workflow,
  TransitionSpec transition,
) {
  for (final fieldName in transition.requiredFields) {
    if (workflow.evidenceFields[fieldName]?.kind ==
        EvidenceKind.structuredJson) {
      return fieldName;
    }
  }
  return null;
}

/// Offline replay check for `lock-tests`: verifies manifest structure, sorting,
/// limits, paths, marker fields, and sealed `manifestDigest` without Git.
Diagnostic? replayTestLockManifest(ReplayCheckContext ctx) {
  Diagnostic bad(String reason) => Diagnostic(
    location: ctx.id,
    field: ctx.fieldLabel,
    rule: 'test_lock.manifest_replay',
    reason: reason,
    repair: 'Restore an unmodified sealed test-lock manifest.',
  );

  if (ctx.kindSpec.testLock == null) {
    return bad(
      'Format "${ctx.kindSpec.formatId ?? ctx.kindSpec.name}" does not declare a testLock policy.',
    );
  }
  final state = _stateFor(ctx.state);
  if (state.manifest != null) {
    return bad(
      'Item "${ctx.id}" already has a test-lock manifest at event ${state.manifestPosition}.',
    );
  }

  final reportField = _structuredReportFieldName(ctx.workflow, ctx.transition);
  if (reportField == null) {
    return bad(
      'Transition "${ctx.action}" does not declare a structuredJson report field.',
    );
  }
  final raw = ctx.event[reportField];
  if (raw is! Map<String, Object?>) {
    return bad(
      'Test-lock event is missing structured manifest "$reportField".',
    );
  }

  for (final key in raw.keys) {
    if (!_manifestReportKeys.contains(key)) {
      return bad('Manifest contains unknown key "$key".');
    }
  }

  final rawPolicy = raw['policy'];
  if (rawPolicy is! Map<String, Object?>) {
    return bad('Manifest is missing "policy" object.');
  }
  for (final key in rawPolicy.keys) {
    if (!_manifestPolicyKeys.contains(key)) {
      return bad('Manifest policy contains unknown key "$key".');
    }
  }
  final directory = rawPolicy['directory'];
  final marker = rawPolicy['marker'];
  final maxFiles = rawPolicy['maxFiles'];
  final maxFileBytes = rawPolicy['maxFileBytes'];
  final maxTotalBytes = rawPolicy['maxTotalBytes'];
  if (directory is! String || validateTestLockDirectory(directory) != null) {
    return bad('Manifest policy has invalid "directory".');
  }
  if (marker is! String || validateTestLockMarker(marker) != null) {
    return bad('Manifest policy has invalid "marker".');
  }
  if (maxFiles is! int || maxFiles < 1) {
    return bad('Manifest policy has invalid "maxFiles".');
  }
  if (maxFileBytes is! int || maxFileBytes < 1) {
    return bad('Manifest policy has invalid "maxFileBytes".');
  }
  if (maxTotalBytes is! int || maxTotalBytes < maxFileBytes) {
    return bad('Manifest policy has invalid "maxTotalBytes".');
  }

  final commit = raw['commit'];
  if (commit is! String || !_commitShaPattern.hasMatch(commit)) {
    return bad('Manifest has invalid "commit".');
  }

  final rawFiles = raw['files'];
  if (rawFiles is! List<Object?>) {
    return bad('Manifest is missing "files" list.');
  }
  if (rawFiles.length > maxFiles) {
    return bad('Manifest lists ${rawFiles.length} files, exceeding $maxFiles.');
  }

  if (rawFiles.isEmpty) {
    if (raw.containsKey('red')) {
      return bad('Empty manifest must not include "red".');
    }
    final reason = raw['reason'];
    if (reason is! String || reason.trim().isEmpty) {
      return bad('Empty manifest requires nonblank "reason".');
    }
  } else {
    if (raw.containsKey('reason')) {
      return bad('Non-empty manifest must not include "reason".');
    }
    final red = raw['red'];
    if (red is! String || red.trim().isEmpty) {
      return bad('Non-empty manifest requires nonblank "red".');
    }
  }

  String? previousPath;
  var totalBytes = 0;
  for (var i = 0; i < rawFiles.length; i++) {
    final entry = rawFiles[i];
    if (entry is! Map<String, Object?>) {
      return bad('Manifest files[$i] must be an object.');
    }
    for (final key in entry.keys) {
      if (!_manifestFileKeys.contains(key)) {
        return bad('Manifest files[$i] contains unknown key "$key".');
      }
    }
    final path = entry['path'];
    if (path is! String || validateTestLockPath(path, directory) != null) {
      return bad('Manifest files[$i] has invalid path "$path".');
    }
    if (previousPath != null && previousPath.compareTo(path) >= 0) {
      return bad(
        'Manifest files must be strictly sorted by path ("$previousPath" before "$path").',
      );
    }
    previousPath = path;

    final mode = entry['mode'];
    if (mode is! String || !_regularFileModes.contains(mode)) {
      return bad('Manifest file "$path" has invalid mode "$mode".');
    }
    final blob = entry['blob'];
    if (blob is! String || !_blobIdPattern.hasMatch(blob)) {
      return bad('Manifest file "$path" has invalid blob ID.');
    }
    final byteLen = entry['bytes'];
    if (byteLen is! int || byteLen < 0 || byteLen > maxFileBytes) {
      return bad('Manifest file "$path" has invalid byte length.');
    }
    totalBytes += byteLen;
    if (totalBytes > maxTotalBytes) {
      return bad('Manifest total bytes $totalBytes exceeds $maxTotalBytes.');
    }
    final digestVal = entry['sha256'];
    if (digestVal is! String || !_sha256HexPattern.hasMatch(digestVal)) {
      return bad('Manifest file "$path" has invalid sha256 digest.');
    }

    final hasPending = entry.containsKey('pendingLine');
    final hasStrippedBytes = entry.containsKey('strippedBytes');
    final hasStrippedSha = entry.containsKey('strippedSha256');
    if (hasPending) {
      final pendingLine = entry['pendingLine'];
      final strippedBytes = entry['strippedBytes'];
      final strippedSha = entry['strippedSha256'];
      if (pendingLine is! int || pendingLine < 1) {
        return bad('Manifest file "$path" has invalid pendingLine.');
      }
      if (strippedBytes is! int ||
          strippedBytes < 0 ||
          strippedBytes >= byteLen) {
        return bad('Manifest file "$path" has invalid strippedBytes.');
      }
      if (strippedSha is! String ||
          !_sha256HexPattern.hasMatch(strippedSha) ||
          strippedSha == digestVal) {
        return bad('Manifest file "$path" has invalid strippedSha256.');
      }
    } else if (hasStrippedBytes || hasStrippedSha) {
      return bad(
        'Manifest file "$path" has stripped marker fields without pendingLine.',
      );
    }
  }

  final recordedDigest = raw['manifestDigest'];
  if (recordedDigest is! String ||
      !_sha256HexPattern.hasMatch(recordedDigest)) {
    return bad('Manifest is missing valid "manifestDigest".');
  }
  final bodyWithoutDigest = Map<String, Object?>.from(raw)
    ..remove('manifestDigest');
  final expectedDigest = computeManifestDigest(bodyWithoutDigest);
  if (recordedDigest != expectedDigest) {
    return bad(
      'Manifest digest mismatch: recorded "$recordedDigest", expected "$expectedDigest".',
    );
  }

  state.manifestPosition = ctx.position;
  state.manifest = raw;
  state.manifestDigest = recordedDigest;
  return null;
}

/// Snapshot check (and stateInvariant) for child activation/completion:
/// refuses when any ancestor with a `testLock` policy has not sealed its
/// test manifest yet.
Diagnostic? checkAncestorTestLocked(SnapshotCheckContext ctx) {
  for (final ancId in ctx.graph.ancestorsOf(ctx.id)) {
    final ancKind = ctx.graph.kindOf(ancId);
    if (ancKind.testLock == null) continue;
    if (isTestLocked(ctx.graph, ancId)) continue;
    final lockTransition = findTestLockTransition(ancKind);
    final lockAction = lockTransition?.action ?? 'lock-tests';
    final repairCmd = lockTransition == null
        ? 'Lock tests on "$ancId" first.'
        : 'Run "${formatTransitionCommand(graph: ctx.graph, id: ancId, transition: lockTransition, revision: ctx.graph.byId[ancId]!.revision)}" first.';
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.ancestor_unlocked',
      reason:
          'Parent "${ancKind.name}" "$ancId" has not run "$lockAction" yet; "${ctx.action}" on "${ctx.id}" is unavailable until tests are locked.',
      repair: repairCmd,
    );
  }
  return null;
}

/// Snapshot check (and stateInvariant) for code submission on a unit whose
/// format declares `testLock`: refuses if tests are not locked yet.
Diagnostic? checkTestLocked(SnapshotCheckContext ctx) {
  final kindSpec = ctx.graph.kindOf(ctx.id);
  if (kindSpec.testLock == null) return null;
  if (isTestLocked(ctx.graph, ctx.id)) return null;
  final lockTransition = findTestLockTransition(kindSpec);
  final lockAction = lockTransition?.action ?? 'lock-tests';
  final repairCmd = lockTransition == null
      ? 'Lock tests on "${ctx.id}" first.'
      : 'Run "${formatTransitionCommand(graph: ctx.graph, id: ctx.id, transition: lockTransition, revision: ctx.graph.byId[ctx.id]!.revision)}" first.';
  return Diagnostic(
    location: ctx.id,
    rule: 'test_lock.required',
    reason:
        '"${kindSpec.name}" "${ctx.id}" must run "$lockAction" before "${ctx.action}".',
    repair: repairCmd,
  );
}
