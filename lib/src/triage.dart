import 'codec.dart';
import 'graph.dart';
import 'integrity.dart';
import 'types.dart';
import 'core/workflow.dart';

class TriageRow {
  const TriageRow({
    required this.triggerId,
    required this.answer,
    required this.isHit,
    required this.location,
    required this.reason,
    required this.minimumLevel,
    required this.minimumRank,
  });

  final String triggerId;
  final String answer;
  final bool isHit;
  final String location;
  final String reason;
  final String minimumLevel;
  final int minimumRank;
}

class TriageEvaluation {
  const TriageEvaluation({
    required this.entries,
    required this.hits,
    required this.tier,
    required this.requiredBlocks,
    required this.triageLevel,
    required this.effectiveLevel,
    this.ratingValue,
    this.ratingLevel,
    this.ratedBullets = const [],
  });

  final List<TriageRow> entries;
  final List<TriageRow> hits;
  final String tier;
  final List<String> requiredBlocks;
  final LevelSpec triageLevel;
  final LevelSpec effectiveLevel;
  final String? ratingValue;
  final LevelSpec? ratingLevel;
  final List<RatedWorkBullet> ratedBullets;
}

typedef RatedWorkBullet = ({
  String rating,
  String level,
  int rank,
  String scope,
});

/// Parses and validates a `ratedBulletList` section (`- <rating> | <scope>`),
/// checking rating scale membership, nonblank unique single-line scopes, and
/// optional `[minWork, maxWork]` count bounds.
List<RatedWorkBullet> parseRatedBulletList(
  String body,
  Workflow workflow,
  String ratingScaleId, {
  String sectionName = 'Work',
  int? minWork,
  int? maxWork,
}) {
  final scale = workflow.ratingScaleById(ratingScaleId);
  if (scale == null) {
    throw FormatException(
      'Section "$sectionName" references unknown ratingScale "$ratingScaleId".',
    );
  }
  final trimmed = body.trim();
  if (trimmed.isEmpty) {
    throw FormatException(
      'Section "$sectionName" must contain at least ${minWork ?? 1} rated bullet(s).',
    );
  }
  final lines = body.split('\n');
  final bullets = <RatedWorkBullet>[];
  final seenScopes = <String>{};

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (!line.startsWith('- ')) {
      throw FormatException(
        'Section "$sectionName" line ${i + 1} must be a "- <rating> | <scope>" bullet.',
      );
    }
    final rest = line.substring(2);
    final pipe = rest.indexOf('|');
    if (pipe < 0) {
      throw FormatException(
        'Section "$sectionName" line ${i + 1} must separate rating and scope with "|".',
      );
    }
    final rating = rest.substring(0, pipe).trim();
    final scope = rest.substring(pipe + 1).trim();
    final option = scale.optionById(rating);
    if (option == null) {
      throw FormatException(
        'Section "$sectionName" line ${i + 1} has unknown rating "$rating"; '
        'expected one of: ${scale.values.map((v) => v.id).join(', ')}.',
      );
    }
    final levelSpec = workflow.levelById(option.level);
    if (levelSpec == null) {
      throw FormatException(
        'Rating "$rating" in scale "$ratingScaleId" references unknown level "${option.level}".',
      );
    }
    if (scope.isEmpty) {
      throw FormatException(
        'Section "$sectionName" line ${i + 1} must have a nonblank scope after "|".',
      );
    }
    if (!seenScopes.add(scope)) {
      throw FormatException(
        'Section "$sectionName" line ${i + 1} repeats scope "$scope"; scopes must be distinct.',
      );
    }
    bullets.add((
      rating: rating,
      level: levelSpec.id,
      rank: levelSpec.rank,
      scope: scope,
    ));
  }

  final effectiveMin = minWork ?? 1;
  if (bullets.length < effectiveMin) {
    throw FormatException(
      'Section "$sectionName" must contain at least $effectiveMin bullet(s) (found ${bullets.length}).',
    );
  }
  if (maxWork != null && bullets.length > maxWork) {
    throw FormatException(
      'Section "$sectionName" allows at most $maxWork bullet(s) (found ${bullets.length}).',
    );
  }
  return List<RatedWorkBullet>.unmodifiable(bullets);
}

/// Parses and validates a triage checklist against [workflow.triageTriggers]
/// and [profile]'s declared answer values.
List<TriageRow> parseTriageChecklist(
  String body,
  Workflow workflow,
  DesignProfileSpec profile, {
  String sectionLabel = 'Triage',
}) {
  final triggers = workflow.triageTriggers;
  if (triggers.isEmpty) {
    throw FormatException(
      '$sectionLabel requires workflow triageTriggers to be declared.',
    );
  }
  final lines = body.split('\n');
  if (lines.length != triggers.length) {
    throw FormatException(
      '$sectionLabel must contain exactly ${triggers.length} trigger rows in order: '
      '${triggers.map((t) => t.id).join(', ')}.',
    );
  }

  final hitSet = profile.hitAnswers.toSet();
  final allowedAnswers = [...profile.hitAnswers, ...profile.clearAnswers];
  final allowedSet = allowedAnswers.toSet();

  final rows = <TriageRow>[];
  for (var i = 0; i < triggers.length; i++) {
    final trigger = triggers[i];
    final line = lines[i];
    if (line.trim().isEmpty) {
      throw FormatException(
        '$sectionLabel line ${i + 1} is blank; expected "${trigger.id}: <${allowedAnswers.join('|')}> | <location> | <reason>".',
      );
    }
    final colon = line.indexOf(':');
    if (colon <= 0) {
      throw FormatException(
        '$sectionLabel line ${i + 1} must start with "${trigger.id}:", found "$line".',
      );
    }
    final key = line.substring(0, colon).trim();
    if (key != trigger.id) {
      throw FormatException(
        '$sectionLabel line ${i + 1} expected trigger "${trigger.id}", found "$key".',
      );
    }
    final rest = line.substring(colon + 1);
    final sep1 = rest.indexOf('|');
    if (sep1 < 0) {
      throw FormatException(
        '$sectionLabel line ${i + 1} ("${trigger.id}") must use "|" separators: '
        '"${trigger.id}: <${allowedAnswers.join('|')}> | <location> | <reason>".',
      );
    }
    final sep2 = rest.indexOf('|', sep1 + 1);
    if (sep2 < 0) {
      throw FormatException(
        '$sectionLabel line ${i + 1} ("${trigger.id}") must include both location and reason separated by "|".',
      );
    }
    final answer = rest.substring(0, sep1).trim();
    if (!allowedSet.contains(answer)) {
      throw FormatException(
        '$sectionLabel line ${i + 1} ("${trigger.id}") has invalid answer "$answer"; '
        'expected one of: ${allowedAnswers.join(', ')}.',
      );
    }
    final location = rest.substring(sep1 + 1, sep2).trim();
    if (location.isEmpty) {
      throw FormatException(
        '$sectionLabel line ${i + 1} ("${trigger.id}") must include a nonblank inspected location.',
      );
    }
    final reason = rest.substring(sep2 + 1).trim();
    if (reason.isEmpty) {
      throw FormatException(
        '$sectionLabel line ${i + 1} ("${trigger.id}") must include a nonblank reason.',
      );
    }
    final levelSpec = workflow.levelById(trigger.minimumLevel);
    if (levelSpec == null) {
      throw FormatException(
        'Workflow trigger "${trigger.id}" references unknown level "${trigger.minimumLevel}".',
      );
    }
    rows.add(
      TriageRow(
        triggerId: trigger.id,
        answer: answer,
        isHit: hitSet.contains(answer),
        location: location,
        reason: reason,
        minimumLevel: levelSpec.id,
        minimumRank: levelSpec.rank,
      ),
    );
  }
  return List<TriageRow>.unmodifiable(rows);
}

/// Evaluates tier, required blocks, and derived risk level from parsed triage
/// rows and an optional rating field value.
TriageEvaluation evaluateTriage(
  List<TriageRow> rows,
  Workflow workflow,
  DesignProfileSpec profile, {
  String? ratingScaleId,
  String? ratingValue,
}) {
  if (workflow.levels.isEmpty) {
    throw const FormatException(
      'Workflow must declare levels to evaluate triage.',
    );
  }
  final hits = <TriageRow>[
    for (final r in rows)
      if (r.isHit) r,
  ];
  final tier = hits.isEmpty ? profile.lightTier : profile.fullTier;
  final requiredBlocks = hits.isEmpty
      ? profile.lightBlocks
      : profile.fullBlocks;

  var triageLevel = workflow.levels.first;
  for (final hit in hits) {
    final level = workflow.levelById(hit.minimumLevel)!;
    if (level.rank > triageLevel.rank) {
      triageLevel = level;
    }
  }

  LevelSpec? ratingLevel;
  var effectiveLevel = triageLevel;
  if (ratingScaleId != null && ratingValue != null) {
    final scale = workflow.ratingScaleById(ratingScaleId);
    final option = scale?.optionById(ratingValue);
    if (option != null) {
      ratingLevel = workflow.levelById(option.level);
      if (ratingLevel != null && ratingLevel.rank > effectiveLevel.rank) {
        effectiveLevel = ratingLevel;
      }
    }
  }

  return TriageEvaluation(
    entries: rows,
    hits: List<TriageRow>.unmodifiable(hits),
    tier: tier,
    requiredBlocks: requiredBlocks,
    triageLevel: triageLevel,
    effectiveLevel: effectiveLevel,
    ratingValue: ratingValue,
    ratingLevel: ratingLevel,
  );
}

/// Validates a Design section's blocks against [profile] and returns the
/// computed [TriageEvaluation].
TriageEvaluation validateDesignBlocksProfile(
  List<DesignBlock> blocks,
  Workflow workflow,
  DesignProfileSpec profile,
) {
  if (blocks.isEmpty || blocks.first.key != profile.triageBlock) {
    throw FormatException(
      'Design must start with required block "[${profile.triageBlock}]".',
    );
  }
  final rows = parseTriageChecklist(
    blocks.first.body,
    workflow,
    profile,
    sectionLabel: 'Design#${profile.triageBlock}',
  );
  final eval = evaluateTriage(rows, workflow, profile);
  final present = {for (final b in blocks) b.key};
  for (final req in eval.requiredBlocks) {
    if (!present.contains(req)) {
      throw FormatException(
        'Design (${eval.tier} tier) is missing required block "[$req]".',
      );
    }
  }
  return eval;
}

/// Parses and validates a task's Design detail section against [requiredBlocks].
Map<String, String> parseDesignDetail(
  String body,
  String sectionName,
  List<String> requiredBlocks,
) {
  final lines = <String>[
    for (final line in body.split('\n'))
      if (line.isNotEmpty) line,
  ];
  if (lines.length != requiredBlocks.length) {
    throw FormatException(
      'Section "$sectionName" must contain exactly ${requiredBlocks.length} entries in order: '
      '${requiredBlocks.join(', ')}.',
    );
  }
  final entries = <String, String>{};
  for (var i = 0; i < requiredBlocks.length; i++) {
    final label = requiredBlocks[i];
    final prefix = '$label:';
    final line = lines[i];
    if (!line.startsWith(prefix)) {
      throw FormatException(
        'Section "$sectionName" line ${i + 1} must start with "$prefix", found "$line".',
      );
    }
    final value = line.substring(prefix.length).trim();
    if (value.isEmpty) {
      throw FormatException(
        'Section "$sectionName" entry "$label" must have a nonblank single-line value.',
      );
    }
    entries[label] = value;
  }
  return Map<String, String>.unmodifiable(entries);
}

/// Evaluates triage for [item] if its format declares a `designProfile`.
/// Returns null for legacy formats or workflows without a design profile.
TriageEvaluation? evaluateItemTriage(Item item, DocumentCodec codec) {
  final workflow = codec.workflow;
  final kindSpec = workflow.resolveKindForItem(item.fields);
  if (kindSpec == null || kindSpec.designProfile == null) return null;
  final profile = workflow.designProfileById(kindSpec.designProfile!);
  if (profile == null) return null;

  String? ratingScaleId;
  String? ratingValue;
  if (kindSpec.ratingField != null) {
    final cf = kindSpec.customFieldById(kindSpec.ratingField!);
    ratingScaleId = cf?.ratingScale;
    final raw = item.fields[kindSpec.ratingField!];
    if (raw is String) ratingValue = raw;
  }

  final checklistSection = kindSpec.triageChecklistSection;
  if (checklistSection != null) {
    final body = item.sections[checklistSection.name];
    if (body == null) return null;
    final rows = parseTriageChecklist(
      body,
      workflow,
      profile,
      sectionLabel: checklistSection.name,
    );
    return evaluateTriage(
      rows,
      workflow,
      profile,
      ratingScaleId: ratingScaleId,
      ratingValue: ratingValue,
    );
  }

  final designSection = kindSpec.designSection;
  if (designSection != null) {
    final body = item.sections[designSection.name];
    if (body == null) return null;
    final blocks = codec.parseDesignBlocks(body);
    if (blocks.isEmpty || blocks.first.key != profile.triageBlock) return null;
    final rows = parseTriageChecklist(
      blocks.first.body,
      workflow,
      profile,
      sectionLabel: '${designSection.name}#${profile.triageBlock}',
    );
    final baseEval = evaluateTriage(
      rows,
      workflow,
      profile,
      ratingScaleId: ratingScaleId,
      ratingValue: ratingValue,
    );
    final ratedSection = kindSpec.ratedWorkSection;
    if (ratedSection != null && ratedSection.ratingScale != null) {
      final workBody = item.sections[ratedSection.name];
      if (workBody != null) {
        final bullets = parseRatedBulletList(
          workBody,
          workflow,
          ratedSection.ratingScale!,
          sectionName: ratedSection.name,
          minWork: kindSpec.minWork,
          maxWork: kindSpec.maxWork,
        );
        var effectiveLevel = baseEval.effectiveLevel;
        for (final b in bullets) {
          final bLevel = workflow.levelById(b.level);
          if (bLevel != null && bLevel.rank > effectiveLevel.rank) {
            effectiveLevel = bLevel;
          }
        }
        return TriageEvaluation(
          entries: baseEval.entries,
          hits: baseEval.hits,
          tier: baseEval.tier,
          requiredBlocks: baseEval.requiredBlocks,
          triageLevel: baseEval.triageLevel,
          effectiveLevel: effectiveLevel,
          ratingValue: baseEval.ratingValue,
          ratingLevel: baseEval.ratingLevel,
          ratedBullets: bullets,
        );
      }
    }
    return baseEval;
  }

  return null;
}

/// Replay state key for pinned proposal acceptance policy and retained risk
/// floor.
const String proposalPolicyStateKey = 'proposalPolicy';

/// Replay state for pinned proposal acceptance policy and retained risk floor.
class ProposalPolicyReplayState {
  int maxRank = 0;
  String? maxLevel;
  List<String> levelSources = const [];
  Fields? pinnedPolicy;
  bool ownerAccepted = false;
}

ProposalPolicyReplayState proposalPolicyStateFor(Map<String, Object?> state) =>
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
const Set<String> validReviewDecisionResults = {'open', 'resolved', 'advice'};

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

bool _hasExactKeys(Map<String, Object?> map, Set<String> expected) =>
    map.length == expected.length && map.keys.every(expected.contains);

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

/// Owning module ID for named review cycles and step round limits.
const String cyclesModuleId = 'cycles';

/// Owning module ID for default workflow review settings.
const String defaultModuleId = 'default';

/// Compiled configuration for one named review cycle.
typedef CycleConfig = ({String id, int? rounds, int? legacyRounds});

/// Returns the compiled [CycleConfig] for [cycleId] on [workflow], or null if
/// the `cycles` module is not selected or [cycleId] is undeclared.
CycleConfig? cycleConfigOf(Workflow workflow, String cycleId) {
  final raw = workflow.extension(cyclesModuleId, 'reviewCycles');
  if (raw is! Map) return null;
  final entry = raw[cycleId];
  if (entry is! Map) return null;
  return (
    id: cycleId,
    rounds: entry['rounds'] as int?,
    legacyRounds: entry['legacyRounds'] as int?,
  );
}

/// Returns the cycle ID bound to step [stepId] on [workflow], or null.
String? stepCycleOf(Workflow workflow, String stepId) {
  final raw = workflow.extension(
    cyclesModuleId,
    'cycle',
    path: 'steps[id=$stepId]',
  );
  return raw is String ? raw : null;
}

/// Returns the explicit `roundLimit` override on step [stepId], or null.
int? stepRoundLimitOverrideOf(Workflow workflow, String stepId) {
  final raw = workflow.extension(
    cyclesModuleId,
    'roundLimit',
    path: 'steps[id=$stepId]',
  );
  return raw is int ? raw : null;
}

/// Returns the effective round limit for step [stepId] (preferring step
/// `roundLimit` over the referenced cycle's `rounds`), or null if unbound.
int? stepEffectiveRoundLimitOf(Workflow workflow, String stepId) {
  final cycleId = stepCycleOf(workflow, stepId);
  if (cycleId == null) return null;
  final override = stepRoundLimitOverrideOf(workflow, stepId);
  if (override != null) return override;
  return cycleConfigOf(workflow, cycleId)?.rounds;
}

/// Returns the `legacyRounds` fallback for the cycle bound to [stepId], or null.
int? stepLegacyRoundsOf(Workflow workflow, String stepId) {
  final cycleId = stepCycleOf(workflow, stepId);
  if (cycleId == null) return null;
  return cycleConfigOf(workflow, cycleId)?.legacyRounds;
}

/// Returns all compiled [ReviewerSpec]s declared on [workflow]'s `default`
/// module extension slot.
List<ReviewerSpec> reviewersOf(Workflow workflow) {
  final raw = workflow.extension(defaultModuleId, 'reviewers');
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item is Map)
        ReviewerSpec(
          id: item['id'] as String,
          skill: item['skill'] as String,
          attachments: [
            for (final att in (item['attachments'] as List))
              if (att is Map)
                ReviewerAttachmentSpec(
                  id: att['id'] as String,
                  step: att['step'] as String,
                  when: att['when'] as String,
                  rank: att['rank'] as int?,
                ),
          ],
        ),
  ];
}

/// Returns all `(reviewer, attachment)` pairs attached to [stepId] in
/// declaration order.
List<({ReviewerSpec reviewer, ReviewerAttachmentSpec attachment})>
reviewersForStepOf(Workflow workflow, String stepId) => [
  for (final r in reviewersOf(workflow))
    for (final a in r.attachments)
      if (a.step == stepId) (reviewer: r, attachment: a),
];

/// Returns the [VerdictRole] for [transition] on [workflow], reading the
/// shipped `default` transition extension slot and falling back to legacy Dart
/// [TransitionSpec.verdictRole] when the workflow was not compiled from YAML.
VerdictRole? transitionVerdictRoleOf(
  Workflow workflow,
  TransitionSpec transition,
) {
  final tid = transition.id;
  if (tid != null) {
    final raw = workflow.extension(
      defaultModuleId,
      'verdictRole',
      path: 'transitions[id=$tid]',
    );
    if (raw == 'pass') return VerdictRole.pass;
    if (raw == 'request') return VerdictRole.request;
  }
  return transition.verdictRole;
}
