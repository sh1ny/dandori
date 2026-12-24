/// Shipped `default` module schema declarations and validators for `reviewers`
/// and transition `verdictRole`.
library;

import '../../core/modules.dart';
import '../../integrity.dart';
import '../../triage.dart'
    show
        cyclesModuleId,
        defaultModuleId,
        reviewersOf,
        stepCycleOf,
        transitionVerdictRoleOf;
import '../../core/workflow.dart';
import '../../workflow_loader.dart' show validWorkflowIdPattern;

export '../../triage.dart'
    show
        defaultModuleId,
        reviewersForStepOf,
        reviewersOf,
        transitionVerdictRoleOf;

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

/// Scoped fragments declared by the shipped `default` module.
final List<ModuleFragment> shippedDefaultFragments = [
  const ModuleFragment(
    scope: ModuleScope.workflow,
    key: 'reviewers',
    patchableIdList: true,
    decode: parseReviewers,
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
    final hasReviewPolicy =
        step.selection != null ||
        step.choices.isNotEmpty ||
        step.release != null ||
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
      if (step.release == null) {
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
    for (final cid in step.choices) {
      if (!reviewersById.containsKey(cid)) {
        return Diagnostic(
          location: 'steps[id=${step.id}]',
          field: 'choices',
          rule: 'review.unknown_choice',
          reason:
              'Step "${step.id}" choice "$cid" references unknown reviewer.',
          repair: 'Reference a declared reviewer ID in choices.',
        );
      }
      if (!attachedIds.contains(cid)) {
        return Diagnostic(
          location: 'steps[id=${step.id}]',
          field: 'choices',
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
