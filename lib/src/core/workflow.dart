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
  ratedBulletList,
  openQuestions,
  labeledFields,
  triageChecklist,
  designDetail,
}

/// Maps a legacy [SectionShape] alias to its canonical string shape ID.
String sectionShapeIdOf(SectionShape shape) => switch (shape) {
  SectionShape.prose => 'prose',
  SectionShape.designBlocks => 'designBlocks',
  SectionShape.bulletList => 'bulletList',
  SectionShape.ratedBulletList => 'ratedBulletList',
  SectionShape.openQuestions => 'openQuestions',
  SectionShape.labeledFields => 'labeledFields',
  SectionShape.triageChecklist => 'triageChecklist',
  SectionShape.designDetail => 'designDetail',
};

/// The person and agent a write accepts. A role name never decides this.
enum ActorIdentity {
  any('any'),
  creatorPair('creator-pair'),
  directPerson('direct-person'),
  rootOwner('root-owner'),
  effectiveAssignee('effective-assignee'),
  creatorOrOwner('creator-or-owner');

  const ActorIdentity(this.id);

  /// The value workflow authors write in a role entry.
  final String id;

  bool get allowsAgent => this != directPerson && this != rootOwner;
}

/// A role that can write, bound to its identity rule. The text fields are
/// display data and default to the declared ID.
class ActingRole {
  const ActingRole({
    required this.id,
    required this.identity,
    String? label,
    String? title,
    String? placeholder,
    this.mismatchCode = 'states.actor',
    this.neitherText = 'is neither the creator nor the root owner',
  }) : label = label ?? id,
       title = title ?? label ?? id,
       placeholder = placeholder ?? '<$id>';

  final String id;
  final ActorIdentity identity;
  final String label;

  /// The label at the start of a sentence.
  final String title;

  /// Stands in for `--person` when the workflow cannot name the actor.
  final String placeholder;

  /// The code guidance reports when the current person does not match.
  final String mismatchCode;

  /// How a refusal describes an actor outside both halves of
  /// [ActorIdentity.creatorOrOwner].
  final String neitherText;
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
    this.ratingScale,
  });

  final String id;
  final CustomFieldType type;
  final bool required;
  final String? ratingScale;
}

class LevelSpec {
  const LevelSpec({required this.id, required this.rank});

  final String id;
  final int rank;
}

class TriageTriggerSpec {
  const TriageTriggerSpec({required this.id, required this.minimumLevel});

  final String id;
  final String minimumLevel;
}

class DesignProfileSpec {
  const DesignProfileSpec({
    required this.id,
    required this.triageBlock,
    required this.lightBlocks,
    required this.fullBlocks,
    required this.lightTier,
    required this.fullTier,
    required this.hitAnswers,
    required this.clearAnswers,
  });

  final String id;
  final String triageBlock;
  final List<String> lightBlocks;
  final List<String> fullBlocks;
  final String lightTier;
  final String fullTier;
  final List<String> hitAnswers;
  final List<String> clearAnswers;
}

class RatingOptionSpec {
  const RatingOptionSpec({required this.id, required this.level});

  final String id;
  final String level;
}

class RatingScaleSpec {
  const RatingScaleSpec({required this.id, required this.values});

  final String id;
  final List<RatingOptionSpec> values;

  RatingOptionSpec? optionById(String id) {
    for (final v in values) {
      if (v.id == id) return v;
    }
    return null;
  }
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

class SkillSpec {
  const SkillSpec({
    required this.id,
    required this.version,
    required this.directory,
    required this.sha256,
    this.companions = const {},
    this.sourceLayer,
    this.resourcePath,
    this.instructions,
    this.files = const {},
  });

  final String id;
  final String version;
  final String directory;
  final String sha256;
  final Map<String, String> companions;
  final String? sourceLayer;
  final String? resourcePath;
  final String? instructions;
  final Map<String, String> files;

  SkillSpec withInstructions(
    String normalizedInstructions, {
    Map<String, String> files = const {},
  }) => SkillSpec(
    id: id,
    version: version,
    directory: directory,
    sha256: sha256,
    companions: companions,
    sourceLayer: sourceLayer,
    resourcePath: resourcePath,
    instructions: normalizedInstructions,
    files: Map<String, String>.unmodifiable(files),
  );
}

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

class StepSpec {
  const StepSpec({
    required this.id,
    required this.formatRef,
    required this.status,
    this.terminal = false,
    this.role,
    this.skill,
    this.selection,
    this.choices = const [],
    this.release,
    this.triggers = const [],
  });

  final String id;
  final String formatRef;
  final String status;
  final bool terminal;
  final StepRole? role;
  final String? skill;
  final String? selection;
  final List<String> choices;
  final String? release;
  final List<TriggerSpec> triggers;

  StepSpec copyWith({
    String? id,
    String? formatRef,
    String? status,
    bool? terminal,
    StepRole? role,
    String? skill,
    String? selection,
    List<String>? choices,
    String? release,
    List<TriggerSpec>? triggers,
  }) => StepSpec(
    id: id ?? this.id,
    formatRef: formatRef ?? this.formatRef,
    status: status ?? this.status,
    terminal: terminal ?? this.terminal,
    role: role ?? this.role,
    skill: skill ?? this.skill,
    selection: selection ?? this.selection,
    choices: choices ?? this.choices,
    release: release ?? this.release,
    triggers: triggers ?? this.triggers,
  );
}

class SectionSpec {
  const SectionSpec(
    this.name,
    this.shape, {
    this.id,
    this.shapeId,
    this.role,
    this.requiredLabels = const [],
    this.ratingScale,
    this.defaultText,
  });

  final String? id;
  final String name;
  final SectionShape shape;
  final String? shapeId;
  final String? role;
  final List<String> requiredLabels;
  final String? ratingScale;
  final String? defaultText;

  /// Canonical string shape ID, resolving legacy [SectionShape] aliases when
  /// [shapeId] is omitted.
  String get effectiveShapeId => shapeId ?? sectionShapeIdOf(shape);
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
  final ActingRole actor;
  final Set<String>? sections;
  final bool allowAnySection;
  final bool allowDesignBlock;
  final bool allowSummary;
}

class ApprovalChannelSpec {
  const ApprovalChannelSpec({required this.id, required this.provider});

  final String id;
  final String provider;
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
    this.optionalFields = const {},
    this.bootstrapExtraFields = const {},
    this.lockEffect = LockEffect.none,
    this.verdictRole,
    this.writesSections = const {},
    this.adviceSection,
    this.checks = const [],
    this.edges = const [],
    this.guards = const [],
    this.triggers = const [],
    this.approvals = const [],
    this.approvalPurpose,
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
  final ActingRole actor;
  final Set<String> requiredFields;
  final Set<String> optionalFields;
  final Set<String> bootstrapExtraFields;
  final LockEffect lockEffect;
  final VerdictRole? verdictRole;
  final Set<String> writesSections;
  final String? adviceSection;
  final List<String> checks;
  final List<EdgeSpec> edges;
  final List<GuardSpec> guards;
  final List<TriggerSpec> triggers;
  final List<ApprovalChannelSpec> approvals;
  final String? approvalPurpose;

  ApprovalChannelSpec? approvalById(String id) {
    for (final a in approvals) {
      if (a.id == id) return a;
    }
    return null;
  }

  ApprovalChannelSpec? approvalByProvider(String provider) {
    for (final a in approvals) {
      if (a.provider == provider) return a;
    }
    return null;
  }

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

class TestLockSpec {
  const TestLockSpec({
    required this.directory,
    required this.marker,
    required this.maxFiles,
    required this.maxFileBytes,
    required this.maxTotalBytes,
    this.excludeLockedFromSize = false,
  });

  final String directory;
  final String marker;
  final int maxFiles;
  final int maxFileBytes;
  final int maxTotalBytes;
  final bool excludeLockedFromSize;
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
    this.allTransitions = const [],
    this.readStepStatuses = const {},
    this.versions = const {},
    this.createFormat,
    this.designProfile,
    this.ratingField,
    this.testLock,
    this.acceptanceMinimum,
    this.minWork,
    this.maxWork,
    this.generatedChildKind,
    this.generatedChildFormat,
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
  final ActingRole? importActor;
  final Set<String> importRequiredFields;
  final List<EditRule> editRules;
  final Map<String, TransitionSpec> transitions;
  final List<TransitionSpec> allTransitions;
  final Map<String, Set<String>> readStepStatuses;
  final Map<int, KindSpec> versions;
  final int? createFormat;
  final String? designProfile;
  final String? ratingField;
  final TestLockSpec? testLock;
  final String? acceptanceMinimum;
  final int? minWork;
  final int? maxWork;
  final String? generatedChildKind;
  final int? generatedChildFormat;

  List<String> get sectionNames => [for (final s in sections) s.name];

  Iterable<TransitionSpec> get effectiveTransitions =>
      allTransitions.isNotEmpty ? allTransitions : transitions.values;

  List<TransitionSpec> transitionsForAction(String action) => [
    for (final t in effectiveTransitions)
      if (t.action == action) t,
  ];

  TransitionSpec? transitionFor(String action, String fromStatus) {
    for (final t in effectiveTransitions) {
      if (t.action == action && t.from.contains(fromStatus)) return t;
    }
    return null;
  }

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

  SectionSpec? sectionByRole(String role) {
    for (final s in sections) {
      if (s.role == role) return s;
    }
    return null;
  }

  SectionSpec? get designSection {
    for (final s in sections) {
      if (s.shape == SectionShape.designBlocks) return s;
    }
    return null;
  }

  SectionSpec? get triageChecklistSection {
    for (final s in sections) {
      if (s.shape == SectionShape.triageChecklist) return s;
    }
    return null;
  }

  SectionSpec? get designDetailSection {
    for (final s in sections) {
      if (s.shape == SectionShape.designDetail) return s;
    }
    return null;
  }

  SectionSpec? get ratedWorkSection {
    for (final s in sections) {
      if (s.shape == SectionShape.ratedBulletList) return s;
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
    this.terminalApprovalProvider,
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
    this.readCommandOptions = const {},
    this.readCommandActorRoles = const {},
    this.roles = const [],
    this.createRole,
    this.gates = const {},
    this.loops = const {},
    this.steps = const {},
    this.providers = const [],
    this.skills = const [],
    this.raiseRules = const [],
    this.levels = const [],
    this.triageTriggers = const [],
    this.designProfiles = const [],
    this.ratingScales = const [],
    this.policySources = const [],
    this.extensions = const {},
    this.scopedExtensions = const {},
    this.fromYaml = false,
  });

  final String? id;
  final int formatVersion;
  final int summaryMaxScalarLength;
  final String summaryFieldName;
  final List<String> fieldOrder;
  final String cliChannel;
  final String bootstrapChannel;
  final String? terminalApprovalProvider;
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
  final Map<String, List<String>> readCommandOptions;
  final Map<String, String> readCommandActorRoles;
  final List<String> roles;

  /// The role shown when guidance suggests creating a record. Creation itself
  /// accepts any valid actor.
  final ActingRole? createRole;
  final Map<String, GateSpec> gates;
  final Map<String, LoopSpec> loops;
  final Map<String, StepSpec> steps;
  final List<String> providers;
  final List<SkillSpec> skills;
  final List<RaiseRuleSpec> raiseRules;
  final List<LevelSpec> levels;
  final List<TriageTriggerSpec> triageTriggers;
  final List<DesignProfileSpec> designProfiles;
  final List<RatingScaleSpec> ratingScales;
  final List<({String name, String sha256})> policySources;
  final Map<String, Map<String, Object?>> extensions;
  final Map<String, Map<String, Map<String, Object?>>> scopedExtensions;
  final bool fromYaml;

  /// Returns the decoded plain JSON-like value for [key] under [moduleId] at
  /// optional definition [path], or `null` when absent.
  Object? extension(String moduleId, String key, {String? path}) {
    final targetPath = path ?? '';
    final scoped = scopedExtensions[moduleId]?[key];
    if (scoped != null && scoped.containsKey(targetPath)) {
      return scoped[targetPath];
    }
    if (targetPath.isEmpty) {
      return extensions[moduleId]?[key];
    }
    return null;
  }

  SkillSpec? skillById(String id) {
    for (final s in skills) {
      if (s.id == id) return s;
    }
    return null;
  }

  LevelSpec? levelById(String id) {
    for (final l in levels) {
      if (l.id == id) return l;
    }
    return null;
  }

  DesignProfileSpec? designProfileById(String id) {
    for (final p in designProfiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  RatingScaleSpec? ratingScaleById(String id) {
    for (final s in ratingScales) {
      if (s.id == id) return s;
    }
    return null;
  }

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

  List<KindSpec> get rootKinds => [
    for (final spec in kinds.values)
      if (spec.isRoot) spec,
  ];

  KindSpec? rootKindForPrefix(String prefix) {
    final spec = kindForPrefix(prefix);
    return (spec != null && spec.isRoot) ? spec : null;
  }

  KindSpec get rootKind {
    final roots = rootKinds;
    if (roots.length != 1) {
      throw StateError(
        roots.isEmpty
            ? 'Workflow declares no root kinds.'
            : 'Workflow declares multiple root kinds (${roots.map((k) => k.name).join(', ')}); resolve roots by prefix or kind instead of rootKind.',
      );
    }
    return roots.single;
  }

  Set<String> expectedLockKeys(KindSpec kindSpec) => {
    ...kindSpec.lockedSections,
    ...lockExtraFields,
  };

  /// Returns all distinct transition action names defined across all kinds and
  /// format versions.
  Set<String> get transitionActions => {
    for (final spec in allKindSpecs)
      for (final t in spec.effectiveTransitions) t.action,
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
      readCommandOptions: workflow.readCommandOptions,
      readCommandActorRoles: workflow.readCommandActorRoles,
      roles: workflow.roles,
      createRole: workflow.createRole,
      gates: workflow.gates,
      loops: workflow.loops,
      steps: workflow.steps,
      providers: workflow.providers,
      skills: workflow.skills,
      raiseRules: workflow.raiseRules,
      levels: workflow.levels,
      triageTriggers: workflow.triageTriggers,
      designProfiles: workflow.designProfiles,
      ratingScales: workflow.ratingScales,
      policySources: workflow.policySources,
      extensions: workflow.extensions,
      scopedExtensions: workflow.scopedExtensions,
      fromYaml: workflow.fromYaml,
    );
