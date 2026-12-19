/// Table-driven workflow, kind, section, evidence, transition, and edit rules.
///
/// The engine, codec, validator, and CLI read this data rather than
/// hard-coding statuses, actions, channels, evidence names, section layouts,
/// or transition logic.
library;

enum SectionShape {
  prose,
  designBlocks,
  bulletList,
  openQuestions,
  labeledFields,
}

enum ActorRole {
  author,
  reviewer,
  owner,
  assignee,
  authorOrOwner,
  directPerson,
}

enum LockEffect { none, computeAndSet, clear, retain }

enum VerdictRole { pass, request }

enum EvidenceKind {
  nonblankText,
  passPosition,
  locksMap,
  constantString,
  orderedSectionList,
  editSectionTarget,
  structuredJson,
}

class EvidenceFieldSpec {
  const EvidenceFieldSpec({
    required this.kind,
    this.constantValue,
    this.cliOption,
    this.placeholder,
  });

  final EvidenceKind kind;
  final String? constantValue;
  final String? cliOption;
  final String? placeholder;
}

enum CustomFieldType { string, integer, boolean }

class CustomFieldSpec {
  const CustomFieldSpec({
    required this.id,
    required this.type,
    required this.required,
  });

  final String id;
  final CustomFieldType type;
  final bool required;
}

enum StepRole { active, blocked, done, dropped }

enum TriggerPhase { enter, leave, transition }

class ActionOutputsSpec {
  const ActionOutputsSpec({this.sections = const [], this.evidence = const []});

  final List<String> sections;
  final List<String> evidence;
}

class ActionBindingSpec {
  const ActionBindingSpec({
    required this.id,
    required this.name,
    this.params = const {},
    this.outputs = const ActionOutputsSpec(),
  });

  final String id;
  final String name;
  final Map<String, Object?> params;
  final ActionOutputsSpec outputs;
}

class TriggerSpec {
  const TriggerSpec({
    required this.id,
    required this.on,
    required this.actions,
  });

  final String id;
  final TriggerPhase on;
  final List<ActionBindingSpec> actions;
}

class CheckRefSpec {
  const CheckRefSpec({
    required this.id,
    required this.name,
    this.negated = false,
    this.params = const {},
  });

  final String id;
  final String name;
  final bool negated;
  final Map<String, Object?> params;
}

class GateSpec {
  const GateSpec({required this.id, required this.checks});

  final String id;
  final List<CheckRefSpec> checks;
}

class GuardSpec {
  const GuardSpec({
    required this.id,
    required this.name,
    this.params = const {},
  });

  final String id;
  final String name;
  final Map<String, Object?> params;
}

class EdgeSpec {
  const EdgeSpec({
    required this.id,
    required this.fromStep,
    this.toStep,
    required this.fromStatus,
    this.toStatus,
    this.restoreBeforeBlock = false,
    this.gates = const [],
    this.loop,
  });

  final String id;
  final String fromStep;
  final String? toStep;
  final String fromStatus;
  final String? toStatus;
  final bool restoreBeforeBlock;
  final List<String> gates;
  final String? loop;
}

class LoopSpec {
  const LoopSpec({required this.id, required this.limit});

  final String id;
  final int limit;
}

class StepSpec {
  const StepSpec({
    required this.id,
    required this.formatRef,
    required this.status,
    this.terminal = false,
    this.role,
    this.triggers = const [],
  });

  final String id;
  final String formatRef;
  final String status;
  final bool terminal;
  final StepRole? role;
  final List<TriggerSpec> triggers;
}

class SectionSpec {
  const SectionSpec(
    this.name,
    this.shape, {
    this.id,
    this.requiredLabels = const [],
  });

  final String? id;
  final String name;
  final SectionShape shape;
  final List<String> requiredLabels;
}

class EditRule {
  const EditRule({
    required this.statuses,
    required this.actor,
    this.sections,
    this.allowAnySection = false,
    this.allowDesignBlock = false,
    this.allowSummary = false,
  });

  final Set<String> statuses;
  final ActorRole actor;
  final Set<String>? sections;
  final bool allowAnySection;
  final bool allowDesignBlock;
  final bool allowSummary;
}

class TransitionSpec {
  const TransitionSpec({
    this.id,
    required this.action,
    required this.from,
    this.to,
    this.restoreBeforeBlock = false,
    this.setsBlocked = false,
    this.recordsAuthorship = false,
    this.grantsChildren = false,
    this.suggest = true,
    this.successNote,
    required this.actor,
    this.requiredFields = const {},
    this.bootstrapExtraFields = const {},
    this.lockEffect = LockEffect.none,
    this.verdictRole,
    this.writesSections = const {},
    this.adviceSection,
    this.checks = const [],
    this.edges = const [],
    this.guards = const [],
    this.triggers = const [],
  });

  final String? id;
  final String action;
  final Set<String> from;
  final String? to;
  final bool restoreBeforeBlock;
  final bool setsBlocked;
  final bool recordsAuthorship;
  final bool grantsChildren;
  final bool suggest;
  final String? successNote;
  final ActorRole actor;
  final Set<String> requiredFields;
  final Set<String> bootstrapExtraFields;
  final LockEffect lockEffect;
  final VerdictRole? verdictRole;
  final Set<String> writesSections;
  final String? adviceSection;
  final List<String> checks;
  final List<EdgeSpec> edges;
  final List<GuardSpec> guards;
  final List<TriggerSpec> triggers;

  Set<String> get targetStatuses => edges.isNotEmpty
      ? {
          for (final e in edges)
            if (e.toStatus != null) e.toStatus!,
        }
      : {if (to != null) to!};

  List<EdgeSpec> edgesFromStatus(String status) => [
    for (final e in edges)
      if (e.fromStatus == status) e,
  ];
}

class KindSpec {
  const KindSpec({
    required this.name,
    required this.prefix,
    required this.isRoot,
    required this.allowedChildren,
    required this.directoryName,
    required this.initialStatus,
    required this.bootstrapInitialStatuses,
    required this.liveStatuses,
    required this.closedStatuses,
    this.doneStatus,
    this.droppedStatus,
    this.activeStatus,
    this.blockedStatus,
    required this.canHaveChildrenIn,
    required this.sections,
    this.customFields = const [],
    this.stepsByStatus = const {},
    this.formatId,
    this.formatNumber,
    this.descriptionSection,
    this.lockedSections = const {},
    this.hasOwner = false,
    this.allowsAssignee = false,
    this.allowsDepends = false,
    this.allowsDependencyTarget = false,
    this.allowsDesignRefs = false,
    this.importableStatuses = const {},
    this.importActor,
    this.importRequiredFields = const {},
    required this.editRules,
    required this.transitions,
    this.readStepStatuses = const {},
    this.versions = const {},
    this.createFormat,
  });

  final String name;
  final String prefix;
  final bool isRoot;
  final Set<String> allowedChildren;
  final String? directoryName;
  final String initialStatus;
  final Set<String> bootstrapInitialStatuses;
  final Set<String> liveStatuses;
  final Set<String> closedStatuses;
  final String? doneStatus;
  final String? droppedStatus;
  final String? activeStatus;
  final String? blockedStatus;
  final Set<String> canHaveChildrenIn;
  final List<SectionSpec> sections;
  final List<CustomFieldSpec> customFields;
  final Map<String, StepSpec> stepsByStatus;
  final String? formatId;
  final int? formatNumber;
  final String? descriptionSection;
  final Set<String> lockedSections;
  final bool hasOwner;
  final bool allowsAssignee;
  final bool allowsDepends;
  final bool allowsDependencyTarget;
  final bool allowsDesignRefs;
  final Set<String> importableStatuses;
  final ActorRole? importActor;
  final Set<String> importRequiredFields;
  final List<EditRule> editRules;
  final Map<String, TransitionSpec> transitions;
  final Map<String, Set<String>> readStepStatuses;
  final Map<int, KindSpec> versions;
  final int? createFormat;

  List<String> get sectionNames => [for (final s in sections) s.name];

  Set<String> get allStatuses => {...liveStatuses, ...closedStatuses};

  SectionSpec? sectionByName(String name) {
    for (final s in sections) {
      if (s.name == name) return s;
    }
    return null;
  }

  SectionSpec? sectionById(String id) {
    for (final s in sections) {
      if (s.id == id) return s;
    }
    return null;
  }

  CustomFieldSpec? customFieldById(String id) {
    for (final f in customFields) {
      if (f.id == id) return f;
    }
    return null;
  }

  SectionSpec? get designSection {
    for (final s in sections) {
      if (s.shape == SectionShape.designBlocks) return s;
    }
    return null;
  }

  SectionSpec? get openQuestionsSection {
    for (final s in sections) {
      if (s.shape == SectionShape.openQuestions) return s;
    }
    return null;
  }

  bool isLive(String status) => liveStatuses.contains(status);

  bool isClosed(String status) => closedStatuses.contains(status);

  /// Finds the transition that moves this kind into [activeStatus], if any.
  TransitionSpec? get activationTransition {
    if (activeStatus == null) return null;
    for (final transition in transitions.values) {
      if (transition.targetStatuses.contains(activeStatus)) return transition;
    }
    return null;
  }
}

class Workflow {
  const Workflow({
    this.id,
    required this.formatVersion,
    required this.summaryMaxScalarLength,
    required this.summaryFieldName,
    required this.fieldOrder,
    required this.cliChannel,
    required this.bootstrapChannel,
    required this.createAction,
    required this.editAction,
    required this.editSectionField,
    required this.importAction,
    required this.lockExtraFields,
    this.titleLockKey = 'title',
    this.identityLockKey = 'identity',
    required this.identityLockFields,
    required this.evidenceFields,
    required this.kinds,
    this.readCommands = const {},
    this.gates = const {},
    this.loops = const {},
    this.steps = const {},
    this.providers = const [],
    this.fromYaml = false,
  });

  final String? id;
  final int formatVersion;
  final int summaryMaxScalarLength;
  final String summaryFieldName;
  final List<String> fieldOrder;
  final String cliChannel;
  final String bootstrapChannel;
  final String createAction;
  final String editAction;
  final String editSectionField;
  final String importAction;
  final List<String> lockExtraFields;
  final String titleLockKey;
  final String identityLockKey;
  final List<String> identityLockFields;
  final Map<String, EvidenceFieldSpec> evidenceFields;
  final Map<String, KindSpec> kinds;
  final Map<String, String> readCommands;
  final Map<String, GateSpec> gates;
  final Map<String, LoopSpec> loops;
  final Map<String, StepSpec> steps;
  final List<String> providers;
  final bool fromYaml;

  Set<String> get allowedChannels => {cliChannel, bootstrapChannel};

  /// Returns the format version to use when creating a new record of [kindName].
  int creationFormatFor(String kindName) =>
      kinds[kindName]?.createFormat ?? formatVersion;

  /// Resolves the [KindSpec] for [kindName] at [format], returning null when
  /// the kind or format version is unsupported.
  KindSpec? resolveKind(String kindName, int format) {
    final base = kinds[kindName];
    if (base == null) return null;
    final versioned = base.versions[format];
    if (versioned != null) return versioned;
    if (fromYaml) {
      return base.formatNumber == format ? base : null;
    }
    if (format == formatVersion) return base;
    return null;
  }

  /// Resolves the [KindSpec] for [item] from its `kind` and `format` fields.
  KindSpec? resolveKindForItem(Map<String, Object?> fields) {
    final kindName = fields['kind'];
    final format = fields['format'];
    if (kindName is! String || format is! int) return null;
    return resolveKind(kindName, format);
  }

  /// Returns every [KindSpec] (base plus versioned overrides) for [kindName].
  Iterable<KindSpec> allKindVersions(String kindName) sync* {
    final base = kinds[kindName];
    if (base == null) return;
    if (fromYaml && base.versions.isNotEmpty) {
      yield* base.versions.values;
      return;
    }
    yield base;
    for (final entry in base.versions.entries) {
      if (entry.key != formatVersion) {
        yield entry.value;
      }
    }
  }

  /// Returns every [KindSpec] across all kinds and format versions.
  Iterable<KindSpec> get allKindSpecs sync* {
    for (final kindName in kinds.keys) {
      yield* allKindVersions(kindName);
    }
  }

  KindSpec? kindForPrefix(String prefix) {
    for (final spec in kinds.values) {
      if (spec.prefix == prefix) return spec;
    }
    return null;
  }

  Set<String> get allStatuses => {
    for (final spec in allKindSpecs) ...spec.allStatuses,
  };

  KindSpec get rootKind => kinds.values.firstWhere((spec) => spec.isRoot);

  Set<String> expectedLockKeys(KindSpec kindSpec) => {
    ...kindSpec.lockedSections,
    ...lockExtraFields,
  };

  /// Returns all distinct transition action names defined across all kinds and
  /// format versions.
  Set<String> get transitionActions => {
    for (final spec in allKindSpecs) ...spec.transitions.keys,
  };
}

/// Return a workflow with only the supplied CLI name to read-step bindings.
Workflow withReadCommands(Workflow workflow, Map<String, String> commands) =>
    Workflow(
      id: workflow.id,
      formatVersion: workflow.formatVersion,
      summaryMaxScalarLength: workflow.summaryMaxScalarLength,
      summaryFieldName: workflow.summaryFieldName,
      fieldOrder: workflow.fieldOrder,
      cliChannel: workflow.cliChannel,
      bootstrapChannel: workflow.bootstrapChannel,
      createAction: workflow.createAction,
      editAction: workflow.editAction,
      editSectionField: workflow.editSectionField,
      importAction: workflow.importAction,
      lockExtraFields: workflow.lockExtraFields,
      titleLockKey: workflow.titleLockKey,
      identityLockKey: workflow.identityLockKey,
      identityLockFields: workflow.identityLockFields,
      evidenceFields: workflow.evidenceFields,
      kinds: workflow.kinds,
      readCommands: Map<String, String>.unmodifiable(commands),
      gates: workflow.gates,
      loops: workflow.loops,
      steps: workflow.steps,
      providers: workflow.providers,
      fromYaml: workflow.fromYaml,
    );

const KindSpec _defaultPlanFormat2 = KindSpec(
  name: 'plan',
  prefix: 'p',
  isRoot: true,
  allowedChildren: {'epic', 'story', 'task'},
  directoryName: null,
  initialStatus: 'draft',
  bootstrapInitialStatuses: {'draft', 'review'},
  liveStatuses: {'draft', 'review', 'passed', 'accepted'},
  closedStatuses: {'done', 'dropped'},
  doneStatus: 'done',
  droppedStatus: 'dropped',
  canHaveChildrenIn: {'accepted'},
  sections: [
    SectionSpec('Why', SectionShape.prose),
    SectionSpec('What', SectionShape.prose),
    SectionSpec(
      'Risk',
      SectionShape.labeledFields,
      requiredLabels: ['Users', 'Threats', 'Scale', 'Good enough'],
    ),
    SectionSpec('Plan', SectionShape.prose),
    SectionSpec('Design', SectionShape.designBlocks),
    SectionSpec('Acceptance', SectionShape.bulletList),
    SectionSpec('Open questions', SectionShape.openQuestions),
    SectionSpec('Notes', SectionShape.prose),
  ],
  lockedSections: {
    'Why',
    'What',
    'Risk',
    'Plan',
    'Design',
    'Acceptance',
    'Open questions',
  },
  hasOwner: true,
  allowsAssignee: false,
  allowsDepends: false,
  allowsDependencyTarget: false,
  allowsDesignRefs: false,
  importableStatuses: {'draft'},
  importActor: ActorRole.directPerson,
  importRequiredFields: {'reason', 'sections'},
  readStepStatuses: {
    'reviewPacket': {'review'},
  },
  editRules: [
    EditRule(
      statuses: {'draft'},
      actor: ActorRole.author,
      allowAnySection: true,
      allowDesignBlock: true,
      allowSummary: true,
    ),
    EditRule(
      statuses: {'accepted'},
      actor: ActorRole.author,
      sections: {'Notes'},
    ),
  ],
  transitions: {
    'submit': TransitionSpec(
      action: 'submit',
      from: {'draft'},
      to: 'review',
      recordsAuthorship: true,
      actor: ActorRole.author,
      checks: ['structuralValid'],
    ),
    'withdraw': TransitionSpec(
      action: 'withdraw',
      from: {'review'},
      to: 'draft',
      suggest: false,
      actor: ActorRole.author,
    ),
    'request': TransitionSpec(
      action: 'request',
      from: {'review'},
      to: 'draft',
      suggest: false,
      actor: ActorRole.reviewer,
      requiredFields: {'reason', 'report'},
      verdictRole: VerdictRole.request,
      writesSections: {'Notes'},
      adviceSection: 'Notes',
      checks: ['distinctReviewer', 'reviewVerdict'],
    ),
    'pass': TransitionSpec(
      action: 'pass',
      from: {'review'},
      to: 'passed',
      actor: ActorRole.reviewer,
      requiredFields: {'review', 'locks', 'report'},
      lockEffect: LockEffect.computeAndSet,
      verdictRole: VerdictRole.pass,
      writesSections: {'Notes'},
      adviceSection: 'Notes',
      checks: ['distinctReviewer', 'reviewVerdict', 'noBlockingQuestions'],
    ),
    'revise': TransitionSpec(
      action: 'revise',
      from: {'passed'},
      to: 'draft',
      suggest: false,
      actor: ActorRole.author,
      lockEffect: LockEffect.clear,
    ),
    'accept': TransitionSpec(
      action: 'accept',
      from: {'passed'},
      to: 'accepted',
      grantsChildren: true,
      successNote: 'Local acceptance is attested, not verified.',
      actor: ActorRole.owner,
      requiredFields: {'pass', 'assurance'},
      bootstrapExtraFields: {'decision'},
      checks: [
        'locksMatchLatestPass',
        'immediatelyAfterPass',
        'terminalConfirm',
        'reviewAdvice',
      ],
    ),
    'finish': TransitionSpec(
      action: 'finish',
      from: {'accepted'},
      to: 'done',
      actor: ActorRole.owner,
      requiredFields: {'reason'},
      checks: ['parentChildrenComplete'],
    ),
    'drop': TransitionSpec(
      action: 'drop',
      from: {'draft', 'review', 'passed', 'accepted'},
      to: 'dropped',
      suggest: false,
      actor: ActorRole.owner,
      requiredFields: {'reason'},
      lockEffect: LockEffect.retain,
      checks: ['noLiveChildren'],
    ),
  },
);

const Workflow defaultWorkflow = Workflow(
  formatVersion: 1,
  readCommands: {'review': 'reviewPacket'},
  summaryMaxScalarLength: 240,
  summaryFieldName: 'summary',
  fieldOrder: [
    'format',
    'id',
    'kind',
    'status',
    'summary',
    'owner',
    'assignee',
    'parent',
    'depends',
    'design',
    'history',
    'locks',
  ],
  cliChannel: 'cli',
  bootstrapChannel: 'bootstrap',
  createAction: 'create',
  editAction: 'edit',
  editSectionField: 'section',
  importAction: 'import',
  lockExtraFields: ['title', 'summary', 'identity'],
  identityLockFields: ['format', 'id', 'kind', 'owner'],
  evidenceFields: {
    'reason': EvidenceFieldSpec(
      kind: EvidenceKind.nonblankText,
      cliOption: 'reason',
      placeholder: 'EVIDENCE',
    ),
    'review': EvidenceFieldSpec(
      kind: EvidenceKind.nonblankText,
      cliOption: 'review',
      placeholder: 'REVIEW',
    ),
    'decision': EvidenceFieldSpec(kind: EvidenceKind.nonblankText),
    'assurance': EvidenceFieldSpec(
      kind: EvidenceKind.constantString,
      constantValue: 'attested',
    ),
    'pass': EvidenceFieldSpec(kind: EvidenceKind.passPosition),
    'locks': EvidenceFieldSpec(kind: EvidenceKind.locksMap),
    'section': EvidenceFieldSpec(kind: EvidenceKind.editSectionTarget),
    'sections': EvidenceFieldSpec(kind: EvidenceKind.orderedSectionList),
    'report': EvidenceFieldSpec(
      kind: EvidenceKind.structuredJson,
      cliOption: 'text-file',
      placeholder: 'FILE',
    ),
  },
  kinds: {
    'plan': KindSpec(
      name: 'plan',
      prefix: 'p',
      isRoot: true,
      allowedChildren: {'epic', 'story', 'task'},
      directoryName: null,
      initialStatus: 'draft',
      bootstrapInitialStatuses: {'draft', 'review'},
      liveStatuses: {'draft', 'review', 'passed', 'accepted'},
      closedStatuses: {'done', 'dropped'},
      doneStatus: 'done',
      droppedStatus: 'dropped',
      canHaveChildrenIn: {'accepted'},
      sections: [
        SectionSpec('Why', SectionShape.prose),
        SectionSpec('What', SectionShape.prose),
        SectionSpec('Plan', SectionShape.prose),
        SectionSpec('Design', SectionShape.designBlocks),
        SectionSpec('Acceptance', SectionShape.bulletList),
        SectionSpec('Open questions', SectionShape.openQuestions),
        SectionSpec('Notes', SectionShape.prose),
      ],
      lockedSections: {
        'Why',
        'What',
        'Plan',
        'Design',
        'Acceptance',
        'Open questions',
      },
      hasOwner: true,
      allowsAssignee: false,
      allowsDepends: false,
      allowsDependencyTarget: false,
      allowsDesignRefs: false,
      importableStatuses: {'draft'},
      importActor: ActorRole.directPerson,
      importRequiredFields: {'reason', 'sections'},
      editRules: [
        EditRule(
          statuses: {'draft'},
          actor: ActorRole.author,
          allowAnySection: true,
          allowDesignBlock: true,
          allowSummary: true,
        ),
        EditRule(
          statuses: {'accepted'},
          actor: ActorRole.author,
          sections: {'Notes'},
        ),
      ],
      transitions: {
        'submit': TransitionSpec(
          action: 'submit',
          from: {'draft'},
          to: 'review',
          recordsAuthorship: true,
          actor: ActorRole.author,
          checks: ['structuralValid'],
        ),
        'withdraw': TransitionSpec(
          action: 'withdraw',
          from: {'review'},
          to: 'draft',
          suggest: false,
          actor: ActorRole.author,
        ),
        'request': TransitionSpec(
          action: 'request',
          from: {'review'},
          to: 'draft',
          suggest: false,
          actor: ActorRole.reviewer,
          requiredFields: {'reason'},
          checks: ['distinctReviewer'],
        ),
        'pass': TransitionSpec(
          action: 'pass',
          from: {'review'},
          to: 'passed',
          actor: ActorRole.reviewer,
          requiredFields: {'review', 'locks'},
          lockEffect: LockEffect.computeAndSet,
          checks: ['noBlockingQuestions', 'distinctReviewer'],
        ),
        'revise': TransitionSpec(
          action: 'revise',
          from: {'passed'},
          to: 'draft',
          suggest: false,
          actor: ActorRole.author,
          lockEffect: LockEffect.clear,
        ),
        'accept': TransitionSpec(
          action: 'accept',
          from: {'passed'},
          to: 'accepted',
          grantsChildren: true,
          successNote: 'Local acceptance is attested, not verified.',
          actor: ActorRole.owner,
          requiredFields: {'pass', 'assurance'},
          bootstrapExtraFields: {'decision'},
          checks: [
            'locksMatchLatestPass',
            'immediatelyAfterPass',
            'terminalConfirm',
          ],
        ),
        'finish': TransitionSpec(
          action: 'finish',
          from: {'accepted'},
          to: 'done',
          actor: ActorRole.owner,
          requiredFields: {'reason'},
          checks: ['parentChildrenComplete'],
        ),
        'drop': TransitionSpec(
          action: 'drop',
          from: {'draft', 'review', 'passed', 'accepted'},
          to: 'dropped',
          suggest: false,
          actor: ActorRole.owner,
          requiredFields: {'reason'},
          lockEffect: LockEffect.retain,
          checks: ['noLiveChildren'],
        ),
      },
      versions: {2: _defaultPlanFormat2},
      createFormat: 2,
    ),
    'epic': KindSpec(
      name: 'epic',
      prefix: 'e',
      isRoot: false,
      allowedChildren: {'story', 'task'},
      directoryName: 'epics',
      initialStatus: 'open',
      bootstrapInitialStatuses: {'open'},
      liveStatuses: {'open', 'blocked'},
      closedStatuses: {'done', 'dropped'},
      doneStatus: 'done',
      droppedStatus: 'dropped',
      blockedStatus: 'blocked',
      canHaveChildrenIn: {'open', 'blocked'},
      descriptionSection: 'Outcome',
      sections: [
        SectionSpec('Outcome', SectionShape.prose),
        SectionSpec('Acceptance', SectionShape.bulletList),
        SectionSpec('Notes', SectionShape.prose),
      ],
      hasOwner: false,
      allowsAssignee: true,
      allowsDepends: false,
      allowsDependencyTarget: false,
      allowsDesignRefs: true,
      editRules: [
        EditRule(
          statuses: {'open'},
          actor: ActorRole.authorOrOwner,
          sections: {'Outcome', 'Acceptance'},
        ),
        EditRule(
          statuses: {'open', 'blocked'},
          actor: ActorRole.assignee,
          sections: {'Notes'},
        ),
      ],
      transitions: {
        'block': TransitionSpec(
          action: 'block',
          from: {'open'},
          to: 'blocked',
          setsBlocked: true,
          suggest: false,
          actor: ActorRole.assignee,
          requiredFields: {'reason'},
        ),
        'resume': TransitionSpec(
          action: 'resume',
          from: {'blocked'},
          restoreBeforeBlock: true,
          actor: ActorRole.assignee,
          checks: ['noBlockedAncestor'],
        ),
        'finish': TransitionSpec(
          action: 'finish',
          from: {'open'},
          to: 'done',
          actor: ActorRole.assignee,
          requiredFields: {'reason'},
          checks: ['noBlockedAncestor', 'parentChildrenComplete'],
        ),
        'drop': TransitionSpec(
          action: 'drop',
          from: {'open', 'blocked'},
          to: 'dropped',
          suggest: false,
          actor: ActorRole.owner,
          requiredFields: {'reason'},
          checks: ['noLiveChildren'],
        ),
      },
    ),
    'story': KindSpec(
      name: 'story',
      prefix: 's',
      isRoot: false,
      allowedChildren: {'task'},
      directoryName: 'stories',
      initialStatus: 'open',
      bootstrapInitialStatuses: {'open'},
      liveStatuses: {'open', 'blocked'},
      closedStatuses: {'done', 'dropped'},
      doneStatus: 'done',
      droppedStatus: 'dropped',
      blockedStatus: 'blocked',
      canHaveChildrenIn: {'open', 'blocked'},
      descriptionSection: 'Scenario',
      sections: [
        SectionSpec('Scenario', SectionShape.prose),
        SectionSpec('Acceptance', SectionShape.bulletList),
        SectionSpec('Notes', SectionShape.prose),
      ],
      hasOwner: false,
      allowsAssignee: true,
      allowsDepends: false,
      allowsDependencyTarget: false,
      allowsDesignRefs: true,
      editRules: [
        EditRule(
          statuses: {'open'},
          actor: ActorRole.authorOrOwner,
          sections: {'Scenario', 'Acceptance'},
        ),
        EditRule(
          statuses: {'open', 'blocked'},
          actor: ActorRole.assignee,
          sections: {'Notes'},
        ),
      ],
      transitions: {
        'block': TransitionSpec(
          action: 'block',
          from: {'open'},
          to: 'blocked',
          setsBlocked: true,
          suggest: false,
          actor: ActorRole.assignee,
          requiredFields: {'reason'},
        ),
        'resume': TransitionSpec(
          action: 'resume',
          from: {'blocked'},
          restoreBeforeBlock: true,
          actor: ActorRole.assignee,
          checks: ['noBlockedAncestor'],
        ),
        'finish': TransitionSpec(
          action: 'finish',
          from: {'open'},
          to: 'done',
          actor: ActorRole.assignee,
          requiredFields: {'reason'},
          checks: ['noBlockedAncestor', 'parentChildrenComplete'],
        ),
        'drop': TransitionSpec(
          action: 'drop',
          from: {'open', 'blocked'},
          to: 'dropped',
          suggest: false,
          actor: ActorRole.owner,
          requiredFields: {'reason'},
          checks: ['noLiveChildren'],
        ),
      },
    ),
    'task': KindSpec(
      name: 'task',
      prefix: 't',
      isRoot: false,
      allowedChildren: {},
      directoryName: 'tasks',
      initialStatus: 'open',
      bootstrapInitialStatuses: {'open'},
      liveStatuses: {'open', 'active', 'blocked'},
      closedStatuses: {'done', 'dropped'},
      doneStatus: 'done',
      droppedStatus: 'dropped',
      activeStatus: 'active',
      blockedStatus: 'blocked',
      canHaveChildrenIn: {},
      descriptionSection: 'Work',
      sections: [
        SectionSpec('Work', SectionShape.prose),
        SectionSpec('Acceptance', SectionShape.bulletList),
        SectionSpec('Notes', SectionShape.prose),
      ],
      hasOwner: false,
      allowsAssignee: true,
      allowsDepends: true,
      allowsDependencyTarget: true,
      allowsDesignRefs: true,
      editRules: [
        EditRule(
          statuses: {'open'},
          actor: ActorRole.authorOrOwner,
          sections: {'Work', 'Acceptance'},
        ),
        EditRule(
          statuses: {'open', 'active', 'blocked'},
          actor: ActorRole.assignee,
          sections: {'Notes'},
        ),
      ],
      transitions: {
        'start': TransitionSpec(
          action: 'start',
          from: {'open'},
          to: 'active',
          actor: ActorRole.assignee,
          checks: ['noBlockedAncestor', 'allDependenciesDone'],
        ),
        'block': TransitionSpec(
          action: 'block',
          from: {'open', 'active'},
          to: 'blocked',
          setsBlocked: true,
          suggest: false,
          actor: ActorRole.assignee,
          requiredFields: {'reason'},
        ),
        'resume': TransitionSpec(
          action: 'resume',
          from: {'blocked'},
          restoreBeforeBlock: true,
          actor: ActorRole.assignee,
          checks: ['noBlockedAncestor'],
        ),
        'finish': TransitionSpec(
          action: 'finish',
          from: {'active'},
          to: 'done',
          actor: ActorRole.assignee,
          requiredFields: {'reason'},
          checks: ['noBlockedAncestor'],
        ),
        'drop': TransitionSpec(
          action: 'drop',
          from: {'open', 'active', 'blocked'},
          to: 'dropped',
          suggest: false,
          actor: ActorRole.owner,
          requiredFields: {'reason'},
          checks: ['noLiveDependants'],
        ),
      },
    ),
  },
);
