/// Bounded test-manifest locking, exact pending-marker deletion, offline
/// replay verification, and snapshot readiness checks.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'core/checks.dart';
import 'comparison_scope.dart' show diffTextLines, lockBaseline;
import 'core/configuration_types.dart';
import 'discovery.dart';
import 'graph.dart';
import 'integrity.dart';
import 'json_strict.dart';
import 'types.dart';
import 'core/workflow.dart';

const String testLockStateKey = 'testLock';

/// The module that owns the `testLock` format setting, and its key.
const String testLockModuleId = 'default';
const String testLockPolicyKey = 'testLock';
const String testLockManifestCheckName = 'testLockManifest';
const String testLockGrantCheckName = 'testLockGrant';
const String testLockUpgradeCheckName = 'testLockUpgrade';

final RegExp _commitShaPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');
final RegExp _sha256HexPattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _blobIdPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');
final RegExp _drivePrefixPattern = RegExp(r'^[A-Za-z]:');

const Set<String> _regularFileModes = {'100644', '100755'};
const Set<String> _lockInputKeys = {'commit', 'files', 'red', 'reason'};
const Set<String> _lockFileInputKeys = {'path', 'pendingLine', 'task'};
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
  'task',
  'introduced',
};

/// The decoded `testLock` setting of one format, read in place.
extension type const TestLockPolicy(Map<String, Object?> _setting) {
  String get directory => _setting['directory'] as String;
  String get marker => _setting['marker'] as String;
  int get maxFiles => _setting['maxFiles'] as int;
  int get maxFileBytes => _setting['maxFileBytes'] as int;
  int get maxTotalBytes => _setting['maxTotalBytes'] as int;
  bool get excludeLockedFromSize => _setting['excludeLockedFromSize'] as bool;
}

/// Definition path of the format that owns a `testLock` setting.
String testLockFormatPath(String kindId, String? formatId) =>
    'kinds[id=$kindId].formats[id=$formatId]';

/// Returns the lock policy that the shipped `default` module decoded for
/// exactly the format version [kindSpec] describes, or null when it has none.
TestLockPolicy? testLockPolicyOf(Workflow workflow, KindSpec kindSpec) {
  final raw = workflow.extension(
    testLockModuleId,
    testLockPolicyKey,
    path: testLockFormatPath(kindSpec.name, kindSpec.formatId),
  );
  return raw is Map<String, Object?> ? TestLockPolicy(raw) : null;
}

/// Replay state tracked per item for test-lock manifests and replacement grants.
class TestLockReplayState {
  int? manifestPosition;
  Fields? manifest;
  String? manifestDigest;
  int? upgradePosition;
  Fields? upgrade;
  String? upgradeDigest;
  final Map<String, ({String task, bool introduced})> upgradedByPath = {};
  final List<({int position, Fields grant, String reason})> grants = [];
  final Map<String, ({int position, Fields grant})> latestGrantByPath = {};
  final List<({int position, String path, String task})> retiredProofClaims =
      [];

  /// Returns the effective task ownership and introduction provenance for a
  /// manifest file entry, reflecting an appended lock upgrade if present.
  ({String? task, bool? introduced}) effectiveAssociationFor(
    Fields manifestEntry,
  ) {
    final path = manifestEntry['path'] as String;
    final upgraded = upgradedByPath[path];
    if (upgraded != null) {
      return (task: upgraded.task, introduced: upgraded.introduced);
    }
    final task = manifestEntry['task'] as String?;
    final introduced = manifestEntry['introduced'] as bool?;
    return (task: task, introduced: introduced);
  }

  /// Returns the effective expectation for a manifest file entry, reflecting
  /// the latest owner-approved replacement grant if one exists.
  ({
    String path,
    String mode,
    String blob,
    String sha256,
    int? pendingLine,
    String? strippedSha256,
    int? grantPosition,
    String? grantDigest,
  })
  effectiveExpectationFor(Fields manifestEntry) {
    final path = manifestEntry['path'] as String;
    final latest = latestGrantByPath[path];
    if (latest != null) {
      final g = latest.grant;
      return (
        path: path,
        mode: g['mode'] as String,
        blob: g['newBlob'] as String,
        sha256: g['newDigest'] as String,
        pendingLine: g['pendingLine'] as int?,
        strippedSha256: g['strippedSha256'] as String?,
        grantPosition: latest.position,
        grantDigest: g['grantDigest'] as String,
      );
    }
    return (
      path: path,
      mode: manifestEntry['mode'] as String,
      blob: manifestEntry['blob'] as String,
      sha256: manifestEntry['sha256'] as String,
      pendingLine: manifestEntry['pendingLine'] as int?,
      strippedSha256: manifestEntry['strippedSha256'] as String?,
      grantPosition: null,
      grantDigest: null,
    );
  }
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

/// Returns direct leaf child IDs (task children) of [id] in [graph].
List<String> directTaskChildrenOf(GraphSnapshot graph, String id) {
  final children = graph.childrenByParent[id] ?? const <String>[];
  return [
    for (final childId in children)
      if (graph.byId.containsKey(childId) &&
          graph.kindOf(childId).allowedChildren.isEmpty)
        childId,
  ];
}

/// Validates sealed test-lock task associations and retired-suite proofs
/// against actual direct child tasks and cross-unit claims in [graph] on reload.
List<Diagnostic> validateTestLockGraph(GraphSnapshot graph) {
  final diagnostics = <Diagnostic>[];
  final sortedIds = graph.byId.keys.toList()..sort();
  final allClaims = collectTestLockClaims(graph, requireAssignments: false);
  for (final id in sortedIds) {
    final lockState = testLockStateOf(graph, id);
    final manifest = lockState?.manifest;
    if (lockState == null || manifest == null) continue;
    final directTasks = directTaskChildrenOf(graph, id).toSet();
    final files = (manifest['files'] as List).cast<Fields>();
    final policy = manifest['policy'] as Fields;
    final directory = policy['directory'] as String;
    for (final entry in files) {
      final assoc = lockState.effectiveAssociationFor(entry);
      final task = assoc.task;
      if (task != null && !directTasks.contains(task)) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'history',
            rule: 'test_lock.invalid_task',
            reason:
                'Locked file "${entry['path']}" references "$task", which is not a direct child task of "$id".',
            repair: 'Restore the bound child task or fix the lock record.',
          ),
        );
      }
    }
    for (final claim in lockState.retiredProofClaims) {
      final path = claim.path;
      final task = claim.task;
      if (!isTestSuitePathForDirectory(path, directory)) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'history',
            rule: 'test_lock.invalid_retirement',
            reason:
                'Proof at event ${claim.position} claims retired non-suite path "$path".',
            repair: 'Restore the locked helper file and valid proof.',
          ),
        );
        continue;
      }
      if (!directTasks.contains(task) || !graph.byId.containsKey(task)) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'history',
            rule: 'test_lock.invalid_retirement',
            reason:
                'Proof at event ${claim.position} retires "$path" under non-child task "$task".',
            repair: 'Restore the dropped direct child task and valid proof.',
          ),
        );
        continue;
      }
      final pathClaims = allClaims[path] ?? const <TestLockClaim>[];
      final allDroppedIntroduced =
          pathClaims.isNotEmpty &&
          pathClaims.every((c) => c.introduced && c.taskIsDropped);
      if (!allDroppedIntroduced) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'history',
            rule: 'test_lock.invalid_retirement',
            reason:
                'Proof at event ${claim.position} retires "$path", but not every claim is an introduced dropped task.',
            repair: 'Restore the locked file or drop every claiming task.',
          ),
        );
      }
    }
  }
  return diagnostics;
}

/// Finds the transition on [kindSpec] that seals a test-lock manifest, if any.
TransitionSpec? findTestLockTransition(KindSpec kindSpec) {
  for (final transition in kindSpec.effectiveTransitions) {
    if (transition.checks.contains(testLockManifestCheckName)) {
      return transition;
    }
  }
  return null;
}

/// Whether [transition], which seals a manifest, comes next for the unsealed
/// unit [id]: its format locks tests, and the unit is in one of the
/// transition's source statuses or blocked.
bool isAwaitingTestLock(
  GraphSnapshot graph,
  String id,
  TransitionSpec transition,
) {
  final kindSpec = graph.kindOf(id);
  if (testLockPolicyOf(graph.workflow, kindSpec) == null ||
      isTestLocked(graph, id)) {
    return false;
  }
  final status = graph.statusOf(id);
  return transition.from.contains(status) || status == kindSpec.blockedStatus;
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
  if (testLockPolicyOf(ctx.graph.workflow, kindSpec) == null) {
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
  final policy = testLockPolicyOf(ctx.graph.workflow, kindSpec);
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

  final directTasks = directTaskChildrenOf(ctx.graph, ctx.id);
  final directTaskSet = directTasks.toSet();
  final parsedEntries = <({String path, int? pendingLine, String? task})>[];
  final seenPaths = <String>{};
  var explicitTaskCount = 0;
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
    String? taskId;
    if (entry.containsKey('task')) {
      final rawTask = entry['task'];
      if (rawTask is! String || !directTaskSet.contains(rawTask)) {
        return fail(
          'test_lock.invalid_task',
          'Manifest entry "$path" task "$rawTask" must be a full direct child task ID of "${ctx.id}".',
          field: 'task',
        );
      }
      taskId = rawTask;
      explicitTaskCount++;
    } else if (directTasks.length == 1) {
      taskId = directTasks.single;
    }
    parsedEntries.add((path: path, pendingLine: pendingLine, task: taskId));
  }
  if (explicitTaskCount > 0 &&
      explicitTaskCount < parsedEntries.length &&
      directTasks.length != 1) {
    return fail(
      'test_lock.incomplete_mapping',
      'When binding tasks explicitly, every locked file must specify a direct child task ID.',
      field: 'files',
    );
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
      <({String path, int? pendingLine, String? task, TreeEntry entry})>[];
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
      task: item.task,
      entry: treeEntry,
    ));
  }

  // Derive introduction provenance against all parent trees of the lock commit
  // once. An empty manifest needs no parent read.
  bool Function(String path) preExisting = (_) => false;
  if (resolvedTreeEntries.isNotEmpty) {
    final baseline = await lockBaseline(
      comparison: comparison,
      id: ctx.id,
      commit: commit,
    );
    if (baseline.error != null) {
      return (
        eventFields: const <String, Object?>{},
        sectionEdits: const <String, String>{},
        extraResultData: const <String, Object?>{},
        diagnostics: [baseline.error!],
      );
    }
    preExisting = baseline.preExisting!;
  }

  // Check per-file and aggregate byte limits before reading any blob bytes.
  final sizeCache = <String, int>{};
  var preflightTotal = 0;
  for (final item in resolvedTreeEntries) {
    final objectId = item.entry.object;
    var byteSize = sizeCache[objectId];
    if (byteSize == null) {
      try {
        byteSize = await comparison.blobSize(objectId);
      } catch (e) {
        return fail(
          'test_lock.blob_unreadable',
          'Unable to inspect size of blob "$objectId" for "${item.path}": $e',
          field: 'files',
        );
      }
      sizeCache[objectId] = byteSize;
    }
    if (byteSize > policy.maxFileBytes) {
      return fail(
        'test_lock.file_too_large',
        'File "${item.path}" is $byteSize bytes, exceeding the per-file limit of ${_formatByteLimit(policy.maxFileBytes)}.',
        field: 'files',
      );
    }
    preflightTotal += byteSize;
    if (preflightTotal > policy.maxTotalBytes) {
      return fail(
        'test_lock.total_too_large',
        'Manifest total size $preflightTotal bytes exceeds the aggregate limit of ${_formatByteLimit(policy.maxTotalBytes)}.',
        field: 'files',
      );
    }
  }

  // Read and hash each distinct blob once per command while enforcing per-file
  // and aggregate byte limits.
  final blobCache = <String, ({List<int> bytes, String sha256})>{};
  final manifestFiles = <Fields>[];
  final alwaysRunPaths = <String>[];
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

    final introduced = !preExisting(item.path);
    if (!introduced) {
      alwaysRunPaths.add(item.path);
    }

    manifestFiles.add({
      'path': item.path,
      'mode': item.entry.mode,
      'blob': objectId,
      'bytes': cached.bytes.length,
      'sha256': cached.sha256,
      if (item.task != null) 'task': item.task,
      'introduced': introduced,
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
    extraResultData: <String, Object?>{
      'manifestDigest': manifestDigest,
      'alwaysRun': alwaysRunPaths,
      if (alwaysRunPaths.isNotEmpty)
        'notice':
            'Pre-existing locked files always run in CI: ${alwaysRunPaths.join(', ')}. Add new red suites in a new file in the lock commit itself; never move old tests into a new suite.',
    },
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

  if (testLockPolicyOf(ctx.workflow, ctx.kindSpec) == null) {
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
  var introducedCount = 0;
  var taskCount = 0;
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

    if (entry.containsKey('introduced')) {
      if (entry['introduced'] is! bool) {
        return bad('Manifest file "$path" has invalid introduced flag.');
      }
      introducedCount++;
    }
    if (entry.containsKey('task')) {
      final taskVal = entry['task'];
      if (taskVal is! String || taskVal.trim().isEmpty) {
        return bad('Manifest file "$path" has invalid task ID.');
      }
      taskCount++;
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
  if (rawFiles.isNotEmpty) {
    if (introducedCount != 0 && introducedCount != rawFiles.length) {
      return bad(
        'Manifest mixes entries with and without "introduced" provenance.',
      );
    }
    if (taskCount != 0 && taskCount != rawFiles.length) {
      return bad('Manifest mixes entries with and without "task" ownership.');
    }
    if (taskCount > 0 && introducedCount == 0) {
      return bad('Manifest binds "task" without "introduced" provenance.');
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
    if (testLockPolicyOf(ctx.graph.workflow, ancKind) == null) continue;
    if (isTestLocked(ctx.graph, ancId)) continue;
    final lockTransition = findTestLockTransition(ancKind);
    final lockAction = lockTransition?.action;
    final command = lockTransition == null
        ? null
        : formatTransitionCommand(
            graph: ctx.graph,
            id: ancId,
            transition: lockTransition,
            revision: ctx.graph.byId[ancId]!.revision,
          );
    final repairCmd = command == null
        ? 'Lock tests on "$ancId" first.'
        : 'Run "$command" first.';
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.ancestor_unlocked',
      reason: lockAction != null
          ? 'Parent "${ancKind.name}" "$ancId" has not run "$lockAction" yet; "${ctx.action}" on "${ctx.id}" is unavailable until tests are locked.'
          : 'Parent "${ancKind.name}" "$ancId" has not locked its tests yet; "${ctx.action}" on "${ctx.id}" is unavailable until tests are locked.',
      repair: repairCmd,
    );
  }
  return null;
}

/// Snapshot check (and stateInvariant) for code submission on a unit whose
/// format declares `testLock`: refuses if tests are not locked yet.
Diagnostic? checkTestLocked(SnapshotCheckContext ctx) {
  final kindSpec = ctx.graph.kindOf(ctx.id);
  if (testLockPolicyOf(ctx.graph.workflow, kindSpec) == null) return null;
  if (isTestLocked(ctx.graph, ctx.id)) return null;
  final lockTransition = findTestLockTransition(kindSpec);
  final lockAction = lockTransition?.action;
  final command = lockTransition == null
      ? null
      : formatTransitionCommand(
          graph: ctx.graph,
          id: ctx.id,
          transition: lockTransition,
          revision: ctx.graph.byId[ctx.id]!.revision,
        );
  final repairCmd = command == null
      ? 'Lock tests on "${ctx.id}" first.'
      : 'Run "$command" first.';
  return Diagnostic(
    location: ctx.id,
    rule: 'test_lock.required',
    reason: lockAction != null
        ? '"${kindSpec.name}" "${ctx.id}" must run "$lockAction" before "${ctx.action}".'
        : '"${kindSpec.name}" "${ctx.id}" must lock its tests before "${ctx.action}".',
    repair: repairCmd,
  );
}

const Set<String> _proofKeys = {
  'manifestPosition',
  'manifestDigest',
  'commit',
  'requirePendingRemoved',
  'activeGrants',
  'files',
  'retired',
  'proofDigest',
};

const Set<String> _proofFileKeys = {'path', 'mode', 'blob', 'sha256', 'match'};
const Set<String> _proofRetiredKeys = {'path', 'task'};

/// Verifies every locked file in [lockState]'s manifest against [commit]
/// through [comparison], checking exact path, regular mode, and raw blob
/// SHA-256 digest against the latest effective expectation (original manifest
/// or latest owner-approved replacement grant), or authorized dropped-suite
/// retirement via the shared retirement predicate.
Future<({Fields? proof, List<Diagnostic> diagnostics})> verifyLockedTree({
  required GraphSnapshot graph,
  required String id,
  required ComparisonSource comparison,
  required String commit,
  required TestLockReplayState lockState,
  required bool requirePendingRemoved,
  Map<String, ({List<int> bytes, String sha256})>? blobCache,
}) async {
  ({Fields? proof, List<Diagnostic> diagnostics}) fail(
    String rule,
    String reason,
    String repair,
  ) => (
    proof: null,
    diagnostics: [
      Diagnostic(
        location: id,
        field: 'testLock',
        rule: rule,
        reason: reason,
        repair: repair,
      ),
    ],
  );

  final Map<String, TreeEntry> tree;
  try {
    tree = await comparison.tree(commit);
  } catch (e) {
    return fail(
      'test_lock.commit_unreadable',
      'Unable to read Git tree for commit "$commit": $e',
      'Ensure commit "$commit" exists in the local Git repository.',
    );
  }

  final cache = blobCache ?? <String, ({List<int> bytes, String sha256})>{};
  final rawFiles = (lockState.manifest!['files'] as List).cast<Fields>();
  final manifestPolicy = lockState.manifest!['policy'] as Fields;
  final directory = manifestPolicy['directory'] as String;
  final maxFileBytes = manifestPolicy['maxFileBytes'] as int;
  final maxTotalBytes = manifestPolicy['maxTotalBytes'] as int;
  final proofFiles = <Fields>[];
  final retiredFiles = <Fields>[];
  final activeGrants = <Fields>[];
  final allClaims = collectTestLockClaims(graph, requireAssignments: false);
  var totalCheckedBytes = 0;

  // Resolve tree entries and enforce size bounds before reading blob bytes
  // when the comparison source supports size queries.
  final resolved =
      <
        ({
          String path,
          String expectedMode,
          String expectedSha256,
          int? pendingLine,
          String? strippedSha256,
          TreeEntry treeEntry,
        })
      >[];
  for (final entry in rawFiles) {
    final exp = lockState.effectiveExpectationFor(entry);
    final path = exp.path;
    final expectedMode = exp.mode;
    final expectedSha256 = exp.sha256;
    if (exp.grantPosition != null) {
      activeGrants.add({
        'path': path,
        'position': exp.grantPosition,
        'grantDigest': exp.grantDigest,
      });
    }

    final treeEntry = tree[path];
    if (treeEntry == null) {
      final pathClaims = allClaims[path] ?? const <TestLockClaim>[];
      if (isRetiredLockedPath(
        path: path,
        claims: pathClaims,
        committedTree: tree,
        workingPresent: false,
        isSuitePath: (p) => isTestSuitePathForDirectory(p, directory),
      )) {
        final assoc = lockState.effectiveAssociationFor(entry);
        retiredFiles.add({'path': path, 'task': assoc.task!});
        continue;
      }
      return fail(
        'test_lock.file_missing',
        'Locked file "$path" is missing from commit "$commit" (expected mode $expectedMode, digest $expectedSha256).',
        'Restore "$path" to the locked revision or obtain an owner-approved replacement.',
      );
    }
    if (treeEntry.mode != expectedMode) {
      return fail(
        'test_lock.mode_changed',
        'Locked file "$path" in commit "$commit" has mode "${treeEntry.mode}", expected "$expectedMode".',
        'Restore the Git file mode of "$path" to "$expectedMode".',
      );
    }
    resolved.add((
      path: path,
      expectedMode: expectedMode,
      expectedSha256: expectedSha256,
      pendingLine: exp.pendingLine,
      strippedSha256: exp.strippedSha256,
      treeEntry: treeEntry,
    ));
  }

  final sizeCache = <String, int>{};
  var preflightTotal = 0;
  for (final item in resolved) {
    final oid = item.treeEntry.object;
    var byteSize = sizeCache[oid];
    if (byteSize == null) {
      try {
        byteSize = await comparison.blobSize(oid);
      } catch (e) {
        return fail(
          'test_lock.blob_unreadable',
          'Unable to inspect size of blob "$oid" for locked file "${item.path}" in commit "$commit": $e',
          'Ensure all blobs for "$commit" are available in Git.',
        );
      }
      sizeCache[oid] = byteSize;
    }
    if (byteSize > maxFileBytes) {
      return fail(
        'test_lock.file_too_large',
        'Locked file "${item.path}" in commit "$commit" is $byteSize bytes, exceeding ${_formatByteLimit(maxFileBytes)}.',
        'Restore "${item.path}" to the locked revision.',
      );
    }
    preflightTotal += byteSize;
    if (preflightTotal > maxTotalBytes) {
      return fail(
        'test_lock.total_too_large',
        'Locked files total size $preflightTotal bytes in commit "$commit" exceeds ${_formatByteLimit(maxTotalBytes)}.',
        'Restore the locked files to the expected revisions.',
      );
    }
  }

  for (final item in resolved) {
    final path = item.path;
    final expectedMode = item.expectedMode;
    final expectedSha256 = item.expectedSha256;
    final pendingLine = item.pendingLine;
    final strippedSha256 = item.strippedSha256;
    final treeEntry = item.treeEntry;

    var cached = cache[treeEntry.object];
    if (cached == null) {
      final List<int> bytes;
      try {
        bytes = await comparison.blob(treeEntry.object);
      } catch (e) {
        return fail(
          'test_lock.blob_unreadable',
          'Unable to read blob "${treeEntry.object}" for locked file "$path" in commit "$commit": $e',
          'Ensure all blobs for "$commit" are available in Git.',
        );
      }
      if (bytes.length > maxFileBytes) {
        return fail(
          'test_lock.file_too_large',
          'Locked file "$path" in commit "$commit" is ${bytes.length} bytes, exceeding ${_formatByteLimit(maxFileBytes)}.',
          'Restore "$path" to the locked revision.',
        );
      }
      cached = (bytes: bytes, sha256: _sha256Bytes(bytes));
      cache[treeEntry.object] = cached;
    }
    totalCheckedBytes += cached.bytes.length;
    if (totalCheckedBytes > maxTotalBytes) {
      return fail(
        'test_lock.total_too_large',
        'Locked files total size $totalCheckedBytes bytes in commit "$commit" exceeds ${_formatByteLimit(maxTotalBytes)}.',
        'Restore the locked files to the expected revisions.',
      );
    }

    final observedSha256 = cached.sha256;
    final String matchKind;
    if (strippedSha256 != null) {
      if (observedSha256 == strippedSha256) {
        matchKind = 'markerRemoved';
      } else if (observedSha256 == expectedSha256) {
        if (requirePendingRemoved) {
          return fail(
            'test_lock.pending_marker_remaining',
            'Locked file "$path" in commit "$commit" still contains its declared pending marker at line $pendingLine (digest $observedSha256); remove it before passing or closing.',
            'Remove the declared pending marker line in "$path" and resubmit.',
          );
        }
        matchKind = 'originalWithPending';
      } else {
        return fail(
          'test_lock.digest_mismatch',
          'Locked file "$path" in commit "$commit" has digest "$observedSha256", expected "$expectedSha256" (or "$strippedSha256" with declared pending line removed).',
          'Restore "$path" or obtain an owner-approved test replacement.',
        );
      }
    } else if (observedSha256 == expectedSha256) {
      matchKind = 'exact';
    } else {
      return fail(
        'test_lock.digest_mismatch',
        'Locked file "$path" in commit "$commit" has digest "$observedSha256", expected "$expectedSha256".',
        'Restore "$path" or obtain an owner-approved test replacement.',
      );
    }

    proofFiles.add({
      'path': path,
      'mode': expectedMode,
      'blob': treeEntry.object,
      'sha256': observedSha256,
      'match': matchKind,
    });
  }

  final proofBody = <String, Object?>{
    'manifestPosition': lockState.manifestPosition,
    'manifestDigest': lockState.manifestDigest,
    'commit': commit,
    'requirePendingRemoved': requirePendingRemoved,
    if (activeGrants.isNotEmpty) 'activeGrants': activeGrants,
    'files': proofFiles,
    if (retiredFiles.isNotEmpty) 'retired': retiredFiles,
  };
  final proofDigest = computeManifestDigest(proofBody);
  return (
    proof: <String, Object?>{...proofBody, 'proofDigest': proofDigest},
    diagnostics: const <Diagnostic>[],
  );
}

/// Offline replay verification of a sealed `testLock` proof recorded on a
/// `submit-code`, `pass-code`, or `finish` event.
Diagnostic? replayTestLockProof({
  required ReplayCheckContext ctx,
  required Object? rawProof,
  required String expectedCommit,
  required bool requirePendingRemoved,
  String label = 'testLock',
}) {
  Diagnostic bad(String reason) => Diagnostic(
    location: ctx.id,
    field: '${ctx.fieldLabel}.$label',
    rule: 'test_lock.proof_replay',
    reason: reason,
    repair: 'Restore the unmodified test-lock comparison proof.',
  );

  if (testLockPolicyOf(ctx.workflow, ctx.kindSpec) == null) return null;
  final state = _stateFor(ctx.state);
  final manifest = state.manifest;
  if (manifest == null ||
      state.manifestPosition == null ||
      state.manifestDigest == null) {
    return bad(
      '"${ctx.action}" requires a sealed test-lock manifest before event ${ctx.position}.',
    );
  }
  if (rawProof is! Map<String, Object?>) {
    return bad('Event "${ctx.action}" is missing its "$label" proof.');
  }
  for (final key in rawProof.keys) {
    if (!_proofKeys.contains(key)) {
      return bad('Test-lock proof contains unknown key "$key".');
    }
  }
  if (rawProof['manifestPosition'] != state.manifestPosition) {
    return bad(
      'Test-lock proof manifestPosition ${rawProof['manifestPosition']} does not match ${state.manifestPosition}.',
    );
  }
  if (rawProof['manifestDigest'] != state.manifestDigest) {
    return bad(
      'Test-lock proof manifestDigest does not match sealed manifest.',
    );
  }
  if (rawProof['commit'] != expectedCommit) {
    return bad(
      'Test-lock proof commit "${rawProof['commit']}" does not match "$expectedCommit".',
    );
  }
  if (rawProof['requirePendingRemoved'] != requirePendingRemoved) {
    return bad(
      'Test-lock proof requirePendingRemoved must be $requirePendingRemoved.',
    );
  }

  final rawProofFiles = rawProof['files'];
  final manifestFiles = (manifest['files'] as List).cast<Fields>();
  if (rawProofFiles is! List) {
    return bad('Test-lock proof is missing "files" list.');
  }

  final retiredByPath = <String, String>{};
  if (rawProof.containsKey('retired')) {
    final rawRetired = rawProof['retired'];
    if (rawRetired is! List || rawRetired.isEmpty) {
      return bad(
        'Test-lock proof "retired" must be a non-empty list when present.',
      );
    }
    String? prevRetiredPath;
    for (var i = 0; i < rawRetired.length; i++) {
      final rf = rawRetired[i];
      if (rf is! Map<String, Object?>) {
        return bad('Test-lock proof retired[$i] must be an object.');
      }
      for (final key in rf.keys) {
        if (!_proofRetiredKeys.contains(key)) {
          return bad(
            'Test-lock proof retired[$i] contains unknown key "$key".',
          );
        }
      }
      final rPath = rf['path'];
      final rTask = rf['task'];
      if (rPath is! String || rPath.isEmpty) {
        return bad('Test-lock proof retired[$i] has invalid path.');
      }
      if (rTask is! String || rTask.trim().isEmpty) {
        return bad('Test-lock proof retired "$rPath" has invalid task ID.');
      }
      if (prevRetiredPath != null && prevRetiredPath.compareTo(rPath) >= 0) {
        return bad(
          'Test-lock proof retired entries must be strictly sorted by path.',
        );
      }
      prevRetiredPath = rPath;
      retiredByPath[rPath] = rTask;
    }
  }

  if (rawProofFiles.length + retiredByPath.length != manifestFiles.length) {
    return bad('Test-lock proof file count does not match sealed manifest.');
  }

  final expectedActiveGrants = <Fields>[];
  var fileIndex = 0;
  var matchedRetired = 0;
  for (var i = 0; i < manifestFiles.length; i++) {
    final manifestEntry = manifestFiles[i];
    final exp = state.effectiveExpectationFor(manifestEntry);
    if (exp.grantPosition != null) {
      expectedActiveGrants.add({
        'path': exp.path,
        'position': exp.grantPosition,
        'grantDigest': exp.grantDigest,
      });
    }
    final expectedPath = exp.path;
    final retiredTask = retiredByPath[expectedPath];
    if (retiredTask != null) {
      matchedRetired++;
      final assoc = state.effectiveAssociationFor(manifestEntry);
      if (assoc.introduced != true || assoc.task != retiredTask) {
        return bad(
          'Test-lock proof retired "$expectedPath" does not match an introduced bound task.',
        );
      }
      state.retiredProofClaims.add((
        position: ctx.position,
        path: expectedPath,
        task: retiredTask,
      ));
      continue;
    }

    if (fileIndex >= rawProofFiles.length) {
      return bad('Test-lock proof is missing file entry for "$expectedPath".');
    }
    final pf = rawProofFiles[fileIndex++];
    if (pf is! Map<String, Object?>) {
      return bad('Test-lock proof files[${fileIndex - 1}] must be an object.');
    }
    for (final key in pf.keys) {
      if (!_proofFileKeys.contains(key)) {
        return bad(
          'Test-lock proof files[${fileIndex - 1}] contains unknown key "$key".',
        );
      }
    }
    final expectedMode = exp.mode;
    final expectedSha = exp.sha256;
    final strippedSha = exp.strippedSha256;

    if (pf['path'] != expectedPath) {
      return bad(
        'Test-lock proof files[${fileIndex - 1}] path does not match "$expectedPath".',
      );
    }
    if (pf['mode'] != expectedMode) {
      return bad(
        'Test-lock proof "$expectedPath" mode does not match "$expectedMode".',
      );
    }
    final blob = pf['blob'];
    if (blob is! String || !_blobIdPattern.hasMatch(blob)) {
      return bad('Test-lock proof "$expectedPath" has invalid blob ID.');
    }
    final sha = pf['sha256'];
    final match = pf['match'];
    if (sha is! String || !_sha256HexPattern.hasMatch(sha)) {
      return bad('Test-lock proof "$expectedPath" has invalid sha256.');
    }
    if (strippedSha != null) {
      if (requirePendingRemoved) {
        if (sha != strippedSha || match != 'markerRemoved') {
          return bad(
            'Test-lock proof "$expectedPath" must show removed pending marker.',
          );
        }
      } else {
        final okRemoved = sha == strippedSha && match == 'markerRemoved';
        final okOriginal = sha == expectedSha && match == 'originalWithPending';
        if (!okRemoved && !okOriginal) {
          return bad(
            'Test-lock proof "$expectedPath" digest does not match locked file or declared deletion.',
          );
        }
      }
    } else {
      if (sha != expectedSha || match != 'exact') {
        return bad(
          'Test-lock proof "$expectedPath" digest does not match locked file.',
        );
      }
    }
  }
  if (matchedRetired != retiredByPath.length) {
    return bad(
      'Test-lock proof retired entries contain a path not listed in sealed manifest.',
    );
  }

  final rawActiveGrants = rawProof['activeGrants'];
  if (expectedActiveGrants.isEmpty) {
    if (rawActiveGrants != null) {
      return bad('Test-lock proof has unexpected activeGrants.');
    }
  } else {
    if (rawActiveGrants is! List ||
        jsonEncode(_canonicalize(rawActiveGrants)) !=
            jsonEncode(_canonicalize(expectedActiveGrants))) {
      return bad(
        'Test-lock proof activeGrants do not match current grant chain.',
      );
    }
  }

  final recordedDigest = rawProof['proofDigest'];
  if (recordedDigest is! String ||
      !_sha256HexPattern.hasMatch(recordedDigest)) {
    return bad('Test-lock proof is missing valid "proofDigest".');
  }
  final bodyWithoutDigest = Map<String, Object?>.from(rawProof)
    ..remove('proofDigest');
  final expectedDigest = computeManifestDigest(bodyWithoutDigest);
  if (recordedDigest != expectedDigest) {
    return bad('Test-lock proof digest mismatch.');
  }
  return null;
}

const Set<String> _grantInputKeys = {
  'path',
  'oldDigest',
  'commit',
  'sourceCommit',
};
const Set<String> _grantReportKeys = {
  'manifestPosition',
  'manifestDigest',
  'previousGrant',
  'path',
  'mode',
  'oldBlob',
  'oldDigest',
  'commit',
  'newBlob',
  'newBytes',
  'newDigest',
  'pendingLine',
  'strippedBytes',
  'strippedSha256',
  'grantDigest',
};

/// Snapshot check for `approve-test`: requires a sealed test-lock manifest.
Diagnostic? checkTestLockGrantSnapshot(SnapshotCheckContext ctx) {
  final kindSpec = ctx.graph.kindOf(ctx.id);
  if (testLockPolicyOf(ctx.graph.workflow, kindSpec) == null) {
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.unsupported',
      reason:
          'Format "${kindSpec.formatId ?? kindSpec.name}" does not declare a testLock policy.',
      repair: 'Use a format with a testLock policy.',
    );
  }
  final state = testLockStateOf(ctx.graph, ctx.id);
  if (state?.manifest == null) {
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.required',
      reason:
          '"${kindSpec.name}" "${ctx.id}" must lock tests before approving a test replacement.',
      repair: 'Run the test-lock transition first.',
    );
  }
  return null;
}

List<String> _splitLinesForDiff(String text) {
  if (text.isEmpty) return const [];
  final trimmed = text.endsWith('\n')
      ? text.substring(0, text.length - 1)
      : text;
  return trimmed.split('\n');
}

/// Async approval-prepare hook for `approve-test`: validates `{path, oldDigest,
/// commit}` outside the store lock, reads original and replacement blobs from
/// Git, checks UTF-8 text, mode, limits, and marker rules, builds the exact
/// owner diff prompt and typed approval subject, and seals the grant report.
Future<ApprovalPrepareResult> prepareTestLockGrantAsync(
  TransitionAsyncPrepareContext ctx,
) async {
  ApprovalPrepareResult fail(
    String rule,
    String reason, {
    String? field,
    String? repair,
  }) => (
    eventFields: const <String, Object?>{},
    sectionEdits: const <String, String>{},
    extraResultData: const <String, Object?>{},
    approvalSubject: null,
    promptSection: null,
    diagnostics: [
      Diagnostic(
        location: ctx.id,
        field: field,
        rule: rule,
        reason: reason,
        repair:
            repair ??
            'Fix the replacement grant input and re-run "${ctx.transition.action}".',
      ),
    ],
    recheck: null,
  );

  final kindSpec = ctx.graph.kindOf(ctx.id);
  final policy = testLockPolicyOf(ctx.graph.workflow, kindSpec);
  final lockState = testLockStateOf(ctx.graph, ctx.id);
  if (policy == null ||
      lockState?.manifest == null ||
      lockState?.manifestPosition == null ||
      lockState?.manifestDigest == null) {
    return fail(
      'test_lock.required',
      '"${kindSpec.name}" "${ctx.id}" has no sealed test-lock manifest.',
    );
  }

  final rawText = ctx.rawInput;
  if (rawText == null) {
    return fail(
      'test_lock.grant_input_missing',
      'Transition "${ctx.transition.action}" requires JSON input via --text-file.',
      field: 'report',
    );
  }

  final Object? decoded;
  try {
    decoded = strictJsonDecode(rawText);
  } on FormatException catch (e) {
    return fail(
      'test_lock.grant_input_json',
      'Replacement grant JSON is invalid: ${e.message}',
      field: 'report',
    );
  }
  if (decoded is! Map<String, Object?>) {
    return fail(
      'test_lock.grant_input_shape',
      'Replacement grant JSON must be an object.',
      field: 'report',
    );
  }
  for (final key in decoded.keys) {
    if (!_grantInputKeys.contains(key)) {
      return fail(
        'test_lock.grant_unknown_field',
        'Unknown field "$key" in replacement grant input.',
        field: key,
      );
    }
  }

  final path = decoded['path'];
  if (path is! String || path.trim().isEmpty) {
    return fail(
      'test_lock.grant_path_invalid',
      'Field "path" must be a nonblank locked file path.',
      field: 'path',
    );
  }
  final manifestFiles = (lockState!.manifest!['files'] as List).cast<Fields>();
  Fields? manifestEntry;
  for (final f in manifestFiles) {
    if (f['path'] == path) {
      manifestEntry = f;
      break;
    }
  }
  if (manifestEntry == null) {
    return fail(
      'test_lock.grant_unlisted_path',
      'Path "$path" is not listed in the locked test manifest for "${ctx.id}".',
      field: 'path',
    );
  }

  final oldDigest = decoded['oldDigest'];
  if (oldDigest is! String || !_sha256HexPattern.hasMatch(oldDigest)) {
    return fail(
      'test_lock.grant_old_digest',
      'Field "oldDigest" must be a 64-character lowercase SHA-256 hex digest.',
      field: 'oldDigest',
    );
  }
  final currentExp = lockState.effectiveExpectationFor(manifestEntry);
  if (oldDigest != currentExp.sha256) {
    return fail(
      'test_lock.grant_stale_old_digest',
      'Field "oldDigest" ("$oldDigest") does not match current expected digest "${currentExp.sha256}" for "$path".',
      field: 'oldDigest',
    );
  }

  final commit = decoded['commit'];
  if (commit is! String || !_commitShaPattern.hasMatch(commit)) {
    return fail(
      'test_lock.grant_commit_invalid',
      'Field "commit" must be a full lowercase hexadecimal commit SHA.',
      field: 'commit',
    );
  }
  final sourceCommit = decoded['sourceCommit'];
  if (sourceCommit != null &&
      (sourceCommit is! String || !_commitShaPattern.hasMatch(sourceCommit))) {
    return fail(
      'test_lock.grant_source_commit_invalid',
      'Field "sourceCommit" must be a full lowercase hexadecimal commit SHA.',
      field: 'sourceCommit',
    );
  }

  final comparison = ctx.comparison;
  if (comparison == null) {
    return fail(
      'test_lock.comparison_unavailable',
      'Git comparison source is unavailable for "${ctx.transition.action}".',
    );
  }

  // Read replacement blob from the named commit.
  final Map<String, TreeEntry> tree;
  try {
    tree = await comparison.tree(commit);
  } catch (e) {
    return fail(
      'test_lock.grant_commit_unreadable',
      'Unable to read Git commit "$commit": $e',
      field: 'commit',
    );
  }
  final treeEntry = tree[path];
  if (treeEntry == null) {
    return fail(
      'test_lock.grant_missing_file',
      'Replacement path "$path" does not exist in commit "$commit".',
      field: 'path',
    );
  }
  if (treeEntry.mode != currentExp.mode) {
    return fail(
      'test_lock.grant_mode_mismatch',
      'Replacement "$path" in commit "$commit" has mode "${treeEntry.mode}", expected "${currentExp.mode}".',
      field: 'path',
    );
  }

  final int replacementSize;
  try {
    replacementSize = await comparison.blobSize(treeEntry.object);
  } catch (e) {
    return fail(
      'test_lock.grant_blob_unreadable',
      'Unable to inspect replacement blob "${treeEntry.object}" for "$path": $e',
      field: 'commit',
    );
  }
  if (replacementSize > policy.maxFileBytes) {
    return fail(
      'test_lock.file_too_large',
      'Replacement "$path" is $replacementSize bytes, exceeding ${_formatByteLimit(policy.maxFileBytes)}.',
      field: 'path',
    );
  }

  final List<int> newBytes;
  try {
    newBytes = await comparison.blob(treeEntry.object);
  } catch (e) {
    return fail(
      'test_lock.grant_blob_unreadable',
      'Unable to read replacement blob "${treeEntry.object}" for "$path": $e',
      field: 'commit',
    );
  }
  if (newBytes.length > policy.maxFileBytes) {
    return fail(
      'test_lock.file_too_large',
      'Replacement "$path" is ${newBytes.length} bytes, exceeding ${_formatByteLimit(policy.maxFileBytes)}.',
      field: 'path',
    );
  }

  final String newText;
  try {
    newText = utf8.decode(newBytes, allowMalformed: false);
  } on FormatException {
    return fail(
      'test_lock.grant_non_text',
      'Replacement "$path" in commit "$commit" must be valid UTF-8 text.',
      field: 'path',
    );
  }

  final newDigest = _sha256Bytes(newBytes);
  if (newDigest == oldDigest) {
    return fail(
      'test_lock.grant_unchanged',
      'Replacement "$path" in commit "$commit" is identical to the current expected digest "$oldDigest".',
      field: 'commit',
    );
  }

  // Check pending marker rules on the replacement:
  // If the current active expectation has a pendingLine, the replacement may
  // either omit the marker or retain a single standalone marker at the same
  // line (computing its new stripped deletion digest). Once dropped, a marker
  // cannot be reintroduced.
  final currentPendingLine = currentExp.pendingLine;
  int? newPendingLine;
  int? newStrippedBytes;
  String? newStrippedSha256;
  final noMarkerCheck = analyzePendingMarker(
    path: path,
    bytes: newBytes,
    marker: policy.marker,
    pendingLine: null,
  );
  if (noMarkerCheck.error != null) {
    if (currentPendingLine == null) {
      return fail(
        'test_lock.grant_marker_forbidden',
        'Replacement "$path" may not introduce pending marker "${policy.marker}".',
        field: 'path',
      );
    }
    final retainedCheck = analyzePendingMarker(
      path: path,
      bytes: newBytes,
      marker: policy.marker,
      pendingLine: currentPendingLine,
    );
    if (retainedCheck.error != null) {
      return fail(
        'test_lock.grant_marker_invalid',
        retainedCheck.error!,
        field: 'path',
      );
    }
    newPendingLine = currentPendingLine;
    newStrippedBytes = retainedCheck.strippedBytes;
    newStrippedSha256 = retainedCheck.strippedSha256;
  }

  // Read original bytes by stored blob ID (or supplied sourceCommit verified
  // against oldDigest) so the owner sees the exact before/after diff.
  List<int>? oldBytes;
  try {
    oldBytes = await comparison.blob(currentExp.blob);
  } catch (_) {
    if (sourceCommit is String) {
      try {
        final srcTree = await comparison.tree(sourceCommit);
        final srcEntry = srcTree[path];
        if (srcEntry != null) {
          oldBytes = await comparison.blob(srcEntry.object);
        }
      } catch (_) {}
    }
  }
  if (oldBytes == null || _sha256Bytes(oldBytes) != oldDigest) {
    return fail(
      'test_lock.grant_original_unavailable',
      'Unable to load original blob "${currentExp.blob}" matching digest "$oldDigest" for "$path".',
      repair:
          'Restore Git object "${currentExp.blob}" or supply "sourceCommit" containing the original blob.',
    );
  }

  final String oldText;
  try {
    oldText = utf8.decode(oldBytes, allowMalformed: false);
  } on FormatException {
    return fail(
      'test_lock.grant_original_non_text',
      'Original "$path" is not valid UTF-8 text and cannot be diffed for approval.',
    );
  }

  final diffLines = diffTextLines(
    _splitLinesForDiff(oldText),
    _splitLinesForDiff(newText),
  );
  if (diffLines == null) {
    return fail(
      'test_lock.grant_diff_unavailable',
      'Unable to compute exact line diff for "$path" (edit distance exceeds limit); owner approval requires an exact diff.',
      repair: 'Reduce the replacement diff size so an exact before/after diff can be shown to the owner and reviewers.',
    );
  }
  final reasonOption = _reasonOptionValue(
    ctx.graph.workflow,
    ctx.transition,
    ctx.cliOptions,
  );
  final reasonText = reasonOption ?? '';
  final approvalPurpose = ctx.transition.approvalPurpose;
  if (approvalPurpose == null) {
    return fail(
      'test_lock.grant_missing_purpose',
      'Transition "${ctx.transition.action}" must declare approvalPurpose.',
    );
  }

  final promptBuf = StringBuffer()
    ..writeln('Test replacement for $path')
    ..writeln('Reason: $reasonText')
    ..writeln('Commit: $commit')
    ..writeln('Old digest: $oldDigest')
    ..writeln('New digest: $newDigest');
  if (newStrippedSha256 != null) {
    promptBuf.writeln(
      'Pending marker retained at line $newPendingLine (removal digest: $newStrippedSha256)',
    );
  }
  promptBuf.writeln('Diff:');
  for (final d in diffLines) {
    final prefix = d.side == 'old' ? '-' : '+';
    promptBuf.writeln('  $prefix${d.line}: ${d.text}');
  }

  final stored = ctx.graph.byId[ctx.id]!;
  final effectiveOwner = ctx.graph.effectiveOwnerOf(ctx.id);
  final previousGrantPos = currentExp.grantPosition;

  final subject = <String, Object?>{
    'workflow': ctx.graph.workflow.id ?? 'default',
    'transition': ctx.transition.id ?? ctx.transition.action,
    'purpose': approvalPurpose,
    'id': ctx.id,
    'owner': effectiveOwner,
    'revision': stored.revision,
    'manifestPosition': lockState.manifestPosition,
    'manifestDigest': lockState.manifestDigest,
    if (previousGrantPos != null) 'previousGrant': previousGrantPos,
    'path': path,
    'mode': currentExp.mode,
    'oldDigest': oldDigest,
    'commit': commit,
    'newBlob': treeEntry.object,
    'newDigest': newDigest,
    'reason': reasonText,
  };

  final grantBody = <String, Object?>{
    'manifestPosition': lockState.manifestPosition,
    'manifestDigest': lockState.manifestDigest,
    if (previousGrantPos != null) 'previousGrant': previousGrantPos,
    'path': path,
    'mode': currentExp.mode,
    'oldBlob': currentExp.blob,
    'oldDigest': oldDigest,
    'commit': commit,
    'newBlob': treeEntry.object,
    'newBytes': newBytes.length,
    'newDigest': newDigest,
    if (newPendingLine != null) 'pendingLine': newPendingLine,
    if (newStrippedBytes != null) 'strippedBytes': newStrippedBytes,
    if (newStrippedSha256 != null) 'strippedSha256': newStrippedSha256,
  };
  final grantDigest = computeManifestDigest(grantBody);
  final sealedGrant = <String, Object?>{
    ...grantBody,
    'grantDigest': grantDigest,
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
    eventFields: <String, Object?>{reportField: sealedGrant},
    sectionEdits: const <String, String>{},
    extraResultData: <String, Object?>{'grantDigest': grantDigest},
    approvalSubject: subject,
    promptSection: promptBuf.toString(),
    diagnostics: const <Diagnostic>[],
    recheck: null,
  );
}

String? _reasonOptionValue(
  Workflow workflow,
  TransitionSpec transition,
  Map<String, String> cliOptions,
) {
  for (final fieldName in transition.requiredFields) {
    final spec = workflow.evidenceFields[fieldName];
    if (spec != null &&
        spec.kind == EvidenceKind.nonblankText &&
        spec.cliOption != null) {
      final v = cliOptions[spec.cliOption!];
      if (v != null) return v;
    }
  }
  return null;
}

/// Offline replay check for `approve-test`: verifies the grant chain, manifest
/// binding, marker fields, sealed `grantDigest`, and exact approval subject
/// without Git or an approval provider.
Diagnostic? replayTestLockGrant(ReplayCheckContext ctx) {
  Diagnostic bad(String reason) => Diagnostic(
    location: ctx.id,
    field: ctx.fieldLabel,
    rule: 'test_lock.grant_replay',
    reason: reason,
    repair: 'Restore the unmodified test-replacement grant event.',
  );

  if (testLockPolicyOf(ctx.workflow, ctx.kindSpec) == null) {
    return bad(
      'Format "${ctx.kindSpec.formatId ?? ctx.kindSpec.name}" does not declare a testLock policy.',
    );
  }
  final state = _stateFor(ctx.state);
  final manifest = state.manifest;
  if (manifest == null ||
      state.manifestPosition == null ||
      state.manifestDigest == null) {
    return bad(
      '"${ctx.action}" requires a sealed test-lock manifest before event ${ctx.position}.',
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
    return bad('Test-replacement event is missing structured "$reportField".');
  }
  for (final key in raw.keys) {
    if (!_grantReportKeys.contains(key)) {
      return bad('Grant report contains unknown key "$key".');
    }
  }

  if (raw['manifestPosition'] != state.manifestPosition ||
      raw['manifestDigest'] != state.manifestDigest) {
    return bad('Grant report does not match sealed manifest identity.');
  }

  final path = raw['path'];
  if (path is! String) return bad('Grant report is missing "path".');
  final manifestFiles = (manifest['files'] as List).cast<Fields>();
  Fields? manifestEntry;
  for (final f in manifestFiles) {
    if (f['path'] == path) {
      manifestEntry = f;
      break;
    }
  }
  if (manifestEntry == null) {
    return bad('Grant path "$path" is not listed in sealed manifest.');
  }

  final currentExp = state.effectiveExpectationFor(manifestEntry);
  if (raw['previousGrant'] != currentExp.grantPosition) {
    return bad(
      'Grant for "$path" has previousGrant ${raw['previousGrant']}, expected ${currentExp.grantPosition}.',
    );
  }
  if (raw['mode'] != currentExp.mode) {
    return bad('Grant for "$path" has mismatched mode.');
  }
  if (raw['oldBlob'] != currentExp.blob ||
      raw['oldDigest'] != currentExp.sha256) {
    return bad(
      'Grant for "$path" oldDigest does not chain from current expected digest "${currentExp.sha256}".',
    );
  }
  final commit = raw['commit'];
  final newBlob = raw['newBlob'];
  final newBytes = raw['newBytes'];
  final newDigest = raw['newDigest'];
  if (commit is! String || !_commitShaPattern.hasMatch(commit)) {
    return bad('Grant for "$path" has invalid commit.');
  }
  if (newBlob is! String || !_blobIdPattern.hasMatch(newBlob)) {
    return bad('Grant for "$path" has invalid newBlob.');
  }
  final maxFileBytes = (manifest['policy'] as Fields)['maxFileBytes'] as int;
  if (newBytes is! int || newBytes < 0 || newBytes > maxFileBytes) {
    return bad('Grant for "$path" has invalid newBytes.');
  }
  if (newDigest is! String ||
      !_sha256HexPattern.hasMatch(newDigest) ||
      newDigest == currentExp.sha256) {
    return bad('Grant for "$path" has invalid or unchanged newDigest.');
  }

  final currentPendingLine = currentExp.pendingLine;
  if (raw.containsKey('pendingLine')) {
    final pLine = raw['pendingLine'];
    final sBytes = raw['strippedBytes'];
    final sSha = raw['strippedSha256'];
    if (currentPendingLine == null || pLine != currentPendingLine) {
      return bad(
        'Grant for "$path" may only retain the active pendingLine ($currentPendingLine).',
      );
    }
    if (sBytes is! int || sBytes < 0 || sBytes >= newBytes) {
      return bad('Grant for "$path" has invalid strippedBytes.');
    }
    if (sSha is! String ||
        !_sha256HexPattern.hasMatch(sSha) ||
        sSha == newDigest) {
      return bad('Grant for "$path" has invalid strippedSha256.');
    }
  } else if (raw.containsKey('strippedBytes') ||
      raw.containsKey('strippedSha256')) {
    return bad('Grant for "$path" has stripped fields without pendingLine.');
  }

  final recordedDigest = raw['grantDigest'];
  if (recordedDigest is! String ||
      !_sha256HexPattern.hasMatch(recordedDigest)) {
    return bad('Grant for "$path" is missing valid grantDigest.');
  }
  final bodyWithoutDigest = Map<String, Object?>.from(raw)
    ..remove('grantDigest');
  if (recordedDigest != computeManifestDigest(bodyWithoutDigest)) {
    return bad('Grant for "$path" grantDigest mismatch.');
  }

  // Verify approval subject binds this exact grant.
  final approval = ctx.event['approval'];
  if (approval is! Map<String, Object?> ||
      approval['subject'] is! Map<String, Object?>) {
    return bad('Grant event is missing its approval receipt subject.');
  }
  final subject = approval['subject'] as Map<String, Object?>;
  final eventReason = ctx.event['reason'];
  if (subject['manifestPosition'] != state.manifestPosition ||
      subject['manifestDigest'] != state.manifestDigest ||
      subject['previousGrant'] != currentExp.grantPosition ||
      subject['path'] != path ||
      subject['mode'] != currentExp.mode ||
      subject['oldDigest'] != currentExp.sha256 ||
      subject['commit'] != commit ||
      subject['newBlob'] != newBlob ||
      subject['newDigest'] != newDigest ||
      subject['reason'] != eventReason) {
    return bad(
      'Grant approval subject does not match the recorded replacement for "$path".',
    );
  }

  final reasonStr = eventReason is String ? eventReason : '';
  state.grants.add((position: ctx.position, grant: raw, reason: reasonStr));
  state.latestGrantByPath[path] = (position: ctx.position, grant: raw);
  return null;
}

/// Builds reviewer context for every owner-approved test replacement grant on
/// [id], including exact citable diff lines even when the corrected file is
/// outside the round diff. Refuses with a restore-object hint if any
/// referenced blob is unavailable.
Future<({List<Fields> grants, Diagnostic? error})> buildCorrectionContext({
  required GraphSnapshot graph,
  required String id,
  required ComparisonSource comparison,
}) async {
  final lockState = testLockStateOf(graph, id);
  if (lockState == null || lockState.grants.isEmpty) {
    return (grants: const <Fields>[], error: null);
  }

  final result = <Fields>[];
  final blobCache = <String, List<int>>{};
  for (final g in lockState.grants) {
    final path = g.grant['path'] as String;
    final oldBlob = g.grant['oldBlob'] as String;
    final newBlob = g.grant['newBlob'] as String;

    Future<List<int>?> loadBlob(String oid) async {
      if (blobCache.containsKey(oid)) return blobCache[oid];
      try {
        final b = await comparison.blob(oid);
        blobCache[oid] = b;
        return b;
      } catch (_) {
        return null;
      }
    }

    final oldBytes = await loadBlob(oldBlob);
    final newBytes = await loadBlob(newBlob);
    if (oldBytes == null || newBytes == null) {
      final missing = oldBytes == null ? oldBlob : newBlob;
      return (
        grants: const <Fields>[],
        error: Diagnostic(
          location: id,
          field: 'testLock',
          rule: 'test_lock.correction_blob_unavailable',
          reason:
              'Unable to reconstruct correction diff for "$path" (grant ${g.position}): Git object "$missing" is unavailable.',
          repair:
              'Restore Git object "$missing" (for example via git fetch) so reviewers can inspect the approved test correction.',
        ),
      );
    }

    final oldText = utf8.decode(oldBytes, allowMalformed: false);
    final newText = utf8.decode(newBytes, allowMalformed: false);
    final diffLines = diffTextLines(
      _splitLinesForDiff(oldText),
      _splitLinesForDiff(newText),
    );
    if (diffLines == null) {
      return (
        grants: const <Fields>[],
        error: Diagnostic(
          location: id,
          field: 'testLock',
          rule: 'test_lock.correction_diff_unavailable',
          reason:
              'Unable to produce exact correction diff for "$path" (grant ${g.position}): edit distance exceeds limit.',
          repair: 'Ensure the approved replacement diff is within the line-diff limit so reviewers can inspect it.',
        ),
      );
    }
    result.add(<String, Object?>{
      'position': g.position,
      'path': path,
      'reason': g.reason,
      'commit': g.grant['commit'],
      'oldDigest': g.grant['oldDigest'],
      'newDigest': g.grant['newDigest'],
      'diff': [
        for (final d in diffLines)
          {'side': d.side, 'line': d.line, 'text': d.text},
      ],
    });
  }
  return (grants: result, error: null);
}

const Set<String> _upgradeInputKeys = {'commit', 'manifestDigest', 'files'};
const Set<String> _upgradeFileInputKeys = {'path', 'task'};
const Set<String> _upgradeReportKeys = {
  'manifestPosition',
  'manifestDigest',
  'commit',
  'files',
  'upgradeDigest',
};
const Set<String> _upgradeReportFileKeys = {'path', 'task', 'introduced'};

bool _manifestHasTaskAssignments(Fields manifest) {
  final files = manifest['files'];
  if (files is! List) return false;
  for (final entry in files) {
    if (entry is Map<String, Object?> && entry.containsKey('task')) {
      return true;
    }
  }
  return false;
}

/// Snapshot check for `upgrade-lock`: requires a nonempty, wholly unassigned
/// sealed test-lock manifest that has not already been upgraded.
Diagnostic? checkTestLockUpgradeSnapshot(SnapshotCheckContext ctx) {
  final kindSpec = ctx.graph.kindOf(ctx.id);
  if (testLockPolicyOf(ctx.graph.workflow, kindSpec) == null) {
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.unsupported',
      reason:
          'Format "${kindSpec.formatId ?? kindSpec.name}" does not declare a testLock policy.',
      repair: 'Use a format with a testLock policy.',
    );
  }
  final state = testLockStateOf(ctx.graph, ctx.id);
  final manifest = state?.manifest;
  if (state == null || manifest == null) {
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.required',
      reason:
          '"${kindSpec.name}" "${ctx.id}" must lock tests before upgrading task bindings.',
      repair: 'Run the test-lock transition first.',
    );
  }
  final files = manifest['files'] as List;
  if (files.isEmpty) {
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.empty_manifest',
      reason:
          '"${kindSpec.name}" "${ctx.id}" has an empty test-lock manifest and needs no task binding upgrade.',
      repair: 'Do not run "${ctx.action}" on an empty manifest.',
    );
  }
  if (state.upgrade != null || _manifestHasTaskAssignments(manifest)) {
    return Diagnostic(
      location: ctx.id,
      rule: 'test_lock.already_assigned',
      reason:
          '"${kindSpec.name}" "${ctx.id}" already has sealed task assignments for its locked tests.',
      repair: 'Do not run "${ctx.action}" on an already-assigned lock.',
    );
  }
  return null;
}

/// Async prepare hook for `upgrade-lock`: validates explicit per-file task
/// mappings against the original lock commit and its parents (not HEAD) and
/// seals an append-only upgrade report preserving original locks and grants.
Future<TransitionPrepareResult> prepareTestLockUpgradeAsync(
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
            'Fix the lock upgrade input and re-run "${ctx.transition.action}".',
      ),
    ],
  );

  final kindSpec = ctx.graph.kindOf(ctx.id);
  final policy = testLockPolicyOf(ctx.graph.workflow, kindSpec);
  final lockState = testLockStateOf(ctx.graph, ctx.id);
  final manifest = lockState?.manifest;
  if (policy == null ||
      lockState == null ||
      manifest == null ||
      lockState.manifestPosition == null ||
      lockState.manifestDigest == null) {
    return fail(
      'test_lock.required',
      '"${kindSpec.name}" "${ctx.id}" has no sealed test-lock manifest.',
    );
  }

  final manifestFiles = (manifest['files'] as List).cast<Fields>();
  if (manifestFiles.isEmpty) {
    return fail(
      'test_lock.empty_manifest',
      '"${kindSpec.name}" "${ctx.id}" has an empty test-lock manifest and needs no task binding upgrade.',
    );
  }
  if (lockState.upgrade != null || _manifestHasTaskAssignments(manifest)) {
    return fail(
      'test_lock.already_assigned',
      '"${kindSpec.name}" "${ctx.id}" already has sealed task assignments.',
    );
  }

  final rawText = ctx.rawInput;
  if (rawText == null) {
    return fail(
      'test_lock.upgrade_input_missing',
      'Transition "${ctx.transition.action}" requires JSON input via --text-file.',
      field: 'report',
    );
  }

  final Object? decoded;
  try {
    decoded = strictJsonDecode(rawText);
  } on FormatException catch (e) {
    return fail(
      'test_lock.upgrade_input_json',
      'Lock upgrade JSON is invalid: ${e.message}',
      field: 'report',
    );
  }
  if (decoded is! Map<String, Object?>) {
    return fail(
      'test_lock.upgrade_input_shape',
      'Lock upgrade JSON must be an object.',
      field: 'report',
    );
  }
  for (final key in decoded.keys) {
    if (!_upgradeInputKeys.contains(key)) {
      return fail(
        'test_lock.upgrade_unknown_field',
        'Unknown field "$key" in lock upgrade input.',
        field: key,
      );
    }
  }

  final originalCommit = manifest['commit'] as String;
  final commit = decoded['commit'];
  if (commit is! String || !_commitShaPattern.hasMatch(commit)) {
    return fail(
      'test_lock.commit_invalid',
      'Field "commit" must be a full lowercase hexadecimal commit SHA.',
      field: 'commit',
    );
  }
  if (commit != originalCommit) {
    return fail(
      'test_lock.commit_mismatch',
      'Upgrade commit "$commit" does not match locked manifest commit "$originalCommit".',
      field: 'commit',
    );
  }

  final manifestDigestInput = decoded['manifestDigest'];
  if (manifestDigestInput is! String ||
      !_sha256HexPattern.hasMatch(manifestDigestInput)) {
    return fail(
      'test_lock.manifest_mismatch',
      'Field "manifestDigest" must be a 64-character lowercase SHA-256 hex digest matching the sealed manifest.',
      field: 'manifestDigest',
    );
  }
  if (manifestDigestInput != lockState.manifestDigest) {
    return fail(
      'test_lock.manifest_mismatch',
      'Upgrade manifestDigest "$manifestDigestInput" does not match sealed manifest "${lockState.manifestDigest}".',
      field: 'manifestDigest',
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

  final manifestByPath = <String, Fields>{
    for (final entry in manifestFiles) entry['path'] as String: entry,
  };
  final directTaskSet = directTaskChildrenOf(ctx.graph, ctx.id).toSet();
  final taskByPath = <String, String>{};

  for (var i = 0; i < rawFiles.length; i++) {
    final entry = rawFiles[i];
    if (entry is! Map<String, Object?>) {
      return fail(
        'test_lock.file_entry_shape',
        'Upgrade files[$i] must be a JSON object.',
        field: 'files',
      );
    }
    for (final key in entry.keys) {
      if (!_upgradeFileInputKeys.contains(key)) {
        return fail(
          'test_lock.file_unknown_field',
          'Unknown field "$key" in upgrade files[$i].',
          field: key,
        );
      }
    }
    final path = entry['path'];
    if (path is! String || path.isEmpty) {
      return fail(
        'test_lock.path_type',
        'Upgrade files[$i].path must be a non-empty string.',
        field: 'files',
      );
    }
    if (taskByPath.containsKey(path)) {
      return fail(
        'test_lock.duplicate_path',
        'Duplicate path "$path" in lock upgrade files.',
        field: 'files',
      );
    }
    if (!manifestByPath.containsKey(path)) {
      return fail(
        'test_lock.unlisted_path',
        'Path "$path" is not listed in the locked test manifest for "${ctx.id}".',
        field: 'files',
      );
    }
    final rawTask = entry['task'];
    if (rawTask is! String || !directTaskSet.contains(rawTask)) {
      return fail(
        'test_lock.invalid_task',
        'Upgrade entry "$path" task "$rawTask" must be a full direct child task ID of "${ctx.id}".',
        field: 'task',
      );
    }
    taskByPath[path] = rawTask;
  }

  if (taskByPath.length != manifestFiles.length) {
    final missing = [
      for (final entry in manifestFiles)
        if (!taskByPath.containsKey(entry['path'] as String))
          entry['path'] as String,
    ];
    return fail(
      'test_lock.incomplete_mapping',
      'Lock upgrade must map every locked file; missing: ${missing.join(', ')}.',
      field: 'files',
    );
  }

  final comparison = ctx.comparison;
  if (comparison == null) {
    return fail(
      'test_lock.comparison_unavailable',
      'Git comparison source is unavailable for "${ctx.transition.action}".',
    );
  }

  // Verify every original file against the original lock commit (not HEAD).
  final Map<String, TreeEntry> tree;
  try {
    tree = await comparison.tree(originalCommit);
  } catch (e) {
    return fail(
      'test_lock.commit_unreadable',
      'Unable to read Git tree for original lock commit "$originalCommit": $e',
      field: 'commit',
    );
  }

  final manifestPolicy = manifest['policy'] as Fields;
  final maxFileBytes = manifestPolicy['maxFileBytes'] as int;
  final maxTotalBytes = manifestPolicy['maxTotalBytes'] as int;
  final sizeCache = <String, int>{};
  final blobCache = <String, ({List<int> bytes, String sha256})>{};
  var totalBytes = 0;

  for (final entry in manifestFiles) {
    final path = entry['path'] as String;
    final expectedMode = entry['mode'] as String;
    final expectedBlob = entry['blob'] as String;
    final expectedBytes = entry['bytes'] as int;
    final expectedSha256 = entry['sha256'] as String;

    final treeEntry = tree[path];
    if (treeEntry == null) {
      return fail(
        'test_lock.missing_file',
        'Original locked file "$path" is missing from commit "$originalCommit".',
        field: 'commit',
      );
    }
    if (treeEntry.mode != expectedMode) {
      return fail(
        'test_lock.mode_changed',
        'Original locked file "$path" in commit "$originalCommit" has mode "${treeEntry.mode}", expected "$expectedMode".',
        field: 'commit',
      );
    }
    if (treeEntry.object != expectedBlob) {
      return fail(
        'test_lock.blob_mismatch',
        'Original locked file "$path" in commit "$originalCommit" has blob "${treeEntry.object}", expected "$expectedBlob".',
        field: 'commit',
      );
    }

    var byteSize = sizeCache[expectedBlob];
    if (byteSize == null) {
      try {
        byteSize = await comparison.blobSize(expectedBlob);
      } catch (e) {
        return fail(
          'test_lock.blob_unreadable',
          'Unable to inspect original blob "$expectedBlob" for "$path": $e',
          field: 'commit',
        );
      }
      sizeCache[expectedBlob] = byteSize;
    }
    if (byteSize != expectedBytes || byteSize > maxFileBytes) {
      return fail(
        'test_lock.digest_mismatch',
        'Original locked file "$path" size $byteSize does not match sealed size $expectedBytes.',
        field: 'commit',
      );
    }
    totalBytes += byteSize;
    if (totalBytes > maxTotalBytes) {
      return fail(
        'test_lock.total_too_large',
        'Original locked files total size $totalBytes exceeds ${_formatByteLimit(maxTotalBytes)}.',
        field: 'commit',
      );
    }

    var cached = blobCache[expectedBlob];
    if (cached == null) {
      final List<int> bytes;
      try {
        bytes = await comparison.blob(expectedBlob);
      } catch (e) {
        return fail(
          'test_lock.blob_unreadable',
          'Unable to read original blob "$expectedBlob" for "$path": $e',
          field: 'commit',
        );
      }
      cached = (bytes: bytes, sha256: _sha256Bytes(bytes));
      blobCache[expectedBlob] = cached;
    }
    if (cached.bytes.length != expectedBytes ||
        cached.sha256 != expectedSha256) {
      return fail(
        'test_lock.digest_mismatch',
        'Original locked file "$path" digest "${cached.sha256}" does not match sealed digest "$expectedSha256".',
        field: 'commit',
      );
    }
  }

  // Derive introduction provenance against the original lock commit and all
  // its parents (never a later grant commit or HEAD).
  bool Function(String path) preExisting = (_) => false;
  if (manifestFiles.isNotEmpty) {
    final baseline = await lockBaseline(
      comparison: comparison,
      id: ctx.id,
      commit: originalCommit,
    );
    if (baseline.error != null) {
      return (
        eventFields: const <String, Object?>{},
        sectionEdits: const <String, String>{},
        extraResultData: const <String, Object?>{},
        diagnostics: [baseline.error!],
      );
    }
    preExisting = baseline.preExisting!;
  }

  final upgradeFiles = <Fields>[];
  final alwaysRunPaths = <String>[];
  for (final entry in manifestFiles) {
    final path = entry['path'] as String;
    final introduced = !preExisting(path);
    if (entry.containsKey('introduced') && entry['introduced'] != introduced) {
      return fail(
        'test_lock.introduced_mismatch',
        'Derived introduction provenance ($introduced) for "$path" disagrees with sealed manifest (${entry['introduced']}).',
        field: 'commit',
      );
    }
    if (!introduced) {
      alwaysRunPaths.add(path);
    }
    upgradeFiles.add(<String, Object?>{
      'path': path,
      'task': taskByPath[path]!,
      'introduced': introduced,
    });
  }

  final upgradeBody = <String, Object?>{
    'manifestPosition': lockState.manifestPosition,
    'manifestDigest': lockState.manifestDigest,
    'commit': originalCommit,
    'files': upgradeFiles,
  };
  final upgradeDigest = computeManifestDigest(upgradeBody);
  final sealedUpgrade = <String, Object?>{
    ...upgradeBody,
    'upgradeDigest': upgradeDigest,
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
    eventFields: <String, Object?>{reportField: sealedUpgrade},
    sectionEdits: const <String, String>{},
    extraResultData: <String, Object?>{
      'upgradeDigest': upgradeDigest,
      'alwaysRun': alwaysRunPaths,
    },
    diagnostics: const <Diagnostic>[],
  );
}

/// Offline replay check for `upgrade-lock`: verifies one-shot upgrade shape,
/// manifest binding, sorted file order, introduction booleans, and sealed
/// `upgradeDigest` without Git.
Diagnostic? replayTestLockUpgrade(ReplayCheckContext ctx) {
  Diagnostic bad(String reason) => Diagnostic(
    location: ctx.id,
    field: ctx.fieldLabel,
    rule: 'test_lock.upgrade_replay',
    reason: reason,
    repair: 'Restore the unmodified sealed lock-upgrade event.',
  );

  if (testLockPolicyOf(ctx.workflow, ctx.kindSpec) == null) {
    return bad(
      'Format "${ctx.kindSpec.formatId ?? ctx.kindSpec.name}" does not declare a testLock policy.',
    );
  }
  final state = _stateFor(ctx.state);
  final manifest = state.manifest;
  if (manifest == null ||
      state.manifestPosition == null ||
      state.manifestDigest == null) {
    return bad(
      '"${ctx.action}" requires a sealed test-lock manifest before event ${ctx.position}.',
    );
  }
  if (state.upgrade != null) {
    return bad(
      'Item "${ctx.id}" already has a lock upgrade at event ${state.upgradePosition}.',
    );
  }
  final manifestFiles = (manifest['files'] as List).cast<Fields>();
  if (manifestFiles.isEmpty) {
    return bad('Cannot upgrade an empty test-lock manifest.');
  }
  if (_manifestHasTaskAssignments(manifest)) {
    return bad('Cannot upgrade a manifest that already binds task IDs.');
  }

  final reportField = _structuredReportFieldName(ctx.workflow, ctx.transition);
  if (reportField == null) {
    return bad(
      'Transition "${ctx.action}" does not declare a structuredJson report field.',
    );
  }
  final raw = ctx.event[reportField];
  if (raw is! Map<String, Object?>) {
    return bad('Lock-upgrade event is missing structured "$reportField".');
  }
  for (final key in raw.keys) {
    if (!_upgradeReportKeys.contains(key)) {
      return bad('Lock-upgrade report contains unknown key "$key".');
    }
  }

  if (raw['manifestPosition'] != state.manifestPosition ||
      raw['manifestDigest'] != state.manifestDigest) {
    return bad('Lock-upgrade report does not match sealed manifest identity.');
  }
  if (raw['commit'] != manifest['commit']) {
    return bad(
      'Lock-upgrade report commit "${raw['commit']}" does not match manifest commit "${manifest['commit']}".',
    );
  }

  final rawFiles = raw['files'];
  if (rawFiles is! List || rawFiles.length != manifestFiles.length) {
    return bad(
      'Lock-upgrade report file count does not match sealed manifest.',
    );
  }

  final upgraded = <String, ({String task, bool introduced})>{};
  for (var i = 0; i < manifestFiles.length; i++) {
    final mf = manifestFiles[i];
    final expectedPath = mf['path'] as String;
    final uf = rawFiles[i];
    if (uf is! Map<String, Object?>) {
      return bad('Lock-upgrade report files[$i] must be an object.');
    }
    for (final key in uf.keys) {
      if (!_upgradeReportFileKeys.contains(key)) {
        return bad(
          'Lock-upgrade report files[$i] contains unknown key "$key".',
        );
      }
    }
    if (uf['path'] != expectedPath) {
      return bad(
        'Lock-upgrade report files[$i] path does not match "$expectedPath".',
      );
    }
    final taskVal = uf['task'];
    if (taskVal is! String || taskVal.trim().isEmpty) {
      return bad('Lock-upgrade report "$expectedPath" has invalid task ID.');
    }
    final introVal = uf['introduced'];
    if (introVal is! bool) {
      return bad(
        'Lock-upgrade report "$expectedPath" has invalid introduced flag.',
      );
    }
    if (mf.containsKey('introduced') && mf['introduced'] != introVal) {
      return bad(
        'Lock-upgrade report "$expectedPath" introduced flag disagrees with sealed manifest.',
      );
    }
    upgraded[expectedPath] = (task: taskVal, introduced: introVal);
  }

  final recordedDigest = raw['upgradeDigest'];
  if (recordedDigest is! String ||
      !_sha256HexPattern.hasMatch(recordedDigest)) {
    return bad('Lock-upgrade report is missing valid "upgradeDigest".');
  }
  final bodyWithoutDigest = Map<String, Object?>.from(raw)
    ..remove('upgradeDigest');
  if (recordedDigest != computeManifestDigest(bodyWithoutDigest)) {
    return bad('Lock-upgrade report digest mismatch.');
  }

  state.upgradePosition = ctx.position;
  state.upgrade = raw;
  state.upgradeDigest = recordedDigest;
  state.upgradedByPath.addAll(upgraded);
  return null;
}

/// A resolved locked-file claim bound to one owning unit and one direct child
/// task, using workflow live/dropped classification rather than status names.
typedef TestLockClaim = ({
  String unitId,
  bool unitIsLive,
  String taskId,
  bool taskIsLive,
  bool taskIsDropped,
  bool introduced,
  TestLockReplayState lockState,
  Fields manifestEntry,
});

/// Returns true when [path] is a Dart test suite under [directory] (not a
/// support helper).
bool isTestSuitePathForDirectory(String path, String directory) =>
    path.startsWith('$directory/') && path.endsWith('_test.dart');

/// Indexes all locked-file claims across every unit in [graph] once, using
/// workflow live/dropped classification rather than hardcoded status names.
///
/// When [requireAssignments] is true (used by CI suite selection), any
/// nonempty manifest entry lacking sealed task ownership or introduction
/// provenance, or referencing a missing/non-child task, throws
/// [FormatException].
Map<String, List<TestLockClaim>> collectTestLockClaims(
  GraphSnapshot graph, {
  required bool requireAssignments,
}) {
  final claimsByPath = <String, List<TestLockClaim>>{};
  final sortedUnitIds = graph.byId.keys.toList()..sort();
  for (final unitId in sortedUnitIds) {
    final lockState = testLockStateOf(graph, unitId);
    final manifest = lockState?.manifest;
    if (lockState == null || manifest == null) continue;
    final files = (manifest['files'] as List).cast<Fields>();
    if (files.isEmpty) continue;

    final unitKind = graph.kindOf(unitId);
    final unitStatus = graph.statusOf(unitId);
    final unitIsLive = unitKind.liveStatuses.contains(unitStatus);
    final directTasks = directTaskChildrenOf(graph, unitId).toSet();

    for (final entry in files) {
      final path = entry['path'] as String;
      final assoc = lockState.effectiveAssociationFor(entry);
      if (assoc.task == null || assoc.introduced == null) {
        if (requireAssignments) {
          throw FormatException(
            'Locked path "$path" on unit "$unitId" has no sealed task ownership or introduction provenance. '
            'Upgrade the lock with explicit direct child task IDs before running CI selection.',
          );
        }
        claimsByPath.putIfAbsent(path, () => <TestLockClaim>[]).add((
          unitId: unitId,
          unitIsLive: unitIsLive,
          taskId: '',
          taskIsLive: unitIsLive,
          taskIsDropped: false,
          introduced: assoc.introduced ?? false,
          lockState: lockState,
          manifestEntry: entry,
        ));
        continue;
      }
      final taskId = assoc.task!;
      if (!directTasks.contains(taskId) || !graph.byId.containsKey(taskId)) {
        if (requireAssignments) {
          throw FormatException(
            'Locked path "$path" on unit "$unitId" references missing or non-child task "$taskId".',
          );
        }
        claimsByPath.putIfAbsent(path, () => <TestLockClaim>[]).add((
          unitId: unitId,
          unitIsLive: unitIsLive,
          taskId: taskId,
          taskIsLive: true,
          taskIsDropped: false,
          introduced: false,
          lockState: lockState,
          manifestEntry: entry,
        ));
        continue;
      }
      final taskKind = graph.kindOf(taskId);
      final taskStatus = graph.statusOf(taskId);
      final taskIsLive = taskKind.liveStatuses.contains(taskStatus);
      final taskIsDropped =
          taskKind.droppedStatus != null &&
          taskStatus == taskKind.droppedStatus;

      claimsByPath.putIfAbsent(path, () => <TestLockClaim>[]).add((
        unitId: unitId,
        unitIsLive: unitIsLive,
        taskId: taskId,
        taskIsLive: taskIsLive,
        taskIsDropped: taskIsDropped,
        introduced: assoc.introduced!,
        lockState: lockState,
        manifestEntry: entry,
      ));
    }
  }
  return claimsByPath;
}

/// Shared retirement predicate for both CI selection and locked-tree
/// verification: a path is retired only when it is a test suite absent from
/// both [committedTree] (including case aliases) and [workingPresent], and
/// every claim proves `introduced: true` and a workflow-designated dropped
/// task outcome.
bool isRetiredLockedPath({
  required String path,
  required List<TestLockClaim> claims,
  required Map<String, TreeEntry> committedTree,
  required bool workingPresent,
  required bool Function(String path) isSuitePath,
}) {
  if (!isSuitePath(path)) return false;
  if (claims.isEmpty) return false;
  if (workingPresent || committedTree.containsKey(path)) return false;
  final lower = path.toLowerCase();
  for (final existing in committedTree.keys) {
    if (existing.toLowerCase() == lower) return false;
  }
  for (final claim in claims) {
    if (!claim.introduced || !claim.taskIsDropped) return false;
  }
  return true;
}
