/// Shipped `cycles` module schema fragments, readers, and binding validators.
library;

import '../../core/modules.dart';
import '../../integrity.dart';
import '../../workflow.dart';
import '../../workflow_loader.dart' show validWorkflowIdPattern;

/// Owning module ID for named review cycles and step round limits.
const String cyclesModuleId = 'cycles';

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

/// Schema fragments declared by the shipped `cycles` module.
final List<ModuleFragment> shippedCycleFragments = [
  ModuleFragment(
    scope: ModuleScope.workflow,
    key: 'reviewCycles',
    entryFields: const {
      'rounds': ModuleField(type: int, required: false, patchable: true),
      'legacyRounds': ModuleField(type: int, required: false, patchable: true),
    },
    decode: (node) {
      final raw = node.value;
      if (raw is! Map) {
        return Diagnostic(
          location: node.location,
          field: node.path,
          rule: 'modules.type',
          reason: 'Field "${node.path}" must be a mapping.',
          repair: 'Declare reviewCycles as a mapping of cycle IDs to settings.',
        );
      }
      final result = <String, Map<String, Object?>>{};
      for (final entry in raw.entries) {
        final cid = entry.key as String;
        if (!validWorkflowIdPattern.hasMatch(cid)) {
          return Diagnostic(
            location: node.location,
            field: '${node.path}.$cid',
            rule: 'cycles.invalid_id',
            reason:
                'Invalid review cycle ID "$cid"; expected lowercase ASCII words and digits separated by hyphens, starting with a letter.',
            repair: 'Use a valid workflow ID for the review cycle.',
          );
        }
        final entryMap = entry.value as Map;
        final rounds = entryMap['rounds'];
        if (rounds != null && (rounds is! int || rounds <= 0)) {
          return Diagnostic(
            location: node.location,
            field: '${node.path}.$cid.rounds',
            rule: 'cycles.invalid_rounds',
            reason: 'Review cycle "$cid" rounds must be a positive integer.',
            repair: 'Set rounds to an integer greater than 0.',
          );
        }
        final legacyRounds = entryMap['legacyRounds'];
        if (legacyRounds != null &&
            (legacyRounds is! int || legacyRounds <= 0)) {
          return Diagnostic(
            location: node.location,
            field: '${node.path}.$cid.legacyRounds',
            rule: 'cycles.invalid_legacy_rounds',
            reason:
                'Review cycle "$cid" legacyRounds must be a positive integer.',
            repair: 'Set legacyRounds to an integer greater than 0.',
          );
        }
        result[cid] = <String, Object?>{
          'id': cid,
          if (rounds != null) 'rounds': rounds,
          if (legacyRounds != null) 'legacyRounds': legacyRounds,
        };
      }
      return result;
    },
  ),
  ModuleFragment(
    scope: ModuleScope.step,
    key: 'cycle',
    scalar: const ModuleField(type: String, required: false, patchable: true),
    decode: (node) {
      final raw = node.value;
      if (raw is! String || !validWorkflowIdPattern.hasMatch(raw)) {
        return Diagnostic(
          location: node.location,
          field: node.path,
          rule: 'cycles.invalid_id',
          reason:
              'Invalid cycle ID "$raw" at "${node.path}"; expected a valid workflow ID.',
          repair: 'Reference a declared review cycle ID.',
        );
      }
      return raw;
    },
    validate: (workflow, path, value) {
      final cycleId = value as String;
      final cycles = workflow.extension(cyclesModuleId, 'reviewCycles');
      final cycleMap = cycles is Map ? cycles[cycleId] : null;
      if (cycleMap is! Map) {
        return Diagnostic(
          location: path,
          field: 'cycle',
          rule: 'cycles.unknown_cycle',
          reason: 'Step "$path" references unknown review cycle "$cycleId".',
          repair: 'Declare reviewCycles.$cycleId or fix the step cycle ID.',
        );
      }
      final legacyRounds = cycleMap['legacyRounds'];
      if (legacyRounds is! int || legacyRounds <= 0) {
        return Diagnostic(
          location: path,
          field: 'cycle',
          rule: 'cycles.missing_legacy_rounds',
          reason:
              'Review cycle "$cycleId" referenced by "$path" must declare a positive integer legacyRounds.',
          repair:
              'Set reviewCycles.$cycleId.legacyRounds to a positive integer.',
        );
      }
      final stepOverride = workflow.extension(
        cyclesModuleId,
        'roundLimit',
        path: path,
      );
      final effective = (stepOverride is int)
          ? stepOverride
          : (cycleMap['rounds'] as int?);
      if (effective == null || effective <= 0) {
        return Diagnostic(
          location: path,
          field: 'roundLimit',
          rule: 'cycles.missing_round_limit',
          reason:
              'Step "$path" must declare roundLimit or reference cycle "$cycleId" with positive integer rounds.',
          repair:
              'Set a positive integer roundLimit on the step or rounds on reviewCycles.$cycleId.',
        );
      }
      return null;
    },
  ),
  ModuleFragment(
    scope: ModuleScope.step,
    key: 'roundLimit',
    scalar: const ModuleField(type: int, required: false, patchable: true),
    decode: (node) {
      final raw = node.value;
      if (raw is! int || raw <= 0) {
        return Diagnostic(
          location: node.location,
          field: node.path,
          rule: 'cycles.invalid_round_limit',
          reason: 'Field "${node.path}" roundLimit must be a positive integer.',
          repair: 'Set roundLimit to an integer greater than 0.',
        );
      }
      return raw;
    },
    validate: (workflow, path, value) {
      final boundCycle = workflow.extension(
        cyclesModuleId,
        'cycle',
        path: path,
      );
      if (boundCycle == null) {
        return Diagnostic(
          location: path,
          field: 'roundLimit',
          rule: 'cycles.round_limit_without_cycle',
          reason: 'Step "$path" roundLimit requires a cycle binding.',
          repair: 'Bind the step to a review cycle or remove roundLimit.',
        );
      }
      return null;
    },
  ),
];

/// Transition binding validator requiring a cycle on every edge's target step.
Diagnostic? validateCycleOnTargetStep(
  Workflow workflow,
  TransitionSpec transition,
  String guardId,
) {
  for (final edge in transition.edges) {
    final toStepId = edge.toStep;
    if (toStepId != null && stepCycleOf(workflow, toStepId) == null) {
      return Diagnostic(
        location: 'steps[id=$toStepId]',
        field: 'cycle',
        rule: 'cycles.missing_step_cycle',
        reason:
            'Step "$toStepId" requires a cycle binding for transition "${transition.id ?? transition.action}" guard "$guardId".',
        repair: 'Bind step "$toStepId" to a declared review cycle.',
      );
    }
  }
  return null;
}

/// Transition binding validator requiring a cycle on every edge's source step.
Diagnostic? validateCycleOnSourceStep(
  Workflow workflow,
  TransitionSpec transition,
  String guardId,
) {
  for (final edge in transition.edges) {
    final fromStepId = edge.fromStep;
    if (stepCycleOf(workflow, fromStepId) == null) {
      return Diagnostic(
        location: 'steps[id=$fromStepId]',
        field: 'cycle',
        rule: 'cycles.missing_step_cycle',
        reason:
            'Step "$fromStepId" requires a cycle binding for transition "${transition.id ?? transition.action}" guard "$guardId".',
        repair: 'Bind step "$fromStepId" to a declared review cycle.',
      );
    }
  }
  return null;
}

/// Workflow validator for the shipped `default` module requiring a cycle binding
/// on every step that declares review policy (selection, choices, release, or
/// attached reviewers).
Diagnostic? validateReviewStepCycles(Workflow workflow) {
  final stepsWithReviewers = <String>{
    for (final reviewer in workflow.reviewers)
      for (final att in reviewer.attachments) att.step,
  };
  for (final step in workflow.steps.values) {
    final hasReviewPolicy =
        step.selection != null ||
        step.choices.isNotEmpty ||
        step.release != null ||
        stepsWithReviewers.contains(step.id);
    if (hasReviewPolicy && stepCycleOf(workflow, step.id) == null) {
      return Diagnostic(
        location: 'steps[id=${step.id}]',
        field: 'cycle',
        rule: 'cycles.missing_step_cycle',
        reason: 'Review step "${step.id}" must declare a cycle binding.',
        repair: 'Bind step "${step.id}" to a declared review cycle.',
      );
    }
  }
  return null;
}
