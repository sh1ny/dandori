/// Code review submission, tree comparison, raise rules, reviewer selection,
/// and replay invariants for code-review-enabled workflows.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'checks.dart';
import 'codec.dart';
import 'configuration.dart';
import 'graph.dart';
import 'integrity.dart';
import 'json_strict.dart';
import 'release.dart';
import 'review.dart';
import 'store.dart' show storeDirName, storeLockFileName, storePlansDirName;
import 'test_lock.dart';
import 'triage.dart';
import 'types.dart';
import 'workflow.dart';

const String codeReviewStateKey = 'codeReview';
const int _maxDiffEditDistance = 4000;
const String _excludedPlansPrefix = '$storeDirName/$storePlansDirName/';
const String _excludedLockPath = '$storeDirName/$storeLockFileName';

final RegExp _commitShaPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');
final RegExp _pluginBindingPattern = RegExp(
  r'\bname:\s*[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+',
);

const Set<String> _submitInputKeys = {
  'base',
  'candidate',
  'hits',
  'supplement',
  'choices',
};

const Set<String> _hitKeys = {'id', 'location', 'reason'};
const Set<String> _choiceInputKeys = {'id', 'reason'};
const Set<String> _verdictEnvelopeKeys = {
  'id',
  'revision',
  'submit',
  'round',
  'candidate',
  'reports',
};
const Set<String> _roleReportKeys = {
  'id',
  'revision',
  'submit',
  'round',
  'candidate',
  'reviewer',
  'person',
  'agent',
  'findings',
  'decisions',
};
const Set<String> _codeUnitKeys = {'path', 'kind'};

/// Returns true when [path] is excluded from code-review diff comparisons.
bool isCodeReviewExcludedPath(String path) {
  if (path.startsWith(_excludedPlansPrefix)) return true;
  if (path == _excludedLockPath) return true;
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

/// Replay state tracked per item across code-review events.
class CodeReviewReplayState {
  String? pinnedBase;
  ActorPair? implementer;
  final Set<ActorPair> excluded = <ActorPair>{};
  int pinnedRank = 0;
  final List<Fields> pinnedHits = <Fields>[];
  final Map<String, String> pinnedSupplement = <String, String>{};
  final List<Fields> pinnedReviewers = <Fields>[];
  Fields? pinnedPolicy;
  Fields? latestSubmission;
  int? latestSubmitPosition;
  int? latestPassPosition;
  String? latestPassCandidate;
  String? latestPassTreeDigest;
  String? lastReviewedCandidate;
  final Map<String, List<Fields>> openBlockersByRole = <String, List<Fields>>{};
  int completedRounds = 0;
  int currentRound = 0;
  int batchRound = 0;
  bool hasSubmitted = false;
  bool codeAccepted = false;
}

CodeReviewReplayState _stateFor(Map<String, Object?> state) =>
    state.putIfAbsent(codeReviewStateKey, CodeReviewReplayState.new)
        as CodeReviewReplayState;

CodeReviewReplayState? codeReviewStateOf(GraphSnapshot graph, String id) {
  final replay = graph.replays[id];
  if (replay == null) return null;
  final raw = replay.state[codeReviewStateKey];
  return raw is CodeReviewReplayState ? raw : null;
}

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

/// Runs the read-only Git comparison outside any store lock and verifies that
/// HEAD stayed at [candidate] before and after reading trees/blobs.
Future<({TreeComparisonResult? result, Diagnostic? error})> compareCodeTrees({
  required ComparisonSource comparison,
  required Workflow workflow,
  required String id,
  required String base,
  required String candidate,
  List<RaiseRuleSpec>? raiseRules,
  Map<String, int>? levelRanks,
  Set<String> sizeExcludedPaths = const {},
  bool verifyHead = true,
}) async {
  Diagnostic fail(String rule, String reason, String repair) => Diagnostic(
    location: id,
    field: 'report',
    rule: rule,
    reason: reason,
    repair: repair,
  );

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

    final rawBaseTree = await comparison.tree(base);
    final rawCandTree = await comparison.tree(candidate);

    final baseTree = <String, TreeEntry>{
      for (final e in rawBaseTree.entries)
        if (!isCodeReviewExcludedPath(e.key)) e.key: e.value,
    };
    final candTree = <String, TreeEntry>{
      for (final e in rawCandTree.entries)
        if (!isCodeReviewExcludedPath(e.key)) e.key: e.value,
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

    for (final rule in raiseRules ?? workflow.raiseRules) {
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

/// Computes the task floor rank, task finisher actors, and whether all completed
/// child tasks already provide full-tier design blocks.
({
  int floorRank,
  Set<ActorPair> finishers,
  Set<String> missingFullBlocks,
  DesignProfileSpec? profile,
})
_analyzeCompletedChildTasks(GraphSnapshot graph, String storyId) {
  final workflow = graph.workflow;
  var floorRank = workflow.levels.isEmpty ? 1 : workflow.levels.first.rank;
  final finishers = <ActorPair>{};
  DesignProfileSpec? profile;
  var hasLightTask = false;
  final presentFullBlocks = <String>{};

  for (final childId in graph.childrenByParent[storyId] ?? const <String>[]) {
    final stored = graph.byId[childId];
    if (stored == null) continue;
    final childKind = graph.kindOf(childId);
    final childStatus = graph.statusOf(childId);
    if (childStatus != childKind.doneStatus) continue;

    // Record finisher actor from the latest event that moved the task to done.
    final events = (stored.item.fields['history'] as List).cast<Fields>();
    for (var i = events.length - 1; i >= 0; i--) {
      final ev = events[i];
      if (ev['to'] == childKind.doneStatus) {
        final person = ev['person'];
        final agent = ev['agent'];
        if (person is String) {
          finishers.add(ActorPair(person, agent is String ? agent : null));
        }
        break;
      }
    }

    // Evaluate task triage + rating via evaluateItemTriage.
    final eval = evaluateItemTriage(stored.item, graph.codec);
    if (eval != null) {
      if (eval.effectiveLevel.rank > floorRank) {
        floorRank = eval.effectiveLevel.rank;
      }
      final p = workflow.designProfileById(childKind.designProfile!);
      if (p != null) {
        profile ??= p;
        presentFullBlocks.addAll(eval.requiredBlocks);
        if (eval.tier == p.lightTier) {
          hasLightTask = true;
        }
      }
    }
  }

  final missingFullBlocks = <String>{};
  if (hasLightTask && profile != null) {
    for (final b in profile.fullBlocks) {
      if (!profile.lightBlocks.contains(b) && !presentFullBlocks.contains(b)) {
        missingFullBlocks.add(b);
      }
    }
  }

  return (
    floorRank: floorRank,
    finishers: finishers,
    missingFullBlocks: missingFullBlocks,
    profile: profile,
  );
}

StepSpec? _reviewStepForTransition(
  KindSpec kindSpec,
  TransitionSpec transition,
) {
  final destStatuses = <String>{
    if (transition.to != null) transition.to!,
    for (final e in transition.edges)
      if (e.toStatus != null) e.toStatus!,
  };
  StepSpec? fallback;
  for (final st in destStatuses) {
    final step = kindSpec.stepsByStatus[st];
    if (step == null) continue;
    if (step.roundLimit != null) return step;
    fallback ??= step;
  }
  return fallback;
}

/// Async prepare handler for `submit-code` (runs strictly outside the store lock).
Future<TransitionPrepareResult> prepareCodeReviewSubmitAsync(
  TransitionAsyncPrepareContext ctx,
) async {
  TransitionPrepareResult fail(String rule, String reason, String repair) => (
    eventFields: const {},
    sectionEdits: const {},
    extraResultData: const {},
    diagnostics: [
      Diagnostic(
        location: ctx.id,
        field: 'report',
        rule: rule,
        reason: reason,
        repair: repair,
      ),
    ],
  );

  final comparison = ctx.comparison;
  if (comparison == null) {
    return fail(
      'code_review.no_comparison',
      'No Git comparison source is configured for "${ctx.transition.action}".',
      'Provide a ComparisonSource when loading the workflow.',
    );
  }

  final raw = ctx.rawInput;
  if (raw == null || raw.trim().isEmpty) {
    return fail(
      'code_review.missing_input',
      '"${ctx.transition.action}" requires a JSON submission payload.',
      'Supply --text-file with {"base", "candidate", ...}.',
    );
  }

  final Object? decoded;
  try {
    decoded = strictJsonDecode(raw);
  } on FormatException catch (error) {
    return fail(
      'code_review.invalid_json',
      'Submission JSON is invalid: ${error.message}',
      'Fix the JSON syntax and retry.',
    );
  }
  if (decoded is! Map<String, Object?>) {
    return fail(
      'code_review.invalid_json',
      'Submission payload must be a JSON object.',
      'Pass a JSON object with "base" and "candidate".',
    );
  }
  for (final key in decoded.keys) {
    if (!_submitInputKeys.contains(key)) {
      return fail(
        'code_review.unknown_key',
        'Submission payload contains unsupported key "$key".',
        'Allowed keys are: ${_submitInputKeys.join(', ')}.',
      );
    }
  }

  final base = decoded['base'];
  final candidate = decoded['candidate'];
  if (base is! String || !_commitShaPattern.hasMatch(base)) {
    return fail(
      'code_review.invalid_base',
      'Submission "base" must be a full Git commit SHA.',
      'Pass a 40- or 64-character lowercase hex commit SHA for "base".',
    );
  }
  if (candidate is! String || !_commitShaPattern.hasMatch(candidate)) {
    return fail(
      'code_review.invalid_candidate',
      'Submission "candidate" must be a full Git commit SHA.',
      'Pass a 40- or 64-character lowercase hex commit SHA for "candidate".',
    );
  }

  final workflow = ctx.graph.workflow;
  final kindSpec = ctx.graph.kindOf(ctx.id);
  final reviewStep = _reviewStepForTransition(kindSpec, ctx.transition);
  if (reviewStep == null) {
    return fail(
      'code_review.missing_step',
      'Could not resolve destination review step for "${ctx.transition.action}".',
      'Check the workflow transition definition.',
    );
  }

  final prev = codeReviewStateOf(ctx.graph, ctx.id);

  // Enforce pinned base and active implementer on resubmission.
  if (prev != null && prev.hasSubmitted) {
    if (prev.pinnedBase != null && base != prev.pinnedBase) {
      return fail(
        'code_review.base_changed',
        'Resubmission base "$base" does not match pinned base "${prev.pinnedBase}".',
        'Submit against the pinned base commit "${prev.pinnedBase}".',
      );
    }
    if (prev.implementer != null && ctx.actor != prev.implementer) {
      return fail(
        'code_review.wrong_implementer',
        'Only the active implementer "${prev.implementer!.person}"'
            '${prev.implementer!.agent != null ? ' (${prev.implementer!.agent})' : ''} may resubmit.',
        'Resubmit as the pinned implementer or reassign via the release step.',
      );
    }
  }

  // Validate submitter hits.
  final triggerById = <String, TriageTriggerSpec>{
    for (final t in workflow.triageTriggers) t.id: t,
  };
  final inputHits = <Fields>[];
  final rawHits = decoded['hits'];
  if (rawHits != null) {
    if (rawHits is! List) {
      return fail(
        'code_review.invalid_hits',
        'Submission "hits" must be a list of objects.',
        'Pass a list of {"id", "location", "reason"} entries.',
      );
    }
    for (final item in rawHits) {
      if (item is! Map<String, Object?>) {
        return fail(
          'code_review.invalid_hits',
          'Each entry in "hits" must be an object.',
          'Pass {"id", "location", "reason"} for each hit.',
        );
      }
      for (final k in item.keys) {
        if (!_hitKeys.contains(k)) {
          return fail(
            'code_review.invalid_hits',
            'Unknown key "$k" in hit entry.',
            'Allowed hit keys are: id, location, reason.',
          );
        }
      }
      final hid = item['id'];
      final loc = item['location'];
      final reason = item['reason'];
      if (hid is! String || !triggerById.containsKey(hid)) {
        return fail(
          'code_review.invalid_hits',
          'Hit id "$hid" is not a declared triageTrigger.',
          'Use a declared triage trigger ID.',
        );
      }
      if (loc is! String || loc.trim().isEmpty) {
        return fail(
          'code_review.invalid_hits',
          'Hit "$hid" requires a nonblank "location".',
          'Provide a file:line location for the hit.',
        );
      }
      if (reason is! String || reason.trim().isEmpty) {
        return fail(
          'code_review.invalid_hits',
          'Hit "$hid" requires a nonblank "reason".',
          'Explain why trigger "$hid" applies.',
        );
      }
      inputHits.add({'id': hid, 'location': loc, 'reason': reason});
    }
  }

  // Validate supplement map.
  final inputSupplement = <String, String>{};
  final rawSupplement = decoded['supplement'];
  if (rawSupplement != null) {
    if (rawSupplement is! Map<String, Object?>) {
      return fail(
        'code_review.invalid_supplement',
        'Submission "supplement" must be an object mapping block keys to text.',
        'Pass {"block": "detail"} for each supplemental design block.',
      );
    }
    for (final entry in rawSupplement.entries) {
      if (!designKeyPattern.hasMatch(entry.key)) {
        return fail(
          'code_review.invalid_supplement',
          'Invalid supplement block key "${entry.key}".',
          'Use valid design block keys.',
        );
      }
      if (entry.value is! String || (entry.value as String).trim().isEmpty) {
        return fail(
          'code_review.invalid_supplement',
          'Supplement block "${entry.key}" must be a nonblank string.',
          'Provide nonblank design detail for "${entry.key}".',
        );
      }
      inputSupplement[entry.key] = entry.value as String;
    }
  }

  // Validate choices list.
  final attachedForStep = workflow.reviewersForStep(reviewStep.id);
  final attachedById = <String, ReviewerSpec>{
    for (final r in attachedForStep) r.id: r,
  };
  final inputChoices = <({String id, String reason})>[];
  final rawChoices = decoded['choices'];
  if (rawChoices != null) {
    if (rawChoices is! List) {
      return fail(
        'code_review.invalid_choices',
        'Submission "choices" must be a list of {"id", "reason"} objects.',
        'Pass a list of reviewer choices.',
      );
    }
    final seenChoiceIds = <String>{};
    for (final item in rawChoices) {
      if (item is! Map<String, Object?>) {
        return fail(
          'code_review.invalid_choices',
          'Each choice must be an object.',
          'Pass {"id", "reason"} for each choice.',
        );
      }
      for (final k in item.keys) {
        if (!_choiceInputKeys.contains(k)) {
          return fail(
            'code_review.invalid_choices',
            'Unknown key "$k" in choice entry.',
            'Allowed choice keys are: id, reason.',
          );
        }
      }
      final cid = item['id'];
      final reason = item['reason'];
      if (cid is! String || !attachedById.containsKey(cid)) {
        return fail(
          'code_review.invalid_choices',
          'Choice "$cid" is not a reviewer attached to step "${reviewStep.id}".',
          'Choose from: ${attachedById.keys.join(', ')}.',
        );
      }
      if (!seenChoiceIds.add(cid)) {
        return fail(
          'code_review.invalid_choices',
          'Duplicate choice for reviewer "$cid".',
          'List each chosen reviewer at most once.',
        );
      }
      if (reason is! String || reason.trim().isEmpty) {
        return fail(
          'code_review.invalid_choices',
          'Choice "$cid" requires a nonblank "reason".',
          'Provide a nonblank reason for selecting "$cid".',
        );
      }
      inputChoices.add((id: cid, reason: reason));
    }
    final selectionMode = reviewStep.selection ?? 'default';
    if (selectionMode != 'auto' && inputChoices.isNotEmpty) {
      return fail(
        'code_review.choices_disallowed',
        'Step "${reviewStep.id}" selection mode "$selectionMode" does not accept submitter choices.',
        'Remove "choices" from the submission payload.',
      );
    }
  }

  // Verify locked test manifest before diffing so only verified locked paths
  // can be excluded from size raise rules when declared by the format.
  Fields? testLockProof;
  final sizeExcludedPaths = <String>{};
  if (kindSpec.testLock != null) {
    final lockState = testLockStateOf(ctx.graph, ctx.id);
    if (lockState?.manifest == null ||
        lockState?.manifestPosition == null ||
        lockState?.manifestDigest == null) {
      return fail(
        'test_lock.required',
        '"${kindSpec.name}" "${ctx.id}" must lock tests before submitting code.',
        'Lock the test manifest before running "${ctx.transition.action}".',
      );
    }
    final verified = await verifyLockedTree(
      graph: ctx.graph,
      id: ctx.id,
      comparison: comparison,
      commit: candidate,
      lockState: lockState!,
      requirePendingRemoved: false,
    );
    if (verified.diagnostics.isNotEmpty) {
      return (
        eventFields: const <String, Object?>{},
        sectionEdits: const <String, String>{},
        extraResultData: const <String, Object?>{},
        diagnostics: verified.diagnostics,
      );
    }
    testLockProof = verified.proof;
    if (kindSpec.testLock!.excludeLockedFromSize) {
      final lockedFiles = (lockState.manifest!['files'] as List).cast<Fields>();
      for (final f in lockedFiles) {
        final p = f['path'];
        if (p is String) sizeExcludedPaths.add(p);
      }
    }
  }

  // Run read-only Git comparison outside the store lock using pinned raiseRules
  // and level ranks on resubmission so later workflow patches cannot change
  // in-flight thresholds.
  final activeRaiseRules =
      (prev != null && prev.hasSubmitted && prev.pinnedPolicy != null)
      ? _raiseRulesFromPolicy(prev.pinnedPolicy!)
      : workflow.raiseRules;
  final activeLevelRanks =
      (prev != null && prev.hasSubmitted && prev.pinnedPolicy != null)
      ? _levelRanksFromPolicy(prev.pinnedPolicy!)
      : null;
  final cmp = await compareCodeTrees(
    comparison: comparison,
    workflow: workflow,
    id: ctx.id,
    base: base,
    candidate: candidate,
    raiseRules: activeRaiseRules,
    levelRanks: activeLevelRanks,
    sizeExcludedPaths: sizeExcludedPaths,
  );
  if (cmp.error != null) {
    return (
      eventFields: const <String, Object?>{},
      sectionEdits: const <String, String>{},
      extraResultData: const <String, Object?>{},
      diagnostics: [cmp.error!],
    );
  }
  final diffResult = cmp.result!;

  final roundBase = prev?.lastReviewedCandidate ?? base;
  String roundTreeDigest = diffResult.treeDigest;
  if (roundBase != base) {
    final roundCmp = await compareCodeTrees(
      comparison: comparison,
      workflow: workflow,
      id: ctx.id,
      base: roundBase,
      candidate: candidate,
      verifyHead: false,
    );
    if (roundCmp.error != null) {
      return (
        eventFields: const <String, Object?>{},
        sectionEdits: const <String, String>{},
        extraResultData: const <String, Object?>{},
        diagnostics: [roundCmp.error!],
      );
    }
    roundTreeDigest = roundCmp.result!.treeDigest;
  }

  // Compute rank from completed child tasks, proposal floor, submitter hits,
  // diff signals, and prior pinned rank.
  final taskAnalysis = _analyzeCompletedChildTasks(ctx.graph, ctx.id);
  final proposalFloorRank =
      proposalPolicyStateOf(ctx.graph, ctx.id)?.maxRank ?? 0;
  var effectiveRank = taskAnalysis.floorRank > proposalFloorRank
      ? taskAnalysis.floorRank
      : proposalFloorRank;
  if (diffResult.maxRuleRank > effectiveRank) {
    effectiveRank = diffResult.maxRuleRank;
  }

  final mergedHits = <Fields>[
    if (prev != null) ...prev.pinnedHits,
    ...inputHits,
  ];
  final allTriggerIds = <String>{...diffResult.triggeredIds};
  for (final hit in mergedHits) {
    final hid = hit['id'] as String;
    allTriggerIds.add(hid);
    final trig = triggerById[hid];
    if (trig != null) {
      final r = workflow.levelById(trig.minimumLevel)?.rank;
      if (r != null && r > effectiveRank) effectiveRank = r;
    }
  }
  if (prev != null && prev.pinnedRank > effectiveRank) {
    effectiveRank = prev.pinnedRank;
  }

  // Merge supplement blocks and check if triggered light scope requires missing full blocks.
  final mergedSupplement = <String, String>{
    if (prev != null) ...prev.pinnedSupplement,
    ...inputSupplement,
  };
  if (allTriggerIds.isNotEmpty && taskAnalysis.missingFullBlocks.isNotEmpty) {
    final stillMissing = [
      for (final b in taskAnalysis.missingFullBlocks)
        if (!mergedSupplement.containsKey(b)) b,
    ];
    if (stillMissing.isNotEmpty) {
      return fail(
        'code_review.supplement_required',
        'Triggered scope requires supplemental design blocks: ${stillMissing.join(', ')}.',
        'Include "supplement" with nonblank entries for: ${stillMissing.join(', ')}.',
      );
    }
  }

  // Snapshot policy and normalized skill instructions on first submission;
  // reuse the pinned policy snapshot on resubmissions so later patches cannot
  // alter an in-flight review.
  final bool isFirstSubmission = prev == null || !prev.hasSubmitted;
  final Fields policySnapshot = isFirstSubmission
      ? <String, Object?>{
          'step': reviewStep.id,
          'selection': reviewStep.selection ?? 'default',
          'choices': reviewStep.choices,
          'roundLimit': reviewStep.roundLimit,
          'release': reviewStep.release,
          'levels': <String, int>{
            for (final l in workflow.levels) l.id: l.rank,
          },
          'reviewers': [
            for (final r in attachedForStep)
              <String, Object?>{
                'id': r.id,
                'when': r.attachmentForStep(reviewStep.id)!.when,
                if (r.attachmentForStep(reviewStep.id)!.rank != null)
                  'rank': r.attachmentForStep(reviewStep.id)!.rank,
                'skill': <String, Object?>{
                  'id': workflow.skillById(r.skill)!.id,
                  'version': workflow.skillById(r.skill)!.version,
                  'sha256': workflow.skillById(r.skill)!.sha256,
                  'instructions': workflow.skillById(r.skill)!.instructions!,
                },
              },
          ],
          'raiseRules': [
            for (final rr in workflow.raiseRules)
              <String, Object?>{
                'id': rr.id,
                'kind': rr.kind,
                'level': rr.level,
                if (rr.threshold != null) 'threshold': rr.threshold,
                if (rr.segments.isNotEmpty) 'segments': rr.segments,
                if (rr.paths.isNotEmpty) 'paths': rr.paths,
                if (rr.literal != null) 'literal': rr.literal,
                if (rr.trigger != null) 'trigger': rr.trigger,
              },
          ],
        }
      : prev.pinnedPolicy!;

  // Select reviewers in pinned policy declaration order, preserving earlier
  // reviewers monotonically with carry-over reasons.
  final policyReviewers = (policySnapshot['reviewers'] as List).cast<Fields>();
  final selectionMode = (policySnapshot['selection'] as String?) ?? 'default';
  final policyChoices = ((policySnapshot['choices'] as List?) ?? const [])
      .cast<String>()
      .toSet();
  final inputChoiceReason = <String, String>{
    for (final c in inputChoices) c.id: c.reason,
  };
  final prevById = <String, Fields>{
    if (prev != null)
      for (final pr in prev.pinnedReviewers) pr['id'] as String: pr,
  };

  final roster = <Fields>[];
  final seenInRoster = <String>{};
  for (final prSpec in policyReviewers) {
    final rid = prSpec['id'] as String;
    final when = prSpec['when'] as String;
    final attRank = prSpec['rank'] as int?;
    final currentReasons = <String>[];
    if (when == 'always') {
      currentReasons.add('always');
    } else if (when == 'minimum' &&
        attRank != null &&
        effectiveRank >= attRank) {
      currentReasons.add('rank');
    }
    if (selectionMode == 'explicit' && policyChoices.contains(rid)) {
      currentReasons.add('explicit');
    } else if (selectionMode == 'auto' && inputChoiceReason.containsKey(rid)) {
      currentReasons.add(inputChoiceReason[rid]!);
    }

    final prior = prevById[rid];
    if (currentReasons.isEmpty && prior == null) continue;

    final reasons = <String>[...currentReasons];
    if (prior != null) {
      final priorReasons =
          (prior['reasons'] as List?)?.cast<String>() ??
          [if (prior['reason'] is String) prior['reason'] as String];
      for (final r in priorReasons) {
        if (!reasons.contains(r)) reasons.add(r);
      }
      if (currentReasons.isEmpty && !reasons.contains('carry-over')) {
        reasons.insert(0, 'carry-over');
      }
    }

    final skillSnap = prSpec['skill'] as Fields;
    final skillMeta = <String, Object?>{
      'id': skillSnap['id'],
      'version': skillSnap['version'],
      'sha256': skillSnap['sha256'],
    };
    seenInRoster.add(rid);
    roster.add(<String, Object?>{
      'id': rid,
      'reason': reasons.first,
      'reasons': reasons,
      'skill': skillMeta,
    });
  }
  // Preserve any carried-over reviewer that might not appear in policyReviewers.
  if (prev != null) {
    for (final prior in prev.pinnedReviewers) {
      final rid = prior['id'] as String;
      if (seenInRoster.contains(rid)) continue;
      final priorReasons =
          (prior['reasons'] as List?)?.cast<String>() ??
          [if (prior['reason'] is String) prior['reason'] as String];
      final reasons = <String>[
        if (!priorReasons.contains('carry-over')) 'carry-over',
        ...priorReasons,
      ];
      roster.add(<String, Object?>{
        'id': rid,
        'reason': reasons.first,
        'reasons': reasons,
        'skill': Map<String, Object?>.from(prior['skill'] as Fields),
      });
    }
  }

  // Excluded actors: submitter + all completed task finishers + any prior excluded.
  final excludedSet = <ActorPair>{
    ctx.actor,
    ...taskAnalysis.finishers,
    if (prev != null) ...prev.excluded,
  };
  final excludedList =
      excludedSet
          .map(
            (a) => <String, Object?>{
              'person': a.person,
              if (a.agent != null) 'agent': a.agent,
            },
          )
          .toList()
        ..sort((a, b) {
          final p = (a['person'] as String).compareTo(b['person'] as String);
          if (p != 0) return p;
          return ((a['agent'] as String?) ?? '').compareTo(
            (b['agent'] as String?) ?? '',
          );
        });

  final nextRound = (prev == null || !prev.hasSubmitted)
      ? 1
      : prev.completedRounds + 1;
  final nextBatchRound = (prev == null || !prev.hasSubmitted)
      ? 1
      : (prev.batchRound == 0 ? 1 : prev.batchRound);

  final report = <String, Object?>{
    'base': base,
    'candidate': candidate,
    'treeDigest': diffResult.treeDigest,
    'candidateTreeDigest': diffResult.candidateTreeDigest,
    'roundBase': roundBase,
    'roundTreeDigest': roundTreeDigest,
    'changedLines': diffResult.changedLines,
    'rawChangedLines': diffResult.rawChangedLines,
    'rank': effectiveRank,
    'round': nextRound,
    'batchRound': nextBatchRound,
    'implementer': <String, Object?>{
      'person': ctx.actor.person,
      if (ctx.actor.agent != null) 'agent': ctx.actor.agent,
    },
    'excluded': excludedList,
    'reviewers': roster,
    if (isFirstSubmission) 'policy': policySnapshot,
    if (testLockProof != null) 'testLock': testLockProof,
    if (mergedHits.isNotEmpty) 'hits': mergedHits,
    if (mergedSupplement.isNotEmpty) 'supplement': mergedSupplement,
    if (diffResult.signals.isNotEmpty) 'signals': diffResult.signals,
  };

  return (
    eventFields: <String, Object?>{'report': report},
    sectionEdits: const <String, String>{},
    extraResultData: <String, Object?>{'submission': report},
    diagnostics: const <Diagnostic>[],
  );
}

/// Replay invariant for `submit-code` events.
Diagnostic? replayCodeReviewSubmit(ReplayCheckContext ctx) {
  final report = ctx.event['report'];
  if (report is! Map<String, Object?>) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.missing_report',
      reason: 'submit-code event is missing its structured "report".',
      repair: 'Restore the protected submit-code event.',
    );
  }

  final base = report['base'];
  final candidate = report['candidate'];
  final rank = report['rank'];
  final round = report['round'];
  final batchRound = report['batchRound'];
  final reviewers = report['reviewers'];
  if (base is! String ||
      candidate is! String ||
      rank is! int ||
      round is! int ||
      batchRound is! int ||
      reviewers is! List ||
      reviewers.isEmpty) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.invalid_report',
      reason: 'submit-code report is missing required fields.',
      repair: 'Restore the protected submit-code report.',
    );
  }

  final lockProofErr = replayTestLockProof(
    ctx: ctx,
    rawProof: report['testLock'],
    expectedCommit: candidate,
    requirePendingRemoved: false,
  );
  if (lockProofErr != null) return lockProofErr;

  final st = _stateFor(ctx.state);
  final reviewerIds = <String>{
    for (final r in reviewers)
      if (r is Map<String, Object?> && r['id'] is String) r['id'] as String,
  };
  if (st.hasSubmitted) {
    if (st.implementer != null && ctx.actor != st.implementer) {
      return Diagnostic(
        location: ctx.id,
        field: '${ctx.fieldLabel}.person',
        rule: 'code_review.wrong_implementer',
        reason:
            'submit-code actor does not match active implementer "${st.implementer!.person}".',
        repair:
            'Restore the active implementer or preceding reassign-code event.',
      );
    }
    if (st.pinnedBase != null && base != st.pinnedBase) {
      return Diagnostic(
        location: ctx.id,
        field: '${ctx.fieldLabel}.report.base',
        rule: 'code_review.base_changed',
        reason:
            'submit-code base "$base" differs from pinned "${st.pinnedBase}".',
        repair: 'Restore the pinned base commit.',
      );
    }
    if (rank < st.pinnedRank) {
      return Diagnostic(
        location: ctx.id,
        field: '${ctx.fieldLabel}.report.rank',
        rule: 'code_review.rank_lowered',
        reason: 'submit-code rank $rank lowered pinned rank ${st.pinnedRank}.',
        repair: 'Restore monotonic review rank.',
      );
    }
    for (final prior in st.pinnedReviewers) {
      final pid = prior['id'] as String;
      if (!reviewerIds.contains(pid)) {
        return Diagnostic(
          location: ctx.id,
          field: '${ctx.fieldLabel}.report.reviewers',
          rule: 'code_review.reviewer_dropped',
          reason: 'submit-code dropped previously selected reviewer "$pid".',
          repair:
              'Retain every previously selected reviewer across resubmissions.',
        );
      }
    }
  } else {
    st.pinnedBase = base;
    st.hasSubmitted = true;
    final policy = report['policy'];
    if (policy is Map<String, Object?>) {
      st.pinnedPolicy = policy;
    }
  }

  // Verify the roster satisfies the pinned policy floor for this rank.
  final policy = st.pinnedPolicy;
  if (policy != null && policy['reviewers'] is List) {
    for (final pr in (policy['reviewers'] as List).whereType<Fields>()) {
      final rid = pr['id'];
      final when = pr['when'];
      final attRank = pr['rank'];
      if (rid is! String || when is! String) continue;
      final requiredByFloor =
          when == 'always' ||
          (when == 'minimum' && attRank is int && rank >= attRank);
      if (requiredByFloor && !reviewerIds.contains(rid)) {
        return Diagnostic(
          location: ctx.id,
          field: '${ctx.fieldLabel}.report.reviewers',
          rule: 'code_review.missing_floor_reviewer',
          reason:
              'submit-code roster is missing policy-required reviewer "$rid" for rank $rank.',
          repair:
              'Include every reviewer required by the pinned policy for rank $rank.',
        );
      }
    }
  }

  st.implementer = ctx.actor;
  st.pinnedRank = rank;
  st.currentRound = round;
  st.batchRound = batchRound;
  st.latestSubmission = report;
  st.latestSubmitPosition = ctx.position;

  final excluded = report['excluded'];
  final eventExcluded = <ActorPair>{};
  if (excluded is List) {
    for (final entry in excluded) {
      if (entry is Map<String, Object?> && entry['person'] is String) {
        final pair = ActorPair(
          entry['person'] as String,
          entry['agent'] is String ? entry['agent'] as String : null,
        );
        eventExcluded.add(pair);
        st.excluded.add(pair);
      }
    }
  }
  if (!eventExcluded.contains(ctx.actor)) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report.excluded',
      rule: 'code_review.implementer_not_excluded',
      reason:
          'submit-code excluded set must include the submitter/implementer.',
      repair: 'Include the submitter in the excluded actor list.',
    );
  }

  final hits = report['hits'];
  if (hits is List) {
    st.pinnedHits
      ..clear()
      ..addAll(hits.whereType<Fields>());
  }

  final supplement = report['supplement'];
  if (supplement is Map<String, Object?>) {
    for (final e in supplement.entries) {
      if (e.value is String) st.pinnedSupplement[e.key] = e.value as String;
    }
  }

  st.pinnedReviewers
    ..clear()
    ..addAll(reviewers.whereType<Fields>());

  // Offline check: if this transition declares a needsCodeAcceptance gate edge
  // and the submission reaches the pinned acceptance minimum without prior
  // owner acceptance, the event must route to that gate edge's destination.
  final rawProposalState = ctx.state[proposalPolicyStateKey];
  if (rawProposalState is ProposalPolicyReplayState &&
      rawProposalState.pinnedPolicy != null &&
      !rawProposalState.ownerAccepted &&
      !st.codeAccepted) {
    final minRank = rawProposalState.pinnedPolicy!['acceptanceMinimumRank'];
    if (minRank is int && rank >= minRank) {
      String? expectedHoldStatus;
      for (final edge in ctx.transition.edges) {
        final usesGate = edge.gates.any((gid) {
          final gate = ctx.workflow.gates[gid];
          return gate != null &&
              gate.checks.any((c) => c.name == 'needsCodeAcceptance');
        });
        if (usesGate && edge.toStatus != null) {
          expectedHoldStatus = edge.toStatus;
          break;
        }
      }
      if (expectedHoldStatus != null && ctx.event['to'] != expectedHoldStatus) {
        return Diagnostic(
          location: ctx.id,
          field: '${ctx.fieldLabel}.to',
          rule: 'code_review.acceptance_required',
          reason:
              'submit-code at rank $rank reached acceptance minimum $minRank without prior owner acceptance and must route to "$expectedHoldStatus".',
          repair: 'Hold the raised submission for owner acceptance.',
        );
      }
    }
  }

  return null;
}

/// Generates either the code-review listing (`code-review <id>`) or a
/// role-specific packet (`code-review <id> --reviewer <role>`) by
/// reconstructing the exact diff from [ReadStepContext.comparison] verified
/// against the pinned submission receipt.
Future<ReadStepResult> runCodeReviewPacketReadStep(ReadStepContext ctx) async {
  ReadStepResult fail(String rule, String reason, String repair) => (
    data: null,
    plain: null,
    diagnostics: [
      Diagnostic(location: ctx.id, rule: rule, reason: reason, repair: repair),
    ],
  );

  final graph = ctx.graph;
  final stored = graph.byId[ctx.id];
  if (stored == null) {
    return fail(
      'code_review.missing_item',
      'Item "${ctx.id}" was not found.',
      'Pass a valid item ID.',
    );
  }
  final kindSpec = graph.kindOf(ctx.id);
  final status = graph.statusOf(ctx.id);
  final allowedStatuses = kindSpec.readStepStatuses[ctx.stepName];
  if (allowedStatuses == null || !allowedStatuses.contains(status)) {
    return fail(
      'code_review.unavailable',
      '"${ctx.command}" is not available for "${kindSpec.name}" "${ctx.id}" in status "$status".',
      'Submit the story for code review before requesting a packet.',
    );
  }

  final state = codeReviewStateOf(graph, ctx.id);
  final submission = state?.latestSubmission;
  if (submission == null) {
    return fail(
      'code_review.no_submission',
      'Item "${ctx.id}" has no active code review submission.',
      'Run submit-code before requesting a code review packet.',
    );
  }

  final reviewers = (submission['reviewers'] as List).cast<Fields>();
  final base = submission['base'] as String;
  final candidate = submission['candidate'] as String;
  final roundBase = (submission['roundBase'] as String?) ?? base;
  final expectedRoundDigest =
      (submission['roundTreeDigest'] as String?) ??
      (submission['treeDigest'] as String?);
  final role = ctx.options['reviewer'];

  if (role == null) {
    final payload = <String, Object?>{
      'id': ctx.id,
      'revision': stored.revision,
      'base': base,
      'candidate': candidate,
      'rank': submission['rank'],
      'round': submission['round'],
      'batchRound': submission['batchRound'],
      'reviewers': reviewers,
      if (submission.containsKey('hits')) 'hits': submission['hits'],
      if (submission.containsKey('supplement'))
        'supplement': submission['supplement'],
      if (submission.containsKey('signals')) 'signals': submission['signals'],
    };
    final plain = StringBuffer()
      ..writeln('Code review for ${ctx.id}')
      ..writeln('Revision: ${stored.revision}')
      ..writeln('Candidate: $candidate')
      ..writeln(
        'Rank: ${submission['rank']}  Round: ${submission['round']} (batch ${submission['batchRound']})',
      )
      ..writeln('Reviewers: ${reviewers.map((r) => r['id']).join(', ')}');
    return (
      data: payload,
      plain: plain.toString(),
      diagnostics: const <Diagnostic>[],
    );
  }

  Fields? matchedReviewer;
  for (final r in reviewers) {
    if (r['id'] == role) {
      matchedReviewer = r;
      break;
    }
  }
  if (matchedReviewer == null) {
    return fail(
      'code_review.unknown_reviewer',
      'Reviewer "$role" is not selected for "${ctx.id}".',
      'Choose one of: ${reviewers.map((r) => r['id']).join(', ')}.',
    );
  }

  final pinnedSkill = matchedReviewer['skill'] as Fields;
  final pinnedSkillId = pinnedSkill['id'] as String;
  final pinnedSkillVersion = pinnedSkill['version'] as String?;
  final pinnedSkillSha = pinnedSkill['sha256'] as String;

  // Prefer the instructions snapshotted into the submission's pinned policy so
  // later patches that edit or remove skill text cannot break an in-flight
  // packet; fall back to workflow.skillById for legacy submissions without a
  // policy snapshot.
  String? pinnedInstructions;
  final policy = state!.pinnedPolicy;
  if (policy != null && policy['reviewers'] is List) {
    for (final pr in (policy['reviewers'] as List).whereType<Fields>()) {
      if (pr['id'] == role && pr['skill'] is Map<String, Object?>) {
        final ps = pr['skill'] as Fields;
        if (ps['id'] == pinnedSkillId &&
            ps['sha256'] == pinnedSkillSha &&
            ps['instructions'] is String) {
          pinnedInstructions = ps['instructions'] as String;
        }
        break;
      }
    }
  }

  final installedSkill = graph.workflow.skillById(pinnedSkillId);
  String? skillDriftNote;
  if (pinnedInstructions == null) {
    if (installedSkill == null ||
        installedSkill.instructions == null ||
        installedSkill.sha256 != pinnedSkillSha) {
      return fail(
        'code_review.missing_skill',
        'Pinned skill "$pinnedSkillId" ($pinnedSkillSha) is not available in the loaded workflow.',
        'Restore the pinned skill resource for "$pinnedSkillId".',
      );
    }
    pinnedInstructions = installedSkill.instructions!;
  } else if (installedSkill == null ||
      installedSkill.version != pinnedSkillVersion ||
      installedSkill.sha256 != pinnedSkillSha) {
    skillDriftNote =
        'Serving pinned $pinnedSkillId@$pinnedSkillVersion ($pinnedSkillSha); '
        'installed workflow copy differs.';
  }

  final comparison = ctx.comparison;
  if (comparison == null) {
    return fail(
      'code_review.no_comparison',
      'No Git comparison source is configured to reconstruct the diff for "${ctx.id}".',
      'Provide a ComparisonSource when loading the workflow.',
    );
  }

  final cmp = await compareCodeTrees(
    comparison: comparison,
    workflow: graph.workflow,
    id: ctx.id,
    base: roundBase,
    candidate: candidate,
    verifyHead: false,
  );
  if (cmp.error != null) {
    return (data: null, plain: null, diagnostics: [cmp.error!]);
  }
  final diffResult = cmp.result!;
  if (expectedRoundDigest != null &&
      diffResult.treeDigest != expectedRoundDigest) {
    return fail(
      'code_review.digest_mismatch',
      'Reconstructed Git diff digest "${diffResult.treeDigest}" does not match pinned submission "$expectedRoundDigest".',
      'Ensure the repository contains the exact committed objects for "$roundBase" and "$candidate".',
    );
  }

  // Locate root plan's riskBar section and story's criteria/description sections
  // strictly via workflow declarations (never hardcoded section names).
  String? planRiskBar;
  String? cursorId = ctx.id;
  while (cursorId != null) {
    final cur = graph.byId[cursorId];
    if (cur == null) break;
    final curKind = graph.kindOf(cursorId);
    if (curKind.isRoot) {
      final riskSec = curKind.sectionByRole('riskBar');
      if (riskSec != null) {
        planRiskBar = cur.item.sections[riskSec.name];
      }
      break;
    }
    cursorId = cur.item.fields['parent'] as String?;
  }
  final criteriaSec = kindSpec.sectionByRole('criteria');
  final storyAcceptance = criteriaSec == null
      ? null
      : stored.item.sections[criteriaSec.name];
  final descSecName = kindSpec.descriptionSection;
  final storyScenario = descSecName == null
      ? null
      : stored.item.sections[descSecName];

  final diffRows = <Fields>[
    for (final d in diffResult.diffLines)
      {'path': d.path, 'side': d.side, 'line': d.line, 'text': d.text},
  ];
  final pendingFindings = state.openBlockersByRole[role] ?? const <Fields>[];
  final reviewerReasons =
      (matchedReviewer['reasons'] as List?)?.cast<String>() ??
      [
        if (matchedReviewer['reason'] is String)
          matchedReviewer['reason'] as String,
      ];
  final contextBlock = <String, Object?>{
    if (storyScenario != null) 'scenario': storyScenario,
    if (storyAcceptance != null) 'acceptance': storyAcceptance,
    if (planRiskBar != null) 'riskBar': planRiskBar,
    if (submission.containsKey('hits')) 'hits': submission['hits'],
    if (submission.containsKey('supplement'))
      'supplement': submission['supplement'],
  };
  final corrections = await buildCorrectionContext(
    graph: graph,
    id: ctx.id,
    comparison: comparison,
  );
  if (corrections.error != null) {
    return (data: null, plain: null, diagnostics: [corrections.error!]);
  }
  final lockManifest = testLockStateOf(graph, ctx.id)?.manifest;

  final payload = <String, Object?>{
    'id': ctx.id,
    'revision': stored.revision,
    'submit': state.latestSubmitPosition,
    'reviewer': role,
    'reasons': reviewerReasons,
    'base': base,
    'candidate': candidate,
    'comparison': <String, Object?>{
      'base': roundBase,
      'candidate': candidate,
      'cumulativeBase': base,
    },
    'subjectNotice':
        'Committed code only; working tree and untracked files are excluded.',
    'rank': submission['rank'],
    'round': submission['round'],
    'batchRound': submission['batchRound'],
    'skill': pinnedSkill,
    'instructions': pinnedInstructions,
    if (skillDriftNote != null) 'note': skillDriftNote,
    'context': contextBlock,
    'diff': diffRows,
    if (pendingFindings.isNotEmpty) 'findings': pendingFindings,
    if (diffResult.opaqueChanges.isNotEmpty)
      'opaque': [
        for (final o in diffResult.opaqueChanges)
          {'path': o.path, 'kind': o.kind},
      ],
    if (diffResult.eofChanges.isNotEmpty)
      'eofChanges': [
        for (final e in diffResult.eofChanges) {'path': e.path, 'kind': e.kind},
      ],
    if (submission.containsKey('hits')) 'hits': submission['hits'],
    if (submission.containsKey('supplement'))
      'supplement': submission['supplement'],
    if (submission.containsKey('signals')) 'signals': submission['signals'],
    if (lockManifest != null)
      'testLock': <String, Object?>{
        'manifest': lockManifest,
        if (submission.containsKey('testLock')) 'proof': submission['testLock'],
        if (corrections.grants.isNotEmpty) 'grants': corrections.grants,
      },
  };

  final plain = StringBuffer()
    ..writeln('Code review packet for ${ctx.id} ($role)')
    ..writeln('Revision: ${stored.revision}')
    ..writeln('Candidate: $candidate')
    ..writeln(
      'Round: ${submission['round']} (batch ${submission['batchRound']})',
    )
    ..writeln('Skill: $pinnedSkillId@${pinnedSkill['version']}')
    ..writeln('Changed lines: ${diffRows.length}');
  if (lockManifest != null) {
    final lockedFiles = (lockManifest['files'] as List).cast<Fields>();
    if (lockedFiles.isEmpty) {
      plain.writeln('Locked tests: none (reason: ${lockManifest['reason']})');
    } else {
      plain.writeln(
        'Locked tests (${lockedFiles.length}): ${lockedFiles.map((f) => f['path']).join(', ')}',
      );
    }
    if (corrections.grants.isNotEmpty) {
      plain.writeln(
        'Approved test corrections (${corrections.grants.length}):',
      );
      for (final g in corrections.grants) {
        plain.writeln(
          '- ${g['path']} (event ${g['position']}): ${g['reason']}',
        );
      }
    }
  }
  return (
    data: payload,
    plain: plain.toString(),
    diagnostics: const <Diagnostic>[],
  );
}

/// Async prepare handler for `pass-code` and `request-code` (runs strictly
/// outside the store lock).
Future<TransitionPrepareResult> prepareCodeReviewVerdictAsync(
  TransitionAsyncPrepareContext ctx,
) async {
  TransitionPrepareResult fail(String rule, String reason, String repair) => (
    eventFields: const <String, Object?>{},
    sectionEdits: const <String, String>{},
    extraResultData: const <String, Object?>{},
    diagnostics: [
      Diagnostic(
        location: ctx.id,
        field: 'report',
        rule: rule,
        reason: reason,
        repair: repair,
      ),
    ],
  );

  final comparison = ctx.comparison;
  if (comparison == null) {
    return fail(
      'code_review.no_comparison',
      'No Git comparison source is configured for "${ctx.transition.action}".',
      'Provide a ComparisonSource when loading the workflow.',
    );
  }

  final state = codeReviewStateOf(ctx.graph, ctx.id);
  final submission = state?.latestSubmission;
  if (state == null ||
      submission == null ||
      state.latestSubmitPosition == null) {
    return fail(
      'code_review.no_submission',
      'Item "${ctx.id}" has no active code review submission.',
      'Submit code before recording a verdict.',
    );
  }

  if (state.excluded.contains(ctx.actor)) {
    return fail(
      'code_review.excluded_actor',
      'Actor "${ctx.actor.person}"${ctx.actor.agent != null ? ' (${ctx.actor.agent})' : ''} is excluded from reviewing "${ctx.id}".',
      'Run the verdict as an independent reviewer.',
    );
  }

  final raw = ctx.rawInput;
  if (raw == null || raw.trim().isEmpty) {
    return fail(
      'code_review.missing_input',
      '"${ctx.transition.action}" requires a JSON verdict envelope.',
      'Supply --text-file with the review envelope JSON.',
    );
  }

  final Object? decoded;
  try {
    decoded = strictJsonDecode(raw);
  } on FormatException catch (error) {
    return fail(
      'code_review.invalid_json',
      'Verdict JSON is invalid: ${error.message}',
      'Fix the JSON syntax and retry.',
    );
  }
  if (decoded is! Map<String, Object?>) {
    return fail(
      'code_review.invalid_json',
      'Verdict envelope must be a JSON object.',
      'Pass a JSON object with id, revision, submit, round, candidate, and reports.',
    );
  }
  for (final key in decoded.keys) {
    if (!_verdictEnvelopeKeys.contains(key)) {
      return fail(
        'code_review.unknown_key',
        'Verdict envelope contains unsupported key "$key".',
        'Allowed keys are: ${_verdictEnvelopeKeys.join(', ')}.',
      );
    }
  }
  for (final key in _verdictEnvelopeKeys) {
    if (!decoded.containsKey(key)) {
      return fail(
        'code_review.missing_key',
        'Verdict envelope is missing required key "$key".',
        'Include "$key" in the verdict envelope.',
      );
    }
  }

  final stored = ctx.graph.byId[ctx.id]!;
  final expectedSubmit = state.latestSubmitPosition!;
  final expectedRound = state.currentRound;
  final expectedCandidate = submission['candidate'] as String;
  final base = submission['base'] as String;
  final roundBase = (submission['roundBase'] as String?) ?? base;

  if (decoded['id'] != ctx.id ||
      decoded['revision'] != stored.revision ||
      decoded['submit'] != expectedSubmit ||
      decoded['round'] != expectedRound ||
      decoded['candidate'] != expectedCandidate) {
    return fail(
      'code_review.envelope_mismatch',
      'Verdict envelope identity does not match the active submission.',
      'Use id=${ctx.id}, revision=${stored.revision}, submit=$expectedSubmit, round=$expectedRound, candidate=$expectedCandidate.',
    );
  }

  final rawReports = decoded['reports'];
  if (rawReports is! List || rawReports.isEmpty) {
    return fail(
      'code_review.invalid_reports',
      'Verdict envelope "reports" must be a non-empty list.',
      'Include one report per selected reviewer.',
    );
  }

  final expectedReviewers = (submission['reviewers'] as List).cast<Fields>();
  final expectedReviewerById = <String, Fields>{
    for (final r in expectedReviewers) r['id'] as String: r,
  };

  // Verify the current HEAD tree still matches the submitted candidate tree
  // (ignoring excluded store paths); a new committed tree requires withdrawal.
  try {
    final currentHead = await comparison.head();
    if (currentHead != expectedCandidate) {
      final same = await _sameReviewedTree(
        comparison,
        expectedCandidate,
        currentHead,
      );
      if (!same) {
        return fail(
          'code_review.tree_changed',
          'Committed tree at HEAD "$currentHead" differs from submitted candidate "$expectedCandidate".',
          'Withdraw and resubmit before recording a verdict.',
        );
      }
    }
  } on FormatException catch (error) {
    return fail(
      'code_review.git_error',
      error.message,
      'Ensure the repository HEAD and candidate commits are readable.',
    );
  }

  // Reconstruct valid citations from cumulative diff (and round diff if different).
  final cumCmp = await compareCodeTrees(
    comparison: comparison,
    workflow: ctx.graph.workflow,
    id: ctx.id,
    base: base,
    candidate: expectedCandidate,
    verifyHead: false,
  );
  if (cumCmp.error != null) {
    return (
      eventFields: const <String, Object?>{},
      sectionEdits: const <String, String>{},
      extraResultData: const <String, Object?>{},
      diagnostics: [cumCmp.error!],
    );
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
  if (expectedRound == 1) {
    validCitations = cumulativeCitations;
    roundCitations = cumulativeCitations;
    roundMetadataPaths = validMetadataPaths;
  } else {
    final roundCmp = await compareCodeTrees(
      comparison: comparison,
      workflow: ctx.graph.workflow,
      id: ctx.id,
      base: roundBase,
      candidate: expectedCandidate,
      verifyHead: false,
    );
    if (roundCmp.error != null) {
      return (
        eventFields: const <String, Object?>{},
        sectionEdits: const <String, String>{},
        extraResultData: const <String, Object?>{},
        diagnostics: [roundCmp.error!],
      );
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

  final seenRoles = <String>{};
  final reportsByRole = <String, Fields>{};
  final adviceLines = <String>[];
  var remainingOpenBlockers = 0;
  var leadParticipated = false;

  for (final rawReport in rawReports) {
    if (rawReport is! Map<String, Object?>) {
      return fail(
        'code_review.invalid_report',
        'Each entry in "reports" must be an object.',
        'Provide a structured report object for each selected reviewer.',
      );
    }
    for (final k in rawReport.keys) {
      if (!_roleReportKeys.contains(k)) {
        return fail(
          'code_review.unknown_key',
          'Role report contains unsupported key "$k".',
          'Allowed role report keys are: ${_roleReportKeys.join(', ')}.',
        );
      }
    }
    for (final k in _roleReportKeys) {
      if (k == 'agent') continue; // agent may be null/omitted
      if (!rawReport.containsKey(k)) {
        return fail(
          'code_review.missing_key',
          'Role report is missing required key "$k".',
          'Include "$k" on every role report.',
        );
      }
    }

    final role = rawReport['reviewer'];
    if (role is! String || !expectedReviewerById.containsKey(role)) {
      return fail(
        'code_review.unknown_reviewer',
        'Role report references unselected reviewer "$role".',
        'Submit reports only for: ${expectedReviewerById.keys.join(', ')}.',
      );
    }
    if (!seenRoles.add(role)) {
      return fail(
        'code_review.duplicate_reviewer',
        'Duplicate report for reviewer "$role".',
        'Submit exactly one report per selected reviewer.',
      );
    }

    if (rawReport['id'] != ctx.id ||
        rawReport['revision'] != stored.revision ||
        rawReport['submit'] != expectedSubmit ||
        rawReport['round'] != expectedRound ||
        rawReport['candidate'] != expectedCandidate) {
      return fail(
        'code_review.report_mismatch',
        'Report for "$role" does not match the active submission identity.',
        'Match id, revision, submit, round, and candidate on every report.',
      );
    }

    final person = rawReport['person'];
    final agent = rawReport['agent'];
    if (person is! String || person.trim().isEmpty) {
      return fail(
        'code_review.invalid_actor',
        'Report for "$role" requires a nonblank "person".',
        'Set "person" on the report for "$role".',
      );
    }
    if (agent != null && (agent is! String || agent.trim().isEmpty)) {
      return fail(
        'code_review.invalid_actor',
        'Report for "$role" has invalid "agent".',
        'Provide a nonblank string or omit "agent".',
      );
    }
    final reportActor = ActorPair(person, agent as String?);
    if (state.excluded.contains(reportActor)) {
      return fail(
        'code_review.excluded_actor',
        'Reviewer "$role" actor "$person"${agent != null ? ' ($agent)' : ''} is excluded from reviewing "${ctx.id}".',
        'Use an independent reviewer who did not implement or submit the story.',
      );
    }
    if (reportActor == ctx.actor) {
      leadParticipated = true;
    }

    // Validate findings.
    final rawFindings = rawReport['findings'];
    if (rawFindings is! List) {
      return fail(
        'code_review.invalid_findings',
        'Report for "$role" "findings" must be a list.',
        'Pass a list of findings (empty if none).',
      );
    }
    final normalizedFindings = <Fields>[];
    for (var i = 0; i < rawFindings.length; i++) {
      final f = rawFindings[i];
      final coreCheck = validateReviewFindingCore(
        f,
        label: 'Finding ${i + 1} for "$role"',
        fail: (rule, reason, repair) => Diagnostic(
          location: ctx.id,
          field: 'report',
          rule: rule,
          reason: reason,
          repair: repair,
        ),
        rulePrefix: 'code_review',
      );
      if (coreCheck.diagnostic != null) {
        return (
          eventFields: const <String, Object?>{},
          sectionEdits: const <String, String>{},
          extraResultData: const <String, Object?>{},
          diagnostics: [coreCheck.diagnostic!],
        );
      }
      final core = coreCheck.finding!;
      final severity = core.severity;
      final cls = core.findingClass;
      final likelihood = core.likelihood;
      final trigger = core.trigger;
      final effect = core.effect;
      final side = core.side;
      final line = core.line;
      final unit = core.unit;

      if (unit is! Map<String, Object?>) {
        return fail(
          'code_review.invalid_citation',
          'Finding ${i + 1} for "$role" citation unit must be an object.',
          'Provide {path, kind} for unit.',
        );
      }
      for (final k in unit.keys) {
        if (!_codeUnitKeys.contains(k)) {
          return fail(
            'code_review.invalid_citation',
            'Finding ${i + 1} for "$role" citation unit has unsupported key "$k".',
            'Allowed unit keys are: path, kind.',
          );
        }
      }
      final unitPath = unit['path'];
      final unitKind = unit['kind'];
      if (unitPath is! String ||
          unitPath.trim().isEmpty ||
          (unitKind != 'content' && unitKind != 'metadata')) {
        return fail(
          'code_review.invalid_citation',
          'Finding ${i + 1} for "$role" citation unit must specify nonblank path and kind "content" or "metadata".',
          'Provide valid unit path and kind.',
        );
      }
      final bool inChangedScope;
      if (unitKind == 'metadata') {
        if (side != 'new' || line != 1) {
          return fail(
            'code_review.invalid_citation',
            'Finding ${i + 1} for "$role" metadata citation must use side "new" and line 1.',
            'Normalize metadata-unit citations to side "new" and line 1.',
          );
        }
        if (!validMetadataPaths.contains(unitPath)) {
          return fail(
            'code_review.invalid_citation',
            'Finding ${i + 1} for "$role" cites metadata unit "$unitPath", which has no metadata change in the diff.',
            'Cite a path that has a metadata (EOF newline) change.',
          );
        }
        inChangedScope = roundMetadataPaths.contains(unitPath);
      } else {
        if (!validCitations.contains((unitPath, side, line))) {
          return fail(
            'code_review.invalid_citation',
            'Finding ${i + 1} for "$role" cites $unitPath ($side:$line), which is not a changed line in the diff.',
            'Cite an actual changed line from the code review packet.',
          );
        }
        inChangedScope = roundCitations.contains((unitPath, side, line));
      }

      final findingId = '$expectedRound.$role.${i + 1}';
      final normalized = <String, Object?>{
        'id': findingId,
        'severity': severity,
        'class': cls,
        'likelihood': likelihood,
        'trigger': trigger,
        'effect': effect,
        'inChangedScope': inChangedScope,
        'at': {
          'side': side,
          'line': line,
          'unit': {'path': unitPath, 'kind': unitKind},
        },
      };
      normalizedFindings.add(normalized);

      if (isBlockingReviewFinding(
        severity: severity,
        findingClass: cls,
        inChangedScope: inChangedScope,
      )) {
        remainingOpenBlockers++;
      } else {
        adviceLines.add(
          '- [$findingId] (${escapeControlChars(severity)}/${escapeControlChars(cls)}) '
          '${escapeControlChars(unitPath)}:$side:$line: '
          '${escapeControlChars(effect)}',
        );
      }
    }

    // Validate decisions against this role's open blockers from prior rounds.
    final rawDecisions = rawReport['decisions'];
    if (rawDecisions is! List) {
      return fail(
        'code_review.invalid_decisions',
        'Report for "$role" "decisions" must be a list.',
        'Pass a list of decisions for open blockers.',
      );
    }
    final roleOpenBlockers = state.openBlockersByRole[role] ?? const <Fields>[];
    final openIdsForRole = <String>{
      for (final b in roleOpenBlockers) b['id'] as String,
    };
    final decidedIds = <String>{};
    final normalizedDecisions = <Fields>[];
    for (final d in rawDecisions) {
      if (d is! Map<String, Object?>) {
        return fail(
          'code_review.invalid_decision',
          'Each decision for "$role" must be an object.',
          'Pass {id, result, reason} for each decision.',
        );
      }
      for (final k in d.keys) {
        if (!reviewDecisionKeys.contains(k)) {
          return fail(
            'code_review.invalid_decision',
            'Decision for "$role" has unsupported key "$k".',
            'Allowed decision keys are: id, result, reason.',
          );
        }
      }
      final did = d['id'];
      final result = d['result'];
      final reason = d['reason'];
      if (did is! String || !openIdsForRole.contains(did)) {
        return fail(
          'code_review.unknown_decision',
          'Decision "$did" on "$role" does not reference an open blocker owned by "$role".',
          'Decide only open blockers belonging to "$role".',
        );
      }
      if (!decidedIds.add(did)) {
        return fail(
          'code_review.duplicate_decision',
          'Duplicate decision for "$did" on "$role".',
          'Provide exactly one decision per open blocker.',
        );
      }
      if (result is! String || !validReviewDecisionResults.contains(result)) {
        return fail(
          'code_review.invalid_decision',
          'Decision "$did" has invalid result "$result".',
          'Use one of: open, resolved, advice.',
        );
      }
      if (reason is! String || reason.trim().isEmpty) {
        return fail(
          'code_review.invalid_decision',
          'Decision "$did" requires a nonblank "reason".',
          'Provide a nonblank reason for the decision.',
        );
      }
      normalizedDecisions.add({'id': did, 'result': result, 'reason': reason});
      if (result == 'open') {
        remainingOpenBlockers++;
      } else if (result == 'advice') {
        adviceLines.add('- [$did] (advice): ${escapeControlChars(reason)}');
      }
    }
    if (decidedIds.length != openIdsForRole.length) {
      final missing = openIdsForRole.difference(decidedIds).toList()..sort();
      return fail(
        'code_review.missing_decisions',
        'Report for "$role" is missing decisions for open blockers: ${missing.join(', ')}.',
        'Decide every open blocker belonging to "$role".',
      );
    }

    final reviewerEntry = expectedReviewerById[role]!;
    reportsByRole[role] = <String, Object?>{
      'reviewer': role,
      'person': person,
      if (agent != null) 'agent': agent,
      'reason': reviewerEntry['reason'],
      'skill': reviewerEntry['skill'],
      'findings': normalizedFindings,
      'decisions': normalizedDecisions,
    };
  }

  if (seenRoles.length != expectedReviewerById.length) {
    final missing = expectedReviewerById.keys
        .where((r) => !seenRoles.contains(r))
        .toList();
    return fail(
      'code_review.missing_reviewers',
      'Verdict envelope is missing reports for: ${missing.join(', ')}.',
      'Include one report for every selected reviewer.',
    );
  }
  if (!leadParticipated) {
    return fail(
      'code_review.lead_not_participant',
      'The lead submitting the verdict must match at least one participating reviewer report.',
      'Run the verdict as one of the participating reviewers.',
    );
  }

  final isPass = ctx.transition.verdictRole == VerdictRole.pass;
  if (isPass && remainingOpenBlockers > 0) {
    return fail(
      'code_review.open_blockers',
      'Cannot pass code review while $remainingOpenBlockers blocking finding(s) remain open.',
      'Request changes when blocking findings remain open.',
    );
  }
  if (!isPass && remainingOpenBlockers == 0) {
    return fail(
      'code_review.no_blockers',
      'Cannot request code changes with no open blocking findings.',
      'Pass code review when no blocking findings remain open.',
    );
  }

  Fields? passTestLockProof;
  final kindSpec = ctx.graph.kindOf(ctx.id);
  if (isPass && kindSpec.testLock != null) {
    final lockState = testLockStateOf(ctx.graph, ctx.id);
    if (lockState?.manifest == null ||
        lockState?.manifestPosition == null ||
        lockState?.manifestDigest == null) {
      return fail(
        'test_lock.required',
        '"${kindSpec.name}" "${ctx.id}" must have a sealed test-lock manifest before passing code review.',
        'Lock tests before submitting and passing code review.',
      );
    }
    final verified = await verifyLockedTree(
      graph: ctx.graph,
      id: ctx.id,
      comparison: comparison,
      commit: expectedCandidate,
      lockState: lockState!,
      requirePendingRemoved: true,
    );
    if (verified.diagnostics.isNotEmpty) {
      return (
        eventFields: const <String, Object?>{},
        sectionEdits: const <String, String>{},
        extraResultData: const <String, Object?>{},
        diagnostics: verified.diagnostics,
      );
    }
    passTestLockProof = verified.proof;
  }

  final orderedReports = <Fields>[
    for (final r in expectedReviewers) reportsByRole[r['id'] as String]!,
  ];
  final storedReport = <String, Object?>{
    'id': ctx.id,
    'revision': stored.revision,
    'submit': expectedSubmit,
    'round': expectedRound,
    'candidate': expectedCandidate,
    'reports': orderedReports,
    if (passTestLockProof != null) 'testLock': passTestLockProof,
  };

  final sectionEdits = <String, String>{};
  final adviceSecName = ctx.transition.adviceSection;
  if (adviceLines.isNotEmpty && adviceSecName != null) {
    final existingNotes = (stored.item.sections[adviceSecName] ?? '')
        .trimRight();
    final block = adviceLines.join('\n');
    sectionEdits[adviceSecName] = existingNotes.isEmpty
        ? block
        : '$existingNotes\n\n$block';
  }

  return (
    eventFields: <String, Object?>{'report': storedReport},
    sectionEdits: sectionEdits,
    extraResultData: <String, Object?>{'verdict': storedReport},
    diagnostics: const <Diagnostic>[],
  );
}

/// Applies normalized role reports without changing the prior replay state.
({
  CodeReviewReplayState? next,
  List<Fields> reports,
  List<String> advice,
  Diagnostic? error,
})
applyCodeReviewVerdict({
  required CodeReviewReplayState prior,
  required List<Fields> reports,
  required ActorPair lead,
  required VerdictRole verdict,
  required int position,
  required bool entersRelease,
  required String id,
  required String field,
}) => throw UnimplementedError();

/// Replay invariant for `pass-code` and `request-code` events.
Diagnostic? replayCodeReviewVerdict(ReplayCheckContext ctx) {
  final report = ctx.event['report'];
  if (report is! Map<String, Object?>) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.missing_report',
      reason: '"${ctx.action}" event is missing its structured "report".',
      repair: 'Restore the protected verdict event.',
    );
  }

  final round = report['round'];
  final candidate = report['candidate'];
  final reports = report['reports'];
  if (round is! int ||
      candidate is! String ||
      reports is! List ||
      reports.isEmpty) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.invalid_report',
      reason:
          '"${ctx.action}" report is missing required round, candidate, or reports.',
      repair: 'Restore the protected verdict report.',
    );
  }

  if (ctx.transition.verdictRole == VerdictRole.pass) {
    final lockProofErr = replayTestLockProof(
      ctx: ctx,
      rawProof: report['testLock'],
      expectedCommit: candidate,
      requirePendingRemoved: true,
    );
    if (lockProofErr != null) return lockProofErr;
  }

  final st = _stateFor(ctx.state);
  st.completedRounds = round;
  st.lastReviewedCandidate = candidate;

  for (final rawRoleReport in reports) {
    if (rawRoleReport is! Map<String, Object?>) continue;
    final role = rawRoleReport['reviewer'];
    if (role is! String) continue;
    final openList = st.openBlockersByRole.putIfAbsent(role, () => <Fields>[]);

    final decisions = rawRoleReport['decisions'];
    if (decisions is List) {
      final closedIds = <String>{};
      for (final d in decisions) {
        if (d is Map<String, Object?>) {
          final id = d['id'];
          final res = d['result'];
          if (id is String && (res == 'resolved' || res == 'advice')) {
            closedIds.add(id);
          }
        }
      }
      openList.removeWhere((b) => closedIds.contains(b['id']));
    }

    final findings = rawRoleReport['findings'];
    if (findings is List) {
      for (final f in findings) {
        if (f is Map<String, Object?>) {
          final severity = f['severity'];
          final cls = f['class'];
          final inChangedScope = f['inChangedScope'] is bool
              ? f['inChangedScope'] as bool
              : (round == 1);
          if (severity is String &&
              cls is String &&
              isBlockingReviewFinding(
                severity: severity,
                findingClass: cls,
                inChangedScope: inChangedScope,
              )) {
            openList.add(f);
          }
        }
      }
    }
  }

  if (ctx.transition.verdictRole == VerdictRole.pass) {
    st.latestPassPosition = ctx.position;
    st.latestPassCandidate = candidate;
    final subDigest = st.latestSubmission?['candidateTreeDigest'];
    st.latestPassTreeDigest = subDigest is String ? subDigest : null;
  } else if (ctx.transition.verdictRole == VerdictRole.request) {
    final releaseStepId = st.pinnedPolicy?['release'];
    final releaseStatus = releaseStepId is String
        ? ctx.workflow.steps[releaseStepId]?.status
        : null;
    if (ctx.event['to'] != releaseStatus) {
      st.batchRound = (st.batchRound == 0 ? 1 : st.batchRound) + 1;
    }
  }

  return null;
}

List<RaiseRuleSpec> _raiseRulesFromPolicy(Fields policy) {
  final raw = policy['raiseRules'];
  if (raw is! List) return const [];
  final rules = <RaiseRuleSpec>[];
  for (final item in raw.whereType<Fields>()) {
    final id = item['id'];
    final kind = item['kind'];
    final level = item['level'];
    if (id is! String || kind is! String || level is! String) continue;
    rules.add(
      RaiseRuleSpec(
        id: id,
        kind: kind,
        level: level,
        threshold: item['threshold'] is int ? item['threshold'] as int : null,
        segments: item['segments'] is List
            ? (item['segments'] as List).cast<String>()
            : const [],
        paths: item['paths'] is List
            ? (item['paths'] as List).cast<String>()
            : const [],
        literal: item['literal'] is String ? item['literal'] as String : null,
        trigger: item['trigger'] is String ? item['trigger'] as String : null,
      ),
    );
  }
  return rules;
}

Map<String, int>? _levelRanksFromPolicy(Fields policy) {
  final raw = policy['levels'];
  if (raw is! Map<String, Object?>) return null;
  final result = <String, int>{};
  for (final e in raw.entries) {
    if (e.value is int) result[e.key] = e.value as int;
  }
  return result.isEmpty ? null : result;
}

/// Gate check for release routing when a review round reaches `roundLimit`.
/// Compares the gated edge's destination step against the pinned release step;
/// refuses if the submission has not pinned `roundLimit` and `release`.
Diagnostic? checkCodeReviewReleaseGate(SnapshotCheckContext ctx) {
  final targetStepId = ctx.edgeDestinationStepId;
  final state = codeReviewStateOf(ctx.graph, ctx.id);
  final policy = state?.pinnedPolicy;
  final limit = policy?['roundLimit'] as int?;
  final configuredRelease = policy?['release'] as String?;
  final batchRound = state?.batchRound ?? 1;
  if (targetStepId != null &&
      limit != null &&
      configuredRelease != null &&
      batchRound >= limit &&
      configuredRelease == targetStepId) {
    return null;
  }
  return Diagnostic(
    location: ctx.id,
    rule: 'code_review.release_not_reached',
    reason:
        'Batch round $batchRound has not reached pinned release target "$targetStepId" (pinned limit $limit, pinned release "$configuredRelease").',
    repair: 'Continue fixing until the pinned round limit is reached.',
  );
}

const Set<String> _reassignInputKeys = {'person', 'agent'};

/// Synchronous prepare handler for `reassign-code`.
TransitionPrepareResult prepareCodeReviewReassign(
  TransitionPrepareContext ctx,
) {
  TransitionPrepareResult fail(String rule, String reason, String repair) => (
    eventFields: const <String, Object?>{},
    sectionEdits: const <String, String>{},
    extraResultData: const <String, Object?>{},
    diagnostics: [
      Diagnostic(
        location: ctx.id,
        field: 'report',
        rule: rule,
        reason: reason,
        repair: repair,
      ),
    ],
  );

  final state = codeReviewStateOf(ctx.graph, ctx.id);
  if (state == null || !state.hasSubmitted) {
    return fail(
      'code_review.no_submission',
      'Item "${ctx.id}" has no prior code review submission to reassign.',
      'Submit code before reassigning.',
    );
  }

  final raw = ctx.rawInput;
  if (raw == null || raw.trim().isEmpty) {
    return fail(
      'code_review.missing_input',
      'reassign-code requires a JSON payload specifying the replacement implementer.',
      'Pass --text-file with {"person": "...", "agent": "..."}.',
    );
  }
  final Object? decoded;
  try {
    decoded = strictJsonDecode(raw);
  } on FormatException catch (error) {
    return fail(
      'code_review.invalid_json',
      'Reassign JSON is invalid: ${error.message}',
      'Fix the JSON syntax and retry.',
    );
  }
  if (decoded is! Map<String, Object?>) {
    return fail(
      'code_review.invalid_json',
      'Reassign payload must be a JSON object.',
      'Pass {"person": "...", "agent": "..."}.',
    );
  }
  for (final k in decoded.keys) {
    if (!_reassignInputKeys.contains(k)) {
      return fail(
        'code_review.unknown_key',
        'Reassign payload contains unsupported key "$k".',
        'Allowed keys are: person, agent.',
      );
    }
  }
  final person = decoded['person'];
  final agent = decoded['agent'];
  if (person is! String || person.trim().isEmpty) {
    return fail(
      'code_review.invalid_actor',
      'Reassign payload requires a nonblank "person".',
      'Provide a nonblank "person" for the new implementer.',
    );
  }
  if (agent != null && (agent is! String || agent.trim().isEmpty)) {
    return fail(
      'code_review.invalid_actor',
      'Reassign payload "agent" must be a nonblank string when provided.',
      'Provide a nonblank "agent" or omit it.',
    );
  }
  final replacement = ActorPair(person, agent as String?);
  if (state.implementer != null && replacement == state.implementer) {
    return fail(
      'code_review.same_implementer',
      'Replacement implementer must differ from the current implementer.',
      'Assign a different person or agent to take over.',
    );
  }

  final report = <String, Object?>{
    'person': person,
    if (agent != null) 'agent': agent,
  };
  return (
    eventFields: <String, Object?>{'report': report},
    sectionEdits: const <String, String>{},
    extraResultData: <String, Object?>{'implementer': report},
    diagnostics: const <Diagnostic>[],
  );
}

/// Replay invariant for `reassign-code`.
Diagnostic? replayCodeReviewReassign(ReplayCheckContext ctx) {
  final report = ctx.event['report'];
  if (report is! Map<String, Object?>) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.missing_report',
      reason:
          'reassign-code event is missing its replacement implementer report.',
      repair: 'Restore the protected reassign-code report.',
    );
  }
  final person = report['person'];
  final agent = report['agent'];
  if (person is! String ||
      person.trim().isEmpty ||
      (agent != null && (agent is! String || agent.trim().isEmpty))) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.invalid_report',
      reason: 'reassign-code report has invalid implementer identity.',
      repair: 'Restore a valid replacement implementer.',
    );
  }
  final st = _stateFor(ctx.state);
  final replacement = ActorPair(person, agent as String?);
  if (st.implementer != null && replacement == st.implementer) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.same_implementer',
      reason: 'reassign-code did not change the implementer.',
      repair: 'Assign a different implementer on handoff.',
    );
  }
  st.implementer = replacement;
  st.batchRound = 1;
  return null;
}

/// Replay invariant for `authorize-code`: resets batchRound without swapping
/// the active implementer.
Diagnostic? replayCodeReviewAuthorize(ReplayCheckContext ctx) {
  final st = _stateFor(ctx.state);
  st.batchRound = 1;
  return null;
}

/// Replay invariant for `revise-code`: increments batchRound when returning to
/// the non-release step so subsequent rounds count against the batch limit.
Diagnostic? replayCodeReviewRevise(ReplayCheckContext ctx) {
  final st = _stateFor(ctx.state);
  st.latestPassPosition = null;
  st.latestPassCandidate = null;
  st.latestPassTreeDigest = null;
  final releaseStepId = st.pinnedPolicy?['release'];
  final releaseStatus = releaseStepId is String
      ? ctx.workflow.steps[releaseStepId]?.status
      : null;
  if (ctx.event['to'] != releaseStatus) {
    st.batchRound = (st.batchRound == 0 ? 1 : st.batchRound) + 1;
  }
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
  String commit,
) async {
  final raw = await comparison.tree(commit);
  final filtered = <String, TreeEntry>{
    for (final e in raw.entries)
      if (!isCodeReviewExcludedPath(e.key)) e.key: e.value,
  };
  return _reviewedTreeDigestFromMap(filtered);
}

Future<bool> _sameReviewedTree(
  ComparisonSource comparison,
  String commitA,
  String commitB,
) async {
  if (commitA == commitB) return true;
  final a = await _reviewedTreeDigest(comparison, commitA);
  final b = await _reviewedTreeDigest(comparison, commitB);
  return a == b;
}

const Set<String> _finishDirectKeys = {
  'pass',
  'candidate',
  'url',
  'runId',
  'attempt',
  'checkout',
  'tested',
  'conclusion',
};

const Set<String> _finishPrMergeKeys = {..._finishDirectKeys, 'pr', 'head'};

bool _isValidCiUrl(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null) return false;
  if (uri.scheme != 'https') return false;
  if (uri.host.isEmpty) return false;
  if (uri.userInfo.isNotEmpty) return false;
  if (uri.path.isEmpty || uri.path == '/') return false;
  return true;
}

/// Async prepare handler for closing a code-reviewed story with verified CI
/// evidence (runs strictly outside the store lock).
Future<TransitionPrepareResult> prepareCodeReviewFinishAsync(
  TransitionAsyncPrepareContext ctx,
) async {
  TransitionPrepareResult fail(String rule, String reason, String repair) => (
    eventFields: const <String, Object?>{},
    sectionEdits: const <String, String>{},
    extraResultData: const <String, Object?>{},
    diagnostics: [
      Diagnostic(
        location: ctx.id,
        field: 'report',
        rule: rule,
        reason: reason,
        repair: repair,
      ),
    ],
  );

  final comparison = ctx.comparison;
  if (comparison == null) {
    return fail(
      'code_review.no_comparison',
      'No Git comparison source is configured for "${ctx.transition.action}".',
      'Provide a ComparisonSource when loading the workflow.',
    );
  }

  final state = codeReviewStateOf(ctx.graph, ctx.id);
  final latestPass = state?.latestPassPosition;
  final latestCandidate = state?.latestPassCandidate;
  if (state == null || latestPass == null || latestCandidate == null) {
    return fail(
      'code_review.no_pass',
      'Item "${ctx.id}" has no active passing code review to finish.',
      'Pass code review before finishing the story.',
    );
  }

  final raw = ctx.rawInput;
  if (raw == null || raw.trim().isEmpty) {
    return fail(
      'code_review.missing_input',
      '"${ctx.transition.action}" requires CI evidence JSON via --text-file.',
      'Provide verified CI evidence JSON.',
    );
  }

  final Object? decoded;
  try {
    decoded = strictJsonDecode(raw);
  } on FormatException catch (error) {
    return fail(
      'code_review.invalid_json',
      'CI evidence JSON is invalid: ${error.message}',
      'Fix the JSON syntax and retry.',
    );
  }
  if (decoded is! Map<String, Object?>) {
    return fail(
      'code_review.invalid_json',
      'CI evidence payload must be a JSON object.',
      'Provide a JSON object with CI run details.',
    );
  }

  final checkout = decoded['checkout'];
  if (checkout != 'direct' && checkout != 'pr-merge') {
    return fail(
      'code_review.invalid_checkout',
      'CI evidence "checkout" must be "direct" or "pr-merge".',
      'Set checkout to "direct" or "pr-merge".',
    );
  }
  final expectedKeys = checkout == 'pr-merge'
      ? _finishPrMergeKeys
      : _finishDirectKeys;
  for (final k in decoded.keys) {
    if (!expectedKeys.contains(k)) {
      return fail(
        'code_review.unknown_key',
        'CI evidence contains unsupported key "$k" for checkout "$checkout".',
        'Allowed keys are: ${expectedKeys.join(', ')}.',
      );
    }
  }
  for (final k in expectedKeys) {
    if (!decoded.containsKey(k)) {
      return fail(
        'code_review.missing_key',
        'CI evidence is missing required key "$k".',
        'Include "$k" in the CI evidence payload.',
      );
    }
  }

  final passPos = decoded['pass'];
  final candidate = decoded['candidate'];
  final url = decoded['url'];
  final runId = decoded['runId'];
  final attempt = decoded['attempt'];
  final tested = decoded['tested'];
  final conclusion = decoded['conclusion'];

  if (passPos != latestPass) {
    return fail(
      'code_review.stale_pass',
      'CI evidence pass position "$passPos" does not match latest pass $latestPass.',
      'Reference the latest passing review event ($latestPass).',
    );
  }
  if (candidate != latestCandidate) {
    return fail(
      'code_review.candidate_mismatch',
      'CI evidence candidate "$candidate" does not match reviewed candidate "$latestCandidate".',
      'Prove CI against the reviewed candidate "$latestCandidate".',
    );
  }
  if (conclusion != 'success') {
    return fail(
      'code_review.ci_not_success',
      'CI evidence conclusion "$conclusion" must be "success".',
      'Wait for CI to succeed before finishing.',
    );
  }
  if (url is! String || !_isValidCiUrl(url)) {
    return fail(
      'code_review.invalid_url',
      'CI evidence URL "$url" must be an https URL with host, non-root path, and no credentials.',
      'Provide a valid https CI run URL.',
    );
  }
  if (runId is! String || runId.trim().isEmpty) {
    return fail(
      'code_review.invalid_run_id',
      'CI evidence "runId" must be a nonblank string.',
      'Provide the CI run identifier.',
    );
  }
  if (attempt is! int || attempt < 1) {
    return fail(
      'code_review.invalid_attempt',
      'CI evidence "attempt" must be a positive integer.',
      'Provide a positive integer attempt number.',
    );
  }
  if (tested is! String || !_commitShaPattern.hasMatch(tested)) {
    return fail(
      'code_review.invalid_tested',
      'CI evidence "tested" must be a full Git commit SHA.',
      'Provide the exact tested commit SHA.',
    );
  }

  int? prNumber;
  String? prHead;
  if (checkout == 'pr-merge') {
    final rawPr = decoded['pr'];
    final rawHead = decoded['head'];
    if (rawPr is! int || rawPr < 1) {
      return fail(
        'code_review.invalid_pr',
        'PR merge evidence requires a positive integer "pr".',
        'Provide the pull request number.',
      );
    }
    if (rawHead is! String || !_commitShaPattern.hasMatch(rawHead)) {
      return fail(
        'code_review.invalid_head',
        'PR merge evidence requires a full Git commit SHA "head".',
        'Provide the PR head commit SHA.',
      );
    }
    prNumber = rawPr;
    prHead = rawHead;
  }

  // Verify Git ancestry, PR merge parents, and tree equivalence outside lock.
  late final String passTreeDigest;
  late final String testedTreeDigest;
  late final Fields ancestryProof;
  try {
    final headBefore = await comparison.head();
    passTreeDigest = await _reviewedTreeDigest(comparison, latestCandidate);
    final headDescends = await comparison.isAncestor(
      latestCandidate,
      headBefore,
    );
    final checkoutTreeDigest = await _reviewedTreeDigest(
      comparison,
      headBefore,
    );
    if (!headDescends || checkoutTreeDigest != passTreeDigest) {
      return fail(
        'code_review.checkout_mismatch',
        'Repository HEAD "$headBefore" does not match the reviewed tree of "$latestCandidate".',
        'Check out a commit descending from "$latestCandidate" with the same reviewed tree.',
      );
    }

    if (checkout == 'direct') {
      final testedDescends = await comparison.isAncestor(
        latestCandidate,
        tested,
      );
      testedTreeDigest = await _reviewedTreeDigest(comparison, tested);
      if (!testedDescends || testedTreeDigest != passTreeDigest) {
        return fail(
          'code_review.tested_mismatch',
          'Tested commit "$tested" does not descend from "$latestCandidate" with the same reviewed tree.',
          'Run CI on "$latestCandidate" or a descendant with an identical reviewed tree.',
        );
      }
      ancestryProof = <String, Object?>{
        'checkedHead': headBefore,
        'headDescendsFromCandidate': true,
        'testedDescendsFromCandidate': true,
      };
    } else {
      if (tested == prHead || tested == latestCandidate) {
        return fail(
          'code_review.merge_not_distinct',
          'PR merge tested commit "$tested" must be distinct from head "$prHead" and candidate "$latestCandidate".',
          'Record the actual merge commit SHA tested by CI.',
        );
      }
      final prHeadDescends = await comparison.isAncestor(
        latestCandidate,
        prHead!,
      );
      final prHeadTreeDigest = await _reviewedTreeDigest(comparison, prHead);
      if (!prHeadDescends || prHeadTreeDigest != passTreeDigest) {
        return fail(
          'code_review.head_mismatch',
          'PR head "$prHead" does not descend from "$latestCandidate" with the same reviewed tree.',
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
      testedTreeDigest = await _reviewedTreeDigest(comparison, tested);
      if (testedTreeDigest != passTreeDigest) {
        return fail(
          'code_review.merge_tree_mismatch',
          'PR merge commit "$tested" tree differs from the reviewed candidate "$latestCandidate".',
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
  } on FormatException catch (error) {
    return fail(
      'code_review.git_error',
      error.message,
      'Ensure all referenced commits exist in the local Git repository.',
    );
  }

  Fields? passTestLockProof;
  Fields? testedTestLockProof;
  final kindSpec = ctx.graph.kindOf(ctx.id);
  if (kindSpec.testLock != null) {
    final lockState = testLockStateOf(ctx.graph, ctx.id);
    if (lockState?.manifest == null ||
        lockState?.manifestPosition == null ||
        lockState?.manifestDigest == null) {
      return fail(
        'test_lock.required',
        '"${kindSpec.name}" "${ctx.id}" must have a sealed test-lock manifest before closing.',
        'Lock tests before closing.',
      );
    }
    final blobCache = <String, ({List<int> bytes, String sha256})>{};
    final passVerified = await verifyLockedTree(
      graph: ctx.graph,
      id: ctx.id,
      comparison: comparison,
      commit: latestCandidate,
      lockState: lockState!,
      requirePendingRemoved: true,
      blobCache: blobCache,
    );
    if (passVerified.diagnostics.isNotEmpty) {
      return (
        eventFields: const <String, Object?>{},
        sectionEdits: const <String, String>{},
        extraResultData: const <String, Object?>{},
        diagnostics: passVerified.diagnostics,
      );
    }
    passTestLockProof = passVerified.proof;
    if (tested != latestCandidate) {
      final testedVerified = await verifyLockedTree(
        graph: ctx.graph,
        id: ctx.id,
        comparison: comparison,
        commit: tested,
        lockState: lockState,
        requirePendingRemoved: true,
        blobCache: blobCache,
      );
      if (testedVerified.diagnostics.isNotEmpty) {
        return (
          eventFields: const <String, Object?>{},
          sectionEdits: const <String, String>{},
          extraResultData: const <String, Object?>{},
          diagnostics: testedVerified.diagnostics,
        );
      }
      testedTestLockProof = testedVerified.proof;
      if (jsonEncode(_canonicalizeForDigest(passTestLockProof?['retired'])) !=
          jsonEncode(_canonicalizeForDigest(testedTestLockProof?['retired']))) {
        return fail(
          'test_lock.retirement_mismatch',
          'Retired test suite sets differ between reviewed candidate "$latestCandidate" and tested commit "$tested".',
          'Ensure reviewed and tested commits have identical retired test suites.',
        );
      }
    }
  }

  final report = <String, Object?>{
    'pass': latestPass,
    'candidate': latestCandidate,
    'url': url,
    'runId': runId,
    'attempt': attempt,
    'checkout': checkout,
    'tested': tested,
    'conclusion': conclusion,
    'passTreeDigest': passTreeDigest,
    'testedTreeDigest': testedTreeDigest,
    'ancestry': ancestryProof,
    if (passTestLockProof != null) 'testLock': passTestLockProof,
    if (testedTestLockProof != null) 'testedTestLock': testedTestLockProof,
    if (prNumber != null) 'pr': prNumber,
    if (prHead != null) 'head': prHead,
  };
  return (
    eventFields: <String, Object?>{'report': report},
    sectionEdits: const <String, String>{},
    extraResultData: <String, Object?>{'ci': report},
    diagnostics: const <Diagnostic>[],
  );
}

/// Offline replay invariant for closing a code-reviewed story (0 Git calls).
Diagnostic? replayCodeReviewFinish(ReplayCheckContext ctx) {
  final report = ctx.event['report'];
  if (report is! Map<String, Object?>) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.missing_report',
      reason: 'finish event is missing its CI evidence report.',
      repair: 'Restore the protected CI evidence report.',
    );
  }
  final st = _stateFor(ctx.state);
  final checkout = report['checkout'];
  final passPos = report['pass'];
  final candidate = report['candidate'];
  final url = report['url'];
  final runId = report['runId'];
  final attempt = report['attempt'];
  final tested = report['tested'];
  final conclusion = report['conclusion'];
  final passTreeDigest = report['passTreeDigest'];
  final testedTreeDigest = report['testedTreeDigest'];
  final ancestry = report['ancestry'];
  if ((checkout != 'direct' && checkout != 'pr-merge') ||
      passPos != st.latestPassPosition ||
      candidate != st.latestPassCandidate ||
      conclusion != 'success' ||
      url is! String ||
      !_isValidCiUrl(url) ||
      runId is! String ||
      runId.trim().isEmpty ||
      attempt is! int ||
      attempt < 1 ||
      tested is! String ||
      !_commitShaPattern.hasMatch(tested) ||
      passTreeDigest is! String ||
      testedTreeDigest is! String ||
      testedTreeDigest != passTreeDigest ||
      (st.latestPassTreeDigest != null &&
          testedTreeDigest != st.latestPassTreeDigest) ||
      ancestry is! Map<String, Object?> ||
      ancestry['checkedHead'] is! String ||
      !_commitShaPattern.hasMatch(ancestry['checkedHead'] as String) ||
      ancestry['headDescendsFromCandidate'] != true) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.invalid_report',
      reason: 'finish CI evidence report is incomplete or inconsistent with latest pass.',
      repair: 'Restore a valid CI evidence report.',
    );
  }
  if (checkout == 'direct') {
    if (ancestry['testedDescendsFromCandidate'] != true) {
      return Diagnostic(
        location: ctx.id,
        field: '${ctx.fieldLabel}.report.ancestry',
        rule: 'code_review.invalid_report',
        reason: 'Direct CI evidence is missing tested ancestry proof.',
        repair: 'Restore valid direct CI ancestry evidence.',
      );
    }
  } else {
    final pr = report['pr'];
    final head = report['head'];
    final mergeParents = ancestry['mergeParents'];
    final validParents =
        mergeParents is List &&
        mergeParents.length >= 2 &&
        mergeParents.every(
          (p) => p is String && _commitShaPattern.hasMatch(p),
        ) &&
        mergeParents[1] == head;
    if (pr is! int ||
        pr < 1 ||
        head is! String ||
        !_commitShaPattern.hasMatch(head) ||
        ancestry['prHeadDescendsFromCandidate'] != true ||
        ancestry['mergeSecondParentMatchesHead'] != true ||
        !validParents) {
      return Diagnostic(
        location: ctx.id,
        field: '${ctx.fieldLabel}.report',
        rule: 'code_review.invalid_report',
        reason: 'PR merge CI evidence report is missing valid pr, head, or ancestry.',
        repair: 'Restore valid PR merge CI evidence.',
      );
    }
  }
  final passProofErr = replayTestLockProof(
    ctx: ctx,
    rawProof: report['testLock'],
    expectedCommit: candidate as String,
    requirePendingRemoved: true,
  );
  if (passProofErr != null) return passProofErr;
  if (tested != candidate) {
    final testedProofErr = replayTestLockProof(
      ctx: ctx,
      rawProof: report['testedTestLock'],
      expectedCommit: tested,
      requirePendingRemoved: true,
      label: 'testedTestLock',
    );
    if (testedProofErr != null) return testedProofErr;
    final passProof = report['testLock'];
    final testedProof = report['testedTestLock'];
    if (passProof is Map<String, Object?> &&
        testedProof is Map<String, Object?> &&
        jsonEncode(_canonicalizeForDigest(passProof['retired'])) !=
            jsonEncode(_canonicalizeForDigest(testedProof['retired']))) {
      return Diagnostic(
        location: ctx.id,
        field: '${ctx.fieldLabel}.testedTestLock',
        rule: 'test_lock.retirement_mismatch',
        reason: 'Retired test suite sets differ between reviewed and tested proofs.',
        repair: 'Restore matching reviewed and tested test-lock proofs.',
      );
    }
  }
  return null;
}

Object? _canonicalizeForDigest(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return <String, Object?>{
      for (final k in keys) k: _canonicalizeForDigest(value[k]),
    };
  }
  if (value is List) {
    return [for (final item in value) _canonicalizeForDigest(item)];
  }
  return value;
}

String _canonicalJsonDigest(Object? value) => sha256
    .convert(utf8.encode(jsonEncode(_canonicalizeForDigest(value))))
    .toString();

String? _levelIdForRank(Workflow workflow, int rank, Fields? pinnedPolicy) {
  final levels = pinnedPolicy?['levels'];
  if (levels is Map<String, Object?>) {
    for (final e in levels.entries) {
      if (e.value == rank) return e.key;
    }
  }
  for (final l in workflow.levels) {
    if (l.rank == rank) return l.id;
  }
  return null;
}

/// Gate check `needsCodeAcceptance`: holds when a submitted change reaches or
/// exceeds its pinned acceptanceMinimum rank without prior owner acceptance.
Diagnostic? checkNeedsCodeAcceptance(SnapshotCheckContext ctx) {
  final policyState = proposalPolicyStateOf(ctx.graph, ctx.id);
  final pinnedPolicy = policyState?.pinnedPolicy;
  if (policyState == null || pinnedPolicy == null) {
    return Diagnostic(
      location: ctx.id,
      rule: 'code_review.no_proposal_policy',
      reason: 'Item "${ctx.id}" has no pinned proposal policy.',
      repair: 'Proceed directly to code review.',
    );
  }
  final minRank = pinnedPolicy['acceptanceMinimumRank'];
  if (minRank is! int) {
    return Diagnostic(
      location: ctx.id,
      rule: 'code_review.no_acceptance_minimum',
      reason: 'Item "${ctx.id}" has no acceptanceMinimumRank.',
      repair: 'Proceed directly to code review.',
    );
  }
  final replay = ctx.graph.replays[ctx.id];
  final codeState = codeReviewStateOf(ctx.graph, ctx.id);
  final alreadyAccepted =
      (replay?.hasProposalAcceptance ?? false) ||
      policyState.ownerAccepted ||
      (codeState?.codeAccepted ?? false);
  if (alreadyAccepted) {
    return Diagnostic(
      location: ctx.id,
      rule: 'code_review.already_accepted',
      reason: 'Item "${ctx.id}" has already been accepted by the owner.',
      repair: 'Proceed directly to code review.',
    );
  }
  int effectiveRank = codeState?.pinnedRank ?? policyState.maxRank;
  final rawReport = ctx.inputEvidence['report'];
  if (rawReport is Map<String, Object?> && rawReport['rank'] is int) {
    effectiveRank = rawReport['rank'] as int;
  }
  if (effectiveRank >= minRank) {
    return null;
  }
  return Diagnostic(
    location: ctx.id,
    rule: 'code_review.below_acceptance_minimum',
    reason:
        'Submission rank $effectiveRank is below pinned acceptance minimum $minRank.',
    repair: 'Proceed directly to code review.',
  );
}

/// Async approval prepare handler for late owner acceptance of a raised code
/// submission (`codeReviewAcceptance`).
Future<ApprovalPrepareResult> prepareCodeReviewAcceptanceAsync(
  TransitionAsyncPrepareContext ctx,
) async {
  ApprovalPrepareResult fail(String rule, String reason, String repair) => (
    eventFields: const <String, Object?>{},
    sectionEdits: const <String, String>{},
    extraResultData: const <String, Object?>{},
    approvalSubject: null,
    promptSection: null,
    diagnostics: [
      Diagnostic(
        location: ctx.id,
        field: 'report',
        rule: rule,
        reason: reason,
        repair: repair,
      ),
    ],
  );

  final comparison = ctx.comparison;
  if (comparison == null) {
    return fail(
      'code_review.no_comparison',
      'No Git comparison source is configured for "${ctx.transition.action}".',
      'Provide a ComparisonSource when loading the workflow.',
    );
  }

  final state = codeReviewStateOf(ctx.graph, ctx.id);
  final submission = state?.latestSubmission;
  final submitPos = state?.latestSubmitPosition;
  if (state == null || submission == null || submitPos == null) {
    return fail(
      'code_review.no_submission',
      'Item "${ctx.id}" has no pending code submission to accept.',
      'Submit code before recording code acceptance.',
    );
  }

  final candidate = submission['candidate'];
  final candidateTreeDigest = submission['candidateTreeDigest'];
  final rank = submission['rank'];
  if (candidate is! String || candidateTreeDigest is! String || rank is! int) {
    return fail(
      'code_review.invalid_submission',
      'Pending submission for "${ctx.id}" is missing candidate or rank.',
      'Withdraw and resubmit code.',
    );
  }

  try {
    final currentHead = await comparison.head();
    if (currentHead != candidate) {
      return fail(
        'code_review.head_mismatch',
        'Repository HEAD "$currentHead" does not match candidate "$candidate".',
        'Check out "$candidate" or withdraw and resubmit before accepting.',
      );
    }
  } on FormatException catch (error) {
    return fail(
      'code_review.git_error',
      error.message,
      'Ensure repository HEAD is readable and retry.',
    );
  }

  final stored = ctx.graph.byId[ctx.id]!;
  final replay = ctx.graph.replays[ctx.id]!;
  final proposalState = proposalPolicyStateOf(ctx.graph, ctx.id);
  final pinnedPolicy = proposalState?.pinnedPolicy;
  final proposalLevel = proposalState?.maxLevel;
  final proposalRank = proposalState?.maxRank;
  final level = _levelIdForRank(ctx.graph.workflow, rank, state.pinnedPolicy);
  final submissionDigest = _canonicalJsonDigest(submission);
  final generatedChildren = releasedChildIdsOf(stored.item);
  final rawLocks = stored.item.fields['locks'];
  final locks = rawLocks is Map<String, Object?> ? rawLocks : null;
  final changedLines = submission['changedLines'];
  final rawChangedLines = submission['rawChangedLines'];
  final signals = (submission['signals'] as List?)
      ?.whereType<Fields>()
      .toList();

  final report = <String, Object?>{
    'submit': submitPos,
    'candidate': candidate,
    'candidateTreeDigest': candidateTreeDigest,
    'submissionDigest': submissionDigest,
    'rank': rank,
    if (level != null) 'level': level,
    if (proposalLevel != null) 'proposalLevel': proposalLevel,
    if (proposalRank != null && proposalRank > 0) 'proposalRank': proposalRank,
    if (changedLines is int) 'changedLines': changedLines,
    if (rawChangedLines is int) 'rawChangedLines': rawChangedLines,
    if (signals != null && signals.isNotEmpty) 'signals': signals,
    if (replay.latestPassPosition != null)
      'proposalPass': replay.latestPassPosition,
    if (locks != null) 'locks': locks,
    if (generatedChildren != null) 'generatedChildren': generatedChildren,
    if (pinnedPolicy != null) 'policy': pinnedPolicy,
  };

  final purpose = ctx.transition.approvalPurpose ?? 'code-acceptance';
  final subject = <String, Object?>{
    'workflow': ctx.graph.workflow.id ?? 'default',
    'transition': ctx.transition.id ?? ctx.transition.action,
    'purpose': purpose,
    'id': ctx.id,
    'owner': ctx.graph.effectiveOwnerOf(ctx.id),
    'revision': stored.revision,
    ...report,
  };

  final prompt = StringBuffer()
    ..writeln('Purpose: $purpose')
    ..writeln('Candidate: $candidate')
    ..writeln('Submission: #$submitPos ($submissionDigest)')
    ..writeln('Risk rank: $rank${level != null ? ' ($level)' : ''}');
  if (proposalLevel != null) {
    prompt.writeln(
      'Proposal pass level: $proposalLevel${proposalRank != null && proposalRank > 0 ? ' (rank $proposalRank)' : ''}',
    );
  }
  if (changedLines is int || rawChangedLines is int) {
    prompt.writeln(
      'Changed lines: ${changedLines ?? rawChangedLines} counted (${rawChangedLines ?? changedLines} raw)',
    );
  }
  if (signals != null && signals.isNotEmpty) {
    prompt.writeln('Raise signals:');
    for (final s in signals) {
      final rule = s['rule'] ?? s['kind'];
      final sLevel = s['level'];
      final sLines = s['lines'];
      final sPath = s['path'];
      prompt.writeln(
        '  - $rule${sLevel != null ? ' ($sLevel)' : ''}${sLines != null ? ': $sLines lines' : ''}${sPath != null ? ': $sPath' : ''}',
      );
    }
  }
  if (pinnedPolicy != null) {
    prompt.writeln(
      'Pinned acceptance minimum: ${pinnedPolicy['acceptanceMinimum']} (rank ${pinnedPolicy['acceptanceMinimumRank']})',
    );
    final sources = (pinnedPolicy['sources'] as List?)
        ?.whereType<Fields>()
        .toList();
    if (sources != null && sources.isNotEmpty) {
      prompt.writeln('Policy sources:');
      for (final s in sources) {
        prompt.writeln('  - ${s['name']} (${s['sha256']})');
      }
    }
  }
  if (generatedChildren != null && generatedChildren.isNotEmpty) {
    prompt.writeln('Generated tasks: ${generatedChildren.join(', ')}');
  }

  String? structuredFieldName;
  for (final f in ctx.transition.requiredFields) {
    if (ctx.graph.workflow.evidenceFields[f]?.kind ==
        EvidenceKind.structuredJson) {
      structuredFieldName = f;
      break;
    }
  }
  if (structuredFieldName == null) {
    return fail(
      'code_review.missing_field',
      'Transition "${ctx.transition.action}" declares no structuredJson field for code acceptance.',
      'Declare a structuredJson evidence field on "${ctx.transition.action}".',
    );
  }

  return (
    eventFields: <String, Object?>{structuredFieldName: report},
    sectionEdits: const <String, String>{},
    extraResultData: <String, Object?>{'codeAcceptance': report},
    approvalSubject: subject,
    promptSection: prompt.toString(),
    diagnostics: const <Diagnostic>[],
  );
}

/// Offline replay invariant for late owner code acceptance (`codeReviewAcceptance`).
Diagnostic? replayCodeReviewAcceptance(ReplayCheckContext ctx) {
  String? structuredFieldName;
  for (final f in ctx.transition.requiredFields) {
    if (ctx.workflow.evidenceFields[f]?.kind == EvidenceKind.structuredJson) {
      structuredFieldName = f;
      break;
    }
  }
  final report = structuredFieldName == null
      ? null
      : ctx.event[structuredFieldName];
  if (report is! Map<String, Object?>) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.${structuredFieldName ?? 'acceptance'}',
      rule: 'code_review.missing_report',
      reason: 'code acceptance event is missing its bound report.',
      repair: 'Restore the protected code acceptance report.',
    );
  }
  final st = _stateFor(ctx.state);
  final submission = st.latestSubmission;
  final submitPos = st.latestSubmitPosition;
  if (submission == null || submitPos == null) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.no_submission',
      reason: 'code acceptance has no preceding code submission.',
      repair: 'Restore the preceding submit-code event.',
    );
  }
  final expectedDigest = _canonicalJsonDigest(submission);
  if (report['submit'] != submitPos ||
      report['candidate'] != submission['candidate'] ||
      report['candidateTreeDigest'] != submission['candidateTreeDigest'] ||
      report['submissionDigest'] != expectedDigest ||
      report['rank'] != submission['rank']) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report',
      rule: 'code_review.acceptance_mismatch',
      reason: 'code acceptance report does not match the pending submission.',
      repair: 'Restore a code acceptance bound to the pending submission.',
    );
  }
  if (ctx.latestPassPosition != null &&
      report['proposalPass'] != ctx.latestPassPosition) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report.proposalPass',
      rule: 'code_review.acceptance_mismatch',
      reason: 'code acceptance proposalPass does not match latest pass.',
      repair: 'Restore the bound proposal pass position.',
    );
  }
  final expectedLevel = _levelIdForRank(
    ctx.workflow,
    submission['rank'] as int,
    st.pinnedPolicy,
  );
  if (expectedLevel != null && report['level'] != expectedLevel) {
    return Diagnostic(
      location: ctx.id,
      field: '${ctx.fieldLabel}.report.level',
      rule: 'code_review.acceptance_mismatch',
      reason: 'code acceptance level does not match pending submission rank.',
      repair: 'Restore the bound level.',
    );
  }
  if (ctx.latestPassLocks != null) {
    final recordedLocks = report['locks'];
    final matchesLocks =
        recordedLocks is Map<String, Object?> &&
        recordedLocks.length == ctx.latestPassLocks!.length &&
        ctx.latestPassLocks!.entries.every(
          (e) => recordedLocks[e.key] == e.value,
        );
    if (!matchesLocks) {
      return Diagnostic(
        location: ctx.id,
        field: '${ctx.fieldLabel}.report.locks',
        rule: 'code_review.acceptance_mismatch',
        reason: 'code acceptance locks do not match latest pass locks.',
        repair: 'Restore the bound proposal locks.',
      );
    }
  }
  final expectedChildren = releasedChildIdsOf(ctx.item);
  if (expectedChildren != null) {
    final recorded = report['generatedChildren'];
    if (recorded is! List ||
        recorded.length != expectedChildren.length ||
        !List.generate(
          expectedChildren.length,
          (i) => recorded[i] == expectedChildren[i],
        ).every((v) => v)) {
      return Diagnostic(
        location: ctx.id,
        field: '${ctx.fieldLabel}.report.generatedChildren',
        rule: 'code_review.acceptance_mismatch',
        reason: 'code acceptance generatedChildren does not match released task IDs.',
        repair: 'Restore the bound generated task IDs.',
      );
    }
  }
  st.codeAccepted = true;
  return null;
}
