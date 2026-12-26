/// Neutral core check registry, read-step contracts, and module binding.
library;

import 'dart:async';

import '../codec.dart';
import 'configuration_types.dart';
import '../graph.dart';
import '../integrity.dart';
import '../types.dart';
import 'workflow.dart';
import 'modules.dart';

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
    this.statusBeforeLatestBlock,
    this.registry,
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
  final String? statusBeforeLatestBlock;
  final CheckRegistry? registry;
}

class SnapshotCheckContext {
  const SnapshotCheckContext({
    required this.graph,
    required this.id,
    required this.action,
    ActorPair? actor,
    this.terminal,
    this.edgeDestinationStepId,
    this.inputEvidence = const {},
    void Function()? onMissingActorRead,
  }) : _actor = actor,
       _onMissingActorRead = onMissingActorRead;

  final GraphSnapshot graph;
  final String id;
  final String action;
  final ActorPair? _actor;
  final Terminal? terminal;
  final String? edgeDestinationStepId;
  final Map<String, Object?> inputEvidence;
  final void Function()? _onMissingActorRead;

  ActorPair? get actor {
    if (_actor == null) {
      _onMissingActorRead?.call();
    }
    return _actor;
  }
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

/// Internal: what an approval preparer returns to the guarded writer.
///
/// [recheck] belongs to [approvalSubject]. The writer awaits it once after the
/// approval is given, outside the store lock, and refuses the action with the
/// diagnostic it returns. Null means there is nothing to recheck.
typedef ApprovalPrepareResult = ({
  Map<String, Object?> eventFields,
  Map<String, String> sectionEdits,
  Map<String, Object?> extraResultData,
  Fields? approvalSubject,
  String? promptSection,
  List<Diagnostic> diagnostics,
  Future<Diagnostic?> Function()? recheck,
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
/// under [workflow].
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
class RegisteredCheck {
  const RegisteredCheck({
    this.depends = const [],
    this.replay,
    this.snapshot,
    this.prepare,
    this.prepareAsync,
    this.prepareApprovalAsync,
    this.augmentPrompt,
    this.validateTransitionBinding,
    this.stateInvariant = false,
    this.requiresInteractiveTerminal = false,
    this.nonNegatable = false,
    this.requiresOptionalStructuredField = false,
    this.graphInvariant,
    this.waitingPriority,
    this.moduleId,
  });

  /// IDs of the modules this check needs when a guard or gate names it.
  final List<String> depends;
  final ReplayCheckFn? replay;
  final SnapshotCheckFn? snapshot;
  final TransitionPrepareFn? prepare;
  final TransitionAsyncPrepareFn? prepareAsync;
  final TransitionApprovalPrepareFn? prepareApprovalAsync;
  final PromptAugmentFn? augmentPrompt;
  final Diagnostic? Function(
    Workflow workflow,
    TransitionSpec transition,
    String guardId,
  )?
  validateTransitionBinding;
  final bool stateInvariant;
  final bool requiresInteractiveTerminal;
  final bool nonNegatable;
  final bool requiresOptionalStructuredField;

  /// Checks the whole graph once per validation while a transition of any
  /// format version names this check. It sees every item in every status, and
  /// its diagnostics keep the order it returns.
  ///
  /// Internal: only for checks that ship with Dandori, and not part of the
  /// module contract.
  final List<Diagnostic> Function(GraphSnapshot graph)? graphInvariant;

  /// Whether [transition], which names this check, is what the waiting parent
  /// [id] needs before its children are complete. A yes only selects the action
  /// to show. The action's own checks still decide whether it may run.
  ///
  /// Internal: only for checks that ship with Dandori, and not part of the
  /// module contract.
  final bool Function(
    GraphSnapshot graph,
    String id,
    TransitionSpec transition,
  )?
  waitingPriority;
  final String? moduleId;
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

typedef ReadOptionChoicesFn = List<String>? Function(
  GraphSnapshot graph,
  String id,
);

class RegisteredReadStep {
  const RegisteredReadStep({
    required this.run,
    this.description,
    this.choiceOption,
    this.choiceLabel,
    this.choicePlaceholder,
    this.optionChoices,
    this.actorRole,
  });

  final ReadStepFn run;
  final String? description;
  final String? choiceOption;
  final String? choiceLabel;
  final String? choicePlaceholder;
  final ReadOptionChoicesFn? optionChoices;
  final String? actorRole;
}

/// Context passed to a module-registered locked-record phase check during
/// record replay.
class LockedRecordCheckContext {
  const LockedRecordCheckContext({
    required this.id,
    required this.item,
    required this.kindSpec,
    required this.codec,
  });

  final String id;
  final Item item;
  final KindSpec kindSpec;
  final DocumentCodec codec;
}

typedef LockedRecordCheckFn = Diagnostic? Function(
  LockedRecordCheckContext ctx,
);

typedef InternalDescribeFn = ModuleDescriptionOutput Function(
  GraphSnapshot graph,
  Item item,
  String id,
  ModuleTarget target,
);

typedef PlainDescriptionFormatter = void Function(
  StringBuffer buffer,
  Map<String, Object?> payload,
  String indent,
);

/// Registered item or guidance description backed by either a public
/// [ModuleDescription] or an internal engine-aware description callback.
class RegisteredDescription {
  const RegisteredDescription({
    required this.moduleId,
    required this.target,
    this.topLevel = const [],
    this.namespaced = const [],
    this.after,
    this.plainLabels,
    this.formatPlain,
    required this.describe,
  });

  final String moduleId;
  final ModuleTarget target;
  final List<String> topLevel;
  final List<String> namespaced;
  final String? after;
  final Map<String, String>? plainLabels;
  final PlainDescriptionFormatter? formatPlain;
  final InternalDescribeFn describe;
}

typedef RegisteredPrimeRule = ({
  String moduleId,
  String id,
  String after,
  String text,
  bool Function(Workflow workflow) applies,
});

/// Internal policy for a resolved format. Limits are keyed by section ID.
typedef FormatPolicy = ({
  Map<String, ({int? min, int? max})> limits,
  ChildProduction? production,
});

typedef ChildProduction = ({
  String targetKind,
  int targetFormat,
  String evidenceKey,

  /// The field that a failure names when it has no field of its own.
  String sourceField,
  bool Function(String from, String to) requiresEvidence,
  ({Diagnostic? error, List<Item> drafts}) Function(
    Item source,
    ActorPair actor,
    DocumentCodec codec,
  )
  derive,
  Fields Function(
    ActorPair? sourceAuthor,
    String timestamp,
    List<({String id, String digest})> entries,
  )
  seal,
  ChildReceipts receipts,
});

/// How a [ChildProduction] reads back the evidence that its seal wrote.
///
/// Every collection a function receives is immutable.
typedef ChildReceipts = ({
  /// Returns null only when [events] hold no receipt, because the parent may
  /// then generate its children. [events] are in history order.
  ChildReceipt? Function(String id, List<ChildEvidence> events) read,

  /// Checks a parent before the graph is walked. [ids] is null when the
  /// receipt lists no children.
  List<Diagnostic> Function({
    required String id,
    required String kind,
    required String? status,
    required Set<String> childStatuses,
    required List<String> children,
    required List<String>? ids,
  })
  validateParent,

  /// Reports the [missing] children of a parent that cannot run [action].
  Diagnostic Function({
    required String id,
    required String kind,
    required String action,
    required List<String> missing,
  })
  incomplete,

  /// The top-level output field for unfinished parents, and its plain label.
  String pendingKey,
  String pendingLabel,
});

/// The value under the evidence key of one event, with who wrote it and when.
typedef ChildEvidence = ({
  Object? value,
  Object? person,
  Object? agent,
  Object? at,
});

/// The children that a parent's evidence promises.
typedef ChildReceipt = ({
  /// Every readable ID in order, duplicates included, or null without a list.
  List<String>? ids,

  /// The valid entries in order, one for each ID, up to the first bad entry.
  List<({String id, String digest})> entries,
  List<Diagnostic> diagnostics,

  /// Who generated the children, the receipt's time and the event's time. Null
  /// when the reader stopped before the end of the list.
  ({ActorPair actor, String at, Object? eventAt})? origin,
});

/// Internal [WorkflowModule] subclass used by shipped modules to register
/// engine-level checks, read steps, and section shapes without exposing
/// internal engine types on the public [WorkflowModule] API.
class InternalWorkflowModule extends WorkflowModule {
  const InternalWorkflowModule({
    required super.id,
    super.depends = const [],
    super.workflowFields = const {},
    super.fragments = const [],
    super.sectionValidators = const {},
    super.checks = const {},
    super.readSteps = const {},
    super.descriptions = const [],
    super.primeRules = const [],
    this.internalChecks = const {},
    this.internalReadSteps = const {},
    this.internalSectionShapes = const {},
    this.internalLockedRecordChecks = const [],
    this.internalWorkflowValidators = const [],
    this.internalFormatPolicy,
    this.internalDescriptions = const [],
    this.internalPrimeRules = const [],
  });

  final Map<String, RegisteredCheck> internalChecks;
  final Map<String, RegisteredReadStep> internalReadSteps;
  final Set<String> internalSectionShapes;
  final List<LockedRecordCheckFn> internalLockedRecordChecks;

  /// Each also receives the IDs of the selected modules.
  final List<Diagnostic? Function(Workflow workflow, Set<String> modules)>
  internalWorkflowValidators;
  final FormatPolicy Function(ModuleWorkflowView, KindSpec, int version)?
  internalFormatPolicy;
  final List<RegisteredDescription> internalDescriptions;
  final List<RegisteredPrimeRule> internalPrimeRules;
}

class CheckRegistry {
  const CheckRegistry(
    this._checks, {
    Map<String, RegisteredReadStep> readSteps = const {},
    Map<String, HandlerSpec> handlers = const {},
    Set<String> sectionShapes = coreSectionShapes,
    Map<String, Object? Function(ModuleSectionContext)> sectionValidators =
        const {},
    List<LockedRecordCheckFn> lockedRecordChecks = const [],
    List<Diagnostic? Function(Workflow workflow)> workflowValidators = const [],
    this.formatPolicyOwner,
    List<RegisteredDescription> descriptions = const [],
    List<RegisteredPrimeRule> primeRules = const [],
  }) : _readSteps = readSteps,
       _handlers = handlers,
       _sectionShapes = sectionShapes,
       _sectionValidators = sectionValidators,
       _lockedRecordChecks = lockedRecordChecks,
       _workflowValidators = workflowValidators,
       _descriptions = descriptions,
       _primeRules = primeRules;

  final Map<String, RegisteredCheck> _checks;
  final Map<String, RegisteredReadStep> _readSteps;
  final Map<String, HandlerSpec> _handlers;
  final Set<String> _sectionShapes;
  final Map<String, Object? Function(ModuleSectionContext)> _sectionValidators;
  final List<LockedRecordCheckFn> _lockedRecordChecks;
  final List<Diagnostic? Function(Workflow workflow)> _workflowValidators;
  final InternalWorkflowModule? formatPolicyOwner;
  final List<RegisteredDescription> _descriptions;
  final List<RegisteredPrimeRule> _primeRules;

  Set<String> get sectionShapes => _sectionShapes;

  Map<String, Object? Function(ModuleSectionContext)> get sectionValidators =>
      _sectionValidators;

  List<LockedRecordCheckFn> get lockedRecordChecks => _lockedRecordChecks;

  List<Diagnostic? Function(Workflow workflow)> get workflowValidators =>
      _workflowValidators;

  /// The policy that the selected owner gives [kind] at format [version], or
  /// null when no selected module supplies one.
  FormatPolicy? formatPolicyFor(Workflow workflow, KindSpec kind, int version) {
    final owner = formatPolicyOwner;
    if (owner == null) return null;
    return owner.internalFormatPolicy?.call(
      workflowViewForModule(workflow, ModuleInputs(owner)),
      kind,
      version,
    );
  }

  /// How the format of a record with [fields] produces its children, or null
  /// when it does not. [kind] is the kind that the record resolves to.
  ChildProduction? childProductionFor(
    Workflow workflow,
    KindSpec kind,
    Fields fields,
  ) {
    final format = fields['format'];
    return formatPolicyFor(
      workflow,
      kind,
      format is int ? format : workflow.formatVersion,
    )?.production;
  }

  bool containsSectionShape(String shape) => _sectionShapes.contains(shape);

  Object? Function(ModuleSectionContext)? sectionValidator(String shape) =>
      _sectionValidators[shape];

  List<RegisteredDescription> descriptionsFor(ModuleTarget target) => [
    for (final entry in _descriptions)
      if (entry.target == target) entry,
  ];

  List<RegisteredPrimeRule> get primeRules => _primeRules;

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
      sectionValidators: _sectionValidators,
      lockedRecordChecks: _lockedRecordChecks,
      workflowValidators: _workflowValidators,
      formatPolicyOwner: formatPolicyOwner,
      descriptions: _descriptions,
      primeRules: _primeRules,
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
      for (final section in kind.sections) {
        final shapeId = section.effectiveShapeId;
        if (!containsSectionShape(shapeId)) {
          throw FormatException(
            '[modules.unknown_shape] Workflow kind "${kind.name}" section "${section.name}" references unknown section shape "$shapeId".',
          );
        }
      }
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
    for (final validator in workflowValidators) {
      final diag = validator(workflow);
      if (diag != null) {
        throw FormatException(
          '[${diag.rule}] ${diag.location}: ${diag.reason} Repair: ${diag.repair}',
        );
      }
    }
    _checkPendingSlot(workflow);
  }

  /// Keeps the output key for unfinished parents free on `show`, `list` and
  /// `check`. The first producer decides, because one module supplies them all.
  void _checkPendingSlot(Workflow workflow) {
    for (final (kind, version) in resolvedFormats(workflow)) {
      final production = formatPolicyFor(workflow, kind, version)?.production;
      if (production == null) continue;
      final slot = production.receipts.pendingKey;
      if (coreItemPayloadKeys.contains(slot) ||
          slot == 'counts' ||
          slot == 'items') {
        throw FormatException(
          '[modules.reserved_slot] Module "${formatPolicyOwner!.id}" cannot use reserved slot "$slot" for pending output.',
        );
      }
      for (final description in descriptionsFor(ModuleTarget.show)) {
        if (description.topLevel.contains(slot)) {
          throw FormatException(
            _reservedSlotMessage(description.moduleId, slot, ModuleTarget.show),
          );
        }
      }
      return;
    }
  }
}

String _reservedSlotMessage(
  String moduleId,
  String slot,
  ModuleTarget target,
) =>
    '[modules.reserved_slot] Module "$moduleId" cannot claim reserved slot "$slot" for target "${target.name}".';

/// Every kind that a record of [workflow] can resolve to, with its version.
///
/// A base and an override count as two, whatever number the base gives itself.
Iterable<(KindSpec, int)> resolvedFormats(Workflow workflow) sync* {
  for (final MapEntry(key: name, value: base) in workflow.kinds.entries) {
    for (final version in {
      ...base.versions.keys,
      base.formatNumber ?? workflow.formatVersion,
      workflow.formatVersion,
    }) {
      final kind = workflow.resolveKind(name, version);
      if (kind != null) yield (kind, version);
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

final CheckRegistry coreCheckRegistry = CheckRegistry({
  'structuralValid': RegisteredCheck(
    nonNegatable: true,
    snapshot: (ctx) {
      final stored = ctx.graph.byId[ctx.id]!;
      final replay = inspectRecordIntegrity(
        stored.item,
        ctx.graph.codec,
        planOwner: ctx.graph.effectiveOwnerOf(ctx.id),
        registry: ctx.graph.registry,
      );
      final unread = unreadableReceipts(replay.diagnostics).firstOrNull;
      if (unread != null) throw ChildReceiptFailure(unread);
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
      final bound = readChildReceipt(
        ctx.graph.registry,
        ctx.graph.workflow,
        kindSpec,
        ctx.graph.byId[ctx.id]!.item,
      );
      final missing = [
        for (final childId in bound?.receipt?.ids ?? const <String>[])
          if (!ctx.graph.byId.containsKey(childId)) childId,
      ];
      if (missing.isNotEmpty) {
        return ItemLocalDiagnostic(
          bound!.production.receipts.incomplete(
            id: ctx.id,
            kind: kindSpec.name,
            action: ctx.action,
            missing: List.unmodifiable(missing),
          ),
        );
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

Object? freezeModuleValue(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.unmodifiable({
      for (final entry in value.entries)
        entry.key.toString(): freezeModuleValue(entry.value),
    });
  }
  if (value is List<String>) {
    return List<String>.unmodifiable(value);
  }
  if (value is List<int>) {
    return List<int>.unmodifiable(value);
  }
  if (value is List<bool>) {
    return List<bool>.unmodifiable(value);
  }
  if (value is List<num>) {
    return List<num>.unmodifiable(value);
  }
  if (value is List) {
    return List<Object?>.unmodifiable([
      for (final v in value) freezeModuleValue(v),
    ]);
  }
  if (value is Set<String>) {
    return Set<String>.unmodifiable(value);
  }
  if (value is Set<int>) {
    return Set<int>.unmodifiable(value);
  }
  if (value is Set) {
    return Set<Object?>.unmodifiable({
      for (final v in value) freezeModuleValue(v),
    });
  }
  return value;
}

Fields _freezeFields(Fields map) => Map<String, Object?>.unmodifiable({
  for (final entry in map.entries) entry.key: freezeModuleValue(entry.value),
});

Item freezeItemForModule(Item item) => (
  fields: _freezeFields(item.fields),
  title: item.title,
  sections: Map<String, String>.unmodifiable(item.sections),
);

/// The modules whose settings one registration may read: its own module, the
/// ones that module always needs, and the ones the registration itself needs.
class ModuleInputs {
  ModuleInputs(
    WorkflowModule module, {
    String? user,
    List<String> depends = const [],
  }) : ids = Set<String>.unmodifiable({
         module.id,
         ...module.depends,
         ...depends,
       }),
       lists = 'module "${module.id}"${user == null ? '' : ' or its $user'}';

  final Set<String> ids;

  /// Names the places that can declare another input.
  final String lists;
}

/// Thrown when a callback reads settings of a module it did not declare.
class ModuleAccessException implements Exception {
  const ModuleAccessException(this.diagnostic);

  final Diagnostic diagnostic;

  @override
  String toString() => diagnostic.reason;
}

/// How to fix a callback that threw [error], or [fallback] when unknown.
String moduleCallbackRepair(Object error, String fallback) =>
    error is ModuleAccessException ? error.diagnostic.repair : fallback;

/// Marks [diagnostic] when the callback threw [error] for an undeclared read.
Diagnostic markUndeclaredRead(Object error, Diagnostic diagnostic) =>
    error is ModuleAccessException ? _UndeclaredRead(diagnostic) : diagnostic;

/// Whether [diagnostic] reports an undeclared read. A check with one fails for
/// every actor and state once it runs, so guidance must always name it.
bool isUndeclaredRead(Diagnostic? diagnostic) => diagnostic is _UndeclaredRead;

final class _UndeclaredRead extends Diagnostic {
  _UndeclaredRead(Diagnostic of)
    : super(
        location: of.location,
        field: of.field,
        rule: of.rule,
        reason: of.reason,
        repair: of.repair,
      );
}

/// A diagnostic that concerns one item alone, so a briefing about the whole
/// store can go on. Its rule cannot show that, because a module may use any.
final class ItemLocalDiagnostic extends Diagnostic {
  ItemLocalDiagnostic(Diagnostic of)
    : super(
        location: of.location,
        field: of.field,
        rule: of.rule,
        reason: of.reason,
        repair: of.repair,
        extra: of.extra,
      );
}

/// Reports a parent whose evidence the module could not read. Every copy of the
/// graph keeps this type, so a later read that works cannot hide the failure.
final class UnreadableReceiptDiagnostic extends Diagnostic {
  UnreadableReceiptDiagnostic(Diagnostic of)
    : super(
        location: of.location,
        field: of.field,
        rule: of.rule,
        reason: of.reason,
        repair: of.repair,
      );
}

List<Diagnostic> unreadableReceipts(Iterable<Diagnostic> found) =>
    found.whereType<UnreadableReceiptDiagnostic>().toList();

class _ImmutableWorkflowView implements ModuleWorkflowView {
  const _ImmutableWorkflowView(this._workflow, this._inputs);

  final Workflow _workflow;
  final ModuleInputs _inputs;

  @override
  String get id => _workflow.id ?? '';

  @override
  Object? extension(String moduleId, String key, {String? path}) {
    if (!_inputs.ids.contains(moduleId)) {
      final at = path ?? 'workflow';
      throw ModuleAccessException(
        Diagnostic(
          location: at,
          field: key,
          rule: 'modules.missing_dependency',
          reason:
              'It reads "$key" of module "$moduleId" at "$at" without declaring that module.',
          repair:
              'Add "$moduleId" to the depends list of ${_inputs.lists}, or do not read it.',
        ),
      );
    }
    return _workflow.extension(moduleId, key, path: path);
  }
}

class _ImmutableGraphView implements ModuleGraphView {
  const _ImmutableGraphView(this.byId, this.workflow);

  @override
  final Map<String, ModuleGraphNode> byId;

  @override
  final ModuleWorkflowView workflow;
}

typedef _FrozenGraph = ({
  Map<String, ModuleGraphNode> byId,
  Map<ModuleInputs, ModuleGraphView> views,
});

final Expando<_FrozenGraph> _frozenGraphs = Expando<_FrozenGraph>(
  'frozenModuleGraph',
);

int _moduleGraphViewBuildCount = 0;

/// Number of graphs whose records were frozen for modules in this isolate.
int get debugModuleGraphViewBuildCount => _moduleGraphViewBuildCount;

/// Returns [graph] as the registration with [inputs] may see it. The records
/// are frozen at most once per [GraphSnapshot] instance.
ModuleGraphView moduleGraphViewFor(GraphSnapshot graph, ModuleInputs inputs) {
  var frozen = _frozenGraphs[graph];
  if (frozen == null) {
    _moduleGraphViewBuildCount++;
    frozen = (
      byId: Map<String, ModuleGraphNode>.unmodifiable({
        for (final entry in graph.byId.entries)
          entry.key: ModuleGraphNode(
            item: freezeItemForModule(entry.value.item),
          ),
      }),
      views: {},
    );
    _frozenGraphs[graph] = frozen;
  }
  final byId = frozen.byId;
  return frozen.views[inputs] ??= _ImmutableGraphView(
    byId,
    workflowViewForModule(graph.workflow, inputs),
  );
}

bool isValidModuleJsonValue(Object? value) {
  if (value == null || value is bool || value is String) return true;
  if (value is num) return value.isFinite;
  if (value is List) return value.every(isValidModuleJsonValue);
  if (value is Map) {
    return value.entries.every(
      (e) => e.key is String && isValidModuleJsonValue(e.value),
    );
  }
  return false;
}

/// Thrown when a module snapshot check crashes with an unhandled exception,
/// distinct from a check returning a refusal [Diagnostic].
class ModuleCheckFailure implements Exception {
  const ModuleCheckFailure(this.diagnostic);

  final Diagnostic diagnostic;
}

/// Thrown when the module's reader of a parent's evidence throws. The receipt
/// may exist, so no caller may treat this as a parent without one.
class ChildReceiptFailure extends ModuleCheckFailure {
  ChildReceiptFailure(Diagnostic of) : super(UnreadableReceiptDiagnostic(of));
}

/// How the format of [item] generates children, and what its evidence promises,
/// or null when the format generates none. [kind] is the kind that [item]
/// resolves to.
///
/// Throws a [ChildReceiptFailure] when the reader throws. The receipt is null
/// only when the reader found none.
({ChildProduction production, ChildReceipt? receipt})? readChildReceipt(
  CheckRegistry registry,
  Workflow workflow,
  KindSpec kind,
  Item item,
) {
  final production = registry.childProductionFor(workflow, kind, item.fields);
  if (production == null) return null;
  final id = item.fields['id'] as String;
  final key = production.evidenceKey;
  final history = item.fields['history'];
  try {
    final receipt = production.receipts.read(
      id,
      List.unmodifiable([
        if (history is List)
          for (final event in history)
            if (event is Map<String, Object?> && event.containsKey(key))
              (
                value: freezeModuleValue(event[key]),
                person: freezeModuleValue(event['person']),
                agent: freezeModuleValue(event['agent']),
                at: freezeModuleValue(event['at']),
              ),
      ]),
    );
    if (receipt == null) return (production: production, receipt: null);
    final ids = receipt.ids;
    return (
      production: production,
      // The module may keep its lists.
      receipt: (
        ids: ids == null ? null : List.unmodifiable(ids),
        entries: List.unmodifiable(receipt.entries),
        diagnostics: List.unmodifiable(receipt.diagnostics),
        origin: receipt.origin,
      ),
    );
  } catch (error) {
    throw ChildReceiptFailure(
      Diagnostic(
        location: id,
        field: key,
        rule: 'record.format',
        reason:
            'The format policy could not read "$key" in the history of "$id": $error',
        repair: moduleCallbackRepair(
          error,
          'Fix the module that supplies the format policy, then retry.',
        ),
      ),
    );
  }
}

/// Runs [check]'s snapshot callback on a read-only or post-write guidance path,
/// converting a [ModuleCheckFailure] into its [Diagnostic] so reads and
/// post-write guidance treat the item as not ready and display the diagnostic
/// without failing the command. A [ChildReceiptFailure] still fails it.
Diagnostic? runSnapshotForRead(
  RegisteredCheck check,
  SnapshotCheckContext ctx,
) {
  final fn = check.snapshot;
  if (fn == null) return null;
  try {
    return fn(ctx);
  } on ChildReceiptFailure {
    rethrow;
  } on ModuleCheckFailure catch (failure) {
    return failure.diagnostic;
  }
}

final class _TrackingModuleSnapshotContext extends ModuleSnapshotContext {
  const _TrackingModuleSnapshotContext({
    required super.graph,
    required super.id,
    required super.action,
    super.actor,
    void Function()? onMissingActorRead,
  }) : _onMissingActorRead = onMissingActorRead;

  final void Function()? _onMissingActorRead;

  @override
  ActorPair? get actor {
    if (super.actor == null) {
      _onMissingActorRead?.call();
    }
    return super.actor;
  }
}

RegisteredCheck _adaptModuleCheck(
  String moduleId,
  String checkName,
  ModuleCheck check,
  ModuleInputs inputs,
) => RegisteredCheck(
  moduleId: moduleId,
  stateInvariant: check.stateInvariant,
  nonNegatable: check.nonNegatable,
  snapshot: check.snapshot == null
      ? null
      : (ctx) {
          try {
            return check.snapshot!(
              _TrackingModuleSnapshotContext(
                graph: moduleGraphViewFor(ctx.graph, inputs),
                id: ctx.id,
                action: ctx.action,
                actor: ctx._actor,
                onMissingActorRead: ctx._onMissingActorRead,
              ),
            );
          } catch (error) {
            throw ModuleCheckFailure(
              markUndeclaredRead(
                error,
                Diagnostic(
                  location: ctx.id,
                  field: checkName,
                  rule: 'modules.check_failed',
                  reason:
                      'Module "$moduleId" check "$checkName" threw on "${ctx.id}": $error',
                  repair: moduleCallbackRepair(
                    error,
                    'Fix the module check implementation.',
                  ),
                ),
              ),
            );
          }
        },
  replay: check.replay == null
      ? null
      : (ctx) {
          try {
            return check.replay!(
              ModuleReplayContext(
                id: ctx.id,
                position: ctx.position,
                action: ctx.action,
                actor: ctx.actor,
                event: _freezeFields(ctx.event),
                item: freezeItemForModule(ctx.item),
                workflow: workflowViewForModule(ctx.workflow, inputs),
              ),
            );
          } catch (error) {
            return Diagnostic(
              location: ctx.id,
              field: ctx.fieldLabel,
              rule: 'modules.check_failed',
              reason:
                  'Module "$moduleId" check "$checkName" threw during replay of "${ctx.id}" at event ${ctx.position}: $error',
              repair: moduleCallbackRepair(
                error,
                'Fix the module check implementation.',
              ),
            );
          }
        },
);

RegisteredReadStep _adaptModuleReadStep(
  String moduleId,
  String stepName,
  ModuleReadStep step,
  ModuleInputs inputs,
) => RegisteredReadStep(
  description: step.description,
  run: (ctx) {
    final ModuleReadOutput output;
    try {
      output = step.run(
        ModuleReadContext(
          graph: moduleGraphViewFor(ctx.graph, inputs),
          id: ctx.id,
          command: ctx.command,
          options: Map<String, String>.unmodifiable(ctx.options),
        ),
      );
    } catch (error) {
      return (
        data: null,
        plain: null,
        diagnostics: [
          Diagnostic(
            location: ctx.id,
            field: stepName,
            rule: 'modules.read_failed',
            reason:
                'Module "$moduleId" read step "$stepName" threw on "${ctx.id}": $error',
            repair: moduleCallbackRepair(
              error,
              'Fix the module read step implementation.',
            ),
          ),
        ],
      );
    }
    if (!isValidModuleJsonValue(output.data)) {
      return (
        data: null,
        plain: null,
        diagnostics: [
          Diagnostic(
            location: ctx.id,
            field: stepName,
            rule: 'modules.invalid_read_data',
            reason:
                'Module "$moduleId" read step "$stepName" returned non-JSON data on "${ctx.id}".',
            repair: 'Return JSON-compatible values from ModuleReadStep.',
          ),
        ],
      );
    }
    return (
      data: output.data,
      plain: output.plain,
      diagnostics: output.diagnostics,
    );
  },
);

ModuleWorkflowView workflowViewForModule(
  Workflow workflow,
  ModuleInputs inputs,
) => _ImmutableWorkflowView(workflow, inputs);

const Set<String> corePrimeRuleAnchors = {
  'cli_only_writes',
  'text_via_file_or_stdin',
  'no_manual_edits_or_seals',
  'identify_delegated_writes',
  'follow_skill_and_checks',
  'stop_on_refusal',
  'never_act_for_person_only',
  'reads_are_not_approval',
  'revision_is_snapshot',
};

const Set<String> _commonReservedSlots = {'extensions'};

/// Single source of truth for core-owned top-level keys on `show` and `next`
/// item payloads, including optional keys that may be omitted for some items.
const Set<String> coreItemPayloadKeys = {
  ..._commonReservedSlots,
  'id',
  'revision',
  'fields',
  'skill',
  'text',
  'context',
  'next',
  'command',
};

const Map<ModuleTarget, Set<String>> _reservedSlotsByTarget = {
  ModuleTarget.show: coreItemPayloadKeys,
  ModuleTarget.next: coreItemPayloadKeys,
  ModuleTarget.waiting: {
    ..._commonReservedSlots,
    'id',
    'title',
    'kind',
    'revision',
    'person',
    'role',
    'command',
    'prerequisite',
    'skill',
  },
  ModuleTarget.prime: {
    ..._commonReservedSlots,
    'mode',
    'command',
    'argv',
    'actorRole',
    'requiredPerson',
    'requiredAgent',
    'terminal',
    'missingInputs',
    'diagnosticCodes',
    'alternatives',
    'inspect',
    'allowedChildren',
    'reason',
  },
};

const Map<ModuleTarget, List<String>> _orderedCoreKeysByTarget = {
  ModuleTarget.show: [
    'id',
    'revision',
    'fields',
    'skill',
    'text',
    'context',
    'next',
    'command',
  ],
  ModuleTarget.next: [
    'id',
    'revision',
    'fields',
    'skill',
    'text',
    'context',
    'next',
    'command',
  ],
  ModuleTarget.waiting: [
    'id',
    'title',
    'kind',
    'revision',
    'person',
    'role',
    'command',
    'prerequisite',
    'skill',
  ],
  ModuleTarget.prime: [
    'mode',
    'command',
    'argv',
    'actorRole',
    'requiredPerson',
    'requiredAgent',
    'terminal',
    'missingInputs',
    'diagnosticCodes',
    'alternatives',
    'inspect',
    'allowedChildren',
    'reason',
  ],
};

List<String> orderedCoreKeysForTarget(ModuleTarget target) =>
    _orderedCoreKeysByTarget[target] ?? const <String>[];

Set<String> reservedSlotsForTarget(ModuleTarget target) =>
    _reservedSlotsByTarget[target] ?? _commonReservedSlots;

/// Resolves the effective [CheckRegistry] for [codec] and an optional
/// [explicit] registry, rejecting mismatches against
/// [RegistryAwareCodec.boundRegistry] and never falling back to a host default
/// registry from core.
CheckRegistry resolveRegistryForCodec(
  DocumentCodec codec,
  CheckRegistry? explicit,
) {
  final aware = codec is RegistryAwareCodec ? codec : null;
  final bound = aware?.boundRegistry;
  if (explicit != null && bound != null && !identical(explicit, bound)) {
    throw ArgumentError(
      'Explicit CheckRegistry does not match the registry bound to this codec.',
    );
  }
  return explicit ?? bound ?? aware?.defaultRegistry ?? coreCheckRegistry;
}

final RegExp _safeRuleIdPattern = RegExp(r'^[a-z][a-z0-9_]*$');

/// Builds a frozen [CheckRegistry] from [coreCheckRegistry] plus [selected]
/// workflow modules in selection order, rejecting collisions within each
/// namespace without branching on module identity.
CheckRegistry buildRegistryForModules(List<WorkflowModule> selected) {
  final checks = Map<String, RegisteredCheck>.from(coreCheckRegistry._checks);
  final readSteps = Map<String, RegisteredReadStep>.from(
    coreCheckRegistry._readSteps,
  );
  final shapes = Set<String>.from(coreCheckRegistry._sectionShapes);
  final validators = <String, Object? Function(ModuleSectionContext)>{};
  final descriptions = <RegisteredDescription>[];
  final primeRules = <RegisteredPrimeRule>[];
  final seenTopLevelSlots = <ModuleTarget, Map<String, String>>{};
  final seenNamespacedSlots = <ModuleTarget, Map<(String, String), String>>{};
  final seenRuleIds = <String, String>{
    for (final id in corePrimeRuleAnchors) id: 'core',
  };

  void addPrimeRule(RegisteredPrimeRule rule) {
    if (!_safeRuleIdPattern.hasMatch(rule.id)) {
      throw FormatException(
        '[modules.invalid_rule] Prime rule "${rule.id}" in module "${rule.moduleId}" must match ${_safeRuleIdPattern.pattern}.',
      );
    }
    if (rule.text.trim().isEmpty ||
        rule.text.runes.any(
          (rune) => rune <= 0x1F || (rune >= 0x7F && rune <= 0x9F),
        )) {
      throw FormatException(
        '[modules.invalid_rule] Prime rule "${rule.id}" in module "${rule.moduleId}" text must be nonblank single-line plain text without control characters.',
      );
    }
    final existingRuleOwner = seenRuleIds[rule.id];
    if (existingRuleOwner != null) {
      throw FormatException(
        '[modules.duplicate_rule] Duplicate prime rule "${rule.id}": already registered by "$existingRuleOwner", conflicting declaration in module "${rule.moduleId}".',
      );
    }
    seenRuleIds[rule.id] = rule.moduleId;
    if (!corePrimeRuleAnchors.contains(rule.after)) {
      throw FormatException(
        '[modules.unknown_anchor] Prime rule "${rule.id}" in module "${rule.moduleId}" references unknown anchor "${rule.after}".',
      );
    }
    primeRules.add(rule);
  }

  void addDescription(RegisteredDescription desc) {
    final topLevelCopy = List<String>.unmodifiable(desc.topLevel);
    final namespacedCopy = List<String>.unmodifiable(desc.namespaced);
    final reserved = reservedSlotsForTarget(desc.target);
    final validAnchors = orderedCoreKeysForTarget(desc.target);
    if (desc.after != null && !validAnchors.contains(desc.after)) {
      throw FormatException(
        '[modules.unknown_anchor] Module "${desc.moduleId}" description for target "${desc.target.name}" references unknown field anchor "${desc.after}".',
      );
    }
    final claimedTop = seenTopLevelSlots.putIfAbsent(
      desc.target,
      () => <String, String>{},
    );
    for (final slot in topLevelCopy) {
      if (reserved.contains(slot)) {
        throw FormatException(
          _reservedSlotMessage(desc.moduleId, slot, desc.target),
        );
      }
      final existingOwner = claimedTop[slot];
      if (existingOwner != null) {
        throw FormatException(
          '[modules.duplicate_slot] Duplicate top-level slot "$slot" for target "${desc.target.name}": already claimed by module "$existingOwner", conflicting declaration in module "${desc.moduleId}".',
        );
      }
      claimedTop[slot] = desc.moduleId;
    }
    final claimedNs = seenNamespacedSlots.putIfAbsent(
      desc.target,
      () => <(String, String), String>{},
    );
    for (final slot in namespacedCopy) {
      final key = (desc.moduleId, slot);
      final existingOwner = claimedNs[key];
      if (existingOwner != null) {
        throw FormatException(
          '[modules.duplicate_slot] Duplicate namespaced slot "extensions.${desc.moduleId}.$slot" for target "${desc.target.name}": declared twice in module "${desc.moduleId}".',
        );
      }
      claimedNs[key] = desc.moduleId;
    }
    descriptions.add(
      RegisteredDescription(
        moduleId: desc.moduleId,
        target: desc.target,
        topLevel: topLevelCopy,
        namespaced: namespacedCopy,
        after: desc.after,
        plainLabels: desc.plainLabels == null
            ? null
            : Map<String, String>.unmodifiable(desc.plainLabels!),
        formatPlain: desc.formatPlain,
        describe: desc.describe,
      ),
    );
  }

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

  final lockedChecks = <LockedRecordCheckFn>[];
  final workflowValidators = <Diagnostic? Function(Workflow workflow)>[];
  InternalWorkflowModule? formatPolicyOwner;
  final selectedIds = {for (final module in selected) module.id};

  for (final module in selected) {
    final inputs = ModuleInputs(module);
    if (module is InternalWorkflowModule) {
      addChecks(module.id, module.internalChecks);
      addReadSteps(module.id, module.internalReadSteps);
      addShapes(module.id, module.internalSectionShapes);
      lockedChecks.addAll(module.internalLockedRecordChecks);
      workflowValidators.addAll([
        for (final validate in module.internalWorkflowValidators)
          (workflow) => validate(workflow, selectedIds),
      ]);
      if (module.internalFormatPolicy != null) {
        if (formatPolicyOwner != null) {
          throw FormatException(
            '[modules.duplicate_owner] Duplicate format policy registered by module "${module.id}"; module "${formatPolicyOwner.id}" already supplies one.',
          );
        }
        formatPolicyOwner = module;
      }
      for (final desc in module.internalDescriptions) {
        addDescription(desc);
      }
      for (final rule in module.internalPrimeRules) {
        addPrimeRule(rule);
      }
    }
    if (module.checks.isNotEmpty) {
      final adapted = <String, RegisteredCheck>{};
      for (final entry in module.checks.entries) {
        final check = entry.value;
        if (check.snapshot == null && check.replay == null) {
          throw FormatException(
            '[modules.invalid_check] Module "${module.id}" check "${entry.key}" must declare at least one callback (snapshot or replay).',
          );
        }
        if (check.stateInvariant && check.snapshot == null) {
          throw FormatException(
            '[modules.invalid_check] Module "${module.id}" check "${entry.key}" declares stateInvariant: true without a snapshot callback.',
          );
        }
        adapted[entry.key] = _adaptModuleCheck(
          module.id,
          entry.key,
          check,
          ModuleInputs(
            module,
            user: 'check "${entry.key}"',
            depends: check.depends,
          ),
        );
      }
      addChecks(module.id, adapted);
    }
    if (module.readSteps.isNotEmpty) {
      addReadSteps(module.id, {
        for (final entry in module.readSteps.entries)
          entry.key: _adaptModuleReadStep(
            module.id,
            entry.key,
            entry.value,
            ModuleInputs(
              module,
              user: 'read step "${entry.key}"',
              depends: entry.value.depends,
            ),
          ),
      });
    }
    if (module.sectionValidators.isNotEmpty) {
      addShapes(module.id, module.sectionValidators.keys);
      validators.addAll(module.sectionValidators);
    }
    for (final desc in module.descriptions) {
      final fn = desc.describe;
      addDescription(
        RegisteredDescription(
          moduleId: module.id,
          target: desc.target,
          topLevel: desc.topLevel,
          namespaced: desc.namespaced,
          after: desc.after,
          describe: (graph, item, id, target) => fn(
            ModuleDescribeContext(
              target: target,
              item: freezeItemForModule(item),
              workflow: workflowViewForModule(graph.workflow, inputs),
            ),
          ),
        ),
      );
    }
    for (final rule in module.primeRules) {
      final predicate = rule.applies;
      addPrimeRule((
        moduleId: module.id,
        id: rule.id,
        after: rule.after,
        text: rule.text,
        applies: (workflow) =>
            predicate(workflowViewForModule(workflow, inputs)),
      ));
    }
  }

  return CheckRegistry(
    Map<String, RegisteredCheck>.unmodifiable(checks),
    readSteps: Map<String, RegisteredReadStep>.unmodifiable(readSteps),
    sectionShapes: Set<String>.unmodifiable(shapes),
    sectionValidators:
        Map<String, Object? Function(ModuleSectionContext)>.unmodifiable(
          validators,
        ),
    lockedRecordChecks: List<LockedRecordCheckFn>.unmodifiable(lockedChecks),
    workflowValidators:
        List<Diagnostic? Function(Workflow workflow)>.unmodifiable(
          workflowValidators,
        ),
    formatPolicyOwner: formatPolicyOwner,
    descriptions: List<RegisteredDescription>.unmodifiable(descriptions),
    primeRules: List<RegisteredPrimeRule>.unmodifiable(primeRules),
  );
}

String? _findFieldByKind(Workflow workflow, EvidenceKind kind) {
  for (final entry in workflow.evidenceFields.entries) {
    if (entry.value.kind == kind) return entry.key;
  }
  return null;
}
