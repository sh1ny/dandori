/// Shipped `default` module declarations, readers and validators for the review
/// settings: `reviewers`, `raiseRules`, step `selection`, `choices` and
/// `release`, and transition `verdictRole`.
library;

import '../../core/modules.dart';
import '../../integrity.dart';
import '../../core/workflow.dart';
import '../../workflow_loader.dart' show validWorkflowIdPattern;
import 'cycles.dart';
import 'verdict_role.dart' as host;
import 'verdict_role.dart' show VerdictRole;

/// Owning module ID for default workflow review settings.
const String defaultModuleId = 'default';

class ReviewerAttachmentSpec {
  const ReviewerAttachmentSpec({
    required this.id,
    required this.step,
    required this.when,
    this.rank,
  });

  final String id;
  final String step;
  final String when; // 'always' or 'minimum'
  final int? rank;
}

class ReviewerSpec {
  const ReviewerSpec({
    required this.id,
    required this.skill,
    required this.attachments,
  });

  final String id;
  final String skill;
  final List<ReviewerAttachmentSpec> attachments;

  ReviewerAttachmentSpec? attachmentForStep(String stepId) {
    for (final a in attachments) {
      if (a.step == stepId) return a;
    }
    return null;
  }
}

class RaiseRuleSpec {
  const RaiseRuleSpec({
    required this.id,
    required this.kind,
    this.threshold,
    this.segments = const [],
    this.paths = const [],
    this.literal,
    this.trigger,
    required this.level,
  });

  final String id;
  final String kind;
  final int? threshold;
  final List<String> segments;
  final List<String> paths;
  final String? literal;
  final String? trigger;
  final String level;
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
/// shipped `default` transition extension slot and falling back to the typed
/// role of a Dart host's [host.TransitionSpec].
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
  return transition is host.TransitionSpec ? transition.verdictRole : null;
}

/// Returns the selection mode set on step [stepId], or null.
String? stepSelectionOf(Workflow workflow, String stepId) =>
    _stepSettingOf(workflow, 'selection', stepId) as String?;

/// Returns the reviewer IDs in the `choices` of step [stepId], in order.
List<String> stepChoicesOf(Workflow workflow, String stepId) => [
  for (final choice
      in _stepSettingOf(workflow, 'choices', stepId) as List? ?? const [])
    (choice as Map)['id'] as String,
];

/// Returns the release step ID set on step [stepId], or null.
String? stepReleaseOf(Workflow workflow, String stepId) =>
    _stepSettingOf(workflow, 'release', stepId) as String?;

Object? _stepSettingOf(Workflow workflow, String key, String stepId) =>
    workflow.extension(defaultModuleId, key, path: 'steps[id=$stepId]');

/// Returns the raise rules declared on [workflow]'s `default` module extension
/// slot, in order.
List<RaiseRuleSpec> raiseRulesOf(Workflow workflow) => [
  for (final rule
      in (workflow.extension(defaultModuleId, 'raiseRules') as List? ??
              const [])
          .cast<Map>())
    RaiseRuleSpec(
      id: rule['id'] as String,
      kind: rule['kind'] as String,
      level: rule['level'] as String,
      threshold: rule['threshold'] as int?,
      segments: [...?(rule['segments'] as List?)?.cast<String>()],
      paths: [...?(rule['paths'] as List?)?.cast<String>()],
      literal: rule['literal'] as String?,
      trigger: rule['trigger'] as String?,
    ),
];

const Set<String> _reviewerKeys = {'id', 'skill', 'attachments'};
const Set<String> _attachmentKeys = {'id', 'step', 'when', 'rank'};

/// Decoder for the shipped `reviewers` workflow extension field.
Object? parseReviewers(ModuleSchemaNode node) {
  final raw = node.value;
  if (raw is! List) {
    return Diagnostic(
      location: node.location,
      field: node.path,
      rule: 'modules.type',
      reason: 'Field "${node.path}" must be a list.',
      repair: 'Declare reviewers as a YAML list of reviewer objects.',
    );
  }
  final seenIds = <String>{};
  final result = <Map<String, Object?>>[];
  for (var i = 0; i < raw.length; i++) {
    final item = raw[i];
    final itemPath = '${node.path}[$i]';
    if (item is! Map) {
      return Diagnostic(
        location: node.location,
        field: itemPath,
        rule: 'modules.type',
        reason: 'Reviewer entry at "$itemPath" must be a mapping.',
        repair: 'Declare each reviewer as a mapping with id, skill, and attachments.',
      );
    }
    for (final k in item.keys) {
      if (!_reviewerKeys.contains(k)) {
        return Diagnostic(
          location: node.location,
          field: '$itemPath.$k',
          rule: 'modules.unknown_field',
          reason: 'Unknown key "$k" in reviewer.',
          repair: 'Allowed reviewer keys are: id, skill, attachments.',
        );
      }
    }
    final id = item['id'];
    if (id is! String || !validWorkflowIdPattern.hasMatch(id)) {
      return Diagnostic(
        location: node.location,
        field: '$itemPath.id',
        rule: 'review.invalid_reviewer',
        reason: 'Reviewer at "$itemPath" requires a valid workflow ID.',
        repair: 'Provide a lowercase ASCII hyphenated reviewer id.',
      );
    }
    if (!seenIds.add(id)) {
      return Diagnostic(
        location: node.location,
        field: '$itemPath.id',
        rule: 'review.duplicate_reviewer',
        reason: 'Duplicate reviewer ID "$id".',
        repair: 'Use unique IDs for all reviewers.',
      );
    }
    final skill = item['skill'];
    if (skill is! String || skill.trim().isEmpty) {
      return Diagnostic(
        location: node.location,
        field: '$itemPath.skill',
        rule: 'review.invalid_reviewer',
        reason: 'Reviewer "$id" requires a nonblank string "skill".',
        repair: 'Reference a declared skill ID on reviewer "$id".',
      );
    }
    final rawAttachments = item['attachments'];
    if (rawAttachments is! List || rawAttachments.isEmpty) {
      return Diagnostic(
        location: node.location,
        field: '$itemPath.attachments',
        rule: 'review.invalid_reviewer',
        reason: 'Reviewer "$id" must declare at least one attachment.',
        repair: 'Add an attachments list on reviewer "$id".',
      );
    }
    final seenAttIds = <String>{};
    final seenSteps = <String>{};
    final attachments = <Map<String, Object?>>[];
    for (var j = 0; j < rawAttachments.length; j++) {
      final att = rawAttachments[j];
      final attPath = '$itemPath.attachments[$j]';
      if (att is! Map) {
        return Diagnostic(
          location: node.location,
          field: attPath,
          rule: 'modules.type',
          reason: 'Attachment at "$attPath" must be a mapping.',
          repair:
              'Declare each attachment as a mapping with id, step, and when.',
        );
      }
      for (final k in att.keys) {
        if (!_attachmentKeys.contains(k)) {
          return Diagnostic(
            location: node.location,
            field: '$attPath.$k',
            rule: 'modules.unknown_field',
            reason: 'Unknown key "$k" in reviewer attachment.',
            repair: 'Allowed attachment keys are: id, step, when, rank.',
          );
        }
      }
      final aid = att['id'];
      if (aid is! String || !validWorkflowIdPattern.hasMatch(aid)) {
        return Diagnostic(
          location: node.location,
          field: '$attPath.id',
          rule: 'review.invalid_attachment',
          reason:
              'Reviewer "$id" attachment at "$attPath" requires a valid ID.',
          repair: 'Provide a valid workflow ID for the attachment.',
        );
      }
      if (!seenAttIds.add(aid)) {
        return Diagnostic(
          location: node.location,
          field: '$attPath.id',
          rule: 'review.duplicate_attachment',
          reason: 'Duplicate attachment ID "$aid" on reviewer "$id".',
          repair: 'Use unique attachment IDs on reviewer "$id".',
        );
      }
      final stepId = att['step'];
      if (stepId is! String || stepId.trim().isEmpty) {
        return Diagnostic(
          location: node.location,
          field: '$attPath.step',
          rule: 'review.invalid_attachment',
          reason: 'Reviewer "$id" attachment "$aid" requires a string "step".',
          repair: 'Reference a declared step ID.',
        );
      }
      if (!seenSteps.add(stepId)) {
        return Diagnostic(
          location: node.location,
          field: '$attPath.step',
          rule: 'review.duplicate_attachment',
          reason:
              'Reviewer "$id" cannot attach to step "$stepId" more than once.',
          repair: 'Attach reviewer "$id" to step "$stepId" at most once.',
        );
      }
      final when = att['when'];
      if (when is! String || (when != 'always' && when != 'minimum')) {
        return Diagnostic(
          location: node.location,
          field: '$attPath.when',
          rule: 'review.invalid_attachment',
          reason:
              'Reviewer "$id" attachment "$aid" when "$when" must be "always" or "minimum".',
          repair: 'Set when to "always" or "minimum".',
        );
      }
      final rank = att['rank'];
      if (when == 'minimum') {
        if (rank is! int) {
          return Diagnostic(
            location: node.location,
            field: '$attPath.rank',
            rule: 'review.invalid_attachment',
            reason:
                'Reviewer "$id" attachment "$aid" with when "minimum" requires an integer rank.',
            repair: 'Set rank to a declared level rank.',
          );
        }
      } else if (rank != null) {
        return Diagnostic(
          location: node.location,
          field: '$attPath.rank',
          rule: 'review.invalid_attachment',
          reason:
              'Reviewer "$id" attachment "$aid" with when "$when" cannot declare a rank.',
          repair: 'Remove rank or set when to "minimum".',
        );
      }
      attachments.add(<String, Object?>{
        'id': aid,
        'step': stepId,
        'when': when,
        if (rank != null) 'rank': rank,
      });
    }
    result.add(<String, Object?>{
      'id': id,
      'skill': skill,
      'attachments': attachments,
    });
  }
  return result;
}

Diagnostic _wrongType(ModuleSchemaNode node, String path, String type) =>
    Diagnostic(
      location: node.location,
      field: path,
      rule: 'modules.type',
      reason: 'Field "$path" must be $type.',
      repair: 'Set "$path" to $type or remove it.',
    );

Object? _parseSelection(ModuleSchemaNode node) {
  final raw = node.value;
  if (raw is! String) return _wrongType(node, node.path, 'a string');
  if (raw == 'default' || raw == 'explicit' || raw == 'auto') return raw;
  return Diagnostic(
    location: node.location,
    field: node.path,
    rule: 'review.invalid_selection',
    reason: 'Unknown selection "$raw" at "${node.path}".',
    repair: 'Set selection to "default", "explicit" or "auto".',
  );
}

Object? _parseChoices(ModuleSchemaNode node) {
  final raw = node.value;
  if (raw is! List) return _wrongType(node, node.path, 'a list');
  final seen = <String>{};
  for (final (index, choice) in raw.indexed) {
    final path = '${node.path}[$index]';
    if (choice is! Map) return _wrongType(node, path, 'a mapping');
    for (final key in choice.keys) {
      if (key != 'id') {
        return Diagnostic(
          location: node.location,
          field: '$path.$key',
          rule: 'modules.unknown_field',
          reason: 'Unknown key "$key" in the choice at "$path".',
          repair: 'Keep only "id" in the choice.',
        );
      }
    }
    if (!choice.containsKey('id')) {
      return Diagnostic(
        location: node.location,
        field: '$path.id',
        rule: 'modules.missing_field',
        reason: 'The choice at "$path" has no "id".',
        repair: 'Set "id" to the ID of a declared reviewer.',
      );
    }
    final id = choice['id'];
    if (id is! String) return _wrongType(node, '$path.id', 'a string');
    if (!validWorkflowIdPattern.hasMatch(id)) {
      return Diagnostic(
        location: node.location,
        field: '$path.id',
        rule: 'review.invalid_choice',
        reason: 'Choice "$id" at "$path" is not a valid workflow ID.',
        repair: 'Set "id" to the ID of a declared reviewer.',
      );
    }
    if (!seen.add(id)) {
      return Diagnostic(
        location: node.location,
        field: '$path.id',
        rule: 'review.duplicate_choice',
        reason: 'Duplicate choice "$id" at "$path".',
        repair: 'List each reviewer once in choices.',
      );
    }
  }
  return [
    for (final id in seen) <String, Object?>{'id': id},
  ];
}

Object? _parseRelease(ModuleSchemaNode node) {
  final raw = node.value;
  if (raw is! String) return _wrongType(node, node.path, 'a string');
  if (raw.trim().isNotEmpty) return raw;
  return Diagnostic(
    location: node.location,
    field: node.path,
    rule: 'review.invalid_release',
    reason: 'The release step ID at "${node.path}" is blank.',
    repair: 'Set release to a step ID of the same format.',
  );
}

/// The operand that each raise rule kind requires. Other operands are refused.
const Map<String, String?> _raiseRuleOperands = {
  'changedLines': 'threshold',
  'pathSegment': 'segments',
  'exactPath': 'paths',
  'addedText': 'literal',
  'pluginBinding': null,
};
const Set<String> _raiseRuleKeys = {
  'id',
  'kind',
  'level',
  'threshold',
  'segments',
  'paths',
  'literal',
  'trigger',
};

Object? _parseRaiseRules(ModuleSchemaNode node) {
  final raw = node.value;
  if (raw is! List) return _wrongType(node, node.path, 'a list');
  final seen = <String>{};
  for (final (index, rule) in raw.indexed) {
    final path = '${node.path}[$index]';
    if (rule is! Map) return _wrongType(node, path, 'a mapping');
    final error = _checkRaiseRule(node, path, rule);
    if (error != null) return error;
    if (!seen.add(rule['id'] as String)) {
      return Diagnostic(
        location: node.location,
        field: '$path.id',
        rule: 'review.duplicate_raise_rule',
        reason: 'Duplicate raise rule "${rule['id']}" at "$path".',
        repair: 'Use a unique ID for each raise rule.',
      );
    }
  }
  return raw;
}

/// Checks the shape of one raise rule. [validateRaiseRules] checks that its
/// level and trigger exist.
Diagnostic? _checkRaiseRule(
  ModuleSchemaNode node,
  String path,
  Map<Object?, Object?> rule,
) {
  Diagnostic invalid(String field, String reason, String repair) => Diagnostic(
    location: node.location,
    field: field,
    rule: 'review.invalid_raise_rule',
    reason: reason,
    repair: repair,
  );
  Diagnostic missing(String key) => Diagnostic(
    location: node.location,
    field: '$path.$key',
    rule: 'modules.missing_field',
    reason: 'The raise rule at "$path" has no "$key".',
    repair: 'Set "$key" on the raise rule.',
  );

  for (final key in rule.keys) {
    if (!_raiseRuleKeys.contains(key)) {
      return Diagnostic(
        location: node.location,
        field: '$path.$key',
        rule: 'modules.unknown_field',
        reason: 'Unknown key "$key" in the raise rule at "$path".',
        repair: 'Allowed raise rule keys are: ${_raiseRuleKeys.join(', ')}.',
      );
    }
  }
  for (final key in const ['id', 'kind', 'level']) {
    if (!rule.containsKey(key)) return missing(key);
    if (rule[key] is! String) return _wrongType(node, '$path.$key', 'a string');
  }
  final id = rule['id'] as String;
  if (!validWorkflowIdPattern.hasMatch(id)) {
    return invalid(
      '$path.id',
      'Raise rule "$id" at "$path" is not a valid workflow ID.',
      'Provide a lowercase ASCII hyphenated rule ID.',
    );
  }
  final kind = rule['kind'];
  if (!_raiseRuleOperands.containsKey(kind)) {
    return invalid(
      '$path.kind',
      'Raise rule "$id" has unknown kind "$kind".',
      'Use one of these kinds: ${_raiseRuleOperands.keys.join(', ')}.',
    );
  }
  final required = _raiseRuleOperands[kind];
  if (required != null && !rule.containsKey(required)) return missing(required);
  for (final key in _raiseRuleOperands.values.nonNulls) {
    if (!rule.containsKey(key)) continue;
    final field = '$path.$key';
    final value = rule[key];
    final typeError = switch (key) {
      'threshold' => value is int ? null : 'an integer',
      'literal' => value is String ? null : 'a string',
      _ => value is List ? null : 'a list',
    };
    if (typeError != null) return _wrongType(node, field, typeError);
    if (key != required) {
      return invalid(
        field,
        'Raise rule "$id" of kind "$kind" cannot declare "$key".',
        'Remove "$key" or change the kind.',
      );
    }
    if (value is int && value <= 0) {
      return invalid(
        field,
        'Raise rule "$id" needs a threshold above zero.',
        'Set "threshold" to a positive integer.',
      );
    }
    if (value is String && value.trim().isEmpty) {
      return invalid(
        field,
        'Raise rule "$id" has a blank literal.',
        'Set "literal" to the text to find.',
      );
    }
    if (value is! List) continue;
    if (value.isEmpty) {
      return invalid(
        field,
        'Raise rule "$id" has no entries in "$key".',
        'Add at least one entry to "$key".',
      );
    }
    final seen = <String>{};
    for (final (index, entry) in value.indexed) {
      if (entry is! String) {
        return _wrongType(node, '$field[$index]', 'a string');
      }
      if (entry.trim().isEmpty || !seen.add(entry)) {
        return invalid(
          '$field[$index]',
          'Raise rule "$id" has a blank or duplicate entry "$entry" in "$key".',
          'Use unique, nonblank entries in "$key".',
        );
      }
    }
  }
  if (rule.containsKey('trigger') && rule['trigger'] is! String) {
    return _wrongType(node, '$path.trigger', 'a string');
  }
  return null;
}

/// Scoped fragments declared by the shipped `default` module.
final List<ModuleFragment> shippedDefaultFragments = [
  const ModuleFragment(
    scope: ModuleScope.workflow,
    key: 'reviewers',
    patchableIdList: true,
    decode: parseReviewers,
  ),
  const ModuleFragment(
    scope: ModuleScope.workflow,
    key: 'raiseRules',
    patchableIdList: true,
    decode: _parseRaiseRules,
  ),
  const ModuleFragment(
    scope: ModuleScope.step,
    key: 'selection',
    scalar: ModuleField(type: String, required: false, patchable: true),
    decode: _parseSelection,
  ),
  const ModuleFragment(
    scope: ModuleScope.step,
    key: 'choices',
    patchableIdList: true,
    decode: _parseChoices,
  ),
  const ModuleFragment(
    scope: ModuleScope.step,
    key: 'release',
    scalar: ModuleField(type: String, required: false, patchable: true),
    decode: _parseRelease,
  ),
  ModuleFragment(
    scope: ModuleScope.transition,
    key: 'verdictRole',
    scalar: const ModuleField(type: String, required: false, patchable: true),
    decode: (node) {
      final raw = node.value;
      if (raw == 'pass' || raw == 'request') return raw;
      return Diagnostic(
        location: node.location,
        field: node.path,
        rule: 'review.invalid_verdict_role',
        reason: 'Unknown verdictRole "$raw"; expected "pass" or "request".',
        repair: 'Set verdictRole to "pass" or "request".',
      );
    },
  ),
];

/// Validates every supplied step setting, then the release targets in step
/// order. A Dart host can supply values that no decoder has seen, so the shape
/// is checked here too.
Diagnostic? validateStepSettings(Workflow workflow) {
  final slots = workflow.scopedExtensions[defaultModuleId];
  final paths = {for (final id in workflow.steps.keys) 'steps[id=$id]'};
  for (final (key, parse) in const [
    ('selection', _parseSelection),
    ('choices', _parseChoices),
    ('release', _parseRelease),
  ]) {
    for (final MapEntry(key: path, :value)
        in (slots?[key] ?? const <String, Object?>{}).entries) {
      if (!paths.contains(path)) {
        return Diagnostic(
          location: path,
          field: key,
          rule: 'review.unknown_step',
          reason: 'Setting "$key" is supplied for unknown step "$path".',
          repair: 'Add the step to Workflow.steps or correct the path of the setting.',
        );
      }
      final parsed = parse(
        ModuleSchemaNode(
          value: value,
          location: path,
          path: '$path.$key',
          sourceName: path,
          line: 0,
        ),
      );
      if (parsed is Diagnostic) return parsed;
    }
  }
  for (final step in workflow.steps.values) {
    final release = stepReleaseOf(workflow, step.id);
    if (release == null) continue;
    if (workflow.steps[release]?.formatRef != step.formatRef) {
      return Diagnostic(
        location: 'steps[id=${step.id}]',
        field: 'steps[id=${step.id}].release',
        rule: 'review.invalid_release',
        reason:
            'Step "${step.id}" release "$release" must reference a step in format "${step.formatRef}".',
        repair: 'Set release to a step ID of format "${step.formatRef}".',
      );
    }
  }
  return null;
}

/// Validates reviewer skill/step/rank references and review-step policy
/// invariants across [workflow].
Diagnostic? validateReviewersAndPolicy(Workflow workflow, Set<String> modules) {
  final validLevelRanks = {for (final l in workflow.levels) l.rank};
  final reviewers = reviewersOf(workflow);
  final reviewersById = <String, ReviewerSpec>{};
  final attachmentsByStep =
      <
        String,
        List<({String reviewerId, ReviewerAttachmentSpec attachment})>
      >{};

  for (final reviewer in reviewers) {
    reviewersById[reviewer.id] = reviewer;
    if (workflow.skillById(reviewer.skill) == null) {
      return Diagnostic(
        location: 'reviewers[id=${reviewer.id}]',
        field: 'reviewers[id=${reviewer.id}].skill',
        rule: 'review.unknown_skill',
        reason:
            'Reviewer "${reviewer.id}" references unknown skill "${reviewer.skill}".',
        repair: 'Declare skill "${reviewer.skill}" or fix the reviewer skill.',
      );
    }
    for (final att in reviewer.attachments) {
      if (!workflow.steps.containsKey(att.step)) {
        return Diagnostic(
          location: 'reviewers[id=${reviewer.id}]',
          field: 'reviewers[id=${reviewer.id}].attachments[id=${att.id}].step',
          rule: 'review.unknown_step',
          reason:
              'Reviewer "${reviewer.id}" attachment "${att.id}" references unknown step "${att.step}".',
          repair: 'Reference a declared step ID in attachment "${att.id}".',
        );
      }
      if (att.when == 'minimum' &&
          (att.rank == null || !validLevelRanks.contains(att.rank))) {
        return Diagnostic(
          location: 'reviewers[id=${reviewer.id}]',
          field: 'reviewers[id=${reviewer.id}].attachments[id=${att.id}].rank',
          rule: 'review.invalid_rank',
          reason:
              'Reviewer "${reviewer.id}" attachment "${att.id}" rank ${att.rank} does not match any declared level rank.',
          repair: 'Use a rank declared in workflow levels.',
        );
      }
      attachmentsByStep.putIfAbsent(att.step, () => []).add((
        reviewerId: reviewer.id,
        attachment: att,
      ));
    }
  }

  for (final step in workflow.steps.values) {
    final attached = attachmentsByStep[step.id] ?? const [];
    final choices = stepChoicesOf(workflow, step.id);
    final release = stepReleaseOf(workflow, step.id);
    final hasReviewPolicy =
        stepSelectionOf(workflow, step.id) != null ||
        choices.isNotEmpty ||
        release != null ||
        attached.isNotEmpty;
    if (hasReviewPolicy) {
      if (!modules.contains(cyclesModuleId)) {
        return Diagnostic(
          location: 'steps[id=${step.id}]',
          field: 'cycle',
          rule: 'modules.missing_dependency',
          reason:
              'Module "$defaultModuleId" review policy on step "${step.id}" requires unselected module "$cyclesModuleId".',
          repair:
              'Add "$cyclesModuleId" to "modules" or remove the review policy from step "${step.id}".',
        );
      }
      final hasAlways = attached.any((e) => e.attachment.when == 'always');
      if (!hasAlways) {
        return Diagnostic(
          location: 'steps[id=${step.id}]',
          field: 'reviewers',
          rule: 'review.missing_always_reviewer',
          reason:
              'Step "${step.id}" must have at least one reviewer attached with when "always". Module "$defaultModuleId" owns this field.',
          repair: 'Attach an "always" reviewer to step "${step.id}".',
        );
      }
      if (stepCycleOf(workflow, step.id) == null) {
        return Diagnostic(
          location: 'steps[id=${step.id}]',
          field: 'cycle',
          rule: 'cycles.missing_step_cycle',
          reason:
              'Review step "${step.id}" must declare a cycle binding. Module "$cyclesModuleId" owns this field.',
          repair: 'Bind step "${step.id}" to a declared review cycle.',
        );
      }
      if (release == null) {
        return Diagnostic(
          location: 'steps[id=${step.id}]',
          field: 'release',
          rule: 'review.missing_release',
          reason: 'Review step "${step.id}" must declare a release step.',
          repair: 'Declare a release step on "${step.id}".',
        );
      }
    }
    final attachedIds = {for (final e in attached) e.reviewerId};
    for (final cid in choices) {
      if (!reviewersById.containsKey(cid)) {
        return Diagnostic(
          location: 'steps[id=${step.id}]',
          field: 'steps[id=${step.id}].choices[id=$cid].id',
          rule: 'review.unknown_choice',
          reason:
              'Step "${step.id}" choice "$cid" references unknown reviewer.',
          repair: 'Reference a declared reviewer ID in choices.',
        );
      }
      if (!attachedIds.contains(cid)) {
        return Diagnostic(
          location: 'steps[id=${step.id}]',
          field: 'steps[id=${step.id}].choices[id=$cid].id',
          rule: 'review.unattached_choice',
          reason:
              'Step "${step.id}" choice "$cid" is not attached to step "${step.id}".',
          repair:
              'Attach reviewer "$cid" to step "${step.id}" or remove it from choices.',
        );
      }
    }
  }
  return null;
}

/// Validates the effective raise rules, then the level and trigger of each rule
/// in order. A Dart host can supply rules that no decoder has seen, so the
/// shape is checked here too.
Diagnostic? validateRaiseRules(Workflow workflow) {
  const key = 'raiseRules';
  final scoped = workflow.scopedExtensions[defaultModuleId]?[key];
  if (!(scoped?.containsKey('') ?? false) &&
      !(workflow.extensions[defaultModuleId]?.containsKey(key) ?? false)) {
    return null;
  }
  final parsed = _parseRaiseRules(
    ModuleSchemaNode(
      value: workflow.extension(defaultModuleId, key),
      location: key,
      path: key,
      sourceName: key,
      line: 0,
    ),
  );
  if (parsed is Diagnostic) return parsed;
  final triggers = {for (final t in workflow.triageTriggers) t.id};
  for (final rule in raiseRulesOf(workflow)) {
    final path = '$key[id=${rule.id}]';
    // A Dart host can declare a level or trigger with a blank ID, so a blank
    // reference is refused even if it resolves.
    Diagnostic invalid(String field, String label, String value) => Diagnostic(
      location: path,
      field: '$path.$field',
      rule: 'review.invalid_raise_rule',
      reason: value.trim().isEmpty
          ? 'Raise rule "${rule.id}" has a blank $field.'
          : 'Raise rule "${rule.id}" references unknown $label "$value".',
      repair: 'Set "$field" to a declared $label.',
    );
    final RaiseRuleSpec(:level, :trigger) = rule;
    if (level.trim().isEmpty || workflow.levelById(level) == null) {
      return invalid('level', 'level', level);
    }
    if (trigger != null &&
        (trigger.trim().isEmpty || !triggers.contains(trigger))) {
      return invalid('trigger', 'triage trigger', trigger);
    }
  }
  return null;
}

/// Validates that no kind declares duplicate `verdictRole` transitions from
/// the same source status.
Diagnostic? validateVerdictRoleUniqueness(Workflow workflow) {
  for (final kind in workflow.allKindSpecs) {
    final seenVerdictRoles = <(String, VerdictRole)>{};
    for (final transition in kind.effectiveTransitions) {
      final role = transitionVerdictRoleOf(workflow, transition);
      if (role == null) continue;
      for (final from in transition.from) {
        if (!seenVerdictRoles.add((from, role))) {
          return Diagnostic(
            location: transition.id == null
                ? 'kinds[id=${kind.name}]'
                : 'transitions[id=${transition.id}]',
            field: 'verdictRole',
            rule: 'review.duplicate_verdict_role',
            reason:
                'Workflow kind "${kind.name}" declares duplicate verdictRole "${role.name}" from status "$from".',
            repair:
                'Declare at most one "${role.name}" transition per source status.',
          );
        }
      }
    }
  }
  return null;
}
