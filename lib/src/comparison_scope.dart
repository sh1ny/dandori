/// Centralized comparison scope and tree-diff machinery above
/// [ComparisonSource] for code review, finish evidence, and test locks.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'core/configuration_types.dart';
import 'integrity.dart';
import 'store.dart'
    show storeDirName, storeIndexFileName, storeLockFileName, storePlansDirName;
import 'types.dart';
import 'core/workflow.dart';
import 'modules/default/review_config.dart';

const int _maxDiffEditDistance = 4000;
const String _excludedPlansPrefix = '$storeDirName/$storePlansDirName/';
const String _excludedLockPath = '$storeDirName/$storeLockFileName';
const String _excludedIndexPath = '$storeDirName/$storeIndexFileName';

final RegExp _pluginBindingPattern = RegExp(
  r'\bname:\s*[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+',
);

/// A single changed line entry in an exact file diff.
typedef DiffLineEntry = ({String path, String side, int line, String text});

/// Result of comparing two Git trees through a [ComparisonSource].
class TreeComparisonResult {
  const TreeComparisonResult({
    required this.base,
    required this.candidate,
    required this.changedLines,
    required this.rawChangedLines,
    required this.diffLines,
    required this.changedPaths,
    required this.opaqueChanges,
    required this.eofChanges,
    required this.signals,
    required this.triggeredIds,
    required this.maxRuleRank,
    required this.treeDigest,
    required this.candidateTreeDigest,
  });

  final String base;
  final String candidate;
  final int changedLines;
  final int rawChangedLines;
  final List<DiffLineEntry> diffLines;
  final List<String> changedPaths;
  final List<({String path, String kind})> opaqueChanges;
  final List<({String path, String kind})> eofChanges;
  final List<Fields> signals;
  final Set<String> triggeredIds;
  final int maxRuleRank;
  final String treeDigest;
  final String candidateTreeDigest;
}

bool _isCodeReviewExcludedPath(String path) {
  if (path.startsWith(_excludedPlansPrefix)) return true;
  if (path == _excludedLockPath) return true;
  if (path == _excludedIndexPath) return true;
  return false;
}

String _asciiLower(String input) {
  final units = input.codeUnits;
  var changed = false;
  for (final u in units) {
    if (u >= 0x41 && u <= 0x5A) {
      changed = true;
      break;
    }
  }
  if (!changed) return input;
  return String.fromCharCodes([
    for (final u in units) (u >= 0x41 && u <= 0x5A) ? u + 32 : u,
  ]);
}

bool _matchesSensitiveSegment(String path, Set<String> lowerSegments) {
  for (final rawSeg in path.split('/')) {
    if (rawSeg.isEmpty) continue;
    final lowerSeg = _asciiLower(rawSeg);
    if (lowerSegments.contains(lowerSeg)) return true;
    final dot = lowerSeg.indexOf('.');
    if (dot > 0 && lowerSegments.contains(lowerSeg.substring(0, dot))) {
      return true;
    }
  }
  return false;
}

/// Splits exact UTF-8 text into lines without normalizing CRLF to LF so
/// line-ending differences remain visible.
List<String> _splitExactUtf8Lines(String text) {
  if (text.isEmpty) return const [];
  final trimmed = text.endsWith('\n')
      ? text.substring(0, text.length - 1)
      : text;
  return trimmed.split('\n');
}

/// Computes an exact line diff between [oldLines] and [newLines] using
/// prefix/suffix trimming + Myers shortest edit script storing only the
/// `[-d, d]` diagonal band per step. Returns `null` if the edit distance
/// exceeds [maxEditDistance] so callers can treat huge diffs as opaque.
List<({String side, int line, String text})>? diffTextLines(
  List<String> oldLines,
  List<String> newLines, {
  int maxEditDistance = _maxDiffEditDistance,
}) {
  var prefix = 0;
  final minLen = oldLines.length < newLines.length
      ? oldLines.length
      : newLines.length;
  while (prefix < minLen && oldLines[prefix] == newLines[prefix]) {
    prefix++;
  }
  var oldEnd = oldLines.length;
  var newEnd = newLines.length;
  while (oldEnd > prefix &&
      newEnd > prefix &&
      oldLines[oldEnd - 1] == newLines[newEnd - 1]) {
    oldEnd--;
    newEnd--;
  }

  final a = oldLines.sublist(prefix, oldEnd);
  final b = newLines.sublist(prefix, newEnd);
  final n = a.length;
  final m = b.length;

  if (n == 0 && m == 0) return const [];
  if (n == 0) {
    return [
      for (var j = 0; j < m; j++)
        (side: 'new', line: prefix + j + 1, text: b[j]),
    ];
  }
  if (m == 0) {
    return [
      for (var i = 0; i < n; i++)
        (side: 'old', line: prefix + i + 1, text: a[i]),
    ];
  }

  // Myers shortest edit script storing only the [-d, d] band per step (O(d^2) memory).
  final max = n + m;
  final limit = max < maxEditDistance ? max : maxEditDistance;
  final offset = limit;
  final v = List<int>.filled(2 * limit + 1, 0);
  final trace = <List<int>>[];

  var foundD = -1;
  outer:
  for (var d = 0; d <= limit; d++) {
    // Snapshot only the [-d, d] band (2*d + 1 ints).
    final band = List<int>.filled(2 * d + 1, 0);
    for (var k = -d; k <= d; k++) {
      band[k + d] = v[offset + k];
    }
    trace.add(band);
    for (var k = -d; k <= d; k += 2) {
      int x;
      if (k == -d || (k != d && v[offset + k - 1] < v[offset + k + 1])) {
        x = v[offset + k + 1];
      } else {
        x = v[offset + k - 1] + 1;
      }
      var y = x - k;
      while (x < n && y < m && a[x] == b[y]) {
        x++;
        y++;
      }
      v[offset + k] = x;
      if (x >= n && y >= m) {
        foundD = d;
        break outer;
      }
    }
  }
  if (foundD < 0) return null;

  final edits = <({String side, int line, String text})>[];
  var x = n;
  var y = m;
  for (var d = foundD; d > 0; d--) {
    final prevBand = trace[d]; // [-d, d] snapshot before step d
    final k = x - y;
    int prevK;
    if (k == -d || (k != d && prevBand[k - 1 + d] < prevBand[k + 1 + d])) {
      prevK = k + 1;
    } else {
      prevK = k - 1;
    }
    final prevX = prevBand[prevK + d];
    final prevY = prevX - prevK;
    while (x > prevX && y > prevY) {
      x--;
      y--;
    }
    if (x == prevX) {
      edits.add((side: 'new', line: prefix + prevY + 1, text: b[prevY]));
    } else {
      edits.add((side: 'old', line: prefix + prevX + 1, text: a[prevX]));
    }
    x = prevX;
    y = prevY;
  }

  return edits.reversed.toList(growable: false);
}

bool _isBinaryBytes(List<int> bytes) {
  for (final b in bytes) {
    if (b == 0) return true;
  }
  try {
    utf8.decode(bytes, allowMalformed: false);
    return false;
  } on FormatException {
    return true;
  }
}

String? _opaqueModeKind(String? mode) {
  if (mode == '120000') return 'link';
  if (mode == '160000') return 'submodule';
  return null;
}

String _reviewedTreeDigestFromMap(Map<String, TreeEntry> filteredTree) {
  final paths = filteredTree.keys.toList()..sort();
  final entries = <Map<String, Object?>>[
    for (final p in paths)
      {
        'path': p,
        'mode': filteredTree[p]!.mode,
        'object': filteredTree[p]!.object,
      },
  ];
  return sha256.convert(utf8.encode(jsonEncode(entries))).toString();
}

Future<String> _reviewedTreeDigest(
  ComparisonSource comparison,
  String commit, {
  Map<String, Map<String, TreeEntry>>? cachedTrees,
}) async {
  final raw = cachedTrees?[commit] ?? await comparison.tree(commit);
  cachedTrees?[commit] = raw;
  final filtered = <String, TreeEntry>{
    for (final e in raw.entries)
      if (!_isCodeReviewExcludedPath(e.key)) e.key: e.value,
  };
  return _reviewedTreeDigestFromMap(filtered);
}

Future<bool> _sameReviewedTree(
  ComparisonSource comparison,
  String commitA,
  String commitB, {
  Map<String, Map<String, TreeEntry>>? cachedTrees,
}) async {
  if (commitA == commitB) return true;
  final a = await _reviewedTreeDigest(
    comparison,
    commitA,
    cachedTrees: cachedTrees,
  );
  final b = await _reviewedTreeDigest(
    comparison,
    commitB,
    cachedTrees: cachedTrees,
  );
  return a == b;
}

/// Runs a read-only Git tree comparison outside any store lock.
Future<({TreeComparisonResult? result, Diagnostic? error})> _compareCodeTrees({
  required ComparisonSource comparison,
  required Workflow workflow,
  required String id,
  required String base,
  required String candidate,
  List<RaiseRuleSpec>? raiseRules,
  Map<String, int>? levelRanks,
  Set<String> sizeExcludedPaths = const {},
  bool verifyHead = true,
  Map<String, Map<String, TreeEntry>>? cachedTrees,
}) async {
  Diagnostic fail(String rule, String reason, String repair) => Diagnostic(
    location: id,
    field: 'report',
    rule: rule,
    reason: reason,
    repair: repair,
  );

  Future<Map<String, TreeEntry>> loadTree(String commit) async {
    final hit = cachedTrees?[commit];
    if (hit != null) return hit;
    final loaded = await comparison.tree(commit);
    cachedTrees?[commit] = loaded;
    return loaded;
  }

  try {
    if (verifyHead) {
      final headBefore = await comparison.head();
      if (headBefore != candidate) {
        return (
          result: null,
          error: fail(
            'code_review.stale_checkout',
            'Repository HEAD "$headBefore" does not match candidate "$candidate".',
            'Check out commit "$candidate" before submitting.',
          ),
        );
      }
      final ancestor = await comparison.isAncestor(base, candidate);
      if (!ancestor) {
        return (
          result: null,
          error: fail(
            'code_review.non_ancestor',
            'Base commit "$base" is not an ancestor of candidate "$candidate".',
            'Submit a candidate that descends from base "$base".',
          ),
        );
      }
    }

    final rawBaseTree = await loadTree(base);
    final rawCandTree = await loadTree(candidate);

    final baseTree = <String, TreeEntry>{
      for (final e in rawBaseTree.entries)
        if (!_isCodeReviewExcludedPath(e.key)) e.key: e.value,
    };
    final candTree = <String, TreeEntry>{
      for (final e in rawCandTree.entries)
        if (!_isCodeReviewExcludedPath(e.key)) e.key: e.value,
    };

    final allPaths = <String>{...baseTree.keys, ...candTree.keys}.toList()
      ..sort();

    final changedPaths = <String>[];
    final diffLines = <DiffLineEntry>[];
    final addedLinesByPath = <String, List<String>>{};
    final opaqueChanges = <({String path, String kind})>[];
    final eofChanges = <({String path, String kind})>[];
    final manifestEntries = <Map<String, Object?>>[];
    var rawChangedLines = 0;
    var countedChangedLines = 0;

    for (final path in allPaths) {
      final oldEntry = baseTree[path];
      final newEntry = candTree[path];
      if (oldEntry != null &&
          newEntry != null &&
          oldEntry.mode == newEntry.mode &&
          oldEntry.object == newEntry.object) {
        continue;
      }

      changedPaths.add(path);
      manifestEntries.add({
        'path': path,
        'oldMode': oldEntry?.mode,
        'oldObject': oldEntry?.object,
        'newMode': newEntry?.mode,
        'newObject': newEntry?.object,
      });

      final opaqueMode =
          _opaqueModeKind(newEntry?.mode) ?? _opaqueModeKind(oldEntry?.mode);
      if (opaqueMode != null) {
        opaqueChanges.add((path: path, kind: opaqueMode));
        continue;
      }

      final oldBytes = oldEntry == null
          ? const <int>[]
          : await comparison.blob(oldEntry.object);
      final newBytes = newEntry == null
          ? const <int>[]
          : await comparison.blob(newEntry.object);

      if ((oldEntry != null && _isBinaryBytes(oldBytes)) ||
          (newEntry != null && _isBinaryBytes(newBytes))) {
        opaqueChanges.add((path: path, kind: 'binary'));
        continue;
      }

      final oldText = oldEntry == null ? '' : utf8.decode(oldBytes);
      final newText = newEntry == null ? '' : utf8.decode(newBytes);
      final oldLines = oldEntry == null
          ? const <String>[]
          : _splitExactUtf8Lines(oldText);
      final newLines = newEntry == null
          ? const <String>[]
          : _splitExactUtf8Lines(newText);

      final rawEdits = diffTextLines(oldLines, newLines);
      if (rawEdits == null) {
        opaqueChanges.add((path: path, kind: 'large-diff'));
        continue;
      }
      if (oldEntry != null &&
          newEntry != null &&
          oldText.endsWith('\n') != newText.endsWith('\n')) {
        eofChanges.add((
          path: path,
          kind: newText.endsWith('\n')
              ? 'eof-newline-added'
              : 'eof-newline-removed',
        ));
      }
      final fileEdits = rawEdits;
      rawChangedLines += fileEdits.length;
      if (!sizeExcludedPaths.contains(path)) {
        countedChangedLines += fileEdits.length;
      }
      final added = <String>[];
      for (final edit in fileEdits) {
        diffLines.add((
          path: path,
          side: edit.side,
          line: edit.line,
          text: edit.text,
        ));
        if (edit.side == 'new') {
          added.add(edit.text);
        }
      }
      if (added.isNotEmpty) {
        addedLinesByPath[path] = added;
      }
    }

    if (verifyHead) {
      final headAfter = await comparison.head();
      if (headAfter != candidate) {
        return (
          result: null,
          error: fail(
            'code_review.head_moved',
            'Repository HEAD moved from "$candidate" to "$headAfter" during comparison.',
            'Keep HEAD stable and retry submit-code.',
          ),
        );
      }
    }

    // Evaluate workflow raiseRules.
    final signals = <Fields>[];
    final triggeredIds = <String>{};
    final effectiveLevelRanks = <String, int>{
      if (levelRanks != null)
        ...levelRanks
      else
        for (final l in workflow.levels) l.id: l.rank,
    };
    final minRank = effectiveLevelRanks.values.isEmpty
        ? 1
        : effectiveLevelRanks.values.reduce((a, b) => a < b ? a : b);
    var maxRuleRank = minRank;
    final highestLevel = workflow.levels.isEmpty ? null : workflow.levels.last;
    final highestRank = effectiveLevelRanks.values.isEmpty
        ? maxRuleRank
        : effectiveLevelRanks.values.reduce((a, b) => a > b ? a : b);

    int rankOfLevel(String levelId) =>
        effectiveLevelRanks[levelId] ?? maxRuleRank;

    for (final rule in raiseRules ?? raiseRulesOf(workflow)) {
      final ruleRank = rankOfLevel(rule.level);
      switch (rule.kind) {
        case 'changedLines':
          if (countedChangedLines >= rule.threshold!) {
            if (ruleRank > maxRuleRank) maxRuleRank = ruleRank;
            signals.add({
              'rule': rule.id,
              'kind': rule.kind,
              'level': rule.level,
              'lines': countedChangedLines,
            });
            if (rule.trigger != null) triggeredIds.add(rule.trigger!);
          }
        case 'pathSegment':
          final segSet = {for (final s in rule.segments) _asciiLower(s)};
          for (final path in changedPaths) {
            if (_matchesSensitiveSegment(path, segSet)) {
              if (ruleRank > maxRuleRank) maxRuleRank = ruleRank;
              signals.add({
                'rule': rule.id,
                'kind': rule.kind,
                'level': rule.level,
                'path': path,
                if (rule.trigger != null) 'trigger': rule.trigger,
              });
              if (rule.trigger != null) triggeredIds.add(rule.trigger!);
            }
          }
        case 'exactPath':
          final pathSet = rule.paths.toSet();
          for (final path in changedPaths) {
            if (pathSet.contains(path)) {
              if (ruleRank > maxRuleRank) maxRuleRank = ruleRank;
              signals.add({
                'rule': rule.id,
                'kind': rule.kind,
                'level': rule.level,
                'path': path,
                if (rule.trigger != null) 'trigger': rule.trigger,
              });
              if (rule.trigger != null) triggeredIds.add(rule.trigger!);
            }
          }
        case 'addedText':
          final literal = rule.literal!;
          for (final entry in addedLinesByPath.entries) {
            if (entry.value.any((line) => line.contains(literal))) {
              if (ruleRank > maxRuleRank) maxRuleRank = ruleRank;
              signals.add({
                'rule': rule.id,
                'kind': rule.kind,
                'level': rule.level,
                'path': entry.key,
                if (rule.trigger != null) 'trigger': rule.trigger,
              });
              if (rule.trigger != null) triggeredIds.add(rule.trigger!);
            }
          }
        case 'pluginBinding':
          for (final entry in addedLinesByPath.entries) {
            if (entry.value.any(_pluginBindingPattern.hasMatch)) {
              if (ruleRank > maxRuleRank) maxRuleRank = ruleRank;
              signals.add({
                'rule': rule.id,
                'kind': rule.kind,
                'level': rule.level,
                'path': entry.key,
                if (rule.trigger != null) 'trigger': rule.trigger,
              });
              if (rule.trigger != null) triggeredIds.add(rule.trigger!);
            }
          }
      }
    }

    for (final opaque in opaqueChanges) {
      if (highestRank > maxRuleRank) {
        maxRuleRank = highestRank;
      }
      signals.add({
        'kind': opaque.kind,
        'path': opaque.path,
        if (highestLevel != null) 'level': highestLevel.id,
      });
    }

    final treeDigest = sha256
        .convert(utf8.encode(jsonEncode(manifestEntries)))
        .toString();
    final candidateTreeDigest = _reviewedTreeDigestFromMap(candTree);

    return (
      result: TreeComparisonResult(
        base: base,
        candidate: candidate,
        changedLines: countedChangedLines,
        rawChangedLines: rawChangedLines,
        diffLines: List<DiffLineEntry>.unmodifiable(diffLines),
        changedPaths: List<String>.unmodifiable(changedPaths),
        opaqueChanges: List<({String path, String kind})>.unmodifiable(
          opaqueChanges,
        ),
        eofChanges: List<({String path, String kind})>.unmodifiable(eofChanges),
        signals: List<Fields>.unmodifiable(signals),
        triggeredIds: Set<String>.unmodifiable(triggeredIds),
        maxRuleRank: maxRuleRank,
        treeDigest: treeDigest,
        candidateTreeDigest: candidateTreeDigest,
      ),
      error: null,
    );
  } on FormatException catch (error) {
    return (
      result: null,
      error: fail(
        'code_review.git_error',
        error.message,
        'Ensure the base and candidate commits exist in the repository.',
      ),
    );
  }
}

/// Compares cumulative and round scopes for code review submission, verifying
/// stable exact HEAD and cumulative base ancestry.
Future<
  ({
    TreeComparisonResult? cumulative,
    String? roundBase,
    String? roundTreeDigest,
    Diagnostic? error,
  })
>
compareSubmission({
  required ComparisonSource comparison,
  required Workflow workflow,
  required String id,
  required String base,
  required String candidate,
  String? lastReviewedCandidate,
  List<RaiseRuleSpec>? raiseRules,
  Map<String, int>? levelRanks,
  Set<String> sizeExcludedPaths = const {},
}) async {
  final cachedTrees = <String, Map<String, TreeEntry>>{};
  final cmp = await _compareCodeTrees(
    comparison: comparison,
    workflow: workflow,
    id: id,
    base: base,
    candidate: candidate,
    raiseRules: raiseRules,
    levelRanks: levelRanks,
    sizeExcludedPaths: sizeExcludedPaths,
    verifyHead: true,
    cachedTrees: cachedTrees,
  );
  if (cmp.error != null) {
    return (
      cumulative: null,
      roundBase: null,
      roundTreeDigest: null,
      error: cmp.error,
    );
  }
  final cumulative = cmp.result!;
  final roundBase = lastReviewedCandidate ?? base;
  if (roundBase == base) {
    return (
      cumulative: cumulative,
      roundBase: roundBase,
      roundTreeDigest: cumulative.treeDigest,
      error: null,
    );
  }
  final roundCmp = await _compareCodeTrees(
    comparison: comparison,
    workflow: workflow,
    id: id,
    base: roundBase,
    candidate: candidate,
    verifyHead: false,
    cachedTrees: cachedTrees,
  );
  if (roundCmp.error != null) {
    return (
      cumulative: null,
      roundBase: null,
      roundTreeDigest: null,
      error: roundCmp.error,
    );
  }
  return (
    cumulative: cumulative,
    roundBase: roundBase,
    roundTreeDigest: roundCmp.result!.treeDigest,
    error: null,
  );
}

/// Reconstructs and verifies the pinned round comparison for a role packet
/// without reading live HEAD.
Future<({TreeComparisonResult? result, Diagnostic? error})> comparePinnedRound({
  required ComparisonSource comparison,
  required Workflow workflow,
  required String id,
  required Fields submission,
}) async {
  final base = submission['base'];
  final candidate = submission['candidate'];
  if (base is! String || candidate is! String) {
    return (
      result: null,
      error: Diagnostic(
        location: id,
        rule: 'code_review.invalid_submission',
        reason: 'Submission for "$id" is missing base or candidate.',
        repair: 'Ensure the pinned submission includes base and candidate.',
      ),
    );
  }
  final rawRoundBase = submission['roundBase'];
  if (submission.containsKey('roundBase') && rawRoundBase is! String) {
    return (
      result: null,
      error: Diagnostic(
        location: id,
        rule: 'code_review.invalid_submission',
        reason: 'Submission for "$id" has non-string roundBase.',
        repair:
            'Restore a valid string roundBase or omit it for legacy records.',
      ),
    );
  }
  final rawRoundDigest = submission['roundTreeDigest'];
  if (submission.containsKey('roundTreeDigest') && rawRoundDigest is! String) {
    return (
      result: null,
      error: Diagnostic(
        location: id,
        rule: 'code_review.invalid_submission',
        reason: 'Submission for "$id" has non-string roundTreeDigest.',
        repair: 'Restore a valid string roundTreeDigest or omit it for legacy records.',
      ),
    );
  }
  final rawTreeDigest = submission['treeDigest'];
  if (submission.containsKey('treeDigest') && rawTreeDigest is! String) {
    return (
      result: null,
      error: Diagnostic(
        location: id,
        rule: 'code_review.invalid_submission',
        reason: 'Submission for "$id" has non-string treeDigest.',
        repair: 'Restore a valid string treeDigest.',
      ),
    );
  }
  final roundBase = (rawRoundBase as String?) ?? base;
  final expectedRoundDigest =
      (rawRoundDigest as String?) ?? (rawTreeDigest as String?);

  final cmp = await _compareCodeTrees(
    comparison: comparison,
    workflow: workflow,
    id: id,
    base: roundBase,
    candidate: candidate,
    verifyHead: false,
  );
  if (cmp.error != null) {
    return (result: null, error: cmp.error);
  }
  final diffResult = cmp.result!;
  if (expectedRoundDigest != null &&
      diffResult.treeDigest != expectedRoundDigest) {
    return (
      result: null,
      error: Diagnostic(
        location: id,
        rule: 'code_review.digest_mismatch',
        reason:
            'Reconstructed Git diff digest "${diffResult.treeDigest}" does not match pinned submission "$expectedRoundDigest".',
        repair:
            'Ensure the repository contains the exact committed objects for "$roundBase" and "$candidate".',
      ),
    );
  }
  return (result: diffResult, error: null);
}

/// Null for an invalid citation, otherwise whether it changed this round.
typedef CitationLookup = bool? Function(
  String path,
  String kind,
  String side,
  int line,
);

/// Result of checking a single citation against the verdict comparison scope.
typedef CitationCheck = ({
  bool? inChangedScope,
  String? reason,
  String? repair,
});

/// Evaluates a single citation, returning either `inChangedScope` or the
/// rejection reason and repair when invalid.
typedef DetailedCitationLookup = CitationCheck Function(
  String path,
  String kind,
  String side,
  int line,
);

Future<({DetailedCitationLookup? lookup, Diagnostic? error})>
verdictCitationsDetailed({
  required ComparisonSource comparison,
  required Workflow workflow,
  required String id,
  required Fields submission,
}) async {
  Diagnostic fail(String rule, String reason, String repair) => Diagnostic(
    location: id,
    field: 'report',
    rule: rule,
    reason: reason,
    repair: repair,
  );

  final base = submission['base'];
  final candidate = submission['candidate'];
  final round = submission['round'];
  if (base is! String || candidate is! String || round is! int || round < 1) {
    return (
      lookup: null,
      error: fail(
        'code_review.invalid_submission',
        'Submission for "$id" is missing base, candidate, or valid round.',
        'Ensure the pinned submission includes base, candidate, and round.',
      ),
    );
  }
  final rawRoundBase = submission['roundBase'];
  if (submission.containsKey('roundBase') && rawRoundBase is! String) {
    return (
      lookup: null,
      error: fail(
        'code_review.invalid_submission',
        'Submission for "$id" has non-string roundBase.',
        'Restore a valid string roundBase or omit it for legacy records.',
      ),
    );
  }
  final roundBase = (rawRoundBase as String?) ?? base;

  final cachedTrees = <String, Map<String, TreeEntry>>{};

  // Verify the current HEAD tree still matches the submitted candidate tree
  // (ignoring excluded store paths); a new committed tree requires withdrawal.
  try {
    final currentHead = await comparison.head();
    if (currentHead != candidate) {
      final same = await _sameReviewedTree(
        comparison,
        candidate,
        currentHead,
        cachedTrees: cachedTrees,
      );
      if (!same) {
        return (
          lookup: null,
          error: fail(
            'code_review.tree_changed',
            'Committed tree at HEAD "$currentHead" differs from submitted candidate "$candidate".',
            'Withdraw and resubmit before recording a verdict.',
          ),
        );
      }
    }
  } on FormatException catch (error) {
    return (
      lookup: null,
      error: fail(
        'code_review.git_error',
        error.message,
        'Ensure the repository HEAD and candidate commits are readable.',
      ),
    );
  }

  final cumCmp = await _compareCodeTrees(
    comparison: comparison,
    workflow: workflow,
    id: id,
    base: base,
    candidate: candidate,
    verifyHead: false,
    cachedTrees: cachedTrees,
  );
  if (cumCmp.error != null) {
    return (lookup: null, error: cumCmp.error);
  }

  final cumulativeCitations = <(String, String, int)>{
    for (final d in cumCmp.result!.diffLines) (d.path, d.side, d.line),
  };
  final validMetadataPaths = <String>{
    for (final e in cumCmp.result!.eofChanges) e.path,
  };

  late final Set<(String, String, int)> validCitations;
  late final Set<(String, String, int)> roundCitations;
  late final Set<String> roundMetadataPaths;

  if (round == 1 || roundBase == base) {
    validCitations = cumulativeCitations;
    roundCitations = cumulativeCitations;
    roundMetadataPaths = validMetadataPaths;
  } else {
    final roundCmp = await _compareCodeTrees(
      comparison: comparison,
      workflow: workflow,
      id: id,
      base: roundBase,
      candidate: candidate,
      verifyHead: false,
      cachedTrees: cachedTrees,
    );
    if (roundCmp.error != null) {
      return (lookup: null, error: roundCmp.error);
    }
    roundCitations = <(String, String, int)>{
      for (final d in roundCmp.result!.diffLines) (d.path, d.side, d.line),
    };
    roundMetadataPaths = <String>{
      for (final e in roundCmp.result!.eofChanges) e.path,
    };
    // In round 2+, restrict old-side citations to the round diff (roundBase ->
    // candidate) so line numbers are unambiguous against the previous review
    // snapshot; allow new-side citations from either cumulative or round diff.
    validCitations = <(String, String, int)>{
      for (final c in cumulativeCitations)
        if (c.$2 == 'new') c,
      ...roundCitations,
    };
    validMetadataPaths.addAll(roundMetadataPaths);
  }

  CitationCheck lookup(String path, String kind, String side, int line) {
    if (kind == 'metadata') {
      if (side != 'new' || line != 1) {
        return (
          inChangedScope: null,
          reason: 'metadata citation must use side "new" and line 1.',
          repair: 'Normalize metadata-unit citations to side "new" and line 1.',
        );
      }
      if (!validMetadataPaths.contains(path)) {
        return (
          inChangedScope: null,
          reason:
              'cites metadata unit "$path", which has no metadata change in the diff.',
          repair: 'Cite a path that has a metadata (EOF newline) change.',
        );
      }
      return (
        inChangedScope: roundMetadataPaths.contains(path),
        reason: null,
        repair: null,
      );
    }
    if (kind == 'content') {
      if (!validCitations.contains((path, side, line))) {
        return (
          inChangedScope: null,
          reason:
              'cites $path ($side:$line), which is not a changed line in the diff.',
          repair: 'Cite an actual changed line from the code review packet.',
        );
      }
      return (
        inChangedScope: roundCitations.contains((path, side, line)),
        reason: null,
        repair: null,
      );
    }
    return (
      inChangedScope: null,
      reason: 'citation unit kind "$kind" must be "content" or "metadata".',
      repair: 'Provide valid unit path and kind.',
    );
  }

  return (lookup: lookup, error: null);
}

Future<({CitationLookup? lookup, Diagnostic? error})> verdictCitations({
  required ComparisonSource comparison,
  required Workflow workflow,
  required String id,
  required Fields submission,
}) async {
  final detailed = await verdictCitationsDetailed(
    comparison: comparison,
    workflow: workflow,
    id: id,
    submission: submission,
  );
  if (detailed.error != null) {
    return (lookup: null, error: detailed.error);
  }
  final check = detailed.lookup!;
  return (
    lookup: (path, kind, side, line) =>
        check(path, kind, side, line).inChangedScope,
    error: null,
  );
}

/// Verifies that live repository HEAD equals [candidate] exactly without
/// reviewed-tree fallback. Errors name [field], and a mismatch uses
/// [mismatchRepair] when given.
Future<Diagnostic?> verifyExactCheckout({
  required ComparisonSource comparison,
  required String id,
  required String candidate,
  String field = 'report',
  String? mismatchRepair,
}) async {
  try {
    final currentHead = await comparison.head();
    if (currentHead != candidate) {
      return Diagnostic(
        location: id,
        field: field,
        rule: 'code_review.head_mismatch',
        reason:
            'Repository HEAD "$currentHead" does not match candidate "$candidate".',
        repair:
            mismatchRepair ??
            'Check out "$candidate" or withdraw and resubmit before accepting.',
      );
    }
    return null;
  } on FormatException catch (error) {
    return Diagnostic(
      location: id,
      field: field,
      rule: 'code_review.git_error',
      reason: error.message,
      repair: 'Ensure repository HEAD is readable and retry.',
    );
  }
}

/// A non-null PR head selects PR merge evidence rather than a direct checkout.
Future<
  ({
    Fields? ancestry,
    String? passTreeDigest,
    String? testedTreeDigest,
    Diagnostic? error,
  })
>
finishEvidence({
  required ComparisonSource comparison,
  required String id,
  required String candidate,
  required String tested,
  String? prHead,
}) async {
  ({
    Fields? ancestry,
    String? passTreeDigest,
    String? testedTreeDigest,
    Diagnostic? error,
  })
  fail(String rule, String reason, String repair) => (
    ancestry: null,
    passTreeDigest: null,
    testedTreeDigest: null,
    error: Diagnostic(
      location: id,
      field: 'report',
      rule: rule,
      reason: reason,
      repair: repair,
    ),
  );

  final cachedTrees = <String, Map<String, TreeEntry>>{};
  final cachedDigests = <String, String>{};
  Future<String> digestOf(String commit) async {
    final hit = cachedDigests[commit];
    if (hit != null) return hit;
    final computed = await _reviewedTreeDigest(
      comparison,
      commit,
      cachedTrees: cachedTrees,
    );
    cachedDigests[commit] = computed;
    return computed;
  }

  try {
    final headBefore = await comparison.head();
    final passTreeDigest = await digestOf(candidate);
    final headDescends = await comparison.isAncestor(candidate, headBefore);
    final checkoutTreeDigest = await digestOf(headBefore);
    if (!headDescends || checkoutTreeDigest != passTreeDigest) {
      return fail(
        'code_review.checkout_mismatch',
        'Repository HEAD "$headBefore" does not match the reviewed tree of "$candidate".',
        'Check out a commit descending from "$candidate" with the same reviewed tree.',
      );
    }

    late final String testedTreeDigest;
    late final Fields ancestryProof;
    if (prHead == null) {
      final testedDescends = await comparison.isAncestor(candidate, tested);
      testedTreeDigest = await digestOf(tested);
      if (!testedDescends || testedTreeDigest != passTreeDigest) {
        return fail(
          'code_review.tested_mismatch',
          'Tested commit "$tested" does not descend from "$candidate" with the same reviewed tree.',
          'Run CI on "$candidate" or a descendant with an identical reviewed tree.',
        );
      }
      ancestryProof = <String, Object?>{
        'checkedHead': headBefore,
        'headDescendsFromCandidate': true,
        'testedDescendsFromCandidate': true,
      };
    } else {
      if (tested == prHead || tested == candidate) {
        return fail(
          'code_review.merge_not_distinct',
          'PR merge tested commit "$tested" must be distinct from head "$prHead" and candidate "$candidate".',
          'Record the actual merge commit SHA tested by CI.',
        );
      }
      final prHeadDescends = await comparison.isAncestor(candidate, prHead);
      final prHeadTreeDigest = await digestOf(prHead);
      if (!prHeadDescends || prHeadTreeDigest != passTreeDigest) {
        return fail(
          'code_review.head_mismatch',
          'PR head "$prHead" does not descend from "$candidate" with the same reviewed tree.',
          'Ensure the PR head matches the reviewed tree.',
        );
      }
      final mergeParents = await comparison.parents(tested);
      if (mergeParents.length < 2 || mergeParents[1] != prHead) {
        return fail(
          'code_review.merge_parent_mismatch',
          'PR merge commit "$tested" must be a merge commit whose second parent is "$prHead".',
          'Record the actual PR merge commit with second parent "$prHead".',
        );
      }
      testedTreeDigest = await digestOf(tested);
      if (testedTreeDigest != passTreeDigest) {
        return fail(
          'code_review.merge_tree_mismatch',
          'PR merge commit "$tested" tree differs from the reviewed candidate "$candidate".',
          'Rebase or re-review if the target branch altered the merged tree.',
        );
      }
      ancestryProof = <String, Object?>{
        'checkedHead': headBefore,
        'headDescendsFromCandidate': true,
        'prHeadDescendsFromCandidate': true,
        'mergeSecondParentMatchesHead': true,
        'mergeParents': mergeParents,
      };
    }

    final headAfter = await comparison.head();
    if (headAfter != headBefore) {
      return fail(
        'code_review.head_moved',
        'Repository HEAD moved from "$headBefore" to "$headAfter" during finish verification.',
        'Keep HEAD stable and retry finish.',
      );
    }

    return (
      ancestry: ancestryProof,
      passTreeDigest: passTreeDigest,
      testedTreeDigest: testedTreeDigest,
      error: null,
    );
  } on FormatException catch (error) {
    return fail(
      'code_review.git_error',
      error.message,
      'Ensure all referenced commits exist in the local Git repository.',
    );
  }
}

Future<({bool Function(String path)? preExisting, Diagnostic? error})>
lockBaseline({
  required ComparisonSource comparison,
  required String id,
  required String commit,
}) async {
  final List<String> parents;
  try {
    parents = await comparison.parents(commit);
  } catch (e) {
    return (
      preExisting: null,
      error: Diagnostic(
        location: id,
        field: 'commit',
        rule: 'test_lock.parents_unreadable',
        reason: 'Unable to read parents of commit "$commit": $e',
        repair: 'Ensure commit "$commit" and its parent history are readable.',
      ),
    );
  }
  final lowerPaths = <String>{};
  final lowerDirs = <String>{};
  final seenParents = <String>{};
  for (final parentCommit in parents) {
    if (!seenParents.add(parentCommit)) continue;
    final Map<String, TreeEntry> parentTree;
    try {
      parentTree = await comparison.tree(parentCommit);
    } catch (e) {
      return (
        preExisting: null,
        error: Diagnostic(
          location: id,
          field: 'commit',
          rule: 'test_lock.parent_tree_unreadable',
          reason:
              'Unable to read Git tree for parent commit "$parentCommit" of "$commit": $e',
          repair:
              'Ensure parent commit "$parentCommit" of "$commit" is readable.',
        ),
      );
    }
    for (final existingPath in parentTree.keys) {
      final lower = existingPath.toLowerCase();
      lowerPaths.add(lower);
      var slash = lower.indexOf('/');
      while (slash != -1) {
        lowerDirs.add(lower.substring(0, slash));
        slash = lower.indexOf('/', slash + 1);
      }
    }
  }
  bool preExisting(String path) {
    final lower = path.toLowerCase();
    if (lowerPaths.contains(lower) || lowerDirs.contains(lower)) {
      return true;
    }
    var slash = lower.indexOf('/');
    while (slash != -1) {
      if (lowerPaths.contains(lower.substring(0, slash))) {
        return true;
      }
      slash = lower.indexOf('/', slash + 1);
    }
    return false;
  }

  return (preExisting: preExisting, error: null);
}
