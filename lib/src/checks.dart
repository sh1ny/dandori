import 'dart:async';

import 'codec.dart';
import 'code_review.dart';
import 'configuration.dart';
import 'core/modules.dart';
import 'graph.dart';
import 'integrity.dart';
import 'release.dart';
import 'review.dart';
import 'test_lock.dart';
import 'types.dart';
import 'workflow.dart';

class ReplayCheckContext {
  const ReplayCheckContext({
    required this.id,
    required this.position,
    required this.fieldLabel,
    required this.action,
    required this.actor,
    required this.event,
    required this.lastAuthor,
    required this.latestPassPosition,
    required this.latestPassLocks,
    required this.workflow,
    required this.item,
    required this.codec,
    required this.kindSpec,
    required this.transition,
    required this.statusEntryPosition,
    required this.state,
  });

  final String id;
  final int position;
  final String fieldLabel;
  final String action;
  final ActorPair actor;
  final Fields event;
  final ActorPair? lastAuthor;
  final int? latestPassPosition;
  final Map<String, String>? latestPassLocks;
  final Workflow workflow;
  final Item item;
  final DocumentCodec codec;
  final KindSpec kindSpec;
  final TransitionSpec transition;
  final int? statusEntryPosition;
  final Map<String, Object?> state;
}

class SnapshotCheckContext {
  const SnapshotCheckContext({
    required this.graph,
    required this.id,
    required this.action,
    this.actor,
    this.terminal,
    this.edgeDestinationStepId,
    this.inputEvidence = const {},
  });

  final GraphSnapshot graph;
  final String id;
  final String action;
  final ActorPair? actor;
  final Terminal? terminal;
  final String? edgeDestinationStepId;
  final Map<String, Object?> inputEvidence;
}

class TransitionPrepareContext {
  const TransitionPrepareContext({
    required this.graph,
    required this.id,
    required this.transition,
    required this.actor,
    required this.cliOptions,
    required this.rawInput,
  });

  final GraphSnapshot graph;
  final String id;
  final TransitionSpec transition;
  final ActorPair actor;
  final Map<String, String> cliOptions;
  final String? rawInput;
}

typedef TransitionPrepareResult = ({
  Map<String, Object?> eventFields,
  Map<String, String> sectionEdits,
  Map<String, Object?> extraResultData,
  List<Diagnostic> diagnostics,
});

class PromptAugmentContext {
  const PromptAugmentContext({
    required this.graph,
    required this.id,
    required this.transition,
  });

  final GraphSnapshot graph;
  final String id;
  final TransitionSpec transition;
}

typedef PromptAugmentResult = ({
  String? promptSection,
  Map<String, Object?> extraResultData,
});

typedef ReplayCheckFn = Diagnostic? Function(ReplayCheckContext ctx);
typedef SnapshotCheckFn = Diagnostic? Function(SnapshotCheckContext ctx);
typedef TransitionPrepareFn = TransitionPrepareResult Function(
  TransitionPrepareContext ctx,
);

class TransitionAsyncPrepareContext {
  const TransitionAsyncPrepareContext({
    required this.graph,
    required this.id,
    required this.transition,
    required this.actor,
    required this.cliOptions,
    required this.rawInput,
    required this.comparison,
  });

  final GraphSnapshot graph;
  final String id;
  final TransitionSpec transition;
  final ActorPair actor;
  final Map<String, String> cliOptions;
  final String? rawInput;
  final ComparisonSource? comparison;
}

typedef TransitionAsyncPrepareFn = Future<TransitionPrepareResult> Function(
  TransitionAsyncPrepareContext ctx,
);

typedef ApprovalPrepareResult = ({
  Map<String, Object?> eventFields,
  Map<String, String> sectionEdits,
  Map<String, Object?> extraResultData,
  Fields? approvalSubject,
  String? promptSection,
  List<Diagnostic> diagnostics,
});

typedef TransitionApprovalPrepareFn = Future<ApprovalPrepareResult> Function(
  TransitionAsyncPrepareContext ctx,
);

typedef PromptAugmentFn = PromptAugmentResult Function(
  PromptAugmentContext ctx,
);

class ParamSpec {
  const ParamSpec({required this.type, required this.required});

  final String type; // 'string', 'integer', 'boolean'
  final bool required;
}

class HandlerSpec {
  const HandlerSpec({
    required this.name,
    required this.kind,
    this.params = const {},
    this.outputSections = const [],
    this.outputEvidence = const [],
    this.isExternal = false,
    required this.invoke,
  });

  final String name;
  final String kind; // 'check' or 'action'
  final Map<String, ParamSpec> params;
  final List<String> outputSections;
  final List<String> outputEvidence;
  final bool isExternal;
  final FutureOr<Fields> Function(Fields params, Fields context) invoke;
}

/// Fixed engine envelope and event base keys that custom actions may never write.
const Set<String> engineEnvelopeOutputFields = {
  'action',
  'to',
  'person',
  'agent',
  'channel',
  'at',
  'status',
  'id',
  'kind',
  'format',
  'history',
  'locks',
  'seal',
  'title',
  'revision',
  'approval',
};

/// Returns true when [fieldName] is protected from custom action output writes
/// under [workflow]: either a fixed engine envelope/event key, the workflow's
/// edit target field, `owner` when any kind declares ownership, or an evidence
/// field whose declared kind is engine-produced (pass position, locks map,
/// constant attestation, ordered section list, or edit target).
bool isProtectedActionOutputField(Workflow workflow, String fieldName) {
  if (engineEnvelopeOutputFields.contains(fieldName)) return true;
  if (fieldName == workflow.editSectionField) return true;
  if (fieldName == 'owner' && workflow.allKindSpecs.any((k) => k.hasOwner)) {
    return true;
  }
  final evSpec = workflow.evidenceFields[fieldName];
  if (evSpec != null) {
    return switch (evSpec.kind) {
      EvidenceKind.passPosition ||
      EvidenceKind.locksMap ||
      EvidenceKind.constantString ||
      EvidenceKind.orderedSectionList ||
      EvidenceKind.editSectionTarget => true,
      EvidenceKind.nonblankText || EvidenceKind.structuredJson => false,
    };
  }
  return false;
}

/// A named workflow check registered with the engine.
///
/// [replay] runs during history replay of each event.
/// [snapshot] runs against a full [GraphSnapshot] during live transitions,
/// readiness checks, and (when [stateInvariant] is true) graph validation.
/// [prepare] validates structured transition inputs and produces extra event
/// fields and section edits for one atomic replacement.
/// [augmentPrompt] supplies extra confirmation text and result metadata.
class RegisteredCheck {
  const RegisteredCheck({
    this.replay,
    this.snapshot,
    this.prepare,
    this.prepareAsync,
    this.prepareApprovalAsync,
    this.augmentPrompt,
    this.stateInvariant = false,
    this.requiresInteractiveTerminal = false,
    this.nonNegatable = false,
    this.requiresCycleOnSourceStep = false,
    this.requiresCycleOnTargetStep = false,
    this.requiresOptionalStructuredField = false,
  });

  final ReplayCheckFn? replay;
  final SnapshotCheckFn? snapshot;
  final TransitionPrepareFn? prepare;
  final TransitionAsyncPrepareFn? prepareAsync;
  final TransitionApprovalPrepareFn? prepareApprovalAsync;
  final PromptAugmentFn? augmentPrompt;
  final bool stateInvariant;
  final bool requiresInteractiveTerminal;
  final bool nonNegatable;
  final bool requiresCycleOnSourceStep;
  final bool requiresCycleOnTargetStep;
  final bool requiresOptionalStructuredField;
}

class ReadStepContext {
  const ReadStepContext({
    required this.graph,
    required this.id,
    required this.command,
    required this.stepName,
    this.options = const {},
    this.comparison,
  });

  final GraphSnapshot graph;
  final String id;
  final String command;
  final String stepName;
  final Map<String, String> options;
  final ComparisonSource? comparison;
}

typedef ReadStepResult = ({
  Map<String, Object?>? data,
  String? plain,
  List<Diagnostic> diagnostics,
});

typedef ReadStepFn = FutureOr<ReadStepResult> Function(ReadStepContext ctx);

class RegisteredReadStep {
  const RegisteredReadStep({
    required this.run,
    this.description,
    this.reviewerOption,
  });

  final ReadStepFn run;
  final String? description;
  final String? reviewerOption;
}

class CheckRegistry {
  const CheckRegistry(
    this._checks, {
    Map<String, RegisteredReadStep> readSteps = const {},
    Map<String, HandlerSpec> handlers = const {},
    Set<String> sectionShapes = coreSectionShapes,
  }) : _readSteps = readSteps,
       _handlers = handlers,
       _sectionShapes = sectionShapes;

  final Map<String, RegisteredCheck> _checks;
  final Map<String, RegisteredReadStep> _readSteps;
  final Map<String, HandlerSpec> _handlers;
  final Set<String> _sectionShapes;

  Set<String> get sectionShapes => _sectionShapes;

  bool containsSectionShape(String shape) => _sectionShapes.contains(shape);

  RegisteredCheck? operator [](String name) => _checks[name];

  bool contains(String name) => _checks.containsKey(name);

  HandlerSpec? handler(String name) => _handlers[name];

  bool containsHandler(String name) => _handlers.containsKey(name);

  bool containsAny(String name) =>
      _checks.containsKey(name) ||
      _handlers.containsKey(name) ||
      _readSteps.containsKey(name);

  CheckRegistry extendWithHandlers(Iterable<HandlerSpec> extra) {
    final nextHandlers = Map<String, HandlerSpec>.from(_handlers);
    for (final h in extra) {
      if (_checks.containsKey(h.name) ||
          _readSteps.containsKey(h.name) ||
          nextHandlers.containsKey(h.name)) {
        throw FormatException(
          '[modules.shadow] Duplicate or shadowing workflow handler registration "${h.name}".',
        );
      }
      nextHandlers[h.name] = h;
    }
    return CheckRegistry(
      _checks,
      readSteps: _readSteps,
      handlers: Map<String, HandlerSpec>.unmodifiable(nextHandlers),
      sectionShapes: _sectionShapes,
    );
  }

  RegisteredCheck lookup(String name) {
    final check = _checks[name];
    if (check == null) {
      throw FormatException('Workflow references unknown check "$name".');
    }
    return check;
  }

  RegisteredReadStep? readStep(String name) => _readSteps[name];

  RegisteredReadStep lookupReadStep(String name) {
    final step = _readSteps[name];
    if (step == null) {
      throw FormatException('Workflow references unknown read step "$name".');
    }
    return step;
  }

  /// Built-in CLI command names that workflow actions must not shadow.
  static const Set<String> reservedCommands = {
    'check',
    'list',
    'show',
    'next',
    'prime',
    'replace',
    'setup',
    'approval-request',
    'reindex',
    'migrate-store',
  };

  /// Verifies that every check and read step referenced by [workflow] is
  /// registered and no workflow action or read command collides with a built-in
  /// CLI command or with create/edit/import/transition actions.
  /// Throws a [FormatException] on the first violation.
  void validateWorkflow(Workflow workflow) {
    final specialActions = [
      workflow.createAction,
      workflow.editAction,
      workflow.importAction,
    ];
    final seenSpecial = <String>{};
    for (final actionName in specialActions) {
      if (reservedCommands.contains(actionName)) {
        throw FormatException(
          'Workflow action "$actionName" collides with a built-in CLI command.',
        );
      }
      if (!seenSpecial.add(actionName)) {
        throw FormatException(
          'Workflow special action "$actionName" is duplicated across create/edit/import.',
        );
      }
    }
    final allTransitions = <String>{};
    for (final kind in workflow.allKindSpecs) {
      final seenVerdictRoles = <(String, VerdictRole)>{};
      for (final transition in kind.effectiveTransitions) {
        if (reservedCommands.contains(transition.action)) {
          throw FormatException(
            'Workflow kind "${kind.name}" transition "${transition.action}" '
            'collides with a built-in CLI command.',
          );
        }
        if (seenSpecial.contains(transition.action)) {
          throw FormatException(
            'Workflow kind "${kind.name}" transition "${transition.action}" '
            'collides with workflow create/edit/import action.',
          );
        }
        allTransitions.add(transition.action);
        if (transition.verdictRole != null) {
          final fromStatuses = transition.from.isEmpty
              ? const <String>['']
              : transition.from;
          for (final from in fromStatuses) {
            if (!seenVerdictRoles.add((from, transition.verdictRole!))) {
              throw FormatException(
                'Workflow kind "${kind.name}" declares duplicate verdictRole "${transition.verdictRole!.name}" from status "$from".',
              );
            }
          }
        }
        var optionalStructuredFieldCount = 0;
        for (final fieldName in transition.optionalFields) {
          if (!workflow.evidenceFields.containsKey(fieldName)) {
            throw FormatException(
              'Workflow kind "${kind.name}" transition "${transition.action}" '
              'references unknown optional evidence field "$fieldName".',
            );
          }
          if (transition.requiredFields.contains(fieldName)) {
            throw FormatException(
              'Workflow kind "${kind.name}" transition "${transition.action}" '
              'cannot list "$fieldName" in both requiredFields and optionalFields.',
            );
          }
          if (workflow.evidenceFields[fieldName]?.kind ==
              EvidenceKind.structuredJson) {
            optionalStructuredFieldCount++;
          }
        }
        if (optionalStructuredFieldCount > 1) {
          throw FormatException(
            'Workflow kind "${kind.name}" transition "${transition.action}" '
            'declares multiple optional structuredJson evidence fields.',
          );
        }
        var structuredFieldCount = 0;
        for (final fieldName in transition.requiredFields) {
          if (workflow.evidenceFields[fieldName]?.kind ==
              EvidenceKind.structuredJson) {
            structuredFieldCount++;
          }
        }
        if (structuredFieldCount > 1) {
          throw FormatException(
            'Workflow kind "${kind.name}" transition "${transition.action}" '
            'declares multiple structuredJson evidence fields.',
          );
        }
        var requiresTerminal = false;
        for (final checkName in transition.checks) {
          final check = _checks[checkName];
          if (check == null) {
            throw FormatException(
              'Workflow kind "${kind.name}" transition "${transition.action}" '
              'references unknown check "$checkName".',
            );
          }
          if (check.requiresInteractiveTerminal) {
            requiresTerminal = true;
          }
          if (check.requiresOptionalStructuredField &&
              optionalStructuredFieldCount != 1) {
            throw FormatException(
              'Workflow kind "${kind.name}" transition "${transition.action}" '
              'guard "$checkName" requires exactly one optional structuredJson evidence field.',
            );
          }
        }
        if (requiresTerminal &&
            structuredFieldCount > 0 &&
            transition.approvalPurpose == null) {
          throw FormatException(
            'Workflow kind "${kind.name}" transition "${transition.action}" '
            'cannot combine interactive terminal confirmation with structured input.',
          );
        }
        for (final sectionName in transition.writesSections) {
          if (kind.sectionByName(sectionName) == null) {
            throw FormatException(
              'Workflow kind "${kind.name}" transition "${transition.action}" '
              'writesSections references unknown section "$sectionName".',
            );
          }
          if (transition.triggers.isEmpty &&
              kind.lockedSections.contains(sectionName)) {
            throw FormatException(
              'Workflow kind "${kind.name}" transition "${transition.action}" '
              'writesSections cannot include locked section "$sectionName".',
            );
          }
        }
        if (transition.adviceSection != null &&
            !transition.writesSections.contains(transition.adviceSection!)) {
          throw FormatException(
            'Workflow kind "${kind.name}" transition "${transition.action}" '
            'adviceSection "${transition.adviceSection}" must be listed in writesSections.',
          );
        }
      }
      for (final entry in kind.readStepStatuses.entries) {
        if (!_readSteps.containsKey(entry.key)) {
          throw FormatException(
            'Workflow kind "${kind.name}" references unknown read step "${entry.key}".',
          );
        }
        for (final status in entry.value) {
          if (!kind.allStatuses.contains(status)) {
            throw FormatException(
              'Workflow kind "${kind.name}" read step "${entry.key}" references unknown status "$status".',
            );
          }
        }
      }
    }
    for (final entry in workflow.readCommands.entries) {
      final command = entry.key;
      final stepName = entry.value;
      if (reservedCommands.contains(command) ||
          seenSpecial.contains(command) ||
          allTransitions.contains(command)) {
        throw FormatException(
          'Workflow read command "$command" collides with an existing command.',
        );
      }
      if (!_readSteps.containsKey(stepName)) {
        throw FormatException(
          'Workflow read command "$command" references unknown read step "$stepName".',
        );
      }
    }
  }
}

const Set<String> coreSectionShapes = {
  'prose',
  'designBlocks',
  'bulletList',
  'ratedBulletList',
  'labeledFields',
  'triageChecklist',
  'designDetail',
};

const Set<String> shippedDefaultSectionShapes = {'openQuestions'};

const List<String> v1DefaultModuleIds = ['cycles', 'default'];

const List<WorkflowModule> shippedModuleCatalog = [
  WorkflowModule(id: 'cycles'),
  WorkflowModule(id: 'default'),
];

final CheckRegistry coreCheckRegistry = CheckRegistry({
  'structuralValid': RegisteredCheck(
    nonNegatable: true,
    snapshot: (ctx) {
      final stored = ctx.graph.byId[ctx.id]!;
      final replay = inspectRecordIntegrity(
        stored.item,
        ctx.graph.codec,
        planOwner: ctx.graph.effectiveOwnerOf(ctx.id),
      );
      return replay.diagnostics.isEmpty ? null : replay.diagnostics.first;
    },
  ),
  'locksMatchLatestPass': RegisteredCheck(
    nonNegatable: true,
    replay: (ctx) {
      final passFieldName = _findFieldByKind(
        ctx.workflow,
        EvidenceKind.passPosition,
      );
      final passRef = passFieldName == null ? null : ctx.event[passFieldName];
      if (passRef is! int ||
          ctx.latestPassPosition == null ||
          passRef != ctx.latestPassPosition) {
        return Diagnostic(
          location: ctx.id,
          field: ctx.fieldLabel,
          rule: 'evidence.pass_ref',
          reason:
              'Action "${ctx.action}" at event ${ctx.position} references pass "$passRef", expected ${ctx.latestPassPosition}.',
          repair: 'Reference the exact one-based position of the immediately preceding pass.',
        );
      }
      return null;
    },
    snapshot: (ctx) {
      final stored = ctx.graph.byId[ctx.id]!;
      final kindSpec = ctx.graph.kindOf(ctx.id);
      final replay = ctx.graph.replays[ctx.id];
      final currentLocks = parseLocksMap(
        stored.item.fields['locks'],
        kindSpec,
        ctx.graph.workflow,
      );
      final computed = ctx.graph.codec.computeLocks(stored.item);
      if (currentLocks == null ||
          replay?.latestPassLocks == null ||
          !lockMapsEqual(currentLocks, replay!.latestPassLocks!) ||
          !lockMapsEqual(currentLocks, computed)) {
        return Diagnostic(
          location: ctx.id,
          field: 'locks',
          rule: 'digests.pass_mismatch',
          reason: 'Plan locks do not match the latest passing review.',
          repair: 'Revise the plan and obtain a fresh pass.',
        );
      }
      return null;
    },
  ),
  'immediatelyAfterPass': RegisteredCheck(
    nonNegatable: true,
    replay: (ctx) {
      if (ctx.latestPassPosition == null ||
          ctx.position != ctx.latestPassPosition! + 1) {
        return Diagnostic(
          location: ctx.id,
          field: ctx.fieldLabel,
          rule: 'evidence.pass_order',
          reason:
              'Action "${ctx.action}" at event ${ctx.position} must immediately follow the latest pass event.',
          repair: 'Re-submit and obtain a fresh pass before accepting.',
        );
      }
      return null;
    },
    snapshot: (ctx) {
      final stored = ctx.graph.byId[ctx.id]!;
      final replay = ctx.graph.replays[ctx.id];
      final historyLen = (stored.item.fields['history'] as List).length;
      if (replay?.latestPassPosition == null ||
          replay!.latestPassPosition != historyLen) {
        return Diagnostic(
          location: ctx.id,
          field: 'history',
          rule: 'evidence.pass_order',
          reason:
              'Cannot run "${ctx.action}" on "${ctx.id}" because events occurred after the latest pass.',
          repair: 'Obtain a fresh pass before continuing.',
        );
      }
      return null;
    },
  ),
  'terminalConfirm': RegisteredCheck(
    requiresInteractiveTerminal: true,
    nonNegatable: true,
    snapshot: (ctx) {
      if (ctx.terminal != null && !ctx.terminal!.interactive) {
        return Diagnostic(
          location: ctx.id,
          rule: 'commands.terminal_required',
          reason:
              'Action "${ctx.action}" requires an interactive terminal; non-terminal stdin is refused.',
          repair:
              'Run "dandori ${ctx.action} ${ctx.id}" interactively at a terminal.',
        );
      }
      return null;
    },
  ),
  'noBlockedAncestor': RegisteredCheck(
    snapshot: (ctx) {
      if (ctx.graph.hasBlockedAncestor(ctx.id)) {
        return Diagnostic(
          location: ctx.id,
          rule: 'states.blocked_ancestor',
          reason:
              'Cannot run "${ctx.action}" on "${ctx.id}" while an ancestor is blocked.',
          repair: 'Resume the blocked ancestor before continuing.',
        );
      }
      return null;
    },
  ),
  'allDependenciesDone': RegisteredCheck(
    stateInvariant: true,
    snapshot: (ctx) {
      final deps = (ctx.graph.byId[ctx.id]!.item.fields['depends'] as List)
          .cast<String>();
      for (final depId in deps) {
        if (!ctx.graph.byId.containsKey(depId)) continue;
        final depKind = ctx.graph.kindOf(depId);
        final depStatus = ctx.graph.statusOf(depId);
        if (depKind.doneStatus == null || depStatus != depKind.doneStatus) {
          final expected = depKind.doneStatus == null
              ? 'a completed status'
              : '"${depKind.doneStatus}"';
          return Diagnostic(
            location: ctx.id,
            field: 'depends',
            rule: 'graph.unfinished_dependency',
            reason:
                'Item "${ctx.id}" depends on "$depId" which is "$depStatus", not $expected.',
            repair:
                'Complete "$depId" before running "${ctx.action}" on "${ctx.id}".',
          );
        }
      }
      return null;
    },
  ),
  'parentChildrenComplete': RegisteredCheck(
    stateInvariant: true,
    snapshot: (ctx) {
      final kindSpec = ctx.graph.kindOf(ctx.id);
      if (kindSpec.allowedChildren.isEmpty) return null;
      final stored = ctx.graph.byId[ctx.id];
      if (stored != null) {
        final releasedIds = releasedChildIdsOf(stored.item);
        if (releasedIds != null) {
          final missing = [
            for (final cid in releasedIds)
              if (!ctx.graph.byId.containsKey(cid)) cid,
          ];
          if (missing.isNotEmpty) {
            return Diagnostic(
              location: ctx.id,
              field: 'status',
              rule: 'graph.missing_released_child',
              reason:
                  '"${kindSpec.name}" "${ctx.id}" is missing released child task(s): ${missing.join(', ')}.',
              repair:
                  'Recover the missing released children before running "${ctx.action}" on "${ctx.id}".',
            );
          }
        }
      }
      final children = ctx.graph.childrenByParent[ctx.id] ?? const <String>[];
      if (children.isEmpty) {
        final doneLabel = kindSpec.doneStatus == null
            ? 'completed'
            : '"${kindSpec.doneStatus}"';
        return Diagnostic(
          location: ctx.id,
          field: 'status',
          rule: 'graph.no_done_child',
          reason:
              '"${kindSpec.name}" "${ctx.id}" has no children; "${ctx.action}" requires at least one $doneLabel child.',
          repair:
              'Create and complete at least one child under "${ctx.id}", or close it.',
        );
      }
      var doneCount = 0;
      for (final childId in children) {
        if (!ctx.graph.byId.containsKey(childId)) continue;
        final childKind = ctx.graph.kindOf(childId);
        final childStatus = ctx.graph.statusOf(childId);
        if (childKind.isLive(childStatus)) {
          return Diagnostic(
            location: ctx.id,
            field: 'status',
            rule: 'graph.live_child',
            reason:
                '"${kindSpec.name}" "${ctx.id}" still has live child "$childId" (status "$childStatus").',
            repair:
                'Finish or drop live child "$childId" before running "${ctx.action}" on "${ctx.id}".',
          );
        }
        if (childKind.doneStatus != null &&
            childStatus == childKind.doneStatus) {
          doneCount++;
        }
      }
      if (doneCount == 0) {
        return Diagnostic(
          location: ctx.id,
          field: 'status',
          rule: 'graph.no_done_child',
          reason:
              'Every child of "${kindSpec.name}" "${ctx.id}" was dropped; "${ctx.action}" requires at least one completed child.',
          repair:
              'Add and finish a child under "${ctx.id}", or drop "${ctx.id}".',
        );
      }
      return null;
    },
  ),
  'noLiveChildren': RegisteredCheck(
    stateInvariant: true,
    snapshot: (ctx) {
      final kindSpec = ctx.graph.kindOf(ctx.id);
      if (kindSpec.allowedChildren.isEmpty) return null;
      for (final childId
          in ctx.graph.childrenByParent[ctx.id] ?? const <String>[]) {
        if (!ctx.graph.byId.containsKey(childId)) continue;
        final childKind = ctx.graph.kindOf(childId);
        final childStatus = ctx.graph.statusOf(childId);
        if (childKind.isLive(childStatus)) {
          return Diagnostic(
            location: ctx.id,
            field: 'status',
            rule: 'graph.live_child',
            reason:
                '"${kindSpec.name}" "${ctx.id}" still has live child "$childId" (status "$childStatus").',
            repair:
                'Finish or drop live child "$childId" before running "${ctx.action}" on "${ctx.id}".',
          );
        }
      }
      return null;
    },
  ),
  'noLiveDependants': RegisteredCheck(
    stateInvariant: true,
    snapshot: (ctx) {
      final sortedIds = ctx.graph.byId.keys.toList()..sort();
      for (final otherId in sortedIds) {
        if (otherId == ctx.id) continue;
        final otherKind = ctx.graph.kindOf(otherId);
        if (!otherKind.isLive(ctx.graph.statusOf(otherId))) continue;
        final deps = (ctx.graph.byId[otherId]!.item.fields['depends'] as List)
            .cast<String>();
        if (deps.contains(ctx.id)) {
          return Diagnostic(
            location: ctx.id,
            field: 'depends',
            rule: 'graph.live_dependant',
            reason: 'Live item "$otherId" still depends on "${ctx.id}".',
            repair:
                'Drop or finish "$otherId" before running "${ctx.action}" on "${ctx.id}".',
          );
        }
      }
      return null;
    },
  ),
});

final Map<String, RegisteredCheck> _shippedCyclesChecks = {
  'reviewCycleSubmit': RegisteredCheck(
    nonNegatable: true,
    requiresCycleOnTargetStep: true,
    requiresOptionalStructuredField: true,
    replay: replayReviewCycleSubmit,
    prepare: prepareReviewCycleSubmit,
  ),
  'reviewCycleVerdict': RegisteredCheck(
    nonNegatable: true,
    requiresCycleOnSourceStep: true,
    replay: replayReviewCycleVerdict,
  ),
};

final Map<String, RegisteredCheck> _shippedDefaultChecks = {
  'distinctReviewer': RegisteredCheck(
    nonNegatable: true,
    replay: (ctx) {
      if (ctx.lastAuthor != null && ctx.actor == ctx.lastAuthor) {
        return Diagnostic(
          location: ctx.id,
          field: ctx.fieldLabel,
          rule: 'evidence.self_review',
          reason:
              'Reviewer (${ctx.actor.person}, ${ctx.actor.agent}) matches latest author at event ${ctx.position}.',
          repair:
              'Have a distinct person or agent review and pass the proposal.',
        );
      }
      return null;
    },
    snapshot: (ctx) {
      final replay = ctx.graph.replays[ctx.id];
      if (ctx.actor != null &&
          replay?.lastAuthor != null &&
          ctx.actor == replay!.lastAuthor) {
        return Diagnostic(
          location: ctx.id,
          field: 'person',
          rule: 'evidence.self_review',
          reason:
              'Self-review refused: actor (${ctx.actor!.person}, ${ctx.actor!.agent}) authored or submitted the latest revision.',
          repair: 'Have another person or agent review and pass the proposal.',
        );
      }
      return null;
    },
  ),
  'noBlockingQuestions': RegisteredCheck(
    stateInvariant: true,
    snapshot: (ctx) {
      final kindSpec = ctx.graph.kindOf(ctx.id);
      final qSpec = kindSpec.openQuestionsSection;
      if (qSpec == null) return null;
      final body = ctx.graph.byId[ctx.id]!.item.sections[qSpec.name];
      if (body == null) return null;
      if (validateOpenQuestions(body)) {
        return Diagnostic(
          location: ctx.id,
          field: qSpec.name,
          rule: 'states.blocking_questions',
          reason:
              'Cannot run "${ctx.action}" on "${ctx.id}" while blocking open questions remain.',
          repair:
              'Resolve and remove all [blocking] questions before continuing.',
        );
      }
      return null;
    },
  ),
  'reviewVerdict': RegisteredCheck(
    nonNegatable: true,
    requiresCycleOnSourceStep: true,
    replay: replayReviewVerdict,
    prepare: prepareReviewVerdict,
  ),
  'reviewAdvice': RegisteredCheck(
    nonNegatable: true,
    augmentPrompt: augmentAcceptWithReviewAdvice,
  ),
  'proposalPolicy': RegisteredCheck(
    nonNegatable: true,
    replay: replayProposalPolicy,
    prepare: prepareProposalPolicy,
  ),
  'belowAcceptanceMinimum': RegisteredCheck(
    snapshot: checkBelowAcceptanceMinimum,
  ),
  'proposalAcceptancePolicy': RegisteredCheck(
    nonNegatable: true,
    replay: replayProposalAcceptancePolicy,
    augmentPrompt: augmentAcceptWithProposalPolicy,
  ),
  'needsCodeAcceptance': RegisteredCheck(snapshot: checkNeedsCodeAcceptance),
  'codeReviewAcceptance': RegisteredCheck(
    nonNegatable: true,
    replay: replayCodeReviewAcceptance,
    prepareApprovalAsync: prepareCodeReviewAcceptanceAsync,
  ),
  'codeReviewSubmit': RegisteredCheck(
    nonNegatable: true,
    replay: replayCodeReviewSubmit,
    prepareAsync: prepareCodeReviewSubmitAsync,
  ),
  'codeReviewVerdict': RegisteredCheck(
    nonNegatable: true,
    requiresCycleOnSourceStep: true,
    replay: replayCodeReviewVerdict,
    prepareAsync: prepareCodeReviewVerdictAsync,
  ),
  'codeReviewReassign': RegisteredCheck(
    nonNegatable: true,
    replay: replayCodeReviewReassign,
    prepare: prepareCodeReviewReassign,
  ),
  'codeReviewAuthorize': RegisteredCheck(
    nonNegatable: true,
    replay: replayCodeReviewAuthorize,
  ),
  'codeReviewRevise': RegisteredCheck(
    nonNegatable: true,
    replay: replayCodeReviewRevise,
  ),
  'codeReviewFinish': RegisteredCheck(
    nonNegatable: true,
    replay: replayCodeReviewFinish,
    prepareAsync: prepareCodeReviewFinishAsync,
  ),
  'codeReviewRelease': RegisteredCheck(snapshot: checkCodeReviewReleaseGate),
  'testLockManifest': RegisteredCheck(
    nonNegatable: true,
    snapshot: checkTestLockManifestSnapshot,
    replay: replayTestLockManifest,
    prepareAsync: prepareTestLockManifestAsync,
  ),
  'testLockGrant': RegisteredCheck(
    nonNegatable: true,
    snapshot: checkTestLockGrantSnapshot,
    replay: replayTestLockGrant,
    prepareApprovalAsync: prepareTestLockGrantAsync,
  ),
  'testLockUpgrade': RegisteredCheck(
    nonNegatable: true,
    snapshot: checkTestLockUpgradeSnapshot,
    replay: replayTestLockUpgrade,
    prepareAsync: prepareTestLockUpgradeAsync,
  ),
  'ancestorTestLocked': RegisteredCheck(
    nonNegatable: true,
    stateInvariant: true,
    snapshot: checkAncestorTestLocked,
  ),
  'testLocked': RegisteredCheck(
    nonNegatable: true,
    stateInvariant: true,
    snapshot: checkTestLocked,
  ),
};

final Map<String, RegisteredReadStep> _shippedDefaultReadSteps = {
  'reviewPacket': RegisteredReadStep(
    run: runReviewPacketReadStep,
    description: 'Generate the review packet for a submitted item.',
  ),
  'codeReviewPacket': RegisteredReadStep(
    run: runCodeReviewPacketReadStep,
    description: 'Generate the code review packet for a submitted item.',
    reviewerOption: 'reviewer',
  ),
};

/// Builds a frozen [CheckRegistry] from [coreCheckRegistry] plus [selected]
/// workflow modules in selection order, rejecting collisions within each
/// namespace.
CheckRegistry buildRegistryForModules(List<WorkflowModule> selected) {
  final checks = Map<String, RegisteredCheck>.from(coreCheckRegistry._checks);
  final readSteps = Map<String, RegisteredReadStep>.from(
    coreCheckRegistry._readSteps,
  );
  final shapes = Set<String>.from(coreCheckRegistry._sectionShapes);

  void addChecks(String moduleId, Map<String, RegisteredCheck> entries) {
    for (final entry in entries.entries) {
      if (checks.containsKey(entry.key)) {
        throw FormatException(
          '[modules.duplicate_owner] Duplicate check "${entry.key}" registered by module "$moduleId".',
        );
      }
      checks[entry.key] = entry.value;
    }
  }

  void addReadSteps(String moduleId, Map<String, RegisteredReadStep> entries) {
    for (final entry in entries.entries) {
      if (readSteps.containsKey(entry.key)) {
        throw FormatException(
          '[modules.duplicate_owner] Duplicate read step "${entry.key}" registered by module "$moduleId".',
        );
      }
      readSteps[entry.key] = entry.value;
    }
  }

  void addShapes(String moduleId, Iterable<String> names) {
    for (final name in names) {
      if (!shapes.add(name)) {
        throw FormatException(
          '[modules.duplicate_owner] Duplicate section shape "$name" registered by module "$moduleId".',
        );
      }
    }
  }

  for (final module in selected) {
    if (module.id == 'cycles') {
      addChecks(module.id, _shippedCyclesChecks);
    } else if (module.id == 'default') {
      addChecks(module.id, _shippedDefaultChecks);
      addReadSteps(module.id, _shippedDefaultReadSteps);
      addShapes(module.id, shippedDefaultSectionShapes);
    }
    addShapes(module.id, module.sectionValidators.keys);
  }

  return CheckRegistry(
    Map<String, RegisteredCheck>.unmodifiable(checks),
    readSteps: Map<String, RegisteredReadStep>.unmodifiable(readSteps),
    sectionShapes: Set<String>.unmodifiable(shapes),
  );
}

final CheckRegistry defaultCheckRegistry = buildRegistryForModules(
  shippedModuleCatalog,
);

String? _findFieldByKind(Workflow workflow, EvidenceKind kind) {
  for (final entry in workflow.evidenceFields.entries) {
    if (entry.value.kind == kind) return entry.key;
  }
  return null;
}
