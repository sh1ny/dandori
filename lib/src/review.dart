/// Default workflow review policy: review packets, line comparison, structured
/// report validation, replay, and advice handling.
library;

import 'dart:convert';

import 'checks.dart';
import 'codec.dart';
import 'graph.dart';
import 'integrity.dart';
import 'modules/default/cycles.dart';
import 'modules/default/open_questions.dart';
import 'json_strict.dart';
import 'triage.dart';
import 'types.dart';
import 'workflow.dart';

const String reviewStateKey = 'review';
const String reviewCycleStateKey = 'reviewCycle';
const String proposalPolicyStateKey = 'proposalPolicy';

/// Per-cycle replay state tracking pinned round limit and completed verdicts.
class CycleReplayEntry {
  int? pinnedRoundLimit;
  int completedVerdicts = 0;
  bool hasSubmitted = false;
}

class ReviewCycleReplayState {
  final Map<String, CycleReplayEntry> byCycle = <String, CycleReplayEntry>{};

  CycleReplayEntry entryFor(String cycleId) =>
      byCycle.putIfAbsent(cycleId, CycleReplayEntry.new);
}

ReviewCycleReplayState _reviewCycleStateFor(Map<String, Object?> state) =>
    state.putIfAbsent(reviewCycleStateKey, ReviewCycleReplayState.new)
        as ReviewCycleReplayState;

ReviewCycleReplayState? reviewCycleStateOf(GraphSnapshot graph, String id) {
  final replay = graph.replays[id];
  if (replay == null) return null;
  final raw = replay.state[reviewCycleStateKey];
  return raw is ReviewCycleReplayState ? raw : null;
}

StepSpec? _cycleTargetStep(
  Workflow workflow,
  KindSpec kindSpec,
  TransitionSpec transition,
) {
  for (final e in transition.edges) {
    if (e.toStatus == null) continue;
    final step = kindSpec.stepsByStatus[e.toStatus!];
    if (step != null && stepCycleOf(workflow, step.id) != null) return step;
  }
  if (transition.to != null) {
    final step = kindSpec.stepsByStatus[transition.to!];
    if (step != null && stepCycleOf(workflow, step.id) != null) return step;
  }
  return null;
}

StepSpec? _cycleSourceStep(
  Workflow workflow,
  KindSpec kindSpec,
  TransitionSpec transition,
) {
  for (final e in transition.edges) {
    final step = kindSpec.stepsByStatus[e.fromStatus];
    if (step != null && stepCycleOf(workflow, step.id) != null) return step;
  }
  for (final from in transition.from) {
    final step = kindSpec.stepsByStatus[from];
    if (step != null && stepCycleOf(workflow, step.id) != null) return step;
  }
  return null;
}

String? _optionalStructuredJsonFieldName(
  Workflow workflow,
  TransitionSpec transition,
) {
  for (final fieldName in transition.optionalFields) {
    if (workflow.evidenceFields[fieldName]?.kind ==
        EvidenceKind.structuredJson) {
      return fieldName;
    }
  }
  return null;
}

bool _startedInReviewStatus(Item item, String reviewStatus) {
  final history = item.fields['history'];
  if (history is! List || history.isEmpty) return false;
  final first = history.first;
  return first is Map<String, Object?> && first['to'] == reviewStatus;
}

/// Live transition check `reviewCycleSubmit`: pins the effective cycle round
/// limit on first submission and refuses submissions once completed verdicts
/// reach the effective limit.
TransitionPrepareResult prepareReviewCycleSubmit(TransitionPrepareContext ctx) {
  TransitionPrepareResult fail(String rule, String reason, String repair) => (
    eventFields: const <String, Object?>{},
    sectionEdits: const <String, String>{},
    extraResultData: const <String, Object?>{},
    diagnostics: [
      Diagnostic(location: ctx.id, rule: rule, reason: reason, repair: repair),
    ],
  );

  final workflow = ctx.graph.workflow;
  final kindSpec = ctx.graph.kindOf(ctx.id);
  final stored = ctx.graph.byId[ctx.id]!;
  final step = _cycleTargetStep(workflow, kindSpec, ctx.transition);
  final cycleId = step == null ? null : stepCycleOf(workflow, step.id);
  final stepLimit = step == null
      ? null
      : stepEffectiveRoundLimitOf(workflow, step.id);
  if (step == null || cycleId == null || stepLimit == null) {
    return fail(
      'review.cycle_missing',
      'Transition "${ctx.transition.action}" has no target review step with a cycle binding.',
      'Bind the target review step to a declared review cycle.',
    );
  }
  final cycleSpec = cycleConfigOf(workflow, cycleId);
  if (cycleSpec == null || cycleSpec.legacyRounds == null) {
    return fail(
      'review.cycle_missing',
      'Review cycle "$cycleId" is missing or has no legacyRounds.',
      'Declare reviewCycles.$cycleId with positive integer legacyRounds.',
    );
  }

  final prior = reviewCycleStateOf(ctx.graph, ctx.id)?.byCycle[cycleId];
  final isBootstrapReview = _startedInReviewStatus(stored.item, step.status);
  final hasPriorCycleActivity =
      isBootstrapReview ||
      (prior != null && (prior.hasSubmitted || prior.completedVerdicts > 0));
  final completed = prior?.completedVerdicts ?? 0;
  final effectiveLimit =
      prior?.pinnedRoundLimit ??
      (hasPriorCycleActivity ? cycleSpec.legacyRounds! : stepLimit);

  if (completed >= effectiveLimit) {
    return fail(
      'review.round_limit',
      'Item "${ctx.id}" has already used $completed of $effectiveLimit verdict(s) for cycle "$cycleId".',
      'No further submissions are permitted for this review cycle.',
    );
  }

  if (!hasPriorCycleActivity) {
    final policyField = _optionalStructuredJsonFieldName(
      workflow,
      ctx.transition,
    );
    if (policyField == null) {
      return fail(
        'review.cycle_policy_field_missing',
        'Transition "${ctx.transition.action}" must declare an optional structuredJson field to pin cycle policy.',
        'Declare one optional structuredJson field on "${ctx.transition.action}".',
      );
    }
    return (
      eventFields: <String, Object?>{
        policyField: <String, Object?>{'roundLimit': stepLimit},
      },
      sectionEdits: const <String, String>{},
      extraResultData: const <String, Object?>{},
      diagnostics: const <Diagnostic>[],
    );
  }

  return (
    eventFields: const <String, Object?>{},
    sectionEdits: const <String, String>{},
    extraResultData: const <String, Object?>{},
    diagnostics: const <Diagnostic>[],
  );
}

/// Offline replay invariant for `reviewCycleSubmit`.
Diagnostic? replayReviewCycleSubmit(ReplayCheckContext ctx) {
  final step = _cycleTargetStep(ctx.workflow, ctx.kindSpec, ctx.transition);
  final cycleId = step == null ? null : stepCycleOf(ctx.workflow, step.id);
  if (step == null || cycleId == null) {
    return Diagnostic(
      location: ctx.id,
      field: ctx.fieldLabel,
      rule: 'review.cycle_missing',
      reason:
          'Transition "${ctx.transition.action}" at event ${ctx.position} has no target review step with a cycle binding.',
      repair: 'Bind the target review step to a declared review cycle.',
    );
  }
  final st = _reviewCycleStateFor(ctx.state).entryFor(cycleId);
  final isBootstrapReview = _startedInReviewStatus(ctx.item, step.status);
  final hasPriorActivity =
      isBootstrapReview || st.hasSubmitted || st.completedVerdicts > 0;

  final policyField = _optionalStructuredJsonFieldName(
    ctx.workflow,
    ctx.transition,
  );
  if (policyField != null && ctx.event.containsKey(policyField)) {
    if (hasPriorActivity) {
      return Diagnostic(
        location: ctx.id,
        field: ctx.fieldLabel,
        rule: 'evidence.fields',
        reason:
            'Event ${ctx.position} ("${ctx.action}") cannot record "$policyField" after the first submission.',
        repair:
            'Only the first submission of a cycle may record "$policyField".',
      );
    }
    final raw = ctx.event[policyField];
    if (raw is! Map<String, Object?> ||
        raw.length != 1 ||
        !raw.containsKey('roundLimit') ||
        raw['roundLimit'] is! int ||
        (raw['roundLimit'] as int) <= 0) {
      return Diagnostic(
        location: ctx.id,
        field: ctx.fieldLabel,
        rule: 'review.cycle_policy',
        reason:
            'Event ${ctx.position} ("${ctx.action}") has invalid "$policyField"; expected {"roundLimit": <positive int>}.',
        repair:
            'Restore a valid "$policyField" pin with a positive integer roundLimit.',
      );
    }
    st.pinnedRoundLimit = raw['roundLimit'] as int;
  }

  if (st.pinnedRoundLimit != null &&
      st.completedVerdicts >= st.pinnedRoundLimit!) {
    return Diagnostic(
      location: ctx.id,
      field: ctx.fieldLabel,
      rule: 'review.round_limit',
      reason:
          'Event ${ctx.position} ("${ctx.action}") exceeds pinned roundLimit ${st.pinnedRoundLimit} for cycle "$cycleId".',
      repair: 'Restore history within the pinned review cycle budget.',
    );
  }

  st.hasSubmitted = true;
  return null;
}

/// Offline replay invariant for `reviewCycleVerdict`: counts completed verdicts
/// and rejects pinned histories that exceed their recorded roundLimit.
Diagnostic? replayReviewCycleVerdict(ReplayCheckContext ctx) {
  final step = _cycleSourceStep(ctx.workflow, ctx.kindSpec, ctx.transition);
  final cycleId = step == null ? null : stepCycleOf(ctx.workflow, step.id);
  if (step == null || cycleId == null) {
    return Diagnostic(
      location: ctx.id,
      field: ctx.fieldLabel,
      rule: 'review.cycle_missing',
      reason:
          'Transition "${ctx.transition.action}" at event ${ctx.position} has no source review step with a cycle binding.',
      repair: 'Bind the source review step to a declared review cycle.',
    );
  }
  final st = _reviewCycleStateFor(ctx.state).entryFor(cycleId);
  st.completedVerdicts++;
  if (st.pinnedRoundLimit != null &&
      st.completedVerdicts > st.pinnedRoundLimit!) {
    return Diagnostic(
      location: ctx.id,
      field: ctx.fieldLabel,
      rule: 'review.round_limit',
      reason:
          'Event ${ctx.position} ("${ctx.action}") exceeds pinned roundLimit ${st.pinnedRoundLimit} for cycle "$cycleId".',
      repair: 'Restore history within the pinned review cycle budget.',
    );
  }
  return null;
}

/// Replay state for pinned proposal acceptance policy and retained risk floor.
class ProposalPolicyReplayState {
  int maxRank = 0;
  String? maxLevel;
  List<String> levelSources = const [];
  Fields? pinnedPolicy;
  bool ownerAccepted = false;
}

Diagnostic? replayProposalAcceptancePolicy(ReplayCheckContext ctx) {
  _proposalPolicyStateFor(ctx.state).ownerAccepted = true;
  return null;
}

ProposalPolicyReplayState _proposalPolicyStateFor(Map<String, Object?> state) =>
    state.putIfAbsent(proposalPolicyStateKey, ProposalPolicyReplayState.new)
        as ProposalPolicyReplayState;

ProposalPolicyReplayState? proposalPolicyStateOf(
  GraphSnapshot graph,
  String id,
) {
  final replay = graph.replays[id];
  if (replay == null) return null;
  final raw = replay.state[proposalPolicyStateKey];
  return raw is ProposalPolicyReplayState ? raw : null;
}

const Set<String> validReviewSeverities = {
  'critical',
  'major',
  'moderate',
  'suggestion',
};
const Set<String> blockingReviewSeverities = {'critical', 'major'};
const Set<String> validReviewClasses = {
  'behavior',
  'security',
  'criterion',
  'contradiction',
  'other',
};
const Set<String> blockingReviewClasses = {
  'behavior',
  'security',
  'criterion',
  'contradiction',
};
const Set<String> validReviewDecisionResults = {'open', 'resolved', 'advice'};

const Set<String> _reportInputKeys = {
  'id',
  'revision',
  'submit',
  'round',
  'findings',
  'decisions',
};
const Set<String> _reportStoredKeys = {..._reportInputKeys, 'snapshot'};
const Set<String> reviewFindingKeys = {
  'severity',
  'class',
  'likelihood',
  'trigger',
  'effect',
  'at',
};
const Set<String> reviewCitationKeys = {'side', 'unit', 'line'};
const Set<String> reviewDecisionKeys = {'id', 'result', 'reason'};
const Set<String> _snapshotPairKeys = {'name', 'text'};

/// Shared blocking rule for both plan review and code review:
/// a finding in a blocking class blocks when in changed scope at `critical` or
/// `major`, and outside changed scope only at `critical`.
bool isBlockingReviewFinding({
  required String severity,
  required String findingClass,
  required bool inChangedScope,
}) =>
    blockingReviewClasses.contains(findingClass) &&
    (inChangedScope
        ? blockingReviewSeverities.contains(severity)
        : severity == 'critical');

/// Validated core fields of a review finding (shared by plan and code review),
/// leaving citation `unit` shape validation to the caller.
typedef ValidatedReviewFindingCore = ({
  String severity,
  String findingClass,
  String likelihood,
  String trigger,
  String effect,
  String side,
  int line,
  Object? unit,
});

/// Validates the shared finding schema (severity, class, likelihood, trigger,
/// effect, citation side and line) and returns either the validated fields or a
/// diagnostic from [fail].
({ValidatedReviewFindingCore? finding, Diagnostic? diagnostic})
validateReviewFindingCore(
  Object? entry, {
  required String label,
  required Diagnostic Function(String rule, String reason, String repair) fail,
  String rulePrefix = 'review',
}) {
  if (entry is! Map<String, Object?> ||
      !_hasExactKeys(entry, reviewFindingKeys)) {
    return (
      finding: null,
      diagnostic: fail(
        '$rulePrefix.finding_shape',
        '$label must be an object with severity, class, likelihood, trigger, effect, and at.',
        'Provide all six required fields and no extra keys for $label.',
      ),
    );
  }
  final severity = entry['severity'];
  if (severity is! String || !validReviewSeverities.contains(severity)) {
    return (
      finding: null,
      diagnostic: fail(
        '$rulePrefix.finding_severity',
        '$label has invalid severity "$severity".',
        'Use one of: critical, major, moderate, suggestion.',
      ),
    );
  }
  final findingClass = entry['class'];
  if (findingClass is! String || !validReviewClasses.contains(findingClass)) {
    return (
      finding: null,
      diagnostic: fail(
        '$rulePrefix.finding_class',
        '$label has invalid class "$findingClass".',
        'Use one of: behavior, security, criterion, contradiction, other.',
      ),
    );
  }
  for (final key in const ['likelihood', 'trigger', 'effect']) {
    final text = entry[key];
    if (text is! String || text.trim().isEmpty) {
      return (
        finding: null,
        diagnostic: fail(
          '$rulePrefix.finding_$key',
          '$label requires a nonblank string for "$key".',
          'Describe a concrete "$key" for $label.',
        ),
      );
    }
  }
  final at = entry['at'];
  if (at is! Map<String, Object?> || !_hasExactKeys(at, reviewCitationKeys)) {
    return (
      finding: null,
      diagnostic: fail(
        '$rulePrefix.citation_shape',
        '$label citation "at" must have side, unit, and line.',
        'Supply exact keys side, unit, and line for "at".',
      ),
    );
  }
  final side = at['side'];
  final line = at['line'];
  if (side is! String || (side != 'old' && side != 'new')) {
    return (
      finding: null,
      diagnostic: fail(
        '$rulePrefix.citation_side',
        '$label citation side "$side" must be "old" or "new".',
        'Cite a valid line on side "new" or "old".',
      ),
    );
  }
  if (line is! int || line < 1) {
    return (
      finding: null,
      diagnostic: fail(
        '$rulePrefix.citation_line',
        '$label citation line "$line" must be a positive integer.',
        'Use a one-based positive line integer from the review packet.',
      ),
    );
  }
  return (
    finding: (
      severity: severity,
      findingClass: findingClass,
      likelihood: entry['likelihood'] as String,
      trigger: entry['trigger'] as String,
      effect: entry['effect'] as String,
      side: side,
      line: line,
      unit: at['unit'],
    ),
    diagnostic: null,
  );
}

/// Splits normalized text into lines without creating a phantom empty line
/// after a trailing newline.
List<String> splitNormalizedLines(String text) {
  final normalized = text.replaceAll('\r\n', '\n');
  if (normalized.isEmpty) return const [];
  final trimmed = normalized.endsWith('\n')
      ? normalized.substring(0, normalized.length - 1)
      : normalized;
  return trimmed.split('\n');
}

/// Escapes ASCII and C1 control characters so untrusted text cannot inject
/// terminal escapes or structural line breaks into plain output.
String escapeControlChars(String value) {
  final buffer = StringBuffer();
  for (final code in value.codeUnits) {
    if (code == 0x0A) {
      buffer.write(r'\n');
    } else if (code == 0x0D) {
      buffer.write(r'\r');
    } else if (code == 0x09) {
      buffer.write(r'\t');
    } else if (code < 0x20 || (code >= 0x7F && code <= 0x9F)) {
      buffer.write(r'\u');
      buffer.write(code.toRadixString(16).padLeft(4, '0'));
    } else {
      buffer.writeCharCode(code);
    }
  }
  return buffer.toString();
}

/// Escapes DEL and C1 control characters inside already-encoded JSON text so
/// no raw control character can reach Notes or terminal output.
String escapeControlCharsInJson(String jsonText) {
  final buffer = StringBuffer();
  for (final code in jsonText.codeUnits) {
    if (code < 0x20 || (code >= 0x7F && code <= 0x9F)) {
      buffer.write(r'\u');
      buffer.write(code.toRadixString(16).padLeft(4, '0'));
    } else {
      buffer.writeCharCode(code);
    }
  }
  return buffer.toString();
}

/// Builds the ordered name/text snapshot pairs covered by pass locks for [item].
List<Map<String, String>> buildReviewSnapshot(Item item, DocumentCodec codec) {
  final workflow = codec.workflow;
  final kindSpec = workflow.resolveKindForItem(item.fields)!;
  final raw = codec.rawSections(item);
  return [
    {'name': workflow.titleLockKey, 'text': item.title},
    {
      'name': workflow.summaryFieldName,
      'text': item.fields[workflow.summaryFieldName] as String,
    },
    for (final section in kindSpec.sections)
      if (kindSpec.lockedSections.contains(section.name))
        {'name': section.name, 'text': raw[section.name]!},
  ];
}

class ReviewUnit {
  const ReviewUnit({required this.name, required this.lines});

  final String name;
  final List<String> lines;
}

/// Expands a review snapshot into ordered comparison units using [codec] to
/// split Design-shaped sections without parsing Markdown here.
List<ReviewUnit> expandSnapshotUnits(
  List<Map<String, String>> snapshot,
  KindSpec kindSpec,
  DocumentCodec codec,
) {
  final units = <ReviewUnit>[];
  for (final pair in snapshot) {
    final name = pair['name']!;
    final text = pair['text']!;
    final sectionSpec = kindSpec.sectionByName(name);
    if (sectionSpec != null && sectionSpec.shape == SectionShape.designBlocks) {
      final split = codec.splitDesignSectionLines(text);
      units.add(ReviewUnit(name: name, lines: split.preambleLines));
      units.add(ReviewUnit(name: '$name@order', lines: split.blockOrder));
      for (final key in split.blockOrder) {
        units.add(
          ReviewUnit(name: '$name#$key', lines: split.blockLines[key]!),
        );
      }
    } else {
      units.add(ReviewUnit(name: name, lines: splitNormalizedLines(text)));
    }
  }
  return units;
}

class ReviewFindingRecord {
  ReviewFindingRecord({
    required this.id,
    required this.round,
    required this.position,
    required this.severity,
    required this.findingClass,
    required this.likelihood,
    required this.trigger,
    required this.effect,
    required this.at,
    required this.disposition,
    List<Map<String, Object?>>? decisions,
    this.adviceReason,
  }) : decisions = decisions ?? <Map<String, Object?>>[];

  final String id;
  final int round;
  final int position;
  final String severity;
  final String findingClass;
  final String likelihood;
  final String trigger;
  final String effect;
  final Map<String, Object?> at;
  String disposition;
  final List<Map<String, Object?>> decisions;
  String? adviceReason;

  ReviewFindingRecord copy() => ReviewFindingRecord(
    id: id,
    round: round,
    position: position,
    severity: severity,
    findingClass: findingClass,
    likelihood: likelihood,
    trigger: trigger,
    effect: effect,
    at: Map<String, Object?>.from(at),
    disposition: disposition,
    decisions: [for (final d in decisions) Map<String, Object?>.from(d)],
    adviceReason: adviceReason,
  );

  Map<String, Object?> toPacketJson() => {
    'id': id,
    'round': round,
    'severity': severity,
    'class': findingClass,
    'likelihood': likelihood,
    'trigger': trigger,
    'effect': effect,
    'at': Map<String, Object?>.from(at),
    'disposition': disposition,
    'decisions': [for (final d in decisions) Map<String, Object?>.from(d)],
  };

  Map<String, Object?> toAdviceJson() => {
    'id': id,
    'round': round,
    'at': Map<String, Object?>.from(at),
    'class': findingClass,
    'severity': severity,
    'likelihood': likelihood,
    'trigger': trigger,
    'effect': effect,
    if (adviceReason != null) 'reason': adviceReason,
  };
}

class ReviewHistoryState {
  ReviewHistoryState({
    this.completedRounds = 0,
    this.lastSnapshot,
    Map<String, ReviewFindingRecord>? findingsById,
  }) : findingsById = findingsById ?? <String, ReviewFindingRecord>{};

  int completedRounds;
  List<Map<String, String>>? lastSnapshot;
  final Map<String, ReviewFindingRecord> findingsById;

  ReviewHistoryState copy() => ReviewHistoryState(
    completedRounds: completedRounds,
    lastSnapshot: lastSnapshot == null
        ? null
        : [for (final pair in lastSnapshot!) Map<String, String>.from(pair)],
    findingsById: {
      for (final entry in findingsById.entries) entry.key: entry.value.copy(),
    },
  );

  Set<String> get openBlockerIds => {
    for (final f in findingsById.values)
      if (f.disposition == 'open') f.id,
  };

  List<ReviewFindingRecord> sortedFindings() {
    final list = findingsById.values.toList();
    list.sort(_compareFindings);
    return list;
  }

  List<ReviewFindingRecord> sortedAdvice() {
    final list = [
      for (final f in findingsById.values)
        if (f.disposition == 'advice') f,
    ];
    list.sort(_compareFindings);
    return list;
  }
}

int _compareFindings(ReviewFindingRecord a, ReviewFindingRecord b) {
  final byRound = a.round.compareTo(b.round);
  if (byRound != 0) return byRound;
  return a.position.compareTo(b.position);
}

class ReviewDiffResult {
  const ReviewDiffResult({
    required this.diff,
    required this.deletedOldLines,
    required this.changedNewLines,
  });

  final List<Map<String, Object?>> diff;
  final Set<(String, int)> deletedOldLines;
  final Set<(String, int)> changedNewLines;
}

/// Compares ordered comparison units line-by-line using LCS alignment.
///
/// On a tie: take equal heads first, then prefer deleting the old head over
/// inserting the new one. Visits current units in document order (with
/// `Design@order` before blocks), then removed units in old order.
ReviewDiffResult diffReviewUnits(
  List<ReviewUnit> oldUnits,
  List<ReviewUnit> newUnits,
) {
  final oldByName = <String, List<String>>{
    for (final u in oldUnits) u.name: u.lines,
  };
  final newNames = <String>{for (final u in newUnits) u.name};

  final diff = <Map<String, Object?>>[];
  final deletedOld = <(String, int)>{};
  final changedNew = <(String, int)>{};

  for (final newUnit in newUnits) {
    final oldLines = oldByName[newUnit.name];
    if (oldLines == null) {
      for (var j = 0; j < newUnit.lines.length; j++) {
        final lineNum = j + 1;
        diff.add({
          'side': 'new',
          'unit': newUnit.name,
          'line': lineNum,
          'text': newUnit.lines[j],
        });
        changedNew.add((newUnit.name, lineNum));
      }
    } else {
      _diffSingleUnit(
        unitName: newUnit.name,
        oldLines: oldLines,
        newLines: newUnit.lines,
        diff: diff,
        deletedOld: deletedOld,
        changedNew: changedNew,
      );
    }
  }

  for (final oldUnit in oldUnits) {
    if (newNames.contains(oldUnit.name)) continue;
    for (var i = 0; i < oldUnit.lines.length; i++) {
      final lineNum = i + 1;
      diff.add({
        'side': 'old',
        'unit': oldUnit.name,
        'line': lineNum,
        'text': oldUnit.lines[i],
      });
      deletedOld.add((oldUnit.name, lineNum));
    }
  }

  return ReviewDiffResult(
    diff: diff,
    deletedOldLines: deletedOld,
    changedNewLines: changedNew,
  );
}

void _diffSingleUnit({
  required String unitName,
  required List<String> oldLines,
  required List<String> newLines,
  required List<Map<String, Object?>> diff,
  required Set<(String, int)> deletedOld,
  required Set<(String, int)> changedNew,
}) {
  final m = oldLines.length;
  final n = newLines.length;

  // dp[i][j] = length of LCS of oldLines[i..m) and newLines[j..n).
  final dp = List<List<int>>.generate(
    m + 1,
    (_) => List<int>.filled(n + 1, 0),
    growable: false,
  );
  for (var i = m - 1; i >= 0; i--) {
    for (var j = n - 1; j >= 0; j--) {
      if (oldLines[i] == newLines[j]) {
        dp[i][j] = 1 + dp[i + 1][j + 1];
      } else {
        final del = dp[i + 1][j];
        final ins = dp[i][j + 1];
        dp[i][j] = del >= ins ? del : ins;
      }
    }
  }

  var i = 0;
  var j = 0;
  while (i < m && j < n) {
    if (oldLines[i] == newLines[j]) {
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      final lineNum = i + 1;
      diff.add({
        'side': 'old',
        'unit': unitName,
        'line': lineNum,
        'text': oldLines[i],
      });
      deletedOld.add((unitName, lineNum));
      i++;
    } else {
      final lineNum = j + 1;
      diff.add({
        'side': 'new',
        'unit': unitName,
        'line': lineNum,
        'text': newLines[j],
      });
      changedNew.add((unitName, lineNum));
      j++;
    }
  }
  while (i < m) {
    final lineNum = i + 1;
    diff.add({
      'side': 'old',
      'unit': unitName,
      'line': lineNum,
      'text': oldLines[i],
    });
    deletedOld.add((unitName, lineNum));
    i++;
  }
  while (j < n) {
    final lineNum = j + 1;
    diff.add({
      'side': 'new',
      'unit': unitName,
      'line': lineNum,
      'text': newLines[j],
    });
    changedNew.add((unitName, lineNum));
    j++;
  }
}

/// Registered read step `reviewPacket` for the default workflow.
ReadStepResult runReviewPacketReadStep(ReadStepContext ctx) {
  final stored = ctx.graph.byId[ctx.id]!;
  final kindSpec = ctx.graph.kindOf(ctx.id);
  final status = ctx.graph.statusOf(ctx.id);

  final allowedStatuses = kindSpec.readStepStatuses[ctx.stepName];
  if (allowedStatuses == null) {
    return (
      data: null,
      plain: null,
      diagnostics: [
        Diagnostic(
          location: ctx.id,
          rule: 'review.unsupported',
          reason:
              'Record "${ctx.id}" (format ${stored.item.fields['format']}) does not support "${ctx.command}".',
          repair:
              'Run "${ctx.command}" only on records whose workflow version enables structured review.',
        ),
      ],
    );
  }
  if (!allowedStatuses.contains(status)) {
    return (
      data: null,
      plain: null,
      diagnostics: [
        Diagnostic(
          location: ctx.id,
          field: 'status',
          rule: 'review.status',
          reason:
              'Cannot run "${ctx.command}" on "${ctx.id}" in status "$status"; requires status in: ${allowedStatuses.join(', ')}.',
          repair:
              'Submit the record for review before generating a review packet.',
        ),
      ],
    );
  }

  final replay = ctx.graph.replays[ctx.id];
  final submitPosition =
      replay?.currentStatusPosition ??
      _activeSubmitPosition(
        (stored.item.fields['history'] as List).cast<Fields>(),
        status,
      );
  if (submitPosition == null) {
    return (
      data: null,
      plain: null,
      diagnostics: [
        Diagnostic(
          location: ctx.id,
          field: 'history',
          rule: 'review.submit_missing',
          reason:
              'Could not determine the active submission event for "${ctx.id}".',
          repair:
              'Verify the record history includes a transition into "$status".',
        ),
      ],
    );
  }

  final prior =
      (replay?.state[reviewStateKey] as ReviewHistoryState?) ??
      ReviewHistoryState();
  final round = prior.completedRounds + 1;
  final snapshot = buildReviewSnapshot(stored.item, ctx.graph.codec);
  final newUnits = expandSnapshotUnits(snapshot, kindSpec, ctx.graph.codec);

  if (round == 1) {
    final policyState = proposalPolicyStateOf(ctx.graph, ctx.id);
    final linesPayload = <Map<String, Object?>>[
      for (final unit in newUnits)
        for (var i = 0; i < unit.lines.length; i++)
          {'unit': unit.name, 'line': i + 1, 'text': unit.lines[i]},
    ];

    final payload = <String, Object?>{
      'id': ctx.id,
      'revision': stored.revision,
      'submit': submitPosition,
      'round': 1,
      if (policyState?.maxLevel != null) 'risk': policyState!.maxLevel,
      if (policyState != null && policyState.maxRank > 0)
        'rank': policyState.maxRank,
      if (policyState != null && policyState.levelSources.isNotEmpty)
        'levelSources': policyState.levelSources,
      if (policyState?.pinnedPolicy != null)
        'acceptancePolicy': policyState!.pinnedPolicy,
      'lines': linesPayload,
      'findings': const <Map<String, Object?>>[],
    };

    final buffer = StringBuffer()
      ..writeln('ID: ${ctx.id}')
      ..writeln('Revision: ${stored.revision}')
      ..writeln('Submit: $submitPosition')
      ..writeln('Round: 1');
    if (policyState?.maxLevel != null) {
      buffer.writeln('Risk: ${policyState!.maxLevel}');
    }
    if (policyState?.pinnedPolicy != null) {
      final ap = policyState!.pinnedPolicy!;
      buffer.writeln(
        'Acceptance minimum: ${ap['acceptanceMinimum']} (rank ${ap['acceptanceMinimumRank']})',
      );
    }
    buffer
      ..writeln()
      ..writeln('Lines:');
    for (final row in linesPayload) {
      final unit = row['unit'] as String;
      final line = row['line'] as int;
      final text = escapeControlChars(row['text'] as String);
      buffer.writeln('$unit:$line: $text');
    }

    return (
      data: payload,
      plain: buffer.toString(),
      diagnostics: const <Diagnostic>[],
    );
  }

  final oldUnits = expandSnapshotUnits(
    prior.lastSnapshot!,
    kindSpec,
    ctx.graph.codec,
  );
  final diffResult = diffReviewUnits(oldUnits, newUnits);
  final sortedFindings = prior.sortedFindings();
  final findingsPayload = [for (final f in sortedFindings) f.toPacketJson()];
  final policyState = proposalPolicyStateOf(ctx.graph, ctx.id);

  final payload = <String, Object?>{
    'id': ctx.id,
    'revision': stored.revision,
    'submit': submitPosition,
    'round': round,
    if (policyState?.maxLevel != null) 'risk': policyState!.maxLevel,
    if (policyState != null && policyState.maxRank > 0)
      'rank': policyState.maxRank,
    if (policyState != null && policyState.levelSources.isNotEmpty)
      'levelSources': policyState.levelSources,
    if (policyState?.pinnedPolicy != null)
      'acceptancePolicy': policyState!.pinnedPolicy,
    'diff': diffResult.diff,
    'findings': findingsPayload,
  };

  final buffer = StringBuffer()
    ..writeln('ID: ${ctx.id}')
    ..writeln('Revision: ${stored.revision}')
    ..writeln('Submit: $submitPosition')
    ..writeln('Round: $round');
  if (policyState?.maxLevel != null) {
    buffer.writeln('Risk: ${policyState!.maxLevel}');
  }
  if (policyState?.pinnedPolicy != null) {
    final ap = policyState!.pinnedPolicy!;
    buffer.writeln(
      'Acceptance minimum: ${ap['acceptanceMinimum']} (rank ${ap['acceptanceMinimumRank']})',
    );
  }
  buffer
    ..writeln()
    ..writeln('Diff:');
  if (diffResult.diff.isEmpty) {
    buffer.writeln('(none)');
  } else {
    for (final row in diffResult.diff) {
      final side = row['side'] as String;
      final unit = row['unit'] as String;
      final line = row['line'] as int;
      final text = escapeControlChars(row['text'] as String);
      buffer.writeln('$side $unit:$line: $text');
    }
  }

  buffer
    ..writeln()
    ..writeln('Findings:');
  if (sortedFindings.isEmpty) {
    buffer.writeln('(none)');
  } else {
    for (final f in sortedFindings) {
      final at = f.at;
      buffer.writeln(
        '- ${f.id} [${f.disposition}] (${f.severity} ${f.findingClass}, '
        'round ${f.round}, ${at['side']} ${at['unit']}:${at['line']})',
      );
      buffer.writeln('  likelihood: ${escapeControlChars(f.likelihood)}');
      buffer.writeln('  trigger: ${escapeControlChars(f.trigger)}');
      buffer.writeln('  effect: ${escapeControlChars(f.effect)}');
      for (final d in f.decisions) {
        buffer.writeln(
          '  decision (round ${d['round']}, ${d['result']}): '
          '${escapeControlChars(d['reason'] as String)}',
        );
      }
    }
  }

  return (
    data: payload,
    plain: buffer.toString(),
    diagnostics: const <Diagnostic>[],
  );
}

/// Live transition check `reviewVerdict`: validates report JSON from
/// `--text-file`, enforces verdict selection, and attaches the stored report
/// (including snapshot) to the event.
TransitionPrepareResult prepareReviewVerdict(TransitionPrepareContext ctx) {
  TransitionPrepareResult fail(
    String rule,
    String reason,
    String repair, {
    String? field,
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
        repair: repair,
      ),
    ],
  );

  final rawInput = ctx.rawInput;
  if (rawInput == null) {
    return fail(
      'review.report_missing',
      'Missing structured review report input.',
      'Supply a JSON review report via --text-file.',
      field: 'text-file',
    );
  }

  final Object? decoded;
  try {
    decoded = strictJsonDecode(rawInput);
  } on FormatException catch (error) {
    return fail(
      'review.report_json',
      'Invalid review report JSON: ${error.message}',
      'Provide one valid UTF-8 JSON object without duplicate keys.',
      field: 'text-file',
    );
  }
  if (decoded is! Map<String, Object?>) {
    return fail(
      'review.report_shape',
      'Review report must be a JSON object.',
      'Provide a JSON object with id, revision, submit, round, findings, and decisions.',
      field: 'text-file',
    );
  }

  final stored = ctx.graph.byId[ctx.id]!;
  final kindSpec = ctx.graph.kindOf(ctx.id);
  final replay = ctx.graph.replays[ctx.id]!;
  final submitPosition = replay.currentStatusPosition;
  if (submitPosition == null) {
    return fail(
      'review.submit_missing',
      'Cannot locate active submission position for "${ctx.id}".',
      'Submit the record before recording a verdict.',
      field: 'history',
    );
  }

  final priorState =
      ((replay.state[reviewStateKey] as ReviewHistoryState?) ??
              ReviewHistoryState())
          .copy();
  final snapshot = buildReviewSnapshot(stored.item, ctx.graph.codec);

  final reportFieldName = _structuredJsonFieldName(
    ctx.graph.workflow,
    ctx.transition,
  );
  if (reportFieldName == null) {
    return fail(
      'review.report_field_missing',
      'Transition "${ctx.transition.action}" declares no structured JSON evidence field.',
      'Declare one EvidenceKind.structuredJson field in transition.requiredFields.',
    );
  }

  final newAdvice = <ReviewFindingRecord>[];
  final evaluated = _evaluateReport(
    reportObj: decoded,
    isReplay: false,
    id: ctx.id,
    expectedRevision: stored.revision,
    expectedSubmit: submitPosition,
    priorState: priorState,
    snapshot: snapshot,
    item: stored.item,
    codec: ctx.graph.codec,
    kindSpec: kindSpec,
    transition: ctx.transition,
    fieldLabel: reportFieldName,
    newAdviceOut: newAdvice,
  );
  if (evaluated.diagnostic != null) {
    return (
      eventFields: const {},
      sectionEdits: const {},
      extraResultData: const {},
      diagnostics: [evaluated.diagnostic!],
    );
  }

  final storedReport = <String, Object?>{
    'id': decoded['id'],
    'revision': decoded['revision'],
    'submit': decoded['submit'],
    'round': decoded['round'],
    'findings': decoded['findings'],
    'decisions': decoded['decisions'],
    'snapshot': snapshot,
  };

  final sectionEdits = <String, String>{};
  final adviceSection = ctx.transition.adviceSection;
  if (adviceSection != null && newAdvice.isNotEmpty) {
    final currentNotes = stored.item.sections[adviceSection];
    if (currentNotes != null) {
      final lines = <String>[
        for (final entry in newAdvice)
          '  - ${entry.id} ${escapeControlCharsInJson(jsonEncode(entry.toAdviceJson()))}',
      ];
      sectionEdits[adviceSection] = currentNotes == 'None.'
          ? lines.join('\n')
          : '$currentNotes\n${lines.join('\n')}';
    }
  }

  return (
    eventFields: {reportFieldName: storedReport},
    sectionEdits: sectionEdits,
    extraResultData: const {},
    diagnostics: const [],
  );
}

/// Prompt-augment hook `reviewAdvice`: derives all advice from review history
/// (never editable Notes), formats escaped scenarios for confirmation on
/// stderr, and attaches `advice` to preview and acceptance JSON output.
PromptAugmentResult augmentAcceptWithReviewAdvice(PromptAugmentContext ctx) {
  final replay = ctx.graph.replays[ctx.id];
  final prior =
      (replay?.state[reviewStateKey] as ReviewHistoryState?) ??
      ReviewHistoryState();
  final adviceRecords = prior.sortedAdvice();
  final adviceJson = [for (final f in adviceRecords) f.toAdviceJson()];

  final buffer = StringBuffer();
  if (adviceRecords.isEmpty) {
    buffer.writeln('Advice: none');
  } else {
    buffer.writeln('Advice:');
    for (final f in adviceRecords) {
      final at = f.at;
      buffer.writeln(
        '- ${f.id} (round ${f.round}, ${f.severity} ${f.findingClass}, '
        '${at['side']} ${at['unit']}:${at['line']})',
      );
      buffer.writeln('  likelihood: ${escapeControlChars(f.likelihood)}');
      buffer.writeln('  trigger: ${escapeControlChars(f.trigger)}');
      buffer.writeln('  effect: ${escapeControlChars(f.effect)}');
      if (f.adviceReason != null) {
        buffer.writeln('  reason: ${escapeControlChars(f.adviceReason!)}');
      }
    }
  }

  return (
    promptSection: buffer.toString(),
    extraResultData: {'advice': adviceJson},
  );
}

/// Replay check `reviewVerdict`: validates each stored review event's
/// structured report, snapshot, findings, decisions, verdict, and (for passes)
/// snapshot locks.
Diagnostic? replayReviewVerdict(ReplayCheckContext ctx) {
  final reportFieldName = _structuredJsonFieldName(
    ctx.workflow,
    ctx.transition,
  );
  if (reportFieldName == null) {
    return Diagnostic(
      location: ctx.id,
      field: ctx.fieldLabel,
      rule: 'review.report_field_missing',
      reason:
          'Transition "${ctx.action}" declares no structured JSON evidence field.',
      repair: 'Declare one EvidenceKind.structuredJson field in transition.requiredFields.',
    );
  }
  final rawReport = ctx.event[reportFieldName];
  if (rawReport is! Map<String, Object?>) {
    return Diagnostic(
      location: ctx.id,
      field: ctx.fieldLabel,
      rule: 'review.report_missing',
      reason:
          'Event ${ctx.position} is missing a valid "$reportFieldName" object.',
      repair:
          'Restore the structured review report "$reportFieldName" for event ${ctx.position}.',
    );
  }

  final submitPosition = ctx.statusEntryPosition;
  if (submitPosition == null) {
    return Diagnostic(
      location: ctx.id,
      field: ctx.fieldLabel,
      rule: 'review.submit_missing',
      reason:
          'Event ${ctx.position} has no active submission position during replay.',
      repair: 'Restore the preceding submission event in history.',
    );
  }

  final validatedSnapshot = _validateStoredSnapshot(
    rawSnapshot: rawReport['snapshot'],
    id: ctx.id,
    fieldLabel: ctx.fieldLabel,
    position: ctx.position,
    kindSpec: ctx.kindSpec,
    codec: ctx.codec,
  );
  if (validatedSnapshot.diagnostic != null) {
    return validatedSnapshot.diagnostic!;
  }
  final snapshot = validatedSnapshot.snapshot!;

  final priorState =
      (ctx.state[reviewStateKey] as ReviewHistoryState?) ??
      ReviewHistoryState();
  final workingState = priorState.copy();

  final evaluated = _evaluateReport(
    reportObj: rawReport,
    isReplay: true,
    id: ctx.id,
    expectedRevision: null,
    expectedSubmit: submitPosition,
    priorState: workingState,
    snapshot: snapshot,
    item: ctx.item,
    codec: ctx.codec,
    kindSpec: ctx.kindSpec,
    transition: ctx.transition,
    fieldLabel: ctx.fieldLabel,
  );
  if (evaluated.diagnostic != null) {
    return evaluated.diagnostic!;
  }

  // On a pass event, verify that the event's recorded locks match this round's
  // stored snapshot and immutable identity fields.
  if (ctx.transition.lockEffect == LockEffect.computeAndSet) {
    final locksFieldName = _locksFieldName(ctx.workflow, ctx.transition);
    final eventLocks = locksFieldName == null
        ? null
        : parseLocksMap(ctx.event[locksFieldName], ctx.kindSpec, ctx.workflow);
    final expectedLocks = _computeSnapshotLocks(
      snapshot: snapshot,
      item: ctx.item,
      kindSpec: ctx.kindSpec,
      codec: ctx.codec,
    );
    if (eventLocks == null || !lockMapsEqual(eventLocks, expectedLocks)) {
      return Diagnostic(
        location: ctx.id,
        field: ctx.fieldLabel,
        rule: 'review.snapshot_locks_mismatch',
        reason:
            'Pass event ${ctx.position} locks do not match its recorded review snapshot.',
        repair: 'Restore the pass event locks or snapshot from a valid review.',
      );
    }
  }

  ctx.state[reviewStateKey] = workingState;
  return null;
}

({Diagnostic? diagnostic}) _evaluateReport({
  required Map<String, Object?> reportObj,
  required bool isReplay,
  required String id,
  required String? expectedRevision,
  required int expectedSubmit,
  required ReviewHistoryState priorState,
  required List<Map<String, String>> snapshot,
  required Item item,
  required DocumentCodec codec,
  required KindSpec kindSpec,
  required TransitionSpec transition,
  required String fieldLabel,
  List<ReviewFindingRecord>? newAdviceOut,
}) {
  Diagnostic fail(String rule, String reason, String repair) => Diagnostic(
    location: id,
    field: fieldLabel,
    rule: rule,
    reason: reason,
    repair: repair,
  );

  final expectedKeys = isReplay ? _reportStoredKeys : _reportInputKeys;
  if (!_hasExactKeys(reportObj, expectedKeys)) {
    return (
      diagnostic: fail(
        'review.report_keys',
        'Review report keys do not match expected ${expectedKeys.toList()}.',
        'Include exactly the required report fields with no extra or missing keys.',
      ),
    );
  }

  final reportId = reportObj['id'];
  if (reportId is! String || reportId != id) {
    return (
      diagnostic: fail(
        'review.report_id',
        'Report id "$reportId" does not match target "$id".',
        'Regenerate the review packet for "$id" and submit a matching report.',
      ),
    );
  }

  final reportRev = reportObj['revision'];
  if (reportRev is! String || reportRev.trim().isEmpty) {
    return (
      diagnostic: fail(
        'review.report_revision',
        'Report revision must be a nonblank string.',
        'Copy the exact revision from the current review packet.',
      ),
    );
  }
  if (expectedRevision != null && reportRev != expectedRevision) {
    return (
      diagnostic: fail(
        'review.report_stale_revision',
        'Report revision "$reportRev" does not match current revision "$expectedRevision".',
        'Regenerate the review packet and submit against the current revision.',
      ),
    );
  }

  final reportSubmit = reportObj['submit'];
  if (reportSubmit is! int || reportSubmit != expectedSubmit) {
    return (
      diagnostic: fail(
        'review.report_submit',
        'Report submit position "$reportSubmit" does not match active submission $expectedSubmit.',
        'Regenerate the review packet for the current submission.',
      ),
    );
  }

  final expectedRound = priorState.completedRounds + 1;
  final reportRound = reportObj['round'];
  if (reportRound is! int || reportRound != expectedRound) {
    return (
      diagnostic: fail(
        'review.report_round',
        'Report round "$reportRound" does not match expected round $expectedRound.',
        'Submit the report for round $expectedRound.',
      ),
    );
  }

  final rawFindings = reportObj['findings'];
  if (rawFindings is! List) {
    return (
      diagnostic: fail(
        'review.report_findings',
        'Report "findings" must be a JSON array.',
        'Provide a list of findings (or [] when none).',
      ),
    );
  }

  final rawDecisions = reportObj['decisions'];
  if (rawDecisions is! List) {
    return (
      diagnostic: fail(
        'review.report_decisions',
        'Report "decisions" must be a JSON array.',
        'Provide a list of decisions (or [] when no earlier blockers are open).',
      ),
    );
  }

  // Expand snapshot units and (for round >= 2) compute the diff against the
  // last completed round for citation validation and changed-scope checks.
  final newUnits = expandSnapshotUnits(snapshot, kindSpec, codec);
  final newUnitLines = <String, List<String>>{
    for (final u in newUnits) u.name: u.lines,
  };
  Map<String, List<String>> oldUnitLines = const {};
  ReviewDiffResult? diffResult;
  if (expectedRound >= 2) {
    final prevSnapshot = priorState.lastSnapshot;
    if (prevSnapshot == null) {
      return (
        diagnostic: fail(
          'review.baseline_missing',
          'Missing baseline snapshot from round ${expectedRound - 1}.',
          'Restore the completed previous review round before submitting round $expectedRound.',
        ),
      );
    }
    final oldUnits = expandSnapshotUnits(prevSnapshot, kindSpec, codec);
    oldUnitLines = <String, List<String>>{
      for (final u in oldUnits) u.name: u.lines,
    };
    diffResult = diffReviewUnits(oldUnits, newUnits);
  }

  // Validate decisions against currently open blockers.
  final openBefore = priorState.openBlockerIds;
  final seenDecisionIds = <String>{};
  final parsedDecisions = <({String id, String result, String reason})>[];
  for (var i = 0; i < rawDecisions.length; i++) {
    final entry = rawDecisions[i];
    if (entry is! Map<String, Object?> ||
        !_hasExactKeys(entry, reviewDecisionKeys)) {
      return (
        diagnostic: fail(
          'review.decision_shape',
          'Decision ${i + 1} must be an object with id, result, and reason.',
          'Supply exact keys id, result, and reason for every decision.',
        ),
      );
    }
    final targetId = entry['id'];
    final result = entry['result'];
    final reason = entry['reason'];
    if (targetId is! String || targetId.trim().isEmpty) {
      return (
        diagnostic: fail(
          'review.decision_id',
          'Decision ${i + 1} must have a nonblank string id.',
          'Reference an open finding ID string such as "1.1".',
        ),
      );
    }
    if (result is! String || !validReviewDecisionResults.contains(result)) {
      return (
        diagnostic: fail(
          'review.decision_result',
          'Decision for "$targetId" has invalid result "$result".',
          'Use one of: open, resolved, advice.',
        ),
      );
    }
    if (reason is! String || reason.trim().isEmpty) {
      return (
        diagnostic: fail(
          'review.decision_reason',
          'Decision for "$targetId" must have a nonblank reason.',
          'Explain why "$targetId" is $result.',
        ),
      );
    }
    if (!seenDecisionIds.add(targetId)) {
      return (
        diagnostic: fail(
          'review.decision_duplicate',
          'Duplicate decision for finding "$targetId".',
          'Include each open blocker ID at most once.',
        ),
      );
    }
    if (!openBefore.contains(targetId)) {
      return (
        diagnostic: fail(
          'review.decision_target',
          'Decision target "$targetId" is not an open blocker from the previous round.',
          'Decide only currently open blockers; open a new finding for a new issue.',
        ),
      );
    }
    parsedDecisions.add((id: targetId, result: result, reason: reason));
  }

  final missingDecisions =
      openBefore.where((id) => !seenDecisionIds.contains(id)).toList()..sort();
  if (missingDecisions.isNotEmpty) {
    return (
      diagnostic: fail(
        'review.decision_missing',
        'Missing decisions for open blockers: ${missingDecisions.join(', ')}.',
        'Supply an open, resolved, or advice decision for every open blocker.',
      ),
    );
  }

  final newAdvice = <ReviewFindingRecord>[];
  for (final decision in parsedDecisions) {
    final existing = priorState.findingsById[decision.id]!;
    existing.decisions.add({
      'round': expectedRound,
      'result': decision.result,
      'reason': decision.reason,
    });
    existing.disposition = decision.result;
    if (decision.result == 'advice') {
      existing.adviceReason = decision.reason;
      newAdvice.add(existing);
    }
  }

  // Validate new findings using the shared core validator.
  for (var i = 0; i < rawFindings.length; i++) {
    final entry = rawFindings[i];
    final findingId = '$expectedRound.${i + 1}';
    final coreCheck = validateReviewFindingCore(
      entry,
      label: 'Finding $findingId',
      fail: fail,
    );
    if (coreCheck.diagnostic != null) {
      return (diagnostic: coreCheck.diagnostic);
    }
    final core = coreCheck.finding!;
    final severity = core.severity;
    final findingClass = core.findingClass;
    final side = core.side;
    final unit = core.unit;
    final line = core.line;
    if (unit is! String || unit.trim().isEmpty) {
      return (
        diagnostic: fail(
          'review.citation_unit',
          'Finding $findingId citation unit must be a nonblank string.',
          'Cite a valid comparison unit from the review packet.',
        ),
      );
    }

    bool inChangedScope;
    if (expectedRound == 1) {
      if (side != 'new') {
        return (
          diagnostic: fail(
            'review.citation_round_one_side',
            'Round 1 finding $findingId cannot cite side "$side"; only "new" is valid.',
            'Cite a line on side "new" in round 1.',
          ),
        );
      }
      final unitLines = newUnitLines[unit];
      if (unitLines == null || line > unitLines.length) {
        return (
          diagnostic: fail(
            'review.citation_bounds',
            'Finding $findingId cites out-of-range $side $unit:$line.',
            'Cite an existing unit and line within the reviewed snapshot.',
          ),
        );
      }
      inChangedScope = true;
    } else if (side == 'old') {
      final unitLines = oldUnitLines[unit];
      if (unitLines == null || line > unitLines.length) {
        return (
          diagnostic: fail(
            'review.citation_bounds',
            'Finding $findingId cites out-of-range old $unit:$line.',
            'Cite a deleted line from the previous round snapshot.',
          ),
        );
      }
      if (!diffResult!.deletedOldLines.contains((unit, line))) {
        return (
          diagnostic: fail(
            'review.citation_old_unchanged',
            'Finding $findingId cites unchanged old line $unit:$line; old citations are valid only for deletions.',
            'Cite the corresponding line on side "new" or cite an actual deleted line on side "old".',
          ),
        );
      }
      inChangedScope = true;
    } else {
      final unitLines = newUnitLines[unit];
      if (unitLines == null || line > unitLines.length) {
        return (
          diagnostic: fail(
            'review.citation_bounds',
            'Finding $findingId cites out-of-range new $unit:$line.',
            'Cite an existing unit and line within the current snapshot.',
          ),
        );
      }
      inChangedScope = diffResult!.changedNewLines.contains((unit, line));
    }

    final blocks = isBlockingReviewFinding(
      severity: severity,
      findingClass: findingClass,
      inChangedScope: inChangedScope,
    );

    final record = ReviewFindingRecord(
      id: findingId,
      round: expectedRound,
      position: i + 1,
      severity: severity,
      findingClass: findingClass,
      likelihood: core.likelihood,
      trigger: core.trigger,
      effect: core.effect,
      at: {'side': side, 'unit': unit, 'line': line},
      disposition: blocks ? 'open' : 'advice',
    );
    priorState.findingsById[findingId] = record;
    if (!blocks) {
      newAdvice.add(record);
    }
  }

  // Check whether blocking open questions exist in this round's snapshot.
  final hasBlockingQuestions = _snapshotHasBlockingQuestions(
    snapshot: snapshot,
    kindSpec: kindSpec,
  );

  final remainingBlockers = priorState
      .sortedFindings()
      .where((f) => f.disposition == 'open')
      .toList();
  final mustRequest = remainingBlockers.isNotEmpty || hasBlockingQuestions;
  final role = transition.verdictRole;
  if (role == null) {
    return (
      diagnostic: fail(
        'review.verdict_role',
        'Transition "${transition.action}" uses reviewVerdict without an explicit verdictRole.',
        'Set verdictRole to VerdictRole.pass or VerdictRole.request on "${transition.action}".',
      ),
    );
  }
  final isPassTransition = role == VerdictRole.pass;

  if (mustRequest && isPassTransition) {
    final requestAction = _siblingReviewAction(
      kindSpec,
      transition,
      VerdictRole.request,
    );
    final reasons = <String>[
      if (remainingBlockers.isNotEmpty)
        'open blockers: ${remainingBlockers.map((f) => f.id).join(', ')}',
      if (hasBlockingQuestions) 'blocking open questions remain',
    ];
    final requiredText = requestAction == null
        ? 'a request transition is required'
        : 'required action is "$requestAction"';
    final repairText = requestAction == null
        ? 'Use the workflow request transition with this report instead of "${transition.action}".'
        : 'Run "$requestAction" with this report instead of "${transition.action}".';
    return (
      diagnostic: fail(
        'review.verdict_mismatch',
        'Cannot run "${transition.action}" while ${reasons.join(' and ')}; $requiredText.',
        repairText,
      ),
    );
  }

  if (!mustRequest && !isPassTransition) {
    final passAction = _siblingReviewAction(
      kindSpec,
      transition,
      VerdictRole.pass,
    );
    final requiredText = passAction == null
        ? 'a pass transition is required'
        : 'required action is "$passAction"';
    final repairText = passAction == null
        ? 'Use the workflow pass transition with this report instead of "${transition.action}".'
        : 'Run "$passAction" with this report instead of "${transition.action}".';
    return (
      diagnostic: fail(
        'review.verdict_mismatch',
        'Cannot run "${transition.action}" when no open blockers or blocking open questions remain; $requiredText.',
        repairText,
      ),
    );
  }

  newAdvice.sort(_compareFindings);
  newAdviceOut?.addAll(newAdvice);
  priorState.completedRounds = expectedRound;
  priorState.lastSnapshot = snapshot;
  return (diagnostic: null);
}

({List<Map<String, String>>? snapshot, Diagnostic? diagnostic})
_validateStoredSnapshot({
  required Object? rawSnapshot,
  required String id,
  required String fieldLabel,
  required int position,
  required KindSpec kindSpec,
  required DocumentCodec codec,
}) {
  final workflow = codec.workflow;
  Diagnostic fail(String rule, String reason) => Diagnostic(
    location: id,
    field: fieldLabel,
    rule: rule,
    reason: 'Event $position: $reason',
    repair: 'Restore a valid review snapshot for event $position.',
  );

  if (rawSnapshot is! List) {
    return (
      snapshot: null,
      diagnostic: fail(
        'review.snapshot_shape',
        'Report snapshot must be a list of name/text pairs.',
      ),
    );
  }

  final expectedNames = <String>[
    workflow.titleLockKey,
    workflow.summaryFieldName,
    for (final s in kindSpec.sections)
      if (kindSpec.lockedSections.contains(s.name)) s.name,
  ];
  if (rawSnapshot.length != expectedNames.length) {
    return (
      snapshot: null,
      diagnostic: fail(
        'review.snapshot_sections',
        'Report snapshot must list ${expectedNames.join(', ')} in order.',
      ),
    );
  }

  final lastSectionName = kindSpec.sections.isEmpty
      ? null
      : kindSpec.sections.last.name;
  final validated = <Map<String, String>>[];

  for (var i = 0; i < expectedNames.length; i++) {
    final entry = rawSnapshot[i];
    if (entry is! Map<String, Object?> ||
        !_hasExactKeys(entry, _snapshotPairKeys)) {
      return (
        snapshot: null,
        diagnostic: fail(
          'review.snapshot_entry',
          'Snapshot entry ${i + 1} must be an object with name and text.',
        ),
      );
    }
    final name = entry['name'];
    final text = entry['text'];
    if (name is! String || text is! String) {
      return (
        snapshot: null,
        diagnostic: fail(
          'review.snapshot_entry',
          'Snapshot entry ${i + 1} name and text must be strings.',
        ),
      );
    }
    if (name != expectedNames[i]) {
      return (
        snapshot: null,
        diagnostic: fail(
          'review.snapshot_order',
          'Snapshot entry ${i + 1} expected "${expectedNames[i]}", found "$name".',
        ),
      );
    }

    if (name == workflow.titleLockKey) {
      if (text.trim().isEmpty ||
          text.startsWith('\uFEFF') ||
          text.contains('\n') ||
          text.contains('\r') ||
          text.contains('\x00')) {
        return (
          snapshot: null,
          diagnostic: fail(
            'review.snapshot_title',
            'Snapshot title must be a nonblank single line.',
          ),
        );
      }
    } else if (name == workflow.summaryFieldName) {
      if (text.trim().isEmpty ||
          text.startsWith('\uFEFF') ||
          text.contains('\n') ||
          text.contains('\r') ||
          text.contains('\x00') ||
          text.runes.length > workflow.summaryMaxScalarLength) {
        return (
          snapshot: null,
          diagnostic: fail(
            'review.snapshot_summary',
            'Snapshot summary is invalid.',
          ),
        );
      }
    } else {
      final sectionSpec = kindSpec.sectionByName(name)!;
      final body = _extractRawSectionBody(
        name: name,
        rawText: text,
        isLastSection: name == lastSectionName,
      );
      if (body == null) {
        return (
          snapshot: null,
          diagnostic: fail(
            'review.snapshot_section',
            'Snapshot section "$name" has invalid heading or separator boundaries.',
          ),
        );
      }
      try {
        validateSectionBody(sectionSpec, body, codec);
      } on FormatException catch (error) {
        return (
          snapshot: null,
          diagnostic: fail(
            'review.snapshot_section',
            'Snapshot section "$name" is invalid: ${error.message}',
          ),
        );
      }
    }

    validated.add({'name': name, 'text': text});
  }

  return (snapshot: validated, diagnostic: null);
}

String? _extractRawSectionBody({
  required String name,
  required String rawText,
  required bool isLastSection,
}) {
  if (rawText.startsWith('\uFEFF') ||
      rawText.contains('\x00') ||
      rawText.contains('\r')) {
    return null;
  }
  final prefix = '## $name\n\n';
  final suffix = isLastSection ? '\n' : '\n\n';
  if (!rawText.startsWith(prefix) || !rawText.endsWith(suffix)) {
    return null;
  }
  final bodyEnd = rawText.length - suffix.length;
  if (bodyEnd < prefix.length) return null;
  return rawText.substring(prefix.length, bodyEnd);
}

bool _snapshotHasBlockingQuestions({
  required List<Map<String, String>> snapshot,
  required KindSpec kindSpec,
}) {
  final qSpec = firstOpenQuestionsSection(kindSpec);
  if (qSpec == null) return false;
  final lastSectionName = kindSpec.sections.isEmpty
      ? null
      : kindSpec.sections.last.name;
  for (final pair in snapshot) {
    if (pair['name'] == qSpec.name) {
      final body = _extractRawSectionBody(
        name: qSpec.name,
        rawText: pair['text']!,
        isLastSection: qSpec.name == lastSectionName,
      );
      if (body == null) return false;
      return parseOpenQuestions(body);
    }
  }
  return false;
}

Map<String, String> _computeSnapshotLocks({
  required List<Map<String, String>> snapshot,
  required Item item,
  required KindSpec kindSpec,
  required DocumentCodec codec,
}) {
  final workflow = codec.workflow;
  final byName = {for (final pair in snapshot) pair['name']!: pair['text']!};
  final identityValues = [
    for (final key in workflow.identityLockFields) '${item.fields[key]}',
    if (kindSpec.allowsAssignee && item.fields.containsKey('assignee'))
      'assignee=${item.fields['assignee']}',
  ].join('\n');

  final result = <String, String>{
    for (final section in kindSpec.sections)
      if (kindSpec.lockedSections.contains(section.name))
        section.name: codec.sha256Hex(byName[section.name]!),
  };
  for (final extra in workflow.lockExtraFields) {
    if (extra == workflow.titleLockKey) {
      result[extra] = codec.sha256Hex(byName[workflow.titleLockKey]!);
    } else if (extra == workflow.identityLockKey) {
      result[extra] = codec.sha256Hex(identityValues);
    } else if (byName.containsKey(extra)) {
      result[extra] = codec.sha256Hex(byName[extra]!);
    } else {
      result[extra] = codec.sha256Hex('${item.fields[extra]}');
    }
  }
  return result;
}

String? _structuredJsonFieldName(Workflow workflow, TransitionSpec transition) {
  for (final fieldName in transition.requiredFields) {
    if (workflow.evidenceFields[fieldName]?.kind ==
        EvidenceKind.structuredJson) {
      return fieldName;
    }
  }
  return null;
}

String? _locksFieldName(Workflow workflow, TransitionSpec transition) {
  for (final fieldName in transition.requiredFields) {
    if (workflow.evidenceFields[fieldName]?.kind == EvidenceKind.locksMap) {
      return fieldName;
    }
  }
  return null;
}

String? _siblingReviewAction(
  KindSpec kindSpec,
  TransitionSpec current,
  VerdictRole targetRole,
) {
  final fromStatuses = current.from;
  for (final t in kindSpec.effectiveTransitions) {
    if (t.verdictRole != targetRole) continue;
    if (fromStatuses.isEmpty || t.from.any(fromStatuses.contains)) {
      return t.action;
    }
  }
  return null;
}

int? _activeSubmitPosition(List<Fields> history, String activeStatus) {
  for (var i = history.length - 1; i >= 0; i--) {
    final eventTo = history[i]['to'];
    if (eventTo != activeStatus) continue;
    if (i == 0 || history[i - 1]['to'] != activeStatus) {
      return i + 1;
    }
  }
  return null;
}

bool _hasExactKeys(Map<String, Object?> map, Set<String> expected) =>
    map.length == expected.length && map.keys.every(expected.contains);

/// Live transition check `proposalPolicy`: computes the proposal's effective
/// risk level (taking the max of triage hits, rated bullets, and any retained
/// prior submission floor) and pins the acceptance minimum and ordered workflow
/// source provenance on first submission.
TransitionPrepareResult prepareProposalPolicy(TransitionPrepareContext ctx) {
  TransitionPrepareResult fail(String rule, String reason, String repair) => (
    eventFields: const <String, Object?>{},
    sectionEdits: const <String, String>{},
    extraResultData: const <String, Object?>{},
    diagnostics: [
      Diagnostic(location: ctx.id, rule: rule, reason: reason, repair: repair),
    ],
  );

  final graph = ctx.graph;
  final workflow = graph.workflow;
  final kindSpec = graph.kindOf(ctx.id);
  final stored = graph.byId[ctx.id]!;
  final prev = proposalPolicyStateOf(graph, ctx.id);

  final triage = evaluateItemTriage(stored.item, graph.codec);
  if (triage == null) {
    return fail(
      'proposal.triage_missing',
      'Item "${ctx.id}" cannot compute proposal level without a designProfile.',
      'Ensure the format declares a designProfile and valid Design triage.',
    );
  }

  final sources = <String>[
    for (final hit in triage.hits)
      'trigger:${hit.triggerId}=${hit.answer}(${hit.minimumLevel})',
    for (final b in triage.ratedBullets) 'work:${b.rating}(${b.level})',
  ];

  var effectiveRank = triage.effectiveLevel.rank;
  var effectiveLevel = triage.effectiveLevel.id;
  if (prev != null && prev.maxRank > effectiveRank) {
    effectiveRank = prev.maxRank;
    effectiveLevel = prev.maxLevel!;
    sources.add('floor:$effectiveLevel');
  }

  final minLevelId = kindSpec.acceptanceMinimum;
  if (minLevelId == null) {
    return fail(
      'proposal.acceptance_minimum_missing',
      'Format "${kindSpec.formatId ?? kindSpec.name}" must declare acceptanceMinimum.',
      'Declare acceptanceMinimum on the format in the workflow.',
    );
  }
  final currentMinLevel = workflow.levelById(minLevelId);
  if (currentMinLevel == null) {
    return fail(
      'proposal.acceptance_minimum_unknown',
      'Unknown acceptanceMinimum level "$minLevelId".',
      'Use a level ID declared in workflow.levels.',
    );
  }

  final Fields pinnedPolicy;
  if (prev?.pinnedPolicy != null) {
    final pinnedMinRank = prev!.pinnedPolicy!['acceptanceMinimumRank'] as int;
    if (currentMinLevel.rank > pinnedMinRank) {
      return fail(
        'proposal.policy_drift',
        'Current workflow acceptanceMinimum "${currentMinLevel.id}" (rank ${currentMinLevel.rank}) would lower the pinned acceptance requirement "${prev.pinnedPolicy!['acceptanceMinimum']}" (rank $pinnedMinRank).',
        'Restore the pinned workflow/patch layers used at first submission.',
      );
    }
    pinnedPolicy = prev.pinnedPolicy!;
  } else {
    pinnedPolicy = <String, Object?>{
      'acceptanceMinimum': currentMinLevel.id,
      'acceptanceMinimumRank': currentMinLevel.rank,
      'sources': <Fields>[
        for (final s in workflow.policySources)
          {'name': s.name, 'sha256': s.sha256},
      ],
    };
  }

  String? policyField;
  for (final fieldName in ctx.transition.requiredFields) {
    if (workflow.evidenceFields[fieldName]?.kind ==
        EvidenceKind.structuredJson) {
      policyField = fieldName;
      break;
    }
  }
  if (policyField == null) {
    return fail(
      'proposal.missing_policy_field',
      'Transition "${ctx.transition.action}" must declare a structuredJson evidence field.',
      'Add a structuredJson evidence field to requiredFields.',
    );
  }

  final sealed = <String, Object?>{
    'level': effectiveLevel,
    'rank': effectiveRank,
    'sources': sources,
    'acceptance': pinnedPolicy,
  };

  return (
    eventFields: <String, Object?>{policyField: sealed},
    sectionEdits: const <String, String>{},
    extraResultData: <String, Object?>{
      'risk': effectiveLevel,
      'acceptancePolicy': pinnedPolicy,
    },
    diagnostics: const <Diagnostic>[],
  );
}

/// Offline replay invariant for `proposalPolicy`: verifies monotonic risk
/// floor retention and pinned acceptance policy structure.
Diagnostic? replayProposalPolicy(ReplayCheckContext ctx) {
  Diagnostic bad(String reason) => Diagnostic(
    location: ctx.id,
    field: ctx.fieldLabel,
    rule: 'proposal.policy_replay',
    reason: reason,
    repair: 'Restore the unmodified proposal policy submission event.',
  );

  String? policyField;
  for (final fieldName in ctx.transition.requiredFields) {
    if (ctx.workflow.evidenceFields[fieldName]?.kind ==
        EvidenceKind.structuredJson) {
      policyField = fieldName;
      break;
    }
  }
  if (policyField == null) return bad('Transition lacks structuredJson field.');
  final raw = ctx.event[policyField];
  if (raw is! Map<String, Object?>) {
    return bad('Proposal submission event is missing "$policyField".');
  }

  final level = raw['level'];
  final rank = raw['rank'];
  final sources = raw['sources'];
  final acceptance = raw['acceptance'];
  if (level is! String ||
      ctx.workflow.levelById(level) == null ||
      rank is! int ||
      rank != ctx.workflow.levelById(level)!.rank ||
      sources is! List ||
      acceptance is! Map<String, Object?>) {
    return bad('Proposal policy event has invalid level, rank, or acceptance.');
  }

  final minId = acceptance['acceptanceMinimum'];
  final minRank = acceptance['acceptanceMinimumRank'];
  final policySrcs = acceptance['sources'];
  if (minId is! String ||
      ctx.workflow.levelById(minId) == null ||
      minRank is! int ||
      minRank != ctx.workflow.levelById(minId)!.rank ||
      policySrcs is! List) {
    return bad('Proposal acceptance policy is malformed.');
  }

  final st = _proposalPolicyStateFor(ctx.state);
  if (rank < st.maxRank) {
    return bad(
      'Submitted proposal rank $rank cannot lower retained floor ${st.maxRank} ("${st.maxLevel}").',
    );
  }
  if (st.pinnedPolicy != null) {
    if (jsonEncode(acceptance) != jsonEncode(st.pinnedPolicy)) {
      return bad(
        'Pinned proposal acceptance policy changed across submissions.',
      );
    }
  } else {
    st.pinnedPolicy = acceptance;
  }

  st.maxRank = rank;
  st.maxLevel = level;
  st.levelSources = sources.whereType<String>().toList();
  return null;
}
