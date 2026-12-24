/// Shared decision evaluator for workflow gates, conditional edge selection,
/// loop budgets, and handler contexts used by both execution and CLI guidance.
library;

import 'core/checks.dart';
import 'codec.dart';
import 'graph.dart';
import 'integrity.dart';
import 'types.dart';
import 'core/workflow.dart';

/// Exception thrown by a plugin transport or handler call carrying structured
/// failure metadata (`provider`, `method`, `stage`).
class PluginCallException implements Exception {
  const PluginCallException({
    required this.provider,
    required this.method,
    required this.stage,
    required this.message,
  });

  final String provider;
  final String method;
  final String stage;
  final String message;

  @override
  String toString() => '$provider.$method [$stage]: $message';
}

/// Builds the read-only context payload supplied to custom and plugin handlers.
/// Deliberately omits `history`, sibling records, process `environment`, and
/// `terminal` input.
Fields buildHandlerContext({
  required Workflow workflow,
  required KindSpec kindSpec,
  required Item item,
  required String? revision,
  required String command,
  required ActorPair? actor,
  required String? sourceStepId,
  required String? destinationStepId,
  Map<String, Object?> inputEvidence = const {},
  Map<String, String> stagedSections = const {},
  Map<String, Object?> stagedEvidence = const {},
  bool preview = false,
}) {
  final customFieldValues = <String, Object?>{
    for (final cf in kindSpec.customFields)
      if (item.fields.containsKey(cf.id)) cf.id: item.fields[cf.id],
  };
  final sectionValues = <String, String>{
    for (final sec in kindSpec.sections)
      (sec.id ?? sec.name): item.sections[sec.name] ?? '',
  };

  return {
    'item': {
      'id': item.fields['id'],
      'kind': item.fields['kind'],
      'format': item.fields['format'],
      'status': item.fields['status'],
      'title': item.title,
      workflow.summaryFieldName: item.fields[workflow.summaryFieldName],
      'fields': customFieldValues,
      'sections': sectionValues,
    },
    'revision': revision,
    'command': command,
    'actor': actor == null
        ? null
        : {'person': actor.person, 'agent': actor.agent},
    'source': sourceStepId,
    'destination': destinationStepId,
    'evidence': Map<String, Object?>.from(inputEvidence),
    'staged': {
      'sections': Map<String, String>.from(stagedSections),
      'evidence': Map<String, Object?>.from(stagedEvidence),
    },
    'preview': preview,
  };
}

/// Counts committed crossings of each loop ID in [item]'s history.
Map<String, int> countCommittedLoopCrossings(
  Item item,
  Workflow workflow,
  KindSpec kindSpec,
) {
  final counts = <String, int>{};
  if (workflow.loops.isEmpty) return counts;
  final rawHistory = item.fields['history'];
  if (rawHistory is! List) return counts;

  String? currentStatus;
  for (var i = 0; i < rawHistory.length; i++) {
    final event = rawHistory[i];
    if (event is! Map<String, Object?>) break;
    final action = event['action'];
    final to = event['to'];
    if (action is! String || to is! String) break;
    if (i == 0) {
      currentStatus = to;
      continue;
    }
    if (action == workflow.editAction || action == workflow.importAction) {
      continue;
    }
    final transition =
        (currentStatus != null
            ? kindSpec.transitionFor(action, currentStatus)
            : null) ??
        kindSpec.transitions[action];
    if (transition != null && currentStatus != null) {
      final matched = matchEdgeForHistoryEvent(
        transition: transition,
        fromStatus: currentStatus,
        toStatus: to,
      );
      if (matched?.loop != null) {
        counts[matched!.loop!] = (counts[matched.loop!] ?? 0) + 1;
      }
    }
    currentStatus = to;
  }
  return counts;
}

/// Identifies the unique [EdgeSpec] in [transition] corresponding to a history
/// event moving from [fromStatus] to [toStatus].
EdgeSpec? matchEdgeForHistoryEvent({
  required TransitionSpec transition,
  required String fromStatus,
  required String toStatus,
}) {
  if (transition.edges.isEmpty) return null;
  for (final edge in transition.edges) {
    if (edge.fromStatus != fromStatus) continue;
    if (edge.restoreBeforeBlock) return edge;
    if (edge.toStatus == toStatus) return edge;
  }
  return null;
}

/// Result of evaluating a single gate against a snapshot and context.
typedef GateEvalResult = ({bool passed, String? reason, Diagnostic? error});

/// Evaluates all checks in [gate] in order, short-circuiting on the first false
/// result. An evaluation error (exception or malformed result) stops evaluation
/// immediately and returns [error] rather than a false boolean.
Future<GateEvalResult> evaluateGate({
  required GraphSnapshot graph,
  required String id,
  required TransitionSpec transition,
  required EdgeSpec edge,
  required GateSpec gate,
  required ActorPair? actor,
  required Terminal? terminal,
  required Map<String, Object?> inputEvidence,
  required bool preview,
  String? resolvedToStepId,
}) async {
  final stored = graph.byId[id]!;
  final kindSpec = graph.kindOf(id);
  final workflow = graph.workflow;
  final registry = graph.registry;

  for (final check in gate.checks) {
    final core = registry[check.name];
    if (core != null) {
      if (core.requiresInteractiveTerminal) continue;
      if (core.snapshot != null) {
        final Diagnostic? diag;
        try {
          diag = core.snapshot!(
            SnapshotCheckContext(
              graph: graph,
              id: id,
              action: transition.action,
              actor: actor,
              terminal: terminal,
              edgeDestinationStepId: resolvedToStepId ?? edge.toStep,
              inputEvidence: inputEvidence,
            ),
          );
        } on ModuleCheckFailure catch (failure) {
          return (passed: false, reason: null, error: failure.diagnostic);
        }
        final rawBool = diag == null;
        final effective = check.negated ? !rawBool : rawBool;
        if (!effective) {
          return (
            passed: false,
            reason: check.negated
                ? 'Negated check "${check.name}" in gate "${gate.id}" did not hold.'
                : (diag?.reason ??
                      'Check "${check.name}" in gate "${gate.id}" failed.'),
            error: null,
          );
        }
      }
      continue;
    }

    final handler = registry.handler(check.name);
    if (handler == null) {
      return (
        passed: false,
        reason: null,
        error: Diagnostic(
          location: id,
          rule: 'workflow.unknown_check',
          reason: 'Gate "${gate.id}" references unknown check "${check.name}".',
          repair:
              'Register handler "${check.name}" before running this workflow.',
        ),
      );
    }

    final context = buildHandlerContext(
      workflow: workflow,
      kindSpec: kindSpec,
      item: stored.item,
      revision: stored.revision,
      command: transition.action,
      actor: actor,
      sourceStepId: edge.fromStep,
      destinationStepId: resolvedToStepId ?? edge.toStep,
      inputEvidence: inputEvidence,
      preview: preview,
    );

    final Fields rawResult;
    try {
      rawResult = await handler.invoke(check.params, context);
    } on PluginCallException catch (error) {
      return (
        passed: false,
        reason: null,
        error: Diagnostic(
          location: id,
          rule: 'plugin.call_failed',
          reason: error.message,
          repair:
              'Fix or inspect plugin "${error.provider}" (${error.method} at ${error.stage}) and retry.',
          extra: {
            'provider': error.provider,
            'method': error.method,
            'stage': error.stage,
          },
        ),
      );
    } catch (error) {
      return (
        passed: false,
        reason: null,
        error: Diagnostic(
          location: id,
          rule: 'workflow.check_error',
          reason: 'Check "${check.name}" failed with error: $error',
          repair: 'Fix the failing check handler "${check.name}" and retry.',
        ),
      );
    }

    // Validate check result contract: closed object with boolean `value` and
    // optional string/null `reason`.
    for (final key in rawResult.keys) {
      if (key != 'value' && key != 'reason') {
        return (
          passed: false,
          reason: null,
          error: Diagnostic(
            location: id,
            rule: 'workflow.check_result',
            reason: 'Check "${check.name}" returned unknown field "$key".',
            repair:
                'Return only "value" (boolean) and optional "reason" (string).',
          ),
        );
      }
    }
    final rawValue = rawResult['value'];
    if (rawValue is! bool) {
      return (
        passed: false,
        reason: null,
        error: Diagnostic(
          location: id,
          rule: 'workflow.check_result',
          reason: 'Check "${check.name}" must return a boolean "value".',
          repair: 'Return {"value": true|false} from "${check.name}".',
        ),
      );
    }
    final rawReason = rawResult['reason'];
    if (rawReason != null && rawReason is! String) {
      return (
        passed: false,
        reason: null,
        error: Diagnostic(
          location: id,
          rule: 'workflow.check_result',
          reason: 'Check "${check.name}" returned a non-string "reason".',
          repair: 'Return a string or omit "reason" from "${check.name}".',
        ),
      );
    }

    final effective = check.negated ? !rawValue : rawValue;
    if (!effective) {
      final explanation = (rawReason is String && rawReason.trim().isNotEmpty)
          ? rawReason
          : 'Gate "${gate.id}" check "${check.name}" did not hold.';
      return (passed: false, reason: explanation, error: null);
    }
  }

  return (passed: true, reason: null, error: null);
}

/// Result of selecting one conditional edge for [transition] from [currentStatus].
typedef EdgeSelectionResult = ({
  EdgeSpec? edge,
  String? targetStatus,
  String? targetStepId,
  List<String> unmetReasons,
  Diagnostic? error,
});

/// Evaluates matching edges of [transition] from [currentStatus] in declaration
/// order and returns the first whose gates all hold.
Future<EdgeSelectionResult> selectTransitionEdge({
  required GraphSnapshot graph,
  required String id,
  required TransitionSpec transition,
  required String currentStatus,
  required ActorPair? actor,
  required Terminal? terminal,
  required Map<String, Object?> inputEvidence,
  required bool preview,
  bool checkLoopLimit = true,
}) async {
  final kindSpec = graph.kindOf(id);
  final workflow = graph.workflow;
  final replay = graph.replays[id];
  final candidates = transition.edgesFromStatus(currentStatus);

  if (candidates.isEmpty) {
    return (
      edge: null,
      targetStatus: null,
      targetStepId: null,
      unmetReasons: const <String>[],
      error: Diagnostic(
        location: id,
        field: 'status',
        rule: 'states.transition',
        reason:
            'Action "${transition.action}" is not allowed on "${kindSpec.name}" "$id" in status "$currentStatus".',
        repair:
            'Transition "${transition.action}" requires status in: ${transition.from.join(', ')}.',
      ),
    );
  }

  final unmetReasons = <String>[];
  for (final edge in candidates) {
    String? resolvedToStatus;
    String? resolvedToStepId;
    if (edge.restoreBeforeBlock) {
      resolvedToStatus = replay?.statusBeforeLatestBlock;
      if (resolvedToStatus == null) {
        return (
          edge: null,
          targetStatus: null,
          targetStepId: null,
          unmetReasons: const <String>[],
          error: Diagnostic(
            location: id,
            field: 'history',
            rule: 'states.resume',
            reason: 'No prior block event found to restore status for "$id".',
            repair: 'Inspect history for "$id".',
          ),
        );
      }
      resolvedToStepId = kindSpec.stepsByStatus[resolvedToStatus]?.id;
    } else {
      resolvedToStatus = edge.toStatus;
      resolvedToStepId = edge.toStep;
    }

    var allGatesHold = true;
    for (final gateId in edge.gates) {
      final gate = workflow.gates[gateId]!;
      final res = await evaluateGate(
        graph: graph,
        id: id,
        transition: transition,
        edge: edge,
        gate: gate,
        actor: actor,
        terminal: terminal,
        inputEvidence: inputEvidence,
        preview: preview,
        resolvedToStepId: resolvedToStepId,
      );
      if (res.error != null) {
        return (
          edge: null,
          targetStatus: null,
          targetStepId: null,
          unmetReasons: unmetReasons,
          error: res.error,
        );
      }
      if (!res.passed) {
        allGatesHold = false;
        if (res.reason != null) unmetReasons.add(res.reason!);
        break;
      }
    }

    if (allGatesHold) {
      // Selected edge! Now check loop budget without falling through to later
      // edges if exhausted.
      if (checkLoopLimit && edge.loop != null) {
        final loopSpec = workflow.loops[edge.loop!]!;
        final counts = countCommittedLoopCrossings(
          graph.byId[id]!.item,
          workflow,
          kindSpec,
        );
        final used = counts[loopSpec.id] ?? 0;
        if (used >= loopSpec.limit) {
          return (
            edge: null,
            targetStatus: null,
            targetStepId: null,
            unmetReasons: unmetReasons,
            error: Diagnostic(
              location: id,
              field: 'loop',
              rule: 'workflow.loop_limit',
              reason:
                  'Loop "${loopSpec.id}" budget exhausted ($used/${loopSpec.limit}) on edge "${edge.id}" of "${transition.action}".',
              repair:
                  'Take another available exit or raise loop "${loopSpec.id}" limit via a workflow patch.',
              extra: {
                'loop': loopSpec.id,
                'count': used,
                'limit': loopSpec.limit,
              },
            ),
          );
        }
      }

      return (
        edge: edge,
        targetStatus: resolvedToStatus,
        targetStepId: resolvedToStepId,
        unmetReasons: const <String>[],
        error: null,
      );
    }
  }

  return (
    edge: null,
    targetStatus: null,
    targetStepId: null,
    unmetReasons: unmetReasons,
    error: Diagnostic(
      location: id,
      rule: 'workflow.gate_unmet',
      reason: unmetReasons.isEmpty
          ? 'No edge matched for "${transition.action}" on "$id".'
          : unmetReasons.join('; '),
      repair: 'Satisfy the unmet gate conditions and retry.',
    ),
  );
}

/// Result of running ordered trigger action bindings for a creation or
/// transition.
typedef TriggerActionResult = ({
  Map<String, String> sectionEdits,
  Map<String, Object?> evidenceFields,
  Diagnostic? error,
});

/// Runs [triggers] and their action bindings in declaration order, passing
/// earlier staged outputs to subsequent actions and validating every returned
/// section and evidence field against contracts, shapes, locks, and protected
/// field rules.
Future<TriggerActionResult> executeTriggerActions({
  required Workflow workflow,
  required DocumentCodec codec,
  required CheckRegistry registry,
  required KindSpec kindSpec,
  required Item item,
  required String id,
  required String? revision,
  required String command,
  required ActorPair actor,
  required String? sourceStepId,
  required String? destinationStepId,
  required Map<String, Object?> inputEvidence,
  required bool preview,
  required List<TriggerSpec> triggers,
}) async {
  final stagedSectionIds = <String, String>{};
  final stagedSectionNames = <String, String>{};
  final stagedEvidence = <String, Object?>{};
  final activeLocks = item.fields['locks'] is Map
      ? item.fields['locks'] as Map
      : null;

  TriggerActionResult fail(Diagnostic diag) => (
    sectionEdits: const <String, String>{},
    evidenceFields: const <String, Object?>{},
    error: diag,
  );

  for (final trigger in triggers) {
    for (final binding in trigger.actions) {
      final handler = registry.handler(binding.name);
      if (handler == null) {
        return fail(
          Diagnostic(
            location: id,
            rule: 'workflow.unknown_action',
            reason:
                'Trigger "${trigger.id}" references unknown action "${binding.name}".',
            repair: 'Register action handler "${binding.name}".',
          ),
        );
      }

      final context = buildHandlerContext(
        workflow: workflow,
        kindSpec: kindSpec,
        item: item,
        revision: revision,
        command: command,
        actor: actor,
        sourceStepId: sourceStepId,
        destinationStepId: destinationStepId,
        inputEvidence: inputEvidence,
        stagedSections: stagedSectionIds,
        stagedEvidence: stagedEvidence,
        preview: preview,
      );

      final Fields rawResult;
      try {
        rawResult = await handler.invoke(binding.params, context);
      } on PluginCallException catch (error) {
        return fail(
          Diagnostic(
            location: id,
            rule: 'plugin.call_failed',
            reason: error.message,
            repair:
                'Inspect plugin "${error.provider}" (${error.method} at ${error.stage}) and retry.',
            extra: {
              'provider': error.provider,
              'method': error.method,
              'stage': error.stage,
            },
          ),
        );
      } catch (error) {
        return fail(
          Diagnostic(
            location: id,
            rule: 'workflow.action_error',
            reason: 'Action "${binding.name}" failed with error: $error',
            repair:
                'Fix the failing action handler "${binding.name}" and retry.',
          ),
        );
      }

      for (final key in rawResult.keys) {
        if (key != 'sections' && key != 'evidence') {
          return fail(
            Diagnostic(
              location: id,
              field: key,
              rule: 'workflow.action_result',
              reason:
                  'Action "${binding.name}" returned unknown result key "$key".',
              repair:
                  'Return only "sections" and "evidence" maps from actions.',
            ),
          );
        }
      }

      final rawSections = rawResult['sections'];
      if (rawSections != null) {
        if (rawSections is! Map) {
          return fail(
            Diagnostic(
              location: id,
              field: 'sections',
              rule: 'workflow.action_result',
              reason: 'Action "${binding.name}" returned non-map "sections".',
              repair: 'Return a map of section IDs to strings.',
            ),
          );
        }
        for (final entry in rawSections.entries) {
          final secId = entry.key;
          final body = entry.value;
          if (secId is! String) {
            return fail(
              Diagnostic(
                location: id,
                field: 'sections',
                rule: 'workflow.action_result',
                reason:
                    'Action "${binding.name}" returned non-string section key.',
                repair: 'Return a map of string section IDs to strings.',
              ),
            );
          }
          if (!binding.outputs.sections.contains(secId)) {
            return fail(
              Diagnostic(
                location: id,
                field: secId,
                rule: 'workflow.undeclared_output',
                reason:
                    'Action "${binding.id}" ("${binding.name}") wrote undeclared section "$secId".',
                repair:
                    'Declare "$secId" in outputs.sections and transition writesSections.',
              ),
            );
          }
          if (body is! String) {
            return fail(
              Diagnostic(
                location: id,
                field: secId,
                rule: 'workflow.action_result',
                reason:
                    'Action "${binding.name}" returned non-string content for section "$secId".',
                repair: 'Return a string body for section "$secId".',
              ),
            );
          }
          if (stagedSectionIds.containsKey(secId)) {
            return fail(
              Diagnostic(
                location: id,
                field: secId,
                rule: 'workflow.conflicting_output',
                reason:
                    'Conflicting staged write to section "$secId" by action "${binding.id}".',
                repair:
                    'Ensure at most one action writes section "$secId" per transition.',
              ),
            );
          }
          final secSpec = kindSpec.sectionById(secId);
          if (secSpec == null) {
            return fail(
              Diagnostic(
                location: id,
                field: secId,
                rule: 'workflow.undeclared_output',
                reason:
                    'Section "$secId" does not exist on kind "${kindSpec.name}".',
                repair: 'Target a declared section ID.',
              ),
            );
          }
          if (activeLocks != null && activeLocks.containsKey(secSpec.name)) {
            return fail(
              Diagnostic(
                location: id,
                field: secSpec.name,
                rule: 'workflow.locked_section',
                reason:
                    'Action "${binding.id}" cannot edit locked section "${secSpec.name}" on "$id".',
                repair: 'Revise or unlock the record before editing locked sections.',
              ),
            );
          }
          try {
            validateSectionBody(
              secSpec,
              body,
              codec,
              location: id,
              sectionValidators: registry.sectionValidators,
            );
          } on SectionDiagnosticException catch (error) {
            return fail(error.diagnostic);
          } on FormatException catch (error) {
            return fail(
              Diagnostic(
                location: id,
                field: secSpec.name,
                rule: 'workflow.section_shape',
                reason:
                    'Action "${binding.id}" produced invalid content for "${secSpec.name}": ${error.message}',
                repair: 'Return valid content matching the section shape.',
              ),
            );
          }
          stagedSectionIds[secId] = body;
          stagedSectionNames[secSpec.name] = body;
        }
      }

      final rawEvidence = rawResult['evidence'];
      if (rawEvidence != null) {
        if (rawEvidence is! Map) {
          return fail(
            Diagnostic(
              location: id,
              field: 'evidence',
              rule: 'workflow.action_result',
              reason: 'Action "${binding.name}" returned non-map "evidence".',
              repair: 'Return a map of evidence field IDs to values.',
            ),
          );
        }
        for (final entry in rawEvidence.entries) {
          final evId = entry.key;
          final val = entry.value;
          if (evId is! String) {
            return fail(
              Diagnostic(
                location: id,
                field: 'evidence',
                rule: 'workflow.action_result',
                reason:
                    'Action "${binding.name}" returned non-string evidence key.',
                repair: 'Return a map of string evidence field IDs to values.',
              ),
            );
          }
          final evSpec = workflow.evidenceFields[evId];
          if (isProtectedActionOutputField(workflow, evId)) {
            return fail(
              Diagnostic(
                location: id,
                field: evId,
                rule: 'workflow.protected_output',
                reason:
                    'Action "${binding.id}" cannot write protected field "$evId".',
                repair: 'Write only non-protected declared evidence fields.',
              ),
            );
          }
          if (!binding.outputs.evidence.contains(evId)) {
            return fail(
              Diagnostic(
                location: id,
                field: evId,
                rule: 'workflow.undeclared_output',
                reason:
                    'Action "${binding.id}" ("${binding.name}") wrote undeclared evidence "$evId".',
                repair: 'Declare "$evId" in outputs.evidence.',
              ),
            );
          }
          if (stagedEvidence.containsKey(evId)) {
            return fail(
              Diagnostic(
                location: id,
                field: evId,
                rule: 'workflow.conflicting_output',
                reason:
                    'Conflicting staged write to evidence "$evId" by action "${binding.id}".',
                repair:
                    'Ensure at most one action writes evidence "$evId" per transition.',
              ),
            );
          }
          if (evSpec == null) {
            return fail(
              Diagnostic(
                location: id,
                field: evId,
                rule: 'workflow.undeclared_output',
                reason: 'Unknown evidence field "$evId".',
                repair: 'Declare "$evId" in workflow evidenceFields.',
              ),
            );
          }
          if (evSpec.kind == EvidenceKind.nonblankText &&
              (val is! String || val.trim().isEmpty)) {
            return fail(
              Diagnostic(
                location: id,
                field: evId,
                rule: 'evidence.$evId',
                reason:
                    'Action "${binding.id}" produced invalid nonblankText value for "$evId".',
                repair: 'Return a nonblank string for evidence "$evId".',
              ),
            );
          }
          stagedEvidence[evId] = val;
        }
      }
    }
  }

  return (
    sectionEdits: stagedSectionNames,
    evidenceFields: stagedEvidence,
    error: null,
  );
}

/// Source of an ordinary non-ready refusal returned by [evaluateTaskReadiness].
enum TaskReadinessRefusalSource { guard, gate, nonActiveDestination }

/// Result of evaluating whether an item is ready for its activation transition.
typedef TaskReadinessResult = ({
  bool ready,
  Diagnostic? error,
  Diagnostic? refusal,
  TaskReadinessRefusalSource? refusalSource,
});

/// Evaluates whether [id] is ready for its activation transition, surfacing any
/// handler/tool evaluation error as [error] instead of returning `false`, and
/// preserving the ordinary guard or preview refusal for no-ready explanations.
Future<TaskReadinessResult> evaluateTaskReadiness(
  GraphSnapshot graph,
  String id,
) async {
  const notReady = (
    ready: false,
    error: null,
    refusal: null,
    refusalSource: null,
  );
  final kindSpec = graph.kindOf(id);
  final transition = kindSpec.activationTransition;
  if (transition == null) return notReady;
  final status = graph.statusOf(id);
  if (!transition.from.contains(status)) return notReady;

  final rootId = graph.rootPlanById[id];
  if (rootId == null) return notReady;
  final rootKind = graph.kindOf(rootId);
  if (!rootKind.canHaveChildrenIn.contains(graph.statusOf(rootId))) {
    return notReady;
  }

  for (final ancestorId in graph.ancestorsOf(id)) {
    final ancKind = graph.kindOf(ancestorId);
    if (!ancKind.isLive(graph.statusOf(ancestorId))) {
      return notReady;
    }
  }

  final nobody = graph.refusalForEveryone(id, transition);
  if (nobody != null) {
    return (
      ready: false,
      error: null,
      refusal: nobody,
      refusalSource: TaskReadinessRefusalSource.guard,
    );
  }

  for (final checkName in transition.checks) {
    final reg = graph.registry.lookup(checkName);
    if (reg.snapshot != null) {
      final diag = runSnapshotForRead(
        reg,
        SnapshotCheckContext(graph: graph, id: id, action: transition.action),
      );
      if (diag != null) {
        return (
          ready: false,
          error: null,
          refusal: diag,
          refusalSource: TaskReadinessRefusalSource.guard,
        );
      }
    }
  }

  if (transition.edges.isNotEmpty) {
    final selection = await selectTransitionEdge(
      graph: graph,
      id: id,
      transition: transition,
      currentStatus: status,
      actor: null,
      terminal: null,
      inputEvidence: const {},
      preview: true,
    );
    if (selection.error != null) {
      final err = selection.error!;
      if (err.rule == 'workflow.gate_unmet') {
        final firstReason = selection.unmetReasons.isNotEmpty
            ? selection.unmetReasons.first
            : err.reason;
        return (
          ready: false,
          error: null,
          refusal: Diagnostic(
            location: id,
            rule: err.rule,
            reason: firstReason,
            repair: err.repair,
          ),
          refusalSource: TaskReadinessRefusalSource.gate,
        );
      }
      if (err.rule == 'workflow.loop_limit' ||
          err.rule == 'modules.check_failed') {
        return (
          ready: false,
          error: null,
          refusal: err,
          refusalSource: TaskReadinessRefusalSource.gate,
        );
      }
      return (ready: false, error: err, refusal: null, refusalSource: null);
    }
    if (selection.targetStatus == kindSpec.activeStatus) {
      return (ready: true, error: null, refusal: null, refusalSource: null);
    }
    return (
      ready: false,
      error: null,
      refusal: Diagnostic(
        location: id,
        rule: 'discovery.not_active_destination',
        reason: 'Open item "$id" is not ready.',
        repair: 'Inspect "$id" for its next available transition.',
      ),
      refusalSource: TaskReadinessRefusalSource.nonActiveDestination,
    );
  }

  return (ready: true, error: null, refusal: null, refusalSource: null);
}
