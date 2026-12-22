/// Strict schema validation, patch composition hooks, and workflow compilation
/// from parsed YAML AST nodes into immutable [Workflow] and [ConfiguredWorkflow]
/// runtime objects.
library;

import 'dart:typed_data';

import 'codec.dart';
import 'core/checks.dart';
import 'core/configuration_types.dart';
import 'core/modules.dart';
import 'default_workflow_bundle.dart';
import 'engine.dart';
import 'integrity.dart' show Diagnostic;
import 'skills.dart';
import 'test_lock.dart';
import 'types.dart';
import 'workflow.dart';
import 'yaml_subset.dart';

final RegExp validWorkflowIdPattern = RegExp(
  r'^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$',
);
final RegExp validEvidenceFieldIdPattern = RegExp(
  r'^[a-z][A-Za-z0-9]*(?:-[a-z0-9]+)*$',
);
final RegExp validKindPrefixPattern = RegExp(r'^[a-z]$');
final RegExp validChildDirPattern = RegExp(r'^[a-z0-9][a-z0-9_-]*$');

const Set<String> _reservedMetadataFields = {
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
  'title',
  'revision',
};

/// Parsed defaults loaded from the shipped `lib/workflows/schema-v1.yaml`.
final Fields _schemaV1Defaults = (() {
  final doc = parseWorkflowYamlNode((
    name: 'schema-v1.yaml',
    bytes: bundledSchemaV1Bytes,
  )).toPlain();
  return Map<String, Object?>.unmodifiable(doc['defaults'] as Fields);
})();

List<String> _schemaDefaultStringList(String key) =>
    List<String>.unmodifiable((_schemaV1Defaults[key] as List).cast<String>());

const Set<String> _workflowTopLevelKeys = {
  'schema',
  'type',
  'id',
  'modules',
  'formatVersion',
  'summaryMaxScalarLength',
  'summaryFieldName',
  'fieldOrder',
  'cliChannel',
  'bootstrapChannel',
  'terminalApprovalProvider',
  'createAction',
  'editAction',
  'editSectionField',
  'importAction',
  'lockExtraFields',
  'titleLockKey',
  'identityLockKey',
  'identityLockFields',
  'roles',
  'readCommands',
  'evidenceFields',
  'providers',
  'skills',
  'levels',
  'triageTriggers',
  'designProfiles',
  'ratingScales',
  'reviewers',
  'raiseRules',
  'reviewCycles',
  'kinds',
  'steps',
  'gates',
  'transitions',
  'loops',
};

const Set<String> _kindKeys = {
  'id',
  'prefix',
  'root',
  'children',
  'directory',
  'createFormat',
  'formats',
};

const Set<String> _formatKeys = {
  'id',
  'format',
  'initial',
  'bootstrapInitials',
  'canHaveChildrenIn',
  'hasOwner',
  'allowsAssignee',
  'allowsDepends',
  'allowsDependencyTarget',
  'allowsDesignRefs',
  'descriptionSection',
  'lockedSections',
  'designProfile',
  'ratingField',
  'testLock',
  'acceptanceMinimum',
  'minWork',
  'maxWork',
  'generatedChildKind',
  'generatedChildFormat',
  'fields',
  'sections',
  'import',
  'editRules',
  'readSteps',
};

const Set<String> _testLockKeys = {
  'directory',
  'marker',
  'maxFiles',
  'maxFileBytes',
  'maxTotalBytes',
  'excludeLockedFromSize',
};

const Set<String> _stepKeys = {
  'id',
  'formatRef',
  'status',
  'terminal',
  'role',
  'skill',
  'selection',
  'choices',
  'cycle',
  'roundLimit',
  'release',
  'triggers',
};

const Set<String> _transitionKeys = {
  'id',
  'command',
  'actor',
  'edges',
  'guards',
  'requiredFields',
  'optionalFields',
  'bootstrapExtraFields',
  'lockEffect',
  'verdictRole',
  'writesSections',
  'adviceSection',
  'setsBlocked',
  'recordsAuthorship',
  'grantsChildren',
  'suggest',
  'successNote',
  'approvals',
  'approvalPurpose',
  'triggers',
};

const Set<String> _edgeKeys = {
  'id',
  'from',
  'to',
  'restoreBeforeBlock',
  'gates',
  'loop',
};

const Set<String> _gateKeys = {'id', 'checks'};
const Set<String> _checkRefKeys = {'id', 'name', 'params'};
const Set<String> _guardKeys = {'id', 'name', 'params'};
const Set<String> _approvalBindingKeys = {'id', 'provider'};
const Set<String> _loopKeys = {'id', 'limit'};
const Set<String> _providerKeys = {'id'};
const Set<String> _skillKeys = {
  'id',
  'version',
  'directory',
  'sha256',
  'companions',
};
const Set<String> _skillCompanionKeys = {'name', 'sha256'};
const Set<String> _triggerKeys = {'id', 'on', 'actions'};
const Set<String> _actionBindingKeys = {'id', 'name', 'params', 'outputs'};
const Set<String> _outputsKeys = {'sections', 'evidence'};
const Set<String> _customFieldKeys = {'id', 'type', 'required', 'ratingScale'};
const Set<String> _levelKeys = {'id', 'rank'};
const Set<String> _triageTriggerKeys = {'id', 'minimum'};
const Set<String> _designProfileKeys = {
  'id',
  'triageBlock',
  'lightTier',
  'fullTier',
  'hitAnswers',
  'clearAnswers',
  'lightBlocks',
  'fullBlocks',
};
const Set<String> _ratingScaleKeys = {'id', 'values'};
const Set<String> _ratingOptionKeys = {'id', 'level'};
const Set<String> _sectionKeys = {
  'id',
  'name',
  'shape',
  'role',
  'requiredLabels',
  'ratingScale',
  'defaultText',
};
const Set<String> _evidenceFieldKeys = {
  'id',
  'kind',
  'constantValue',
  'cliOption',
  'placeholder',
};
const Set<String> _readCommandKeys = {
  'id',
  'command',
  'step',
  'options',
  'actorRole',
};
const Set<String> _reviewerKeys = {'id', 'skill', 'attachments'};
const Set<String> _reviewCycleKeys = {'rounds', 'legacyRounds'};
const Set<String> _reviewerAttachmentKeys = {'id', 'step', 'when', 'rank'};
const Set<String> _stepChoiceKeys = {'id'};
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
const Set<String> _importKeys = {'steps', 'actor', 'requiredFields'};
const Set<String> _editRuleKeys = {
  'id',
  'steps',
  'actor',
  'sections',
  'allowAnySection',
  'allowDesignBlock',
  'allowSummary',
};
const Set<String> _readStepKeys = {'id', 'step', 'steps'};

const Map<ModuleScope, Set<String>> coreKeysByScope = {
  ModuleScope.workflow: _workflowTopLevelKeys,
  ModuleScope.kind: _kindKeys,
  ModuleScope.format: _formatKeys,
  ModuleScope.section: _sectionKeys,
  ModuleScope.step: _stepKeys,
  ModuleScope.transition: _transitionKeys,
};

/// Copies [source] bytes defensively so caller mutations cannot affect loading.
WorkflowSource copyWorkflowSource(WorkflowSource source) =>
    (name: source.name, bytes: Uint8List.fromList(source.bytes));

/// Parses and compiles a complete workflow YAML document into a [Workflow] and
/// validated [CheckRegistry].
({Workflow workflow, CheckRegistry registry}) compileWorkflowNode(
  YamlMapNode root, {
  List<WorkflowHandler> handlers = const [],
  List<HandlerSpec> extraHandlers = const [],
  Map<String, List<int>> resources = const {},
  List<WorkflowModule> modules = const [],
  List<String> defaultSelection = const [],
  CheckRegistry? baseRegistry,
}) {
  final selectedModules = resolveModuleSelection(
    baseDocument: root,
    catalog: modules,
    defaultSelection: defaultSelection,
  );
  final effectiveBaseRegistry =
      baseRegistry ?? buildRegistryForModules(selectedModules);

  final compiler = _WorkflowCompiler(
    root,
    allowedSectionShapes: effectiveBaseRegistry.sectionShapes,
    knownChecks: effectiveBaseRegistry,
    selectedModules: selectedModules,
  );
  final parsed = compiler.compile();
  final resolvedSkills = resolveWorkflowSkills(parsed.workflow, resources);
  compiler.validateLocalBindings(
    resolvedSkills.workflow,
    parsed,
    effectiveBaseRegistry,
  );

  final allHandlers = <HandlerSpec>[
    for (final h in handlers) parseWorkflowHandlerSpec(h),
    ...extraHandlers,
  ];
  final registry = effectiveBaseRegistry.extendWithHandlers(allHandlers);

  compiler.validateHandlersAndContracts(
    resolvedSkills.workflow,
    parsed,
    registry,
  );
  registry.validateWorkflow(resolvedSkills.workflow);

  return (workflow: resolvedSkills.workflow, registry: registry);
}

/// Async variant of [compileWorkflowNode] that validates the workflow schema
/// and provider declarations first, invokes [resolveProviders] to validate
/// grants and describe external providers, then validates all handler bindings
/// and contracts against the unified [CheckRegistry].
Future<
  ({
    Workflow workflow,
    CheckRegistry registry,
    List<String> referencedResourcePaths,
  })
>
compileWorkflowNodeAsync(
  YamlMapNode root, {
  List<WorkflowHandler> handlers = const [],
  Map<String, List<int>> resources = const {},
  List<({String name, String sha256})> policySources = const [],
  List<WorkflowModule> modules = const [],
  List<String> defaultSelection = const [],
  required Future<List<HandlerSpec>> Function(List<String> providers)
  resolveProviders,
  CheckRegistry? baseRegistry,
}) async {
  final selectedModules = resolveModuleSelection(
    baseDocument: root,
    catalog: modules,
    defaultSelection: defaultSelection,
  );
  final effectiveBaseRegistry =
      baseRegistry ?? buildRegistryForModules(selectedModules);

  final compiler = _WorkflowCompiler(
    root,
    policySources: policySources,
    allowedSectionShapes: effectiveBaseRegistry.sectionShapes,
    knownChecks: effectiveBaseRegistry,
    selectedModules: selectedModules,
  );
  final parsed = compiler.compile();
  final resolvedSkills = resolveWorkflowSkills(parsed.workflow, resources);
  compiler.validateLocalBindings(
    resolvedSkills.workflow,
    parsed,
    effectiveBaseRegistry,
  );

  final localHandlers = <HandlerSpec>[
    for (final h in handlers) parseWorkflowHandlerSpec(h),
  ];
  final pluginHandlers = await resolveProviders(
    resolvedSkills.workflow.providers,
  );
  final registry = effectiveBaseRegistry.extendWithHandlers([
    ...localHandlers,
    ...pluginHandlers,
  ]);

  compiler.validateHandlersAndContracts(
    resolvedSkills.workflow,
    parsed,
    registry,
  );
  registry.validateWorkflow(resolvedSkills.workflow);

  return (
    workflow: resolvedSkills.workflow,
    registry: registry,
    referencedResourcePaths: resolvedSkills.referencedResourcePaths,
  );
}

/// Compiles a workflow node and validates its schema and skill resources
/// without resolving external providers or validating live handler bindings.
/// Used by `dandori setup`.
({Workflow workflow, List<String> referencedResourcePaths})
compileWorkflowNodeForSetup(
  YamlMapNode root, {
  Map<String, List<int>> resources = const {},
  List<({String name, String sha256})> policySources = const [],
  List<WorkflowModule> modules = const [],
  List<String> defaultSelection = const [],
}) {
  final selectedModules = resolveModuleSelection(
    baseDocument: root,
    catalog: modules,
    defaultSelection: defaultSelection,
  );
  final effectiveBaseRegistry = buildRegistryForModules(selectedModules);
  final compiler = _WorkflowCompiler(
    root,
    policySources: policySources,
    allowedSectionShapes: effectiveBaseRegistry.sectionShapes,
    knownChecks: effectiveBaseRegistry,
    selectedModules: selectedModules,
  );
  final parsed = compiler.compile();
  final resolvedSkills = resolveWorkflowSkills(parsed.workflow, resources);
  compiler.validateLocalBindings(
    resolvedSkills.workflow,
    parsed,
    effectiveBaseRegistry,
  );
  return resolvedSkills;
}

HandlerSpec parseWorkflowHandlerSpec(WorkflowHandler handler) {
  if (handler.name.trim().isEmpty) {
    throw const FormatException('Workflow handler name must be nonblank.');
  }
  if (handler.kind != 'check' && handler.kind != 'action') {
    throw FormatException(
      'Workflow handler "${handler.name}" has invalid kind "${handler.kind}"; expected "check" or "action".',
    );
  }
  final params = parseParamContract(
    handler.params,
    location: 'handler:${handler.name}',
  );
  final outputs = parseOutputsContract(
    handler.outputs,
    kind: handler.kind,
    location: 'handler:${handler.name}',
  );
  return HandlerSpec(
    name: handler.name,
    kind: handler.kind,
    params: params,
    outputSections: outputs.sections,
    outputEvidence: outputs.evidence,
    isExternal: false,
    invoke: handler.invoke,
  );
}

Map<String, ParamSpec> parseParamContract(
  Fields raw, {
  required String location,
}) {
  final result = <String, ParamSpec>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    final val = entry.value;
    if (val is! Map<String, Object?>) {
      throw FormatException(
        '$location: Parameter schema for "$key" must be a map.',
      );
    }
    for (final prop in val.keys) {
      if (prop != 'type' && prop != 'required') {
        throw FormatException(
          '$location: Unknown property "$prop" in parameter schema "$key".',
        );
      }
    }
    final type = val['type'];
    if (type is! String ||
        (type != 'string' && type != 'integer' && type != 'boolean')) {
      throw FormatException(
        '$location: Parameter "$key" has unsupported type "$type".',
      );
    }
    final req = val['required'];
    if (req is! bool) {
      throw FormatException(
        '$location: Parameter "$key" must declare a boolean "required" flag.',
      );
    }
    result[key] = ParamSpec(type: type, required: req);
  }
  return Map<String, ParamSpec>.unmodifiable(result);
}

({List<String> sections, List<String> evidence}) parseOutputsContract(
  Fields raw, {
  required String kind,
  required String location,
}) {
  if (raw.isEmpty) {
    return (sections: const [], evidence: const []);
  }
  if (kind == 'check') {
    throw FormatException('$location: Check handlers cannot declare outputs.');
  }
  for (final key in raw.keys) {
    if (key != 'sections' && key != 'evidence') {
      throw FormatException('$location: Unknown output contract key "$key".');
    }
  }
  final sections = <String>[];
  final rawSections = raw['sections'];
  if (rawSections != null) {
    if (rawSections is! List) {
      throw FormatException('$location: outputs.sections must be a list.');
    }
    for (final s in rawSections) {
      if (s is! String || s.isEmpty) {
        throw FormatException(
          '$location: outputs.sections entries must be nonblank strings.',
        );
      }
      sections.add(s);
    }
  }
  final evidence = <String>[];
  final rawEvidence = raw['evidence'];
  if (rawEvidence != null) {
    if (rawEvidence is! List) {
      throw FormatException('$location: outputs.evidence must be a list.');
    }
    for (final e in rawEvidence) {
      if (e is! String || e.isEmpty) {
        throw FormatException(
          '$location: outputs.evidence entries must be nonblank strings.',
        );
      }
      evidence.add(e);
    }
  }
  return (
    sections: List<String>.unmodifiable(sections),
    evidence: List<String>.unmodifiable(evidence),
  );
}

class ConfiguredWorkflowRunner implements ConfiguredWorkflow {
  ConfiguredWorkflowRunner({
    required this.codec,
    required this.registry,
    this.comparison,
    this.initialSourceDigests,
    this.rereadSources,
    this.warnings = const [],
  }) : engine = DandoriEngine(
         codec: codec,
         registry: registry,
         comparison: comparison,
         initialSourceDigests: initialSourceDigests,
         rereadSources: rereadSources,
         warnings: warnings,
       );

  @override
  final DocumentCodec codec;
  final CheckRegistry registry;
  final ComparisonSource? comparison;
  final DandoriEngine engine;
  final List<({String name, String digest})>? initialSourceDigests;
  final Future<List<WorkflowSource>> Function()? rereadSources;
  final List<Fields> warnings;

  @override
  Future<Result> run(
    List<String> arguments, {
    required Store store,
    required DateTime Function() now,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
  }) => engine.run(
    arguments,
    store: store,
    now: now,
    terminal: terminal,
    readText: readText,
  );
}

class _ParsedFormat {
  _ParsedFormat({
    required this.id,
    required this.kindId,
    required this.formatNumber,
    required this.node,
    required this.initialStepId,
    required this.bootstrapInitialStepIds,
    required this.canHaveChildrenStepIds,
    required this.hasOwner,
    required this.allowsAssignee,
    required this.allowsDepends,
    required this.allowsDependencyTarget,
    required this.allowsDesignRefs,
    required this.descriptionSectionId,
    required this.lockedSectionIds,
    required this.designProfileId,
    required this.ratingFieldId,
    required this.testLock,
    required this.acceptanceMinimum,
    required this.minWork,
    required this.maxWork,
    required this.generatedChildKind,
    required this.generatedChildFormat,
    required this.customFields,
    required this.sections,
    required this.sectionById,
    required this.importSpec,
    required this.editRules,
    required this.readSteps,
  });

  final String id;
  final String kindId;
  final int formatNumber;
  final YamlMapNode node;
  final String initialStepId;
  final List<String> bootstrapInitialStepIds;
  final List<String> canHaveChildrenStepIds;
  final bool hasOwner;
  final bool allowsAssignee;
  final bool allowsDepends;
  final bool allowsDependencyTarget;
  final bool allowsDesignRefs;
  final String? descriptionSectionId;
  final List<String> lockedSectionIds;
  final String? designProfileId;
  final String? ratingFieldId;
  final TestLockSpec? testLock;
  final String? acceptanceMinimum;
  final int? minWork;
  final int? maxWork;
  final String? generatedChildKind;
  final int? generatedChildFormat;
  final List<CustomFieldSpec> customFields;
  final List<SectionSpec> sections;
  final Map<String, SectionSpec> sectionById;
  final ({List<String> stepIds, ActorRole actor, List<String> requiredFields})?
  importSpec;
  final List<
    ({
      String id,
      List<String> stepIds,
      ActorRole actor,
      List<String>? sectionIds,
      bool allowAnySection,
      bool allowDesignBlock,
      bool allowSummary,
    })
  >
  editRules;
  final List<({String id, String stepName, List<String> stepIds})> readSteps;
}

class _ParsedKind {
  _ParsedKind({
    required this.id,
    required this.prefix,
    required this.isRoot,
    required this.children,
    required this.directory,
    required this.createFormat,
    required this.formats,
    required this.node,
  });

  final String id;
  final String prefix;
  final bool isRoot;
  final List<String> children;
  final String? directory;
  final int createFormat;
  final List<_ParsedFormat> formats;
  final YamlMapNode node;
}

class _ParsedStep {
  _ParsedStep({
    required this.spec,
    required this.node,
    required this.triggerNodes,
  });

  StepSpec spec;
  final YamlMapNode node;
  final List<YamlMapNode> triggerNodes;
}

class _ParsedTransition {
  _ParsedTransition({
    required this.id,
    required this.command,
    required this.actor,
    required this.formatRef,
    required this.spec,
    required this.node,
    required this.edgeNodes,
    required this.guardNodes,
    required this.triggerNodes,
    required this.writesSectionIds,
  });

  final String id;
  final String command;
  final ActorRole actor;
  final String formatRef;
  final TransitionSpec spec;
  final YamlMapNode node;
  final List<YamlMapNode> edgeNodes;
  final List<YamlMapNode> guardNodes;
  final List<YamlMapNode> triggerNodes;
  final Set<String> writesSectionIds;
}

class _CompiledIntermediate {
  _CompiledIntermediate({
    required this.workflow,
    required this.formatsById,
    required this.stepsById,
    required this.gateNodesById,
    required this.transitions,
  });

  final Workflow workflow;
  final Map<String, _ParsedFormat> formatsById;
  final Map<String, _ParsedStep> stepsById;
  final Map<String, YamlMapNode> gateNodesById;
  final List<_ParsedTransition> transitions;
}

class _WorkflowCompiler {
  _WorkflowCompiler(
    this.root, {
    this.policySources = const [],
    this.allowedSectionShapes = coreSectionShapes,
    this.knownChecks,
    this.selectedModules = const [],
  });

  final YamlMapNode root;
  final List<({String name, String sha256})> policySources;
  final Set<String> allowedSectionShapes;
  final CheckRegistry? knownChecks;
  final List<WorkflowModule> selectedModules;

  Never _fail(YamlNode node, String message) {
    throw FormatException('${node.location}: $message');
  }

  Never _failAt(String sourceName, int line, String message) {
    throw FormatException('$sourceName:$line: $message');
  }

  void _checkClosedKeys(YamlMapNode map, Set<String> allowed, String context) {
    for (final key in map.entries.keys) {
      if (!allowed.contains(key)) {
        _failAt(
          map.sourceName,
          map.lineOf(key),
          'Unknown key "$key" in $context.',
        );
      }
    }
  }

  String _reqString(YamlMapNode map, String key, {bool nonEmpty = true}) {
    final node = map[key];
    if (node == null) {
      _fail(map, 'Missing required string field "$key".');
    }
    if (node is! YamlScalarNode || node.value is! String) {
      _fail(node, 'Field "$key" must be a string.');
    }
    final value = node.value as String;
    if (nonEmpty && value.trim().isEmpty) {
      _fail(node, 'Field "$key" must be nonblank.');
    }
    return value;
  }

  String? _optString(YamlMapNode map, String key, {bool nonEmpty = true}) {
    final node = map[key];
    if (node == null) return null;
    if (node is! YamlScalarNode || node.value is! String) {
      _fail(node, 'Field "$key" must be a string.');
    }
    final value = node.value as String;
    if (nonEmpty && value.trim().isEmpty) {
      _fail(node, 'Field "$key" must be nonblank.');
    }
    return value;
  }

  String _reqId(YamlMapNode map, String key, String context) {
    final node = map[key];
    if (node == null) {
      _fail(map, 'Missing required ID "$key" in $context.');
    }
    if (node is! YamlScalarNode || node.value is! String) {
      _fail(node, 'Field "$key" in $context must be a string ID.');
    }
    final id = node.value as String;
    if (!validWorkflowIdPattern.hasMatch(id)) {
      _fail(
        node,
        'Invalid ID "$id" in $context; expected lowercase ASCII words and digits separated by hyphens, starting with a letter.',
      );
    }
    return id;
  }

  int _reqInt(YamlMapNode map, String key) {
    final node = map[key];
    if (node == null) {
      _fail(map, 'Missing required integer field "$key".');
    }
    if (node is! YamlScalarNode || node.value is! int) {
      _fail(node, 'Field "$key" must be an integer.');
    }
    return node.value as int;
  }

  int? _optInt(YamlMapNode map, String key) {
    final node = map[key];
    if (node == null) return null;
    if (node is! YamlScalarNode || node.value is! int) {
      _fail(node, 'Field "$key" must be an integer.');
    }
    return node.value as int;
  }

  bool _reqBool(YamlMapNode map, String key) {
    final node = map[key];
    if (node == null) {
      _fail(map, 'Missing required boolean field "$key".');
    }
    if (node is! YamlScalarNode || node.value is! bool) {
      _fail(node, 'Field "$key" must be a boolean.');
    }
    return node.value as bool;
  }

  bool _optBool(YamlMapNode map, String key, bool fallback) {
    final node = map[key];
    if (node == null) return fallback;
    if (node is! YamlScalarNode || node.value is! bool) {
      _fail(node, 'Field "$key" must be a boolean.');
    }
    return node.value as bool;
  }

  YamlListNode _reqList(YamlMapNode map, String key) {
    final node = map[key];
    if (node == null) {
      _fail(map, 'Missing required list field "$key".');
    }
    if (node is! YamlListNode) {
      _fail(node, 'Field "$key" must be a list.');
    }
    return node;
  }

  YamlListNode? _optList(YamlMapNode map, String key) {
    final node = map[key];
    if (node == null) return null;
    if (node is! YamlListNode) {
      _fail(node, 'Field "$key" must be a list.');
    }
    return node;
  }

  YamlMapNode _asMap(YamlNode node, String context) {
    if (node is! YamlMapNode) {
      _fail(node, 'Expected a mapping for $context.');
    }
    return node;
  }

  List<String> _stringList(
    YamlListNode list,
    String context, {
    bool unique = false,
  }) {
    final out = <String>[];
    final seen = <String>{};
    for (final item in list.items) {
      if (item is! YamlScalarNode || item.value is! String) {
        _fail(item, 'Entries of $context must be strings.');
      }
      final val = item.value as String;
      if (val.trim().isEmpty) {
        _fail(item, 'Entries of $context must be nonblank strings.');
      }
      if (unique && !seen.add(val)) {
        _fail(item, 'Duplicate entry "$val" in $context.');
      }
      out.add(val);
    }
    return out;
  }

  Map<String, Object?> _optParams(YamlMapNode map, String context) {
    final node = map['params'];
    if (node == null) return const {};
    if (node is! YamlMapNode) {
      _fail(node, 'Field "params" in $context must be a mapping.');
    }
    final params = <String, Object?>{};
    for (final entry in node.entries.entries) {
      final valNode = entry.value;
      if (valNode is! YamlScalarNode) {
        _fail(
          valNode,
          'Parameter "${entry.key}" in $context must be a scalar (string, integer, or boolean).',
        );
      }
      final val = valNode.value;
      if (val is! String && val is! int && val is! bool) {
        _fail(
          valNode,
          'Parameter "${entry.key}" in $context must be string, integer, or boolean.',
        );
      }
      params[entry.key] = val;
    }
    return Map<String, Object?>.unmodifiable(params);
  }

  ActorRole _parseActor(YamlMapNode map, String key) {
    final node = map[key];
    final raw = _reqString(map, key);
    return switch (raw) {
      'author' => ActorRole.author,
      'creator' => ActorRole.creator,
      'reviewer' => ActorRole.reviewer,
      'owner' => ActorRole.owner,
      'assignee' => ActorRole.assignee,
      'authorOrOwner' => ActorRole.authorOrOwner,
      'directPerson' => ActorRole.directPerson,
      _ => _fail(node!, 'Unknown actor role "$raw".'),
    };
  }

  ({SectionShape shape, String shapeId}) _parseShape(
    YamlMapNode map,
    String key,
  ) {
    final node = map[key];
    final raw = _reqString(map, key);
    if (!allowedSectionShapes.contains(raw)) {
      _fail(
        node!,
        '[modules.unknown_shape] Unknown section shape "$raw" at "$key".',
      );
    }
    final shape = switch (raw) {
      'prose' => SectionShape.prose,
      'designBlocks' => SectionShape.designBlocks,
      'bulletList' => SectionShape.bulletList,
      'ratedBulletList' => SectionShape.ratedBulletList,
      'openQuestions' => SectionShape.openQuestions,
      'labeledFields' => SectionShape.labeledFields,
      'triageChecklist' => SectionShape.triageChecklist,
      'designDetail' => SectionShape.designDetail,
      _ => SectionShape.prose,
    };
    return (shape: shape, shapeId: raw);
  }

  LockEffect _parseLockEffect(YamlMapNode map) {
    final node = map['lockEffect'];
    if (node == null) return LockEffect.none;
    final raw = _reqString(map, 'lockEffect');
    return switch (raw) {
      'none' => LockEffect.none,
      'computeAndSet' => LockEffect.computeAndSet,
      'clear' => LockEffect.clear,
      'retain' => LockEffect.retain,
      _ => _fail(node, 'Unknown lockEffect "$raw".'),
    };
  }

  VerdictRole? _parseVerdictRole(YamlMapNode map) {
    final node = map['verdictRole'];
    if (node == null) return null;
    final raw = _reqString(map, 'verdictRole');
    return switch (raw) {
      'pass' => VerdictRole.pass,
      'request' => VerdictRole.request,
      _ => _fail(node, 'Unknown verdictRole "$raw".'),
    };
  }

  EvidenceKind _parseEvidenceKind(YamlMapNode map) {
    final node = map['kind'];
    final raw = _reqString(map, 'kind');
    return switch (raw) {
      'nonblankText' => EvidenceKind.nonblankText,
      'passPosition' => EvidenceKind.passPosition,
      'locksMap' => EvidenceKind.locksMap,
      'constantString' => EvidenceKind.constantString,
      'orderedSectionList' => EvidenceKind.orderedSectionList,
      'editSectionTarget' => EvidenceKind.editSectionTarget,
      'structuredJson' => EvidenceKind.structuredJson,
      _ => _fail(node!, 'Unknown evidence kind "$raw".'),
    };
  }

  CustomFieldType _parseCustomFieldType(YamlMapNode map) {
    final node = map['type'];
    final raw = _reqString(map, 'type');
    return switch (raw) {
      'string' => CustomFieldType.string,
      'integer' => CustomFieldType.integer,
      'boolean' => CustomFieldType.boolean,
      _ => _fail(node!, 'Unknown custom field type "$raw".'),
    };
  }

  StepRole? _parseStepRole(YamlMapNode map) {
    final node = map['role'];
    if (node == null) return null;
    final raw = _reqString(map, 'role');
    return switch (raw) {
      'active' => StepRole.active,
      'blocked' => StepRole.blocked,
      'done' => StepRole.done,
      'dropped' => StepRole.dropped,
      _ => _fail(node, 'Unknown step role "$raw".'),
    };
  }

  List<({TriggerSpec spec, YamlMapNode node})> _parseTriggers(
    YamlMapNode ownerMap, {
    required Set<TriggerPhase> allowedPhases,
    required String context,
  }) {
    final listNode = _optList(ownerMap, 'triggers');
    if (listNode == null) return const [];
    final out = <({TriggerSpec spec, YamlMapNode node})>[];
    final seenIds = <String>{};
    for (final item in listNode.items) {
      final map = _asMap(item, '$context.triggers');
      _checkClosedKeys(map, _triggerKeys, '$context trigger');
      final id = _reqId(map, 'id', '$context trigger');
      if (!seenIds.add(id)) {
        _fail(map, 'Duplicate trigger ID "$id" in $context.');
      }
      final onNode = map['on'];
      final onRaw = _reqString(map, 'on');
      final phase = switch (onRaw) {
        'enter' => TriggerPhase.enter,
        'leave' => TriggerPhase.leave,
        'transition' => TriggerPhase.transition,
        _ => _fail(onNode!, 'Unsupported trigger phase "$onRaw" in $context.'),
      };
      if (!allowedPhases.contains(phase)) {
        _fail(onNode!, 'Trigger phase "$onRaw" is not allowed on $context.');
      }
      final actionsNode = _reqList(map, 'actions');
      if (actionsNode.items.isEmpty) {
        _fail(actionsNode, 'Trigger "$id" must declare at least one action.');
      }
      final bindings = <ActionBindingSpec>[];
      final seenActionIds = <String>{};
      for (final actionItem in actionsNode.items) {
        final amap = _asMap(actionItem, 'trigger "$id" action');
        _checkClosedKeys(amap, _actionBindingKeys, 'trigger "$id" action');
        final aid = _reqId(amap, 'id', 'trigger "$id" action');
        if (!seenActionIds.add(aid)) {
          _fail(amap, 'Duplicate action binding ID "$aid" in trigger "$id".');
        }
        final nameNode = amap['name'];
        final aname = _reqString(amap, 'name');
        if (aname.startsWith('!')) {
          _fail(nameNode!, 'Action binding "$aid" cannot negate "$aname".');
        }
        final params = _optParams(amap, 'action "$aid"');
        var outSections = const <String>[];
        var outEvidence = const <String>[];
        final outputsNode = amap['outputs'];
        if (outputsNode != null) {
          final omap = _asMap(outputsNode, 'action "$aid" outputs');
          _checkClosedKeys(omap, _outputsKeys, 'action "$aid" outputs');
          final secList = _optList(omap, 'sections');
          if (secList != null) {
            outSections = List<String>.unmodifiable(
              _stringList(
                secList,
                'action "$aid" outputs.sections',
                unique: true,
              ),
            );
          }
          final evList = _optList(omap, 'evidence');
          if (evList != null) {
            outEvidence = List<String>.unmodifiable(
              _stringList(
                evList,
                'action "$aid" outputs.evidence',
                unique: true,
              ),
            );
          }
        }
        bindings.add(
          ActionBindingSpec(
            id: aid,
            name: aname,
            params: params,
            outputs: ActionOutputsSpec(
              sections: outSections,
              evidence: outEvidence,
            ),
          ),
        );
      }
      out.add((
        spec: TriggerSpec(
          id: id,
          on: phase,
          actions: List<ActionBindingSpec>.unmodifiable(bindings),
        ),
        node: map,
      ));
    }
    return out;
  }

  late final Map<ModuleScope, Map<String, ModuleFragmentBinding>>
  _fragmentsByScope = buildModuleFragmentIndex(
    selectedModules,
    coreKeysByScope: coreKeysByScope,
    locationPrefix: '${root.sourceName}:${root.line}',
  );
  final Map<String, Map<String, Map<String, Object?>>> _scopedExtensions = {};
  final List<
    ({
      ModuleFragmentBinding binding,
      String definitionPath,
      String location,
      Object? value,
    })
  >
  _pendingFragmentValidations = [];

  bool _isPlainModuleData(Object? value) {
    if (value == null || value is bool || value is String) return true;
    if (value is num) return value.isFinite;
    if (value is List) return value.every(_isPlainModuleData);
    if (value is Set) return value.every(_isPlainModuleData);
    if (value is Map) {
      return value.entries.every(
        (e) => e.key is String && _isPlainModuleData(e.value),
      );
    }
    return false;
  }

  void _validateFragmentFields(
    YamlMapNode node,
    Map<String, ModuleField> fields,
    String path,
  ) {
    for (final childKey in node.entries.keys) {
      if (!fields.containsKey(childKey)) {
        _failAt(
          node.sourceName,
          node.lineOf(childKey),
          '[modules.unknown_field] Unknown key "$childKey" in "$path".',
        );
      }
    }
    for (final fEntry in fields.entries) {
      final childKey = fEntry.key;
      final fieldSpec = fEntry.value;
      final childNode = node[childKey];
      if (childNode == null) {
        if (fieldSpec.required) {
          _fail(
            node,
            '[modules.missing_field] Missing required key "$childKey" in "$path".',
          );
        }
        continue;
      }
      if (childNode is! YamlScalarNode ||
          childNode.value.runtimeType != fieldSpec.type) {
        _fail(
          childNode,
          '[modules.type] Field "$childKey" in "$path" must be ${fieldSpec.type}.',
        );
      }
    }
  }

  void _compileScopeFragments({
    required ModuleScope scope,
    required YamlMapNode map,
    required String definitionPath,
    required Set<String> coreKeys,
    required String context,
  }) {
    final scopeFragments =
        _fragmentsByScope[scope] ?? const <String, ModuleFragmentBinding>{};
    final allowedKeys = {...coreKeys, ...scopeFragments.keys};
    for (final key in map.entries.keys) {
      if (!allowedKeys.contains(key)) {
        _failAt(
          map.sourceName,
          map.lineOf(key),
          '[modules.unknown_field] Unknown key "$key" in $context.',
        );
      }
    }
    for (final entry in scopeFragments.entries) {
      final key = entry.key;
      final binding = entry.value;
      final node = map[key];
      if (node == null && !binding.invokeWhenAbsent) continue;
      final fullPath = definitionPath.isEmpty ? key : '$definitionPath.$key';
      final location = node?.location ?? '${map.sourceName}:${map.line}';
      if (node != null && binding.fragment.fields.isNotEmpty) {
        if (node is! YamlMapNode) {
          _fail(node, '[modules.type] Field "$fullPath" must be a mapping.');
        }
        _validateFragmentFields(node, binding.fragment.fields, fullPath);
      } else if (node != null && binding.fragment.entryFields.isNotEmpty) {
        if (node is! YamlMapNode) {
          _fail(node, '[modules.type] Field "$fullPath" must be a mapping.');
        }
        for (final entry in node.entries.entries) {
          final entryPath = '$fullPath.${entry.key}';
          final entryNode = entry.value;
          if (entryNode is! YamlMapNode) {
            _fail(
              entryNode,
              '[modules.type] Field "$entryPath" must be a mapping.',
            );
          }
          _validateFragmentFields(
            entryNode,
            binding.fragment.entryFields,
            entryPath,
          );
        }
      }
      final schemaNode = ModuleSchemaNode(
        value: node?.toPlain(),
        location: location,
        path: fullPath,
        sourceName: node?.sourceName ?? map.sourceName,
        line: node?.line ?? map.line,
      );
      final Object? decoded;
      try {
        decoded = binding.fragment.decode(schemaNode);
      } catch (error) {
        final msg = error is FormatException ? error.message : '$error';
        throw FormatException(
          '$location: module "${binding.moduleId}" field "$fullPath": $msg',
        );
      }
      if (decoded is Diagnostic) {
        final diagLoc = decoded.location == location
            ? location
            : '$location (${decoded.location})';
        final diagField = (decoded.field == null || decoded.field == key)
            ? 'field "$fullPath"'
            : 'field "$fullPath" (${decoded.field})';
        throw FormatException(
          '[${decoded.rule}] $diagLoc: module "${binding.moduleId}" $diagField: ${decoded.reason} Repair: ${decoded.repair}',
        );
      }
      if (decoded != null) {
        if (!_isPlainModuleData(decoded)) {
          throw FormatException(
            '[modules.invalid_value] $location: module "${binding.moduleId}" field "$fullPath": Decoder must return plain JSON-like data, got ${decoded.runtimeType}.',
          );
        }
        final frozen = freezeModuleValue(decoded);
        _scopedExtensions
                .putIfAbsent(binding.moduleId, () => {})
                .putIfAbsent(key, () => {})[definitionPath] =
            frozen;
        if (binding.fragment.validate != null) {
          _pendingFragmentValidations.add((
            binding: binding,
            definitionPath: definitionPath,
            location: location,
            value: frozen,
          ));
        }
      }
    }
  }

  _CompiledIntermediate compile() {
    _compileScopeFragments(
      scope: ModuleScope.workflow,
      map: root,
      definitionPath: '',
      coreKeys: _workflowTopLevelKeys,
      context: 'workflow document',
    );

    final schemaNode = root['schema'];
    final schema = _reqInt(root, 'schema');
    if (schema != 1) {
      _fail(
        schemaNode!,
        'Unsupported workflow schema version $schema; expected 1.',
      );
    }

    final typeNode = root['type'];
    final type = _reqString(root, 'type');
    if (type != 'workflow') {
      _fail(typeNode!, 'Expected document type "workflow", got "$type".');
    }

    final workflowId = _reqId(root, 'id', 'workflow');
    final formatVersion =
        _optInt(root, 'formatVersion') ??
        (_schemaV1Defaults['formatVersion'] as int);
    if (formatVersion < 1) {
      _fail(
        root['formatVersion']!,
        'formatVersion must be a positive integer.',
      );
    }
    final summaryMaxScalarLength =
        _optInt(root, 'summaryMaxScalarLength') ??
        (_schemaV1Defaults['summaryMaxScalarLength'] as int);
    if (summaryMaxScalarLength < 1) {
      _fail(
        root['summaryMaxScalarLength']!,
        'summaryMaxScalarLength must be positive.',
      );
    }
    final summaryFieldName =
        _optString(root, 'summaryFieldName') ??
        (_schemaV1Defaults['summaryFieldName'] as String);
    final fieldOrderNode = _optList(root, 'fieldOrder');
    final fieldOrder = fieldOrderNode == null
        ? _schemaDefaultStringList('fieldOrder')
        : List<String>.unmodifiable(
            _stringList(fieldOrderNode, 'fieldOrder', unique: true),
          );
    final cliChannel =
        _optString(root, 'cliChannel') ??
        (_schemaV1Defaults['cliChannel'] as String);
    final bootstrapChannel =
        _optString(root, 'bootstrapChannel') ??
        (_schemaV1Defaults['bootstrapChannel'] as String);
    final terminalApprovalProvider =
        _optString(root, 'terminalApprovalProvider') ??
        (_schemaV1Defaults['terminalApprovalProvider'] as String);
    final createAction =
        _optString(root, 'createAction') ??
        (_schemaV1Defaults['createAction'] as String);
    final editAction =
        _optString(root, 'editAction') ??
        (_schemaV1Defaults['editAction'] as String);
    final editSectionField =
        _optString(root, 'editSectionField') ??
        (_schemaV1Defaults['editSectionField'] as String);
    final importAction =
        _optString(root, 'importAction') ??
        (_schemaV1Defaults['importAction'] as String);
    final seenSpecialActions = <String>{};
    for (final (fieldName, actionName) in [
      ('createAction', createAction),
      ('editAction', editAction),
      ('importAction', importAction),
    ]) {
      final node = root[fieldName] ?? root;
      if (CheckRegistry.reservedCommands.contains(actionName)) {
        _fail(
          node,
          'Workflow action "$actionName" collides with a built-in CLI command.',
        );
      }
      if (!seenSpecialActions.add(actionName)) {
        _fail(
          node,
          'Workflow special action "$actionName" is duplicated across create/edit/import.',
        );
      }
    }
    final lockExtraNode = _optList(root, 'lockExtraFields');
    final lockExtraFields = lockExtraNode == null
        ? _schemaDefaultStringList('lockExtraFields')
        : List<String>.unmodifiable(
            _stringList(lockExtraNode, 'lockExtraFields', unique: true),
          );
    final titleLockKey =
        _optString(root, 'titleLockKey') ??
        (_schemaV1Defaults['titleLockKey'] as String);
    final identityLockKey =
        _optString(root, 'identityLockKey') ??
        (_schemaV1Defaults['identityLockKey'] as String);
    final identityLockNode = _optList(root, 'identityLockFields');
    final identityLockFields = identityLockNode == null
        ? _schemaDefaultStringList('identityLockFields')
        : List<String>.unmodifiable(
            _stringList(identityLockNode, 'identityLockFields', unique: true),
          );

    // Parse declared workflow roles.
    final rolesNode = _optList(root, 'roles');
    final roles = rolesNode == null
        ? const <String>[]
        : List<String>.unmodifiable(
            _stringList(rolesNode, 'roles', unique: true),
          );
    for (final role in roles) {
      if (!validWorkflowIdPattern.hasMatch(role)) {
        _fail(rolesNode!, 'Invalid role ID "$role" in "roles".');
      }
    }
    final declaredRoles = roles.toSet();

    // Parse readCommands.
    final readCommands = <String, String>{};
    final readCommandOptions = <String, List<String>>{};
    final readCommandActorRoles = <String, String>{};
    final seenReadCmdIds = <String>{};
    final readCommandsNode = _optList(root, 'readCommands');
    if (readCommandsNode != null) {
      for (final item in readCommandsNode.items) {
        final map = _asMap(item, 'readCommands');
        _checkClosedKeys(map, _readCommandKeys, 'readCommand');
        final id = _reqId(map, 'id', 'readCommand');
        if (!seenReadCmdIds.add(id)) {
          _fail(map, 'Duplicate readCommand ID "$id".');
        }
        final command = _reqString(map, 'command');
        final step = _reqString(map, 'step');
        if (CheckRegistry.reservedCommands.contains(command) ||
            seenSpecialActions.contains(command)) {
          _fail(
            map['command'] ?? map,
            'Read command "$command" collides with a reserved or special command.',
          );
        }
        if (readCommands.containsKey(command)) {
          _fail(map, 'Duplicate readCommand "$command".');
        }
        if (knownChecks != null && knownChecks!.readStep(step) == null) {
          _fail(
            map['step'] ?? map,
            '[modules.unknown_read_step] readCommands entry "$id" references unknown read step "$step".',
          );
        }
        final actorRole = _optString(map, 'actorRole');
        if (actorRole != null) {
          if (!declaredRoles.contains(actorRole)) {
            _fail(
              map['actorRole'] ?? map,
              '[modules.unknown_role] readCommands entry "$id" references undeclared actorRole "$actorRole".',
            );
          }
          readCommandActorRoles[command] = actorRole;
        }
        readCommands[command] = step;
        final optsNode = _optList(map, 'options');
        if (optsNode != null) {
          readCommandOptions[command] = List<String>.unmodifiable(
            _stringList(optsNode, 'readCommand "$id" options', unique: true),
          );
        }
      }
    }

    // Parse evidenceFields.
    final evidenceFields = <String, EvidenceFieldSpec>{};
    final evNode = _optList(root, 'evidenceFields');
    if (evNode != null) {
      for (final item in evNode.items) {
        final map = _asMap(item, 'evidenceFields');
        _checkClosedKeys(map, _evidenceFieldKeys, 'evidenceField');
        final idNode = map['id'];
        final id = _reqString(map, 'id');
        if (!validEvidenceFieldIdPattern.hasMatch(id)) {
          _fail(
            idNode!,
            'Invalid ID "$id" in evidenceField; expected an ASCII identifier starting with a lowercase letter.',
          );
        }
        if (evidenceFields.containsKey(id)) {
          _fail(map, 'Duplicate evidenceField ID "$id".');
        }
        final kind = _parseEvidenceKind(map);
        final constantValue = _optString(map, 'constantValue');
        if (kind == EvidenceKind.constantString && constantValue == null) {
          _fail(
            map,
            'evidenceField "$id" of kind constantString requires constantValue.',
          );
        }
        final cliOption = _optString(map, 'cliOption');
        final placeholder = _optString(map, 'placeholder');
        evidenceFields[id] = EvidenceFieldSpec(
          kind: kind,
          constantValue: constantValue,
          cliOption: cliOption,
          placeholder: placeholder,
        );
      }
    }
    // Always ensure editSectionField exists in evidenceFields for edit replay
    // if not declared explicitly by minimal workflows (like chapter).
    evidenceFields.putIfAbsent(
      editSectionField,
      () => const EvidenceFieldSpec(kind: EvidenceKind.editSectionTarget),
    );

    // Parse providers.
    final providers = <String>[];
    final seenProviders = <String>{};
    final providersNode = _optList(root, 'providers');
    if (providersNode != null) {
      for (final item in providersNode.items) {
        final map = _asMap(item, 'providers');
        _checkClosedKeys(map, _providerKeys, 'provider');
        final id = _reqId(map, 'id', 'provider');
        if (!seenProviders.add(id)) {
          _fail(map, 'Duplicate provider ID "$id".');
        }
        providers.add(id);
      }
    }

    // Parse optional skills.
    final skills = <SkillSpec>[];
    final skillsById = <String, SkillSpec>{};
    final seenSkillLowerIds = <String>{};
    final skillsNode = _optList(root, 'skills');
    if (skillsNode != null) {
      for (final item in skillsNode.items) {
        final map = _asMap(item, 'skill');
        _checkClosedKeys(map, _skillKeys, 'skill');
        final id = _reqId(map, 'id', 'skill');
        if (skillsById.containsKey(id) ||
            !seenSkillLowerIds.add(id.toLowerCase())) {
          _fail(map, 'Duplicate or colliding skill ID "$id".');
        }
        final versionNode = map['version'];
        final version = _reqString(map, 'version');
        if (!exactSemverPattern.hasMatch(version)) {
          _fail(
            versionNode!,
            'Skill "$id" version "$version" must be an exact major.minor.patch string.',
          );
        }
        final dirNode = map['directory'];
        final directory = _reqString(map, 'directory');
        try {
          validateSkillDirectory(directory, id);
        } on FormatException catch (e) {
          _fail(dirNode!, e.message);
        }
        final shaNode = map['sha256'];
        final sha = _reqString(map, 'sha256');
        if (!digestHexPattern.hasMatch(sha)) {
          _fail(
            shaNode!,
            'Skill "$id" sha256 "$sha" must be 64 lowercase hex digits.',
          );
        }
        final companions = <String, String>{};
        final seenCompanionLowerNames = <String>{};
        final companionsNode = _optList(map, 'companions');
        if (companionsNode != null) {
          for (final compItem in companionsNode.items) {
            final compMap = _asMap(compItem, 'skill companion');
            _checkClosedKeys(compMap, _skillCompanionKeys, 'skill companion');
            final compNameNode = compMap['name'];
            final compName = _reqString(compMap, 'name');
            try {
              validateSkillCompanionName(compName, id);
            } on FormatException catch (e) {
              _fail(compNameNode!, e.message);
            }
            if (!seenCompanionLowerNames.add(compName.toLowerCase())) {
              _fail(
                compNameNode!,
                'Skill "$id" declares duplicate or case-colliding companion "$compName".',
              );
            }
            final compShaNode = compMap['sha256'];
            final compSha = _reqString(compMap, 'sha256');
            if (!digestHexPattern.hasMatch(compSha)) {
              _fail(
                compShaNode!,
                'Skill "$id" companion "$compName" sha256 "$compSha" must be 64 lowercase hex digits.',
              );
            }
            companions[compName] = compSha;
          }
        }
        final sourceLayer = dirNode!.sourceName;
        final resourcePath = resolveSkillResourcePath(sourceLayer, directory);
        final spec = SkillSpec(
          id: id,
          version: version,
          directory: directory,
          sha256: sha,
          companions: Map<String, String>.unmodifiable(companions),
          sourceLayer: sourceLayer,
          resourcePath: resourcePath,
        );
        skills.add(spec);
        skillsById[id] = spec;
      }
    }

    // Parse optional levels.
    final levels = <LevelSpec>[];
    final levelsById = <String, LevelSpec>{};
    final levelsNode = _optList(root, 'levels');
    if (levelsNode != null) {
      var prevRank = 0;
      for (final item in levelsNode.items) {
        final map = _asMap(item, 'level');
        _checkClosedKeys(map, _levelKeys, 'level');
        final id = _reqId(map, 'id', 'level');
        if (levelsById.containsKey(id)) {
          _fail(map, 'Duplicate level ID "$id".');
        }
        final rankNode = map['rank'];
        final rank = _reqInt(map, 'rank');
        if (rank <= 0) {
          _fail(rankNode!, 'Level "$id" rank must be a positive integer.');
        }
        if (rank <= prevRank) {
          _fail(
            rankNode!,
            'Level "$id" rank $rank must be strictly greater than previous rank $prevRank.',
          );
        }
        prevRank = rank;
        final spec = LevelSpec(id: id, rank: rank);
        levels.add(spec);
        levelsById[id] = spec;
      }
    }

    // Parse optional triageTriggers.
    final triageTriggers = <TriageTriggerSpec>[];
    final seenTriageTriggers = <String>{};
    final triageTriggersNode = _optList(root, 'triageTriggers');
    if (triageTriggersNode != null) {
      for (final item in triageTriggersNode.items) {
        final map = _asMap(item, 'triageTrigger');
        _checkClosedKeys(map, _triageTriggerKeys, 'triageTrigger');
        final id = _reqId(map, 'id', 'triageTrigger');
        if (!seenTriageTriggers.add(id)) {
          _fail(map, 'Duplicate triageTrigger ID "$id".');
        }
        final minNode = map['minimum'];
        final minimum = _reqString(map, 'minimum');
        if (!levelsById.containsKey(minimum)) {
          _fail(
            minNode!,
            'triageTrigger "$id" references unknown level "$minimum".',
          );
        }
        triageTriggers.add(TriageTriggerSpec(id: id, minimumLevel: minimum));
      }
    }

    // Parse optional designProfiles.
    final designProfiles = <DesignProfileSpec>[];
    final designProfilesById = <String, DesignProfileSpec>{};
    final designProfilesNode = _optList(root, 'designProfiles');
    if (designProfilesNode != null) {
      for (final item in designProfilesNode.items) {
        final map = _asMap(item, 'designProfile');
        _checkClosedKeys(map, _designProfileKeys, 'designProfile');
        final id = _reqId(map, 'id', 'designProfile');
        if (designProfilesById.containsKey(id)) {
          _fail(map, 'Duplicate designProfile ID "$id".');
        }
        final triageBlockNode = map['triageBlock'];
        final triageBlock = _reqString(map, 'triageBlock');
        if (!designKeyPattern.hasMatch(triageBlock)) {
          _fail(
            triageBlockNode!,
            'designProfile "$id" triageBlock "$triageBlock" is not a valid design block key.',
          );
        }
        final lightNode = _reqList(map, 'lightBlocks');
        final lightBlocks = _stringList(
          lightNode,
          'designProfile "$id" lightBlocks',
          unique: true,
        );
        if (lightBlocks.isEmpty) {
          _fail(
            lightNode,
            'designProfile "$id" lightBlocks must not be empty.',
          );
        }
        for (final key in lightBlocks) {
          if (!designKeyPattern.hasMatch(key)) {
            _fail(
              lightNode,
              'designProfile "$id" lightBlocks entry "$key" is not a valid design block key.',
            );
          }
          if (key == triageBlock) {
            _fail(
              lightNode,
              'designProfile "$id" lightBlocks must not repeat triageBlock "$triageBlock".',
            );
          }
        }
        final fullNode = _reqList(map, 'fullBlocks');
        final fullBlocks = _stringList(
          fullNode,
          'designProfile "$id" fullBlocks',
          unique: true,
        );
        if (fullBlocks.isEmpty) {
          _fail(fullNode, 'designProfile "$id" fullBlocks must not be empty.');
        }
        for (final key in fullBlocks) {
          if (!designKeyPattern.hasMatch(key)) {
            _fail(
              fullNode,
              'designProfile "$id" fullBlocks entry "$key" is not a valid design block key.',
            );
          }
          if (key == triageBlock) {
            _fail(
              fullNode,
              'designProfile "$id" fullBlocks must not repeat triageBlock "$triageBlock".',
            );
          }
        }
        final fullSet = fullBlocks.toSet();
        for (final key in lightBlocks) {
          if (!fullSet.contains(key)) {
            _fail(
              fullNode,
              'designProfile "$id" fullBlocks must include lightBlock "$key".',
            );
          }
        }
        final lightTier = _reqString(map, 'lightTier');
        final fullTier = _reqString(map, 'fullTier');
        if (lightTier == fullTier) {
          _fail(
            map,
            'designProfile "$id" lightTier and fullTier must be distinct.',
          );
        }
        final hitNode = _reqList(map, 'hitAnswers');
        final hitAnswers = _stringList(
          hitNode,
          'designProfile "$id" hitAnswers',
          unique: true,
        );
        if (hitAnswers.isEmpty) {
          _fail(hitNode, 'designProfile "$id" hitAnswers must not be empty.');
        }
        final clearNode = _reqList(map, 'clearAnswers');
        final clearAnswers = _stringList(
          clearNode,
          'designProfile "$id" clearAnswers',
          unique: true,
        );
        if (clearAnswers.isEmpty) {
          _fail(
            clearNode,
            'designProfile "$id" clearAnswers must not be empty.',
          );
        }
        for (final ans in hitAnswers) {
          if (clearAnswers.contains(ans)) {
            _fail(
              map,
              'designProfile "$id" answer "$ans" cannot appear in both hitAnswers and clearAnswers.',
            );
          }
        }
        final spec = DesignProfileSpec(
          id: id,
          triageBlock: triageBlock,
          lightBlocks: List<String>.unmodifiable(lightBlocks),
          fullBlocks: List<String>.unmodifiable(fullBlocks),
          lightTier: lightTier,
          fullTier: fullTier,
          hitAnswers: List<String>.unmodifiable(hitAnswers),
          clearAnswers: List<String>.unmodifiable(clearAnswers),
        );
        designProfiles.add(spec);
        designProfilesById[id] = spec;
      }
    }

    // Parse optional ratingScales.
    final ratingScales = <RatingScaleSpec>[];
    final ratingScalesById = <String, RatingScaleSpec>{};
    final ratingScalesNode = _optList(root, 'ratingScales');
    if (ratingScalesNode != null) {
      for (final item in ratingScalesNode.items) {
        final map = _asMap(item, 'ratingScale');
        _checkClosedKeys(map, _ratingScaleKeys, 'ratingScale');
        final id = _reqId(map, 'id', 'ratingScale');
        if (ratingScalesById.containsKey(id)) {
          _fail(map, 'Duplicate ratingScale ID "$id".');
        }
        final valuesNode = _reqList(map, 'values');
        if (valuesNode.items.isEmpty) {
          _fail(valuesNode, 'ratingScale "$id" values must not be empty.');
        }
        final options = <RatingOptionSpec>[];
        final seenOptions = <String>{};
        for (final optItem in valuesNode.items) {
          final optMap = _asMap(optItem, 'ratingScale "$id" option');
          _checkClosedKeys(
            optMap,
            _ratingOptionKeys,
            'ratingScale "$id" option',
          );
          final optId = _reqId(optMap, 'id', 'ratingScale "$id" option');
          if (!seenOptions.add(optId)) {
            _fail(optMap, 'Duplicate option "$optId" in ratingScale "$id".');
          }
          final levelNode = optMap['level'];
          final levelId = _reqString(optMap, 'level');
          if (!levelsById.containsKey(levelId)) {
            _fail(
              levelNode!,
              'ratingScale "$id" option "$optId" references unknown level "$levelId".',
            );
          }
          options.add(RatingOptionSpec(id: optId, level: levelId));
        }
        final spec = RatingScaleSpec(
          id: id,
          values: List<RatingOptionSpec>.unmodifiable(options),
        );
        ratingScales.add(spec);
        ratingScalesById[id] = spec;
      }
    }

    // Parse kinds & formats.
    final kindsNode = _reqList(root, 'kinds');
    if (kindsNode.items.isEmpty) {
      _fail(kindsNode, 'Workflow must declare at least one kind.');
    }
    final parsedKinds = <_ParsedKind>[];
    final kindsById = <String, _ParsedKind>{};
    final seenPrefixes = <String>{};
    final seenDirs = <String>{};
    final formatsById = <String, _ParsedFormat>{};
    final reservedFields = {..._reservedMetadataFields, summaryFieldName};
    var rootCount = 0;

    for (final item in kindsNode.items) {
      final kmap = _asMap(item, 'kind');
      final id = _reqId(kmap, 'id', 'kind');
      _compileScopeFragments(
        scope: ModuleScope.kind,
        map: kmap,
        definitionPath: 'kinds[id=$id]',
        coreKeys: _kindKeys,
        context: 'kind "$id"',
      );
      if (kindsById.containsKey(id)) {
        _fail(kmap, 'Duplicate kind ID "$id".');
      }
      final prefixNode = kmap['prefix'];
      final prefix = _reqString(kmap, 'prefix');
      if (!validKindPrefixPattern.hasMatch(prefix)) {
        _fail(
          prefixNode!,
          'Kind "$id" prefix "$prefix" must be a single lowercase ASCII letter.',
        );
      }
      if (!seenPrefixes.add(prefix)) {
        _fail(prefixNode!, 'Duplicate kind prefix "$prefix".');
      }
      final isRoot = _reqBool(kmap, 'root');
      if (isRoot) rootCount++;

      final dirNode = kmap['directory'];
      final directory = _optString(kmap, 'directory');
      if (directory != null) {
        if (!validChildDirPattern.hasMatch(directory)) {
          _fail(
            dirNode!,
            'Unsafe directory name "$directory" on kind "$id"; use a single lowercase path segment.',
          );
        }
        if (isRoot) {
          _fail(
            dirNode!,
            'Root kind "$id" cannot declare a child directory "$directory".',
          );
        }
        if (!seenDirs.add(directory)) {
          _fail(dirNode!, 'Duplicate child directory "$directory".');
        }
      } else if (!isRoot) {
        _fail(kmap, 'Non-root kind "$id" must declare a safe "directory".');
      }

      final children = _stringList(
        _reqList(kmap, 'children'),
        'kind "$id" children',
        unique: true,
      );
      final createFormatNode = kmap['createFormat'];
      final createFormat = _reqInt(kmap, 'createFormat');
      if (createFormat < 1) {
        _fail(createFormatNode!, 'createFormat must be a positive integer.');
      }

      final formatsNode = _reqList(kmap, 'formats');
      if (formatsNode.items.isEmpty) {
        _fail(formatsNode, 'Kind "$id" must declare at least one format.');
      }
      final parsedFormats = <_ParsedFormat>[];
      final seenFormatNums = <int>{};
      for (final fItem in formatsNode.items) {
        final fmap = _asMap(fItem, 'kind "$id" format');
        final fid = _reqId(fmap, 'id', 'format');
        _compileScopeFragments(
          scope: ModuleScope.format,
          map: fmap,
          definitionPath: 'kinds[id=$id].formats[id=$fid]',
          coreKeys: _formatKeys,
          context: 'format in kind "$id"',
        );
        if (formatsById.containsKey(fid)) {
          _fail(fmap, 'Duplicate format ID "$fid" across kinds.');
        }
        final fnumNode = fmap['format'];
        final fnum = _reqInt(fmap, 'format');
        if (fnum < 1) {
          _fail(fnumNode!, 'Format number must be positive.');
        }
        if (!seenFormatNums.add(fnum)) {
          _fail(fnumNode!, 'Duplicate format number $fnum in kind "$id".');
        }

        final initialStepId = _reqString(fmap, 'initial');
        final bootstrapNode = _optList(fmap, 'bootstrapInitials');
        final bootstrapInitialStepIds = bootstrapNode == null
            ? <String>[initialStepId]
            : _stringList(
                bootstrapNode,
                'format "$fid" bootstrapInitials',
                unique: true,
              );
        final canHaveNode = _optList(fmap, 'canHaveChildrenIn');
        final canHaveChildrenStepIds = canHaveNode == null
            ? const <String>[]
            : _stringList(
                canHaveNode,
                'format "$fid" canHaveChildrenIn',
                unique: true,
              );

        final hasOwner = _optBool(fmap, 'hasOwner', isRoot);
        final allowsAssignee = _optBool(fmap, 'allowsAssignee', false);
        final allowsDepends = _optBool(fmap, 'allowsDepends', false);
        final allowsDependencyTarget = _optBool(
          fmap,
          'allowsDependencyTarget',
          false,
        );
        final allowsDesignRefs = _optBool(fmap, 'allowsDesignRefs', false);

        // Custom user metadata fields.
        final customFields = <CustomFieldSpec>[];
        final seenFieldIds = <String>{};
        final fieldsNode = _optList(fmap, 'fields');
        if (fieldsNode != null) {
          for (final cfItem in fieldsNode.items) {
            final cfMap = _asMap(cfItem, 'format "$fid" field');
            _checkClosedKeys(cfMap, _customFieldKeys, 'format "$fid" field');
            final cfId = _reqId(cfMap, 'id', 'format "$fid" field');
            if (reservedFields.contains(cfId)) {
              _fail(
                cfMap,
                'Custom field "$cfId" in format "$fid" collides with a reserved metadata field.',
              );
            }
            if (!seenFieldIds.add(cfId)) {
              _fail(cfMap, 'Duplicate custom field "$cfId" in format "$fid".');
            }
            final cfType = _parseCustomFieldType(cfMap);
            final cfReq = _reqBool(cfMap, 'required');
            final cfScale = _optString(cfMap, 'ratingScale');
            if (cfScale != null) {
              if (!ratingScalesById.containsKey(cfScale)) {
                _fail(
                  cfMap['ratingScale']!,
                  'Custom field "$cfId" in format "$fid" references unknown ratingScale "$cfScale".',
                );
              }
              if (cfType != CustomFieldType.string) {
                _fail(
                  cfMap['ratingScale']!,
                  'Custom field "$cfId" in format "$fid" with ratingScale must have type "string".',
                );
              }
            }
            customFields.add(
              CustomFieldSpec(
                id: cfId,
                type: cfType,
                required: cfReq,
                ratingScale: cfScale,
              ),
            );
          }
        }

        // Sections.
        final sectionsNode = _reqList(fmap, 'sections');
        if (sectionsNode.items.isEmpty) {
          _fail(
            sectionsNode,
            'Format "$fid" must declare at least one section.',
          );
        }
        final sections = <SectionSpec>[];
        final sectionById = <String, SectionSpec>{};
        final seenSecNames = <String>{};
        for (final sItem in sectionsNode.items) {
          final smap = _asMap(sItem, 'format "$fid" section');
          final sid = _reqId(smap, 'id', 'format "$fid" section');
          _compileScopeFragments(
            scope: ModuleScope.section,
            map: smap,
            definitionPath: 'kinds[id=$id].formats[id=$fid].sections[id=$sid]',
            coreKeys: _sectionKeys,
            context: 'format "$fid" section',
          );
          if (sectionById.containsKey(sid)) {
            _fail(smap, 'Duplicate section ID "$sid" in format "$fid".');
          }
          final sname = _reqString(smap, 'name');
          if (!seenSecNames.add(sname)) {
            _fail(smap, 'Duplicate section name "$sname" in format "$fid".');
          }
          final parsedShape = _parseShape(smap, 'shape');
          final shape = parsedShape.shape;
          final shapeId = parsedShape.shapeId;
          final role = _optString(smap, 'role');
          if (role != null && role != 'criteria' && role != 'riskBar') {
            _fail(
              smap['role']!,
              'Section "$sid" role "$role" must be "criteria" or "riskBar".',
            );
          }
          if (role != null && sections.any((s) => s.role == role)) {
            _fail(
              smap['role']!,
              'Duplicate section role "$role" in format "$fid".',
            );
          }
          final labelsNode = _optList(smap, 'requiredLabels');
          final requiredLabels = labelsNode == null
              ? const <String>[]
              : List<String>.unmodifiable(
                  _stringList(
                    labelsNode,
                    'section "$sid" requiredLabels',
                    unique: true,
                  ),
                );
          final ratingScale = _optString(smap, 'ratingScale');
          if (shape == SectionShape.ratedBulletList) {
            if (ratingScale == null) {
              _fail(
                smap,
                'Section "$sid" with shape "ratedBulletList" requires a ratingScale.',
              );
            }
            if (!ratingScalesById.containsKey(ratingScale)) {
              _fail(
                smap['ratingScale']!,
                'Section "$sid" references unknown ratingScale "$ratingScale".',
              );
            }
            if (sections.any((s) => s.shape == SectionShape.ratedBulletList)) {
              _fail(
                smap,
                'Format "$fid" cannot declare more than one ratedBulletList section.',
              );
            }
          } else if (ratingScale != null) {
            _fail(
              smap['ratingScale']!,
              'Section "$sid" ratingScale is only supported for shape "ratedBulletList".',
            );
          }
          final defaultText = _optString(smap, 'defaultText');
          if (defaultText != null && defaultText.trim().isEmpty) {
            _fail(
              smap['defaultText']!,
              'Section "$sid" defaultText must not be blank.',
            );
          }
          final spec = SectionSpec(
            sname,
            shape,
            id: sid,
            shapeId: shapeId,
            role: role,
            requiredLabels: requiredLabels,
            ratingScale: ratingScale,
            defaultText: defaultText,
          );
          sections.add(spec);
          sectionById[sid] = spec;
        }

        final descriptionSectionId = _optString(fmap, 'descriptionSection');
        if (descriptionSectionId != null &&
            !sectionById.containsKey(descriptionSectionId)) {
          _fail(
            fmap['descriptionSection']!,
            'Unknown descriptionSection "$descriptionSectionId" in format "$fid".',
          );
        }

        final lockedNode = _optList(fmap, 'lockedSections');
        final lockedSectionIds = <String>[];
        if (lockedNode != null) {
          for (final lid in _stringList(
            lockedNode,
            'format "$fid" lockedSections',
            unique: true,
          )) {
            if (!sectionById.containsKey(lid)) {
              _fail(
                lockedNode,
                'Unknown section ID "$lid" in lockedSections of format "$fid".',
              );
            }
            lockedSectionIds.add(lid);
          }
        }

        // Optional import config.
        ({List<String> stepIds, ActorRole actor, List<String> requiredFields})?
        importSpec;
        final importNode = fmap['import'];
        if (importNode != null) {
          final imap = _asMap(importNode, 'format "$fid" import');
          _checkClosedKeys(imap, _importKeys, 'format "$fid" import');
          final iSteps = _stringList(
            _reqList(imap, 'steps'),
            'format "$fid" import.steps',
            unique: true,
          );
          final iActor = _parseActor(imap, 'actor');
          final iReqNode = _optList(imap, 'requiredFields');
          final iReq = iReqNode == null
              ? const <String>[]
              : _stringList(
                  iReqNode,
                  'format "$fid" import.requiredFields',
                  unique: true,
                );
          for (final ef in iReq) {
            if (!evidenceFields.containsKey(ef)) {
              _fail(
                imap,
                'Unknown evidenceField "$ef" in import.requiredFields of format "$fid".',
              );
            }
          }
          importSpec = (stepIds: iSteps, actor: iActor, requiredFields: iReq);
        }

        // Optional editRules.
        final editRules =
            <
              ({
                String id,
                List<String> stepIds,
                ActorRole actor,
                List<String>? sectionIds,
                bool allowAnySection,
                bool allowDesignBlock,
                bool allowSummary,
              })
            >[];
        final editRulesNode = _optList(fmap, 'editRules');
        if (editRulesNode != null) {
          final seenEditIds = <String>{};
          for (final eItem in editRulesNode.items) {
            final emap = _asMap(eItem, 'format "$fid" editRule');
            _checkClosedKeys(emap, _editRuleKeys, 'format "$fid" editRule');
            final eid = _reqId(emap, 'id', 'format "$fid" editRule');
            if (!seenEditIds.add(eid)) {
              _fail(emap, 'Duplicate editRule ID "$eid" in format "$fid".');
            }
            final eSteps = _stringList(
              _reqList(emap, 'steps'),
              'editRule "$eid" steps',
              unique: true,
            );
            final eActor = _parseActor(emap, 'actor');
            final secListNode = _optList(emap, 'sections');
            List<String>? secIds;
            if (secListNode != null) {
              secIds = _stringList(
                secListNode,
                'editRule "$eid" sections',
                unique: true,
              );
              for (final sid in secIds) {
                if (!sectionById.containsKey(sid)) {
                  _fail(
                    secListNode,
                    'Unknown section ID "$sid" in editRule "$eid".',
                  );
                }
              }
            }
            editRules.add((
              id: eid,
              stepIds: eSteps,
              actor: eActor,
              sectionIds: secIds,
              allowAnySection: _optBool(emap, 'allowAnySection', false),
              allowDesignBlock: _optBool(emap, 'allowDesignBlock', false),
              allowSummary: _optBool(emap, 'allowSummary', false),
            ));
          }
        }

        // Optional readSteps.
        final readSteps =
            <({String id, String stepName, List<String> stepIds})>[];
        final readStepsNode = _optList(fmap, 'readSteps');
        if (readStepsNode != null) {
          final seenRsIds = <String>{};
          for (final rsItem in readStepsNode.items) {
            final rmap = _asMap(rsItem, 'format "$fid" readStep');
            _checkClosedKeys(rmap, _readStepKeys, 'format "$fid" readStep');
            final rsid = _reqId(rmap, 'id', 'format "$fid" readStep');
            if (!seenRsIds.add(rsid)) {
              _fail(rmap, 'Duplicate readStep ID "$rsid" in format "$fid".');
            }
            final stepName = _reqString(rmap, 'step');
            final stepIds = _stringList(
              _reqList(rmap, 'steps'),
              'readStep "$rsid" steps',
              unique: true,
            );
            readSteps.add((id: rsid, stepName: stepName, stepIds: stepIds));
          }
        }

        final designProfileId = _optString(fmap, 'designProfile');
        if (designProfileId != null) {
          if (!designProfilesById.containsKey(designProfileId)) {
            _fail(
              fmap['designProfile']!,
              'Unknown designProfile "$designProfileId" in format "$fid".',
            );
          }
          if (levels.isEmpty || triageTriggers.isEmpty) {
            _fail(
              fmap['designProfile']!,
              'Format "$fid" declares designProfile "$designProfileId" without workflow levels and triageTriggers.',
            );
          }
        }

        final hasTriageChecklist = sections.any(
          (s) => s.shape == SectionShape.triageChecklist,
        );
        final hasDesignDetail = sections.any(
          (s) => s.shape == SectionShape.designDetail,
        );
        if (hasTriageChecklist && designProfileId == null) {
          _fail(
            fmap,
            'Format "$fid" has a triageChecklist section without a designProfile.',
          );
        }
        if (hasDesignDetail &&
            (designProfileId == null || !hasTriageChecklist)) {
          _fail(
            fmap,
            'Format "$fid" has a designDetail section without a designProfile and triageChecklist section.',
          );
        }

        final ratingFieldId = _optString(fmap, 'ratingField');
        if (ratingFieldId != null) {
          CustomFieldSpec? matched;
          for (final cf in customFields) {
            if (cf.id == ratingFieldId) {
              matched = cf;
              break;
            }
          }
          if (matched == null) {
            _fail(
              fmap['ratingField']!,
              'Format "$fid" ratingField "$ratingFieldId" is not declared in fields.',
            );
          }
          if (matched.ratingScale == null) {
            _fail(
              fmap['ratingField']!,
              'Format "$fid" ratingField "$ratingFieldId" must declare a ratingScale.',
            );
          }
        }

        TestLockSpec? testLock;
        final testLockNode = fmap['testLock'];
        if (testLockNode != null) {
          final tmap = _asMap(testLockNode, 'format "$fid" testLock');
          _checkClosedKeys(tmap, _testLockKeys, 'format "$fid" testLock');
          final directory = _reqString(tmap, 'directory');
          final dirErr = validateTestLockDirectory(directory);
          if (dirErr != null) {
            _fail(tmap['directory'] ?? tmap, 'Format "$fid" testLock $dirErr');
          }
          final marker = _reqString(tmap, 'marker');
          final markerErr = validateTestLockMarker(marker);
          if (markerErr != null) {
            _fail(tmap['marker'] ?? tmap, 'Format "$fid" testLock $markerErr');
          }
          final maxFiles = _optInt(tmap, 'maxFiles') ?? 128;
          if (maxFiles < 1) {
            _fail(
              tmap['maxFiles'] ?? tmap,
              'Format "$fid" testLock maxFiles must be >= 1.',
            );
          }
          final maxFileBytes = _optInt(tmap, 'maxFileBytes') ?? 2097152;
          if (maxFileBytes < 1) {
            _fail(
              tmap['maxFileBytes'] ?? tmap,
              'Format "$fid" testLock maxFileBytes must be >= 1.',
            );
          }
          final maxTotalBytes = _optInt(tmap, 'maxTotalBytes') ?? 16777216;
          if (maxTotalBytes < maxFileBytes) {
            _fail(
              tmap['maxTotalBytes'] ?? tmap,
              'Format "$fid" testLock maxTotalBytes must be >= maxFileBytes.',
            );
          }
          final excludeLockedFromSize = _optBool(
            tmap,
            'excludeLockedFromSize',
            false,
          );
          testLock = TestLockSpec(
            directory: directory,
            marker: marker,
            maxFiles: maxFiles,
            maxFileBytes: maxFileBytes,
            maxTotalBytes: maxTotalBytes,
            excludeLockedFromSize: excludeLockedFromSize,
          );
        }

        final acceptanceMinimum = _optString(fmap, 'acceptanceMinimum');
        if (acceptanceMinimum != null &&
            !levelsById.containsKey(acceptanceMinimum)) {
          _fail(
            fmap['acceptanceMinimum']!,
            'Format "$fid" acceptanceMinimum "$acceptanceMinimum" is not a declared level.',
          );
        }
        final minWork = _optInt(fmap, 'minWork');
        final maxWork = _optInt(fmap, 'maxWork');
        if (minWork != null && minWork < 1) {
          _fail(fmap['minWork']!, 'Format "$fid" minWork must be >= 1.');
        }
        if (maxWork != null && maxWork < 1) {
          _fail(fmap['maxWork']!, 'Format "$fid" maxWork must be >= 1.');
        }
        if (minWork != null && maxWork != null && minWork > maxWork) {
          _fail(
            fmap['minWork']!,
            'Format "$fid" minWork ($minWork) cannot exceed maxWork ($maxWork).',
          );
        }
        final hasRatedWork = sections.any(
          (s) => s.shape == SectionShape.ratedBulletList,
        );
        if ((minWork != null || maxWork != null) && !hasRatedWork) {
          _fail(
            fmap['minWork'] ?? fmap['maxWork']!,
            'Format "$fid" declares minWork/maxWork without a ratedBulletList section.',
          );
        }

        final generatedChildKind = _optString(fmap, 'generatedChildKind');
        final generatedChildFormat = _optInt(fmap, 'generatedChildFormat');
        if ((generatedChildKind == null) != (generatedChildFormat == null)) {
          _fail(
            fmap['generatedChildKind'] ?? fmap['generatedChildFormat']!,
            'Format "$fid" must declare both generatedChildKind and generatedChildFormat together.',
          );
        }
        if (generatedChildKind != null) {
          if (!children.contains(generatedChildKind)) {
            _fail(
              fmap['generatedChildKind']!,
              'Format "$fid" generatedChildKind "$generatedChildKind" is not in kind "$id" children.',
            );
          }
          if (!hasRatedWork) {
            _fail(
              fmap['generatedChildKind']!,
              'Format "$fid" declares generatedChildKind without a ratedBulletList section.',
            );
          }
        }

        final pf = _ParsedFormat(
          id: fid,
          kindId: id,
          formatNumber: fnum,
          node: fmap,
          initialStepId: initialStepId,
          bootstrapInitialStepIds: bootstrapInitialStepIds,
          canHaveChildrenStepIds: canHaveChildrenStepIds,
          hasOwner: hasOwner,
          allowsAssignee: allowsAssignee,
          allowsDepends: allowsDepends,
          allowsDependencyTarget: allowsDependencyTarget,
          allowsDesignRefs: allowsDesignRefs,
          descriptionSectionId: descriptionSectionId,
          lockedSectionIds: lockedSectionIds,
          designProfileId: designProfileId,
          ratingFieldId: ratingFieldId,
          testLock: testLock,
          acceptanceMinimum: acceptanceMinimum,
          minWork: minWork,
          maxWork: maxWork,
          generatedChildKind: generatedChildKind,
          generatedChildFormat: generatedChildFormat,
          customFields: List<CustomFieldSpec>.unmodifiable(customFields),
          sections: List<SectionSpec>.unmodifiable(sections),
          sectionById: Map<String, SectionSpec>.unmodifiable(sectionById),
          importSpec: importSpec,
          editRules: editRules,
          readSteps: readSteps,
        );
        parsedFormats.add(pf);
        formatsById[fid] = pf;
      }

      if (!seenFormatNums.contains(createFormat)) {
        _fail(
          createFormatNode!,
          'Kind "$id" createFormat $createFormat is not declared in its formats list.',
        );
      }

      final pk = _ParsedKind(
        id: id,
        prefix: prefix,
        isRoot: isRoot,
        children: children,
        directory: directory,
        createFormat: createFormat,
        formats: parsedFormats,
        node: kmap,
      );
      parsedKinds.add(pk);
      kindsById[id] = pk;
    }

    if (rootCount < 1) {
      _fail(
        kindsNode,
        'Workflow must declare at least one root kind (found 0).',
      );
    }

    for (final pk in parsedKinds) {
      for (final childId in pk.children) {
        final childKind = kindsById[childId];
        if (childKind == null) {
          _fail(
            pk.node['children']!,
            'Kind "${pk.id}" references unknown child kind "$childId".',
          );
        }
        if (childKind.isRoot) {
          _fail(
            pk.node['children']!,
            'Kind "${pk.id}" cannot declare root kind "$childId" as a child.',
          );
        }
      }
      for (final pf in pk.formats) {
        if (pf.generatedChildKind != null && pf.generatedChildFormat != null) {
          final targetKind = kindsById[pf.generatedChildKind!];
          _ParsedFormat? targetFormat;
          if (targetKind != null) {
            for (final f in targetKind.formats) {
              if (f.formatNumber == pf.generatedChildFormat) {
                targetFormat = f;
                break;
              }
            }
          }
          if (targetFormat == null) {
            _fail(
              pf.node['generatedChildFormat']!,
              'Format "${pf.id}" generatedChildFormat ${pf.generatedChildFormat} is not declared on kind "${pf.generatedChildKind}".',
            );
          }
          final childDescName = targetFormat.descriptionSectionId == null
              ? null
              : targetFormat
                    .sectionById[targetFormat.descriptionSectionId!]
                    ?.name;
          final rootHasCriteria = pf.sections.any((s) => s.role == 'criteria');
          for (final sec in targetFormat.sections) {
            final isKnownSource =
                sec.shape == SectionShape.triageChecklist ||
                sec.shape == SectionShape.designDetail ||
                sec.name == childDescName ||
                (sec.role == 'criteria' && rootHasCriteria) ||
                sec.defaultText != null;
            if (!isKnownSource) {
              _fail(
                pf.node['generatedChildFormat']!,
                'Format "${pf.id}" generated child "${targetFormat.id}" section "${sec.name}" has no generation source or defaultText.',
              );
            }
          }
        }
      }
    }

    // Parse optional reviewCycles map.
    final reviewCycles = <String, ReviewCycleSpec>{};
    final reviewCycleNodes = <String, YamlMapNode>{};
    final cyclesRaw = root['reviewCycles'];
    if (cyclesRaw != null) {
      final cyclesMap = _asMap(cyclesRaw, 'reviewCycles');
      for (final entry in cyclesMap.entries.entries) {
        final cid = entry.key;
        if (!validWorkflowIdPattern.hasMatch(cid)) {
          _fail(
            cyclesMap,
            'Review cycle ID "$cid" must match ${validWorkflowIdPattern.pattern}.',
          );
        }
        final cmap = _asMap(entry.value, 'reviewCycles.$cid');
        _checkClosedKeys(cmap, _reviewCycleKeys, 'reviewCycles.$cid');
        int? rounds;
        if (cmap.entries.containsKey('rounds')) {
          final rNode = cmap['rounds']!;
          if (rNode is! YamlScalarNode ||
              rNode.value is! int ||
              (rNode.value as int) <= 0) {
            _fail(
              rNode,
              'Review cycle "$cid" rounds must be a positive integer.',
            );
          }
          rounds = rNode.value as int;
        }
        int? legacyRounds;
        if (cmap.entries.containsKey('legacyRounds')) {
          final lNode = cmap['legacyRounds']!;
          if (lNode is! YamlScalarNode ||
              lNode.value is! int ||
              (lNode.value as int) <= 0) {
            _fail(
              lNode,
              'Review cycle "$cid" legacyRounds must be a positive integer.',
            );
          }
          legacyRounds = lNode.value as int;
        }
        reviewCycles[cid] = ReviewCycleSpec(
          id: cid,
          rounds: rounds,
          legacyRounds: legacyRounds,
        );
        reviewCycleNodes[cid] = cmap;
      }
    }

    // Parse steps.
    final stepsNode = _reqList(root, 'steps');
    if (stepsNode.items.isEmpty) {
      _fail(stepsNode, 'Workflow must declare at least one step.');
    }
    final stepsById = <String, _ParsedStep>{};
    final stepsByFormat = <String, List<_ParsedStep>>{};
    final seenStatusPerFormat = <String, Set<String>>{};
    final seenRolePerFormat = <String, Set<StepRole>>{};

    for (final item in stepsNode.items) {
      final smap = _asMap(item, 'step');
      final id = _reqId(smap, 'id', 'step');
      _compileScopeFragments(
        scope: ModuleScope.step,
        map: smap,
        definitionPath: 'steps[id=$id]',
        coreKeys: _stepKeys,
        context: 'step',
      );
      if (stepsById.containsKey(id)) {
        _fail(smap, 'Duplicate step ID "$id".');
      }
      final formatRefNode = smap['formatRef'];
      final formatRef = _reqString(smap, 'formatRef');
      if (!formatsById.containsKey(formatRef)) {
        _fail(
          formatRefNode!,
          'Step "$id" references unknown formatRef "$formatRef".',
        );
      }
      final statusNode = smap['status'];
      final status = _reqString(smap, 'status');
      final fmtStatuses = seenStatusPerFormat.putIfAbsent(formatRef, () => {});
      if (!fmtStatuses.add(status)) {
        _fail(
          statusNode!,
          'Duplicate status "$status" in format "$formatRef" on step "$id".',
        );
      }
      final terminal = _optBool(smap, 'terminal', false);
      final role = _parseStepRole(smap);
      if (role != null) {
        if ((role == StepRole.done || role == StepRole.dropped) && !terminal) {
          _fail(
            smap['role']!,
            'Step "$id" with role "${role.name}" must be terminal: true.',
          );
        }
        if ((role == StepRole.active || role == StepRole.blocked) && terminal) {
          _fail(
            smap['role']!,
            'Step "$id" with role "${role.name}" cannot be terminal.',
          );
        }
        final fmtRoles = seenRolePerFormat.putIfAbsent(formatRef, () => {});
        if (!fmtRoles.add(role)) {
          _fail(
            smap['role']!,
            'Duplicate step role "${role.name}" in format "$formatRef".',
          );
        }
      }
      final skillId = _optString(smap, 'skill');
      if (skillId != null && !skillsById.containsKey(skillId)) {
        _fail(
          smap['skill']!,
          'Step "$id" references unknown skill "$skillId".',
        );
      }
      final selection = _optString(smap, 'selection');
      if (selection != null &&
          selection != 'default' &&
          selection != 'explicit' &&
          selection != 'auto') {
        _fail(
          smap['selection']!,
          'Step "$id" selection "$selection" must be "default", "explicit", or "auto".',
        );
      }
      final choices = <String>[];
      final seenChoices = <String>{};
      final choicesNode = _optList(smap, 'choices');
      if (choicesNode != null) {
        for (final cItem in choicesNode.items) {
          final cmap = _asMap(cItem, 'step "$id" choice');
          _checkClosedKeys(cmap, _stepChoiceKeys, 'step "$id" choice');
          final cid = _reqId(cmap, 'id', 'step "$id" choice');
          if (!seenChoices.add(cid)) {
            _fail(cmap, 'Duplicate choice "$cid" on step "$id".');
          }
          choices.add(cid);
        }
      }
      final cycle = _optString(smap, 'cycle');
      int? roundLimit;
      if (smap.entries.containsKey('roundLimit')) {
        final roundLimitNode = smap['roundLimit']!;
        if (roundLimitNode is! YamlScalarNode ||
            roundLimitNode.value is! int ||
            (roundLimitNode.value as int) <= 0) {
          _fail(
            roundLimitNode,
            'Step "$id" roundLimit must be a positive integer.',
          );
        }
        roundLimit = roundLimitNode.value as int;
      }
      final release = _optString(smap, 'release');
      final parsedTriggers = _parseTriggers(
        smap,
        allowedPhases: const {TriggerPhase.enter, TriggerPhase.leave},
        context: 'step "$id"',
      );
      final spec = StepSpec(
        id: id,
        formatRef: formatRef,
        status: status,
        terminal: terminal,
        role: role,
        skill: skillId,
        selection: selection,
        choices: List<String>.unmodifiable(choices),
        cycle: cycle,
        roundLimit: roundLimit,
        release: release,
        triggers: List<TriggerSpec>.unmodifiable([
          for (final t in parsedTriggers) t.spec,
        ]),
      );
      final ps = _ParsedStep(
        spec: spec,
        node: smap,
        triggerNodes: [for (final t in parsedTriggers) t.node],
      );
      stepsById[id] = ps;
      stepsByFormat.putIfAbsent(formatRef, () => []).add(ps);
    }

    // Validate step release references and parse reviewers + raiseRules.
    for (final ps in stepsById.values) {
      final releaseId = ps.spec.release;
      if (releaseId != null) {
        final target = stepsById[releaseId];
        if (target == null || target.spec.formatRef != ps.spec.formatRef) {
          _fail(
            ps.node['release']!,
            'Step "${ps.spec.id}" release "$releaseId" must reference a step in format "${ps.spec.formatRef}".',
          );
        }
      }
    }

    final validLevelRanks = {for (final l in levels) l.rank};
    final reviewers = <ReviewerSpec>[];
    final reviewersById = <String, ReviewerSpec>{};
    final attachmentsByStep =
        <
          String,
          List<({String reviewerId, ReviewerAttachmentSpec attachment})>
        >{};
    final reviewersNode = _optList(root, 'reviewers');
    if (reviewersNode != null) {
      for (final item in reviewersNode.items) {
        final rmap = _asMap(item, 'reviewer');
        _checkClosedKeys(rmap, _reviewerKeys, 'reviewer');
        final id = _reqId(rmap, 'id', 'reviewer');
        if (reviewersById.containsKey(id)) {
          _fail(rmap, 'Duplicate reviewer ID "$id".');
        }
        final skillNode = rmap['skill'];
        final skillId = _reqString(rmap, 'skill');
        if (!skillsById.containsKey(skillId)) {
          _fail(
            skillNode!,
            'Reviewer "$id" references unknown skill "$skillId".',
          );
        }
        final attListNode = _reqList(rmap, 'attachments');
        if (attListNode.items.isEmpty) {
          _fail(
            attListNode,
            'Reviewer "$id" must declare at least one attachment.',
          );
        }
        final attachments = <ReviewerAttachmentSpec>[];
        final seenAttIds = <String>{};
        final seenAttSteps = <String>{};
        for (final aItem in attListNode.items) {
          final amap = _asMap(aItem, 'reviewer "$id" attachment');
          _checkClosedKeys(
            amap,
            _reviewerAttachmentKeys,
            'reviewer "$id" attachment',
          );
          final aid = _reqId(amap, 'id', 'reviewer "$id" attachment');
          if (!seenAttIds.add(aid)) {
            _fail(amap, 'Duplicate attachment ID "$aid" on reviewer "$id".');
          }
          final stepNode = amap['step'];
          final stepId = _reqString(amap, 'step');
          if (!stepsById.containsKey(stepId)) {
            _fail(
              stepNode!,
              'Reviewer "$id" attachment "$aid" references unknown step "$stepId".',
            );
          }
          if (!seenAttSteps.add(stepId)) {
            _fail(
              stepNode!,
              'Reviewer "$id" cannot attach to step "$stepId" more than once.',
            );
          }
          final whenNode = amap['when'];
          final when = _reqString(amap, 'when');
          if (when != 'always' && when != 'minimum') {
            _fail(
              whenNode!,
              'Reviewer "$id" attachment "$aid" when "$when" must be "always" or "minimum".',
            );
          }
          final rankNode = amap['rank'];
          final rank = _optInt(amap, 'rank');
          if (when == 'minimum') {
            if (rank == null) {
              _fail(
                amap,
                'Reviewer "$id" attachment "$aid" with when "minimum" requires a rank.',
              );
            }
            if (!validLevelRanks.contains(rank)) {
              _fail(
                rankNode!,
                'Reviewer "$id" attachment "$aid" rank $rank does not match any declared level rank.',
              );
            }
          } else if (rank != null) {
            _fail(
              rankNode!,
              'Reviewer "$id" attachment "$aid" with when "$when" cannot declare a rank.',
            );
          }
          final att = ReviewerAttachmentSpec(
            id: aid,
            step: stepId,
            when: when,
            rank: rank,
          );
          attachments.add(att);
          attachmentsByStep.putIfAbsent(stepId, () => []).add((
            reviewerId: id,
            attachment: att,
          ));
        }
        final spec = ReviewerSpec(
          id: id,
          skill: skillId,
          attachments: List<ReviewerAttachmentSpec>.unmodifiable(attachments),
        );
        reviewers.add(spec);
        reviewersById[id] = spec;
      }
    }

    for (final ps in stepsById.values) {
      if (ps.spec.roundLimit != null && ps.spec.cycle == null) {
        _fail(
          ps.node['roundLimit'] ?? ps.node,
          'Step "${ps.spec.id}" roundLimit requires a cycle binding.',
        );
      }
      if (ps.spec.cycle != null) {
        final cycleSpec = reviewCycles[ps.spec.cycle!];
        if (cycleSpec == null) {
          _fail(
            ps.node['cycle'] ?? ps.node,
            'Step "${ps.spec.id}" references unknown review cycle "${ps.spec.cycle}".',
          );
        }
        if (cycleSpec.legacyRounds == null) {
          _fail(
            reviewCycleNodes[cycleSpec.id]!,
            'Review cycle "${cycleSpec.id}" referenced by step "${ps.spec.id}" must declare a positive integer legacyRounds.',
          );
        }
        final effectiveLimit = ps.spec.roundLimit ?? cycleSpec.rounds;
        if (effectiveLimit == null) {
          _fail(
            ps.node,
            'Step "${ps.spec.id}" must declare roundLimit or reference cycle "${cycleSpec.id}" with positive integer rounds.',
          );
        }
        ps.spec = ps.spec.copyWith(roundLimit: effectiveLimit);
      }
      final attached = attachmentsByStep[ps.spec.id] ?? const [];
      final hasReviewPolicy =
          ps.spec.selection != null ||
          ps.spec.choices.isNotEmpty ||
          ps.spec.release != null ||
          attached.isNotEmpty;
      if (hasReviewPolicy) {
        final hasAlways = attached.any((e) => e.attachment.when == 'always');
        if (!hasAlways) {
          _fail(
            ps.node,
            'Step "${ps.spec.id}" must have at least one reviewer attached with when "always".',
          );
        }
        if (ps.spec.cycle == null) {
          _fail(
            ps.node,
            'Review step "${ps.spec.id}" must declare a cycle binding.',
          );
        }
        if (ps.spec.release == null) {
          _fail(
            ps.node,
            'Review step "${ps.spec.id}" must declare a release step.',
          );
        }
      }
      final attachedIds = {for (final e in attached) e.reviewerId};
      for (final cid in ps.spec.choices) {
        if (!reviewersById.containsKey(cid)) {
          _fail(
            ps.node['choices']!,
            'Step "${ps.spec.id}" choice "$cid" references unknown reviewer.',
          );
        }
        if (!attachedIds.contains(cid)) {
          _fail(
            ps.node['choices']!,
            'Step "${ps.spec.id}" choice "$cid" is not attached to step "${ps.spec.id}".',
          );
        }
      }
    }

    final raiseRules = <RaiseRuleSpec>[];
    final seenRaiseRuleIds = <String>{};
    final raiseRulesNode = _optList(root, 'raiseRules');
    if (raiseRulesNode != null) {
      for (final item in raiseRulesNode.items) {
        final rmap = _asMap(item, 'raiseRule');
        _checkClosedKeys(rmap, _raiseRuleKeys, 'raiseRule');
        final id = _reqId(rmap, 'id', 'raiseRule');
        if (!seenRaiseRuleIds.add(id)) {
          _fail(rmap, 'Duplicate raiseRule ID "$id".');
        }
        final kindNode = rmap['kind'];
        final kind = _reqString(rmap, 'kind');
        if (kind != 'changedLines' &&
            kind != 'pathSegment' &&
            kind != 'exactPath' &&
            kind != 'addedText' &&
            kind != 'pluginBinding') {
          _fail(kindNode!, 'raiseRule "$id" has unsupported kind "$kind".');
        }
        final levelNode = rmap['level'];
        final level = _reqString(rmap, 'level');
        if (!levelsById.containsKey(level)) {
          _fail(
            levelNode!,
            'raiseRule "$id" references unknown level "$level".',
          );
        }
        final thresholdNode = rmap['threshold'];
        final threshold = _optInt(rmap, 'threshold');
        if (kind == 'changedLines') {
          if (threshold == null || threshold <= 0) {
            _fail(
              thresholdNode ?? rmap,
              'raiseRule "$id" of kind "changedLines" requires a positive integer threshold.',
            );
          }
        } else if (threshold != null) {
          _fail(
            thresholdNode!,
            'raiseRule "$id" of kind "$kind" cannot declare threshold.',
          );
        }
        final segmentsNode = _optList(rmap, 'segments');
        var segments = const <String>[];
        if (kind == 'pathSegment') {
          if (segmentsNode == null || segmentsNode.items.isEmpty) {
            _fail(
              segmentsNode ?? rmap,
              'raiseRule "$id" of kind "pathSegment" requires a non-empty segments list.',
            );
          }
          segments = List<String>.unmodifiable(
            _stringList(segmentsNode, 'raiseRule "$id" segments', unique: true),
          );
        } else if (segmentsNode != null) {
          _fail(
            segmentsNode,
            'raiseRule "$id" of kind "$kind" cannot declare segments.',
          );
        }
        final pathsNode = _optList(rmap, 'paths');
        var paths = const <String>[];
        if (kind == 'exactPath') {
          if (pathsNode == null || pathsNode.items.isEmpty) {
            _fail(
              pathsNode ?? rmap,
              'raiseRule "$id" of kind "exactPath" requires a non-empty paths list.',
            );
          }
          paths = List<String>.unmodifiable(
            _stringList(pathsNode, 'raiseRule "$id" paths', unique: true),
          );
        } else if (pathsNode != null) {
          _fail(
            pathsNode,
            'raiseRule "$id" of kind "$kind" cannot declare paths.',
          );
        }
        final literalNode = rmap['literal'];
        final literal = _optString(rmap, 'literal');
        if (kind == 'addedText') {
          if (literal == null) {
            _fail(
              rmap,
              'raiseRule "$id" of kind "addedText" requires a literal.',
            );
          }
        } else if (literal != null) {
          _fail(
            literalNode!,
            'raiseRule "$id" of kind "$kind" cannot declare literal.',
          );
        }
        final triggerNode = rmap['trigger'];
        final trigger = _optString(rmap, 'trigger');
        if (trigger != null && !seenTriageTriggers.contains(trigger)) {
          _fail(
            triggerNode!,
            'raiseRule "$id" references unknown triageTrigger "$trigger".',
          );
        }
        raiseRules.add(
          RaiseRuleSpec(
            id: id,
            kind: kind,
            threshold: threshold,
            segments: segments,
            paths: paths,
            literal: literal,
            trigger: trigger,
            level: level,
          ),
        );
      }
    }

    // Validate format step references (initial, bootstrapInitials, canHaveChildrenIn, import, editRules, readSteps).
    for (final pf in formatsById.values) {
      StepSpec resolveFormatStep(
        String stepId,
        YamlNode errNode,
        String field,
      ) {
        final step = stepsById[stepId];
        if (step == null || step.spec.formatRef != pf.id) {
          _fail(
            errNode,
            'Format "${pf.id}" $field references unknown step "$stepId" (expected a step in format "${pf.id}").',
          );
        }
        return step.spec;
      }

      resolveFormatStep(pf.initialStepId, pf.node['initial']!, 'initial');
      for (final sid in pf.bootstrapInitialStepIds) {
        resolveFormatStep(
          sid,
          pf.node['bootstrapInitials'] ?? pf.node['initial']!,
          'bootstrapInitials',
        );
      }
      for (final sid in pf.canHaveChildrenStepIds) {
        resolveFormatStep(
          sid,
          pf.node['canHaveChildrenIn']!,
          'canHaveChildrenIn',
        );
      }
      if (pf.importSpec != null) {
        for (final sid in pf.importSpec!.stepIds) {
          resolveFormatStep(sid, pf.node['import']!, 'import.steps');
        }
      }
      for (final er in pf.editRules) {
        for (final sid in er.stepIds) {
          resolveFormatStep(sid, pf.node['editRules']!, 'editRule "${er.id}"');
        }
      }
      for (final rs in pf.readSteps) {
        for (final sid in rs.stepIds) {
          resolveFormatStep(sid, pf.node['readSteps']!, 'readStep "${rs.id}"');
        }
      }
    }

    // Parse loops.
    final loops = <String, LoopSpec>{};
    final loopNodes = <String, YamlMapNode>{};
    final loopsNode = _optList(root, 'loops');
    if (loopsNode != null) {
      for (final item in loopsNode.items) {
        final lmap = _asMap(item, 'loop');
        _checkClosedKeys(lmap, _loopKeys, 'loop');
        final id = _reqId(lmap, 'id', 'loop');
        if (loops.containsKey(id)) {
          _fail(lmap, 'Duplicate loop ID "$id".');
        }
        final limit = _reqInt(lmap, 'limit');
        if (limit < 1) {
          _fail(
            lmap['limit']!,
            'Loop "$id" limit must be a positive integer (>= 1).',
          );
        }
        loops[id] = LoopSpec(id: id, limit: limit);
        loopNodes[id] = lmap;
      }
    }

    // Parse gates.
    final gates = <String, GateSpec>{};
    final gateNodes = <String, YamlMapNode>{};
    final gatesNode = _optList(root, 'gates');
    if (gatesNode != null) {
      for (final item in gatesNode.items) {
        final gmap = _asMap(item, 'gate');
        _checkClosedKeys(gmap, _gateKeys, 'gate');
        final id = _reqId(gmap, 'id', 'gate');
        if (gates.containsKey(id)) {
          _fail(gmap, 'Duplicate gate ID "$id".');
        }
        final checksNode = _reqList(gmap, 'checks');
        if (checksNode.items.isEmpty) {
          _fail(checksNode, 'Gate "$id" must declare at least one check.');
        }
        final checks = <CheckRefSpec>[];
        final seenCheckIds = <String>{};
        for (final cItem in checksNode.items) {
          final cmap = _asMap(cItem, 'gate "$id" check');
          _checkClosedKeys(cmap, _checkRefKeys, 'gate "$id" check');
          final cid = _reqId(cmap, 'id', 'gate "$id" check');
          if (!seenCheckIds.add(cid)) {
            _fail(cmap, 'Duplicate check ID "$cid" in gate "$id".');
          }
          final nameNode = cmap['name'];
          final rawName = _reqString(cmap, 'name');
          var negated = false;
          var name = rawName;
          if (rawName.startsWith('!')) {
            negated = true;
            name = rawName.substring(1);
            if (name.isEmpty || name.startsWith('!')) {
              _fail(
                nameNode!,
                'Invalid check negation "$rawName" in gate "$id"; only a single leading "!" is allowed.',
              );
            }
          }
          final params = _optParams(cmap, 'gate "$id" check "$cid"');
          checks.add(
            CheckRefSpec(id: cid, name: name, negated: negated, params: params),
          );
        }
        gates[id] = GateSpec(
          id: id,
          checks: List<CheckRefSpec>.unmodifiable(checks),
        );
        gateNodes[id] = gmap;
      }
    }

    // Parse transitions.
    final transitionsNode = _reqList(root, 'transitions');
    final parsedTransitions = <_ParsedTransition>[];
    final seenTransitionIds = <String>{};
    final usedLoops = <String>{};
    final ownerBySourceCommand = <(String, String), String>{};
    final forbiddenCommands = {
      ...CheckRegistry.reservedCommands,
      createAction,
      editAction,
      importAction,
      ...readCommands.keys,
    };

    for (final item in transitionsNode.items) {
      final tmap = _asMap(item, 'transition');
      final tid = _reqId(tmap, 'id', 'transition');
      _compileScopeFragments(
        scope: ModuleScope.transition,
        map: tmap,
        definitionPath: 'transitions[id=$tid]',
        coreKeys: _transitionKeys,
        context: 'transition',
      );
      if (!seenTransitionIds.add(tid)) {
        _fail(tmap, 'Duplicate transition ID "$tid".');
      }
      final cmdNode = tmap['command'];
      final command = _reqString(tmap, 'command');
      if (forbiddenCommands.contains(command)) {
        _fail(
          cmdNode!,
          'Transition "$tid" command "$command" collides with a reserved or special command.',
        );
      }
      final actor = _parseActor(tmap, 'actor');

      final edgesNode = _reqList(tmap, 'edges');
      if (edgesNode.items.isEmpty) {
        _fail(edgesNode, 'Transition "$tid" must declare at least one edge.');
      }

      final edges = <EdgeSpec>[];
      final edgeNodes = <YamlMapNode>[];
      final seenEdgeIds = <String>{};
      String? transitionFormatRef;

      // Per-(fromStep) destination uniqueness and fallback ordering within this transition.
      final destinationsByFrom = <String, Set<String>>{};
      final hasRestoreByFrom = <String, bool>{};
      final seenFallbackByFrom = <String, bool>{};

      for (final eItem in edgesNode.items) {
        final emap = _asMap(eItem, 'transition "$tid" edge');
        _checkClosedKeys(emap, _edgeKeys, 'transition "$tid" edge');
        final eid = _reqId(emap, 'id', 'transition "$tid" edge');
        if (!seenEdgeIds.add(eid)) {
          _fail(emap, 'Duplicate edge ID "$eid" in transition "$tid".');
        }
        final fromNode = emap['from'];
        final fromStepId = _reqString(emap, 'from');
        final fromStep = stepsById[fromStepId];
        if (fromStep == null) {
          _fail(
            fromNode!,
            'Edge "$eid" references unknown source step "$fromStepId".',
          );
        }
        if (fromStep.spec.terminal) {
          _fail(
            fromNode!,
            'Terminal step "$fromStepId" cannot have outgoing edge "$eid".',
          );
        }

        transitionFormatRef ??= fromStep.spec.formatRef;
        if (fromStep.spec.formatRef != transitionFormatRef) {
          _fail(
            fromNode!,
            'Edge "$eid" crosses formats ("${fromStep.spec.formatRef}" vs "$transitionFormatRef").',
          );
        }

        final existingOwner = ownerBySourceCommand[(fromStepId, command)];
        if (existingOwner != null && existingOwner != tid) {
          _fail(
            emap,
            'Source step "$fromStepId" and command "$command" are already handled by transition "$existingOwner".',
          );
        }
        ownerBySourceCommand[(fromStepId, command)] = tid;

        final restoreBeforeBlock = _optBool(emap, 'restoreBeforeBlock', false);
        final toNode = emap['to'];
        final toStepId = _optString(emap, 'to');
        String? toStatus;
        if (restoreBeforeBlock) {
          if (toStepId != null) {
            _fail(
              toNode!,
              'Edge "$eid" cannot set both "to" and "restoreBeforeBlock: true".',
            );
          }
          if (hasRestoreByFrom[fromStepId] == true) {
            _fail(
              emap,
              'Ambiguous duplicate restoreBeforeBlock destination from "$fromStepId" on "$command".',
            );
          }
          hasRestoreByFrom[fromStepId] = true;
        } else {
          if (toStepId == null) {
            _fail(
              emap,
              'Edge "$eid" requires a destination step "to" (or restoreBeforeBlock: true).',
            );
          }
          final toStep = stepsById[toStepId];
          if (toStep == null) {
            _fail(
              toNode!,
              'Edge "$eid" references unknown destination step "$toStepId".',
            );
          }
          if (toStep.spec.formatRef != fromStep.spec.formatRef) {
            _fail(
              toNode!,
              'Edge "$eid" cannot cross formats ("${fromStep.spec.formatRef}" -> "${toStep.spec.formatRef}").',
            );
          }
          final seenDests = destinationsByFrom.putIfAbsent(
            fromStepId,
            () => {},
          );
          if (!seenDests.add(toStepId)) {
            _fail(
              emap,
              'Ambiguous destination "$toStepId" from "$fromStepId" on "$command" in edge "$eid".',
            );
          }
          toStatus = toStep.spec.status;
        }

        final gateListNode = _optList(emap, 'gates');
        final edgeGates = gateListNode == null
            ? const <String>[]
            : List<String>.unmodifiable(
                _stringList(gateListNode, 'edge "$eid" gates', unique: true),
              );
        for (final gid in edgeGates) {
          if (!gates.containsKey(gid)) {
            _fail(gateListNode!, 'Edge "$eid" references unknown gate "$gid".');
          }
        }

        if (seenFallbackByFrom[fromStepId] == true) {
          _fail(
            emap,
            'Unconditional fallback edge from "$fromStepId" on "$command" must be last (edge "$eid" follows it).',
          );
        }
        if (edgeGates.isEmpty) {
          seenFallbackByFrom[fromStepId] = true;
        }

        final loopNode = emap['loop'];
        final loopId = _optString(emap, 'loop');
        if (loopId != null) {
          if (!loops.containsKey(loopId)) {
            _fail(loopNode!, 'Edge "$eid" references unknown loop "$loopId".');
          }
          usedLoops.add(loopId);
        }

        edges.add(
          EdgeSpec(
            id: eid,
            fromStep: fromStepId,
            toStep: toStepId,
            fromStatus: fromStep.spec.status,
            toStatus: toStatus,
            restoreBeforeBlock: restoreBeforeBlock,
            gates: edgeGates,
            loop: loopId,
          ),
        );
        edgeNodes.add(emap);
      }

      final format = formatsById[transitionFormatRef!]!;

      // Guards.
      final guards = <GuardSpec>[];
      final guardNodes = <YamlMapNode>[];
      final guardsNode = _optList(tmap, 'guards');
      if (guardsNode != null) {
        final seenGuardIds = <String>{};
        for (final gItem in guardsNode.items) {
          final gmap = _asMap(gItem, 'transition "$tid" guard');
          _checkClosedKeys(gmap, _guardKeys, 'transition "$tid" guard');
          final gid = _reqId(gmap, 'id', 'transition "$tid" guard');
          if (!seenGuardIds.add(gid)) {
            _fail(gmap, 'Duplicate guard ID "$gid" in transition "$tid".');
          }
          final nameNode = gmap['name'];
          final gname = _reqString(gmap, 'name');
          if (gname.startsWith('!')) {
            _fail(nameNode!, 'Guard "$gid" cannot negate "$gname".');
          }
          final params = _optParams(gmap, 'guard "$gid"');
          guards.add(GuardSpec(id: gid, name: gname, params: params));
          guardNodes.add(gmap);
          if (knownChecks != null && !knownChecks!.contains(gname)) {
            _fail(
              gmap,
              '[modules.unknown_check] Transition "$tid" guards entry "$gid" references unknown check "$gname".',
            );
          }
        }
      }

      // Required & bootstrap fields.
      final reqFieldsNode = _optList(tmap, 'requiredFields');
      final requiredFields = reqFieldsNode == null
          ? const <String>{}
          : Set<String>.unmodifiable(
              _stringList(
                reqFieldsNode,
                'transition "$tid" requiredFields',
                unique: true,
              ),
            );
      for (final ef in requiredFields) {
        if (!evidenceFields.containsKey(ef)) {
          _fail(
            reqFieldsNode!,
            'Transition "$tid" references unknown evidenceField "$ef".',
          );
        }
      }
      final optFieldsNode = _optList(tmap, 'optionalFields');
      final optionalFields = optFieldsNode == null
          ? const <String>{}
          : Set<String>.unmodifiable(
              _stringList(
                optFieldsNode,
                'transition "$tid" optionalFields',
                unique: true,
              ),
            );
      for (final ef in optionalFields) {
        if (!evidenceFields.containsKey(ef)) {
          _fail(
            optFieldsNode!,
            'Transition "$tid" references unknown optionalField "$ef".',
          );
        }
        if (requiredFields.contains(ef)) {
          _fail(
            optFieldsNode!,
            'Transition "$tid" cannot list "$ef" in both requiredFields and optionalFields.',
          );
        }
      }
      final bootFieldsNode = _optList(tmap, 'bootstrapExtraFields');
      final bootstrapExtraFields = bootFieldsNode == null
          ? const <String>{}
          : Set<String>.unmodifiable(
              _stringList(
                bootFieldsNode,
                'transition "$tid" bootstrapExtraFields',
                unique: true,
              ),
            );
      for (final ef in bootstrapExtraFields) {
        if (!evidenceFields.containsKey(ef)) {
          _fail(
            bootFieldsNode!,
            'Transition "$tid" references unknown bootstrapExtraField "$ef".',
          );
        }
      }

      final lockEffect = _parseLockEffect(tmap);
      final verdictRole = _parseVerdictRole(tmap);

      // writesSections & adviceSection (specified by section ID, resolved to section name).
      final writesSecNode = _optList(tmap, 'writesSections');
      final writesSectionIds = <String>{};
      final writesSectionNames = <String>{};
      if (writesSecNode != null) {
        for (final sid in _stringList(
          writesSecNode,
          'transition "$tid" writesSections',
          unique: true,
        )) {
          final sec = format.sectionById[sid];
          if (sec == null) {
            _fail(
              writesSecNode,
              'Transition "$tid" writesSections references unknown section ID "$sid" in format "${format.id}".',
            );
          }
          writesSectionIds.add(sid);
          writesSectionNames.add(sec.name);
        }
      }

      String? adviceSectionName;
      final adviceId = _optString(tmap, 'adviceSection');
      if (adviceId != null) {
        if (!writesSectionIds.contains(adviceId)) {
          _fail(
            tmap['adviceSection']!,
            'Transition "$tid" adviceSection "$adviceId" must be listed in writesSections.',
          );
        }
        adviceSectionName = format.sectionById[adviceId]!.name;
      }

      final setsBlocked = _optBool(tmap, 'setsBlocked', false);
      final recordsAuthorship = _optBool(tmap, 'recordsAuthorship', false);
      final grantsChildren = _optBool(tmap, 'grantsChildren', false);
      final suggest = _optBool(tmap, 'suggest', true);
      final successNote = _optString(tmap, 'successNote');

      // Parse optional approvals allowlist.
      final approvals = <ApprovalChannelSpec>[];
      final approvalsNode = _optList(tmap, 'approvals');
      if (approvalsNode != null) {
        if (approvalsNode.items.isEmpty) {
          _fail(
            approvalsNode,
            'Transition "$tid" approvals list must not be empty when declared.',
          );
        }
        final seenApprovalIds = <String>{};
        var sawTerminalProvider = false;
        for (final aItem in approvalsNode.items) {
          final amap = _asMap(aItem, 'transition "$tid" approval');
          _checkClosedKeys(
            amap,
            _approvalBindingKeys,
            'transition "$tid" approval',
          );
          final aid = _reqId(amap, 'id', 'transition "$tid" approval');
          if (aid == cliChannel || aid == bootstrapChannel) {
            _fail(
              amap['id']!,
              'Transition "$tid" approval channel "$aid" is reserved for CLI/bootstrap events.',
            );
          }
          if (!seenApprovalIds.add(aid)) {
            _fail(
              amap,
              'Duplicate approval channel ID "$aid" on transition "$tid".',
            );
          }
          final providerNode = amap['provider'];
          final provider = _reqString(amap, 'provider');
          if (provider == terminalApprovalProvider) {
            if (sawTerminalProvider) {
              _fail(
                providerNode!,
                'Transition "$tid" declares more than one "$terminalApprovalProvider" approval channel.',
              );
            }
            sawTerminalProvider = true;
          } else {
            if (aid == terminalApprovalProvider) {
              _fail(
                providerNode!,
                'Transition "$tid" channel ID "$terminalApprovalProvider" is reserved for the built-in "$terminalApprovalProvider" provider.',
              );
            }
            final dot = provider.indexOf('.');
            if (dot <= 0 ||
                dot != provider.lastIndexOf('.') ||
                dot == provider.length - 1) {
              _fail(
                providerNode!,
                'Transition "$tid" approval provider "$provider" must be "$terminalApprovalProvider" or "<providerId>.<name>".',
              );
            }
            final providerId = provider.substring(0, dot);
            if (!seenProviders.contains(providerId)) {
              _fail(
                providerNode!,
                'Transition "$tid" approval provider "$provider" references undeclared provider "$providerId".',
              );
            }
          }
          approvals.add(ApprovalChannelSpec(id: aid, provider: provider));
        }
      }

      // Any transition that records an engine constant attestation field must
      // pair it with either an explicit approvals allowlist or the
      // terminalConfirm guard. If the built-in terminal provider is in
      // approvals, terminalConfirm remains required so patches cannot drop
      // interactive confirmation.
      final requiresAttestation = requiredFields.any(
        (f) => evidenceFields[f]?.kind == EvidenceKind.constantString,
      );
      final hasTerminalApproval = approvals.any(
        (a) => a.provider == terminalApprovalProvider,
      );
      if (requiresAttestation &&
          (approvals.isEmpty || hasTerminalApproval) &&
          !guards.any((g) => g.name == 'terminalConfirm')) {
        _fail(
          tmap,
          'Transition "$tid" requires the "terminalConfirm" guard when recording a constant attestation field.',
        );
      }

      final parsedTriggers = _parseTriggers(
        tmap,
        allowedPhases: const {TriggerPhase.transition},
        context: 'transition "$tid"',
      );

      // Build backward-compatible TransitionSpec fields alongside the new graph fields.
      final fromStatuses = Set<String>.unmodifiable({
        for (final e in edges) e.fromStatus,
      });
      final distinctToStatuses = {
        for (final e in edges)
          if (e.toStatus != null) e.toStatus!,
      };
      final allRestore = edges.every((e) => e.restoreBeforeBlock);
      final singleTo = !allRestore && distinctToStatuses.length == 1
          ? distinctToStatuses.single
          : null;

      // Legacy checks list combines non-negatable guards so replay and snapshot
      // invariants work uniformly across both compiled and Dart workflows.
      final guardNames = List<String>.unmodifiable([
        for (final g in guards) g.name,
      ]);

      final approvalPurpose = _optString(tmap, 'approvalPurpose');
      if (approvalPurpose != null) {
        if (!validWorkflowIdPattern.hasMatch(approvalPurpose)) {
          _fail(
            tmap['approvalPurpose']!,
            'Transition "$tid" approvalPurpose "$approvalPurpose" is not a valid ID.',
          );
        }
        if (approvals.isEmpty) {
          _fail(
            tmap['approvalPurpose']!,
            'Transition "$tid" declares approvalPurpose "$approvalPurpose" without approvals.',
          );
        }
      }

      final spec = TransitionSpec(
        id: tid,
        action: command,
        from: fromStatuses,
        to: singleTo,
        restoreBeforeBlock: allRestore,
        setsBlocked: setsBlocked,
        recordsAuthorship: recordsAuthorship,
        grantsChildren: grantsChildren,
        suggest: suggest,
        successNote: successNote,
        actor: actor,
        requiredFields: requiredFields,
        optionalFields: optionalFields,
        bootstrapExtraFields: bootstrapExtraFields,
        lockEffect: lockEffect,
        verdictRole: verdictRole,
        writesSections: Set<String>.unmodifiable(writesSectionNames),
        adviceSection: adviceSectionName,
        checks: guardNames,
        edges: List<EdgeSpec>.unmodifiable(edges),
        guards: List<GuardSpec>.unmodifiable(guards),
        triggers: List<TriggerSpec>.unmodifiable([
          for (final t in parsedTriggers) t.spec,
        ]),
        approvals: List<ApprovalChannelSpec>.unmodifiable(approvals),
        approvalPurpose: approvalPurpose,
      );

      parsedTransitions.add(
        _ParsedTransition(
          id: tid,
          command: command,
          actor: actor,
          formatRef: format.id,
          spec: spec,
          node: tmap,
          edgeNodes: edgeNodes,
          guardNodes: guardNodes,
          triggerNodes: [for (final t in parsedTriggers) t.node],
          writesSectionIds: Set<String>.unmodifiable(writesSectionIds),
        ),
      );
    }

    // Reject unused loops.
    for (final entry in loopNodes.entries) {
      if (!usedLoops.contains(entry.key)) {
        _fail(
          entry.value,
          'Declared loop "${entry.key}" is unused by any transition edge.',
        );
      }
    }

    // Validate reachability and acyclicity (expanding restoreBeforeBlock) per format.
    for (final pf in formatsById.values) {
      final formatSteps = stepsByFormat[pf.id] ?? const <_ParsedStep>[];
      final formatTransitions = [
        for (final t in parsedTransitions)
          if (t.formatRef == pf.id) t,
      ];

      // Build incoming non-terminal sources for each step (used to expand restoreBeforeBlock).
      final incomingNonTerminal = <String, Set<String>>{};
      for (final t in formatTransitions) {
        for (final e in t.spec.edges) {
          if (!e.restoreBeforeBlock && e.toStep != null) {
            final fromStep = stepsById[e.fromStep]!;
            if (!fromStep.spec.terminal) {
              incomingNonTerminal
                  .putIfAbsent(e.toStep!, () => <String>{})
                  .add(e.fromStep);
            }
          }
        }
      }

      // Collect all directed edges (with loop marker and YAML node for error location).
      final allDirected =
          <({String from, String to, String? loop, YamlMapNode node})>[];
      for (final t in formatTransitions) {
        for (var i = 0; i < t.spec.edges.length; i++) {
          final e = t.spec.edges[i];
          final enode = t.edgeNodes[i];
          if (e.restoreBeforeBlock) {
            final sources = incomingNonTerminal[e.fromStep] ?? const <String>{};
            if (sources.isEmpty) {
              _fail(
                enode,
                'restoreBeforeBlock edge "${e.id}" from "${e.fromStep}" has no incoming non-terminal transitions to restore to.',
              );
            }
            for (final prev in sources) {
              // Ensure restoreBeforeBlock cannot collide on replay with an
              // explicit edge destination from the same (fromStep, command).
              for (final other in t.spec.edges) {
                if (identical(other, e)) continue;
                if (other.fromStep == e.fromStep && other.toStep == prev) {
                  _fail(
                    enode,
                    'restoreBeforeBlock edge "${e.id}" from "${e.fromStep}" collides with explicit destination "$prev" on edge "${other.id}".',
                  );
                }
              }
              allDirected.add((
                from: e.fromStep,
                to: prev,
                loop: e.loop,
                node: enode,
              ));
            }
          } else {
            allDirected.add((
              from: e.fromStep,
              to: e.toStep!,
              loop: e.loop,
              node: enode,
            ));
          }
        }
      }

      // 1. Reachability from legal initial states.
      final adjAll = <String, List<String>>{};
      for (final edge in allDirected) {
        adjAll.putIfAbsent(edge.from, () => []).add(edge.to);
      }
      final visited = <String>{};
      final queue = <String>[pf.initialStepId, ...pf.bootstrapInitialStepIds];
      while (queue.isNotEmpty) {
        final cur = queue.removeLast();
        if (!visited.add(cur)) continue;
        for (final next in adjAll[cur] ?? const <String>[]) {
          if (!visited.contains(next)) queue.add(next);
        }
      }
      for (final ps in formatSteps) {
        if (!visited.contains(ps.spec.id)) {
          _fail(
            ps.node,
            'Step "${ps.spec.id}" in format "${pf.id}" is unreachable from initial step "${pf.initialStepId}".',
          );
        }
      }

      // Validate testLock <-> testLockManifest transition pairing on this format.
      final lockTransitions = [
        for (final pt in formatTransitions)
          if (pt.spec.checks.contains(testLockManifestCheckName)) pt,
      ];
      if (pf.testLock != null) {
        if (lockTransitions.isEmpty) {
          _fail(
            pf.node['testLock'] ?? pf.node,
            'Format "${pf.id}" declares testLock without a transition carrying "$testLockManifestCheckName".',
          );
        }
        if (lockTransitions.length > 1) {
          _fail(
            lockTransitions[1].node,
            'Format "${pf.id}" declares more than one transition carrying "$testLockManifestCheckName".',
          );
        }
      } else if (lockTransitions.isNotEmpty) {
        _fail(
          lockTransitions.first.node,
          'Transition "${lockTransitions.first.id}" carries "$testLockManifestCheckName" on format "${pf.id}" which does not declare testLock.',
        );
      }
      for (final pt in formatTransitions) {
        if (pt.spec.checks.contains(testLockGrantCheckName)) {
          if (pf.testLock == null) {
            _fail(
              pt.node,
              'Transition "${pt.id}" carries "$testLockGrantCheckName" on format "${pf.id}" which does not declare testLock.',
            );
          }
          if (pt.spec.approvalPurpose == null) {
            _fail(
              pt.node,
              'Transition "${pt.id}" carries "$testLockGrantCheckName" without declaring approvalPurpose.',
            );
          }
        }
        if (pt.spec.checks.contains(testLockUpgradeCheckName)) {
          if (pf.testLock == null) {
            _fail(
              pt.node,
              'Transition "${pt.id}" carries "$testLockUpgradeCheckName" on format "${pf.id}" which does not declare testLock.',
            );
          }
        }
      }

      // 2. Acyclicity after removing all loop-marked edges (including self-edges).
      final unmarkedAdj = <String, List<({String to, YamlMapNode node})>>{};
      for (final edge in allDirected) {
        if (edge.loop != null) continue;
        if (edge.from == edge.to) {
          _fail(
            edge.node,
            'Unbounded self-loop on step "${edge.from}"; mark it with a declared loop.',
          );
        }
        unmarkedAdj.putIfAbsent(edge.from, () => []).add((
          to: edge.to,
          node: edge.node,
        ));
      }

      // 3-color DFS: 0 = unvisited, 1 = visiting, 2 = done.
      final color = <String, int>{};
      for (final ps in formatSteps) {
        if ((color[ps.spec.id] ?? 0) == 0) {
          _dfsCheckUnboundedCycles(ps.spec.id, color, unmarkedAdj);
        }
      }
    }

    // Build immutable KindSpecs per format and assemble Workflow.
    final transitionsByFormat = <String, Map<String, TransitionSpec>>{};
    final allTransitionsByFormat = <String, List<TransitionSpec>>{};
    for (final pt in parsedTransitions) {
      final fmtMap = transitionsByFormat.putIfAbsent(pt.formatRef, () => {});
      final fmtList = allTransitionsByFormat.putIfAbsent(
        pt.formatRef,
        () => <TransitionSpec>[],
      );
      for (final existing in fmtList) {
        if (existing.action != pt.command) continue;
        if (existing.from.any(pt.spec.from.contains)) {
          _fail(
            pt.node,
            'Format "${pt.formatRef}" declares overlapping transitions for command "${pt.command}".',
          );
        }
      }
      fmtList.add(pt.spec);
      fmtMap.putIfAbsent(pt.command, () => pt.spec);
    }

    final kindsMap = <String, KindSpec>{};
    for (final pk in parsedKinds) {
      final versionSpecs = <int, KindSpec>{};
      for (final pf in pk.formats) {
        final fSteps = stepsByFormat[pf.id] ?? const <_ParsedStep>[];
        final liveStatuses = <String>{};
        final closedStatuses = <String>{};
        String? doneStatus;
        String? droppedStatus;
        String? activeStatus;
        String? blockedStatus;
        final stepMapByStatus = <String, StepSpec>{};

        for (final ps in fSteps) {
          stepMapByStatus[ps.spec.status] = ps.spec;
          if (ps.spec.terminal) {
            closedStatuses.add(ps.spec.status);
          } else {
            liveStatuses.add(ps.spec.status);
          }
          switch (ps.spec.role) {
            case StepRole.done:
              doneStatus = ps.spec.status;
            case StepRole.dropped:
              droppedStatus = ps.spec.status;
            case StepRole.active:
              activeStatus = ps.spec.status;
            case StepRole.blocked:
              blockedStatus = ps.spec.status;
            case null:
              break;
          }
        }
        if (pf.allowsDependencyTarget && doneStatus == null) {
          _fail(
            pf.node,
            'Format "${pf.id}" enables allowsDependencyTarget but declares no step with role: done.',
          );
        }
        // If no explicit role: done step exists, leave doneStatus null unless
        // there is a single terminal step? Wait: leaving doneStatus null when
        // no role: done is declared avoids guessing (e.g. chapter has no
        // children or dependencies, and nested explicitly declares role: done).

        final initialStatus = stepsById[pf.initialStepId]!.spec.status;
        final bootstrapInitialStatuses = Set<String>.unmodifiable({
          for (final sid in pf.bootstrapInitialStepIds)
            stepsById[sid]!.spec.status,
        });
        final canHaveChildrenStatuses = Set<String>.unmodifiable({
          for (final sid in pf.canHaveChildrenStepIds)
            stepsById[sid]!.spec.status,
        });
        final lockedSectionNames = Set<String>.unmodifiable({
          for (final sid in pf.lockedSectionIds) pf.sectionById[sid]!.name,
        });
        final descSectionName = pf.descriptionSectionId == null
            ? null
            : pf.sectionById[pf.descriptionSectionId!]!.name;

        final importStatuses = pf.importSpec == null
            ? const <String>{}
            : Set<String>.unmodifiable({
                for (final sid in pf.importSpec!.stepIds)
                  stepsById[sid]!.spec.status,
              });
        final importReqFields = pf.importSpec == null
            ? const <String>{}
            : Set<String>.unmodifiable(pf.importSpec!.requiredFields);

        final editRules = List<EditRule>.unmodifiable([
          for (final er in pf.editRules)
            EditRule(
              statuses: Set<String>.unmodifiable({
                for (final sid in er.stepIds) stepsById[sid]!.spec.status,
              }),
              actor: er.actor,
              sections: er.sectionIds == null
                  ? null
                  : Set<String>.unmodifiable({
                      for (final sid in er.sectionIds!)
                        pf.sectionById[sid]!.name,
                    }),
              allowAnySection: er.allowAnySection,
              allowDesignBlock: er.allowDesignBlock,
              allowSummary: er.allowSummary,
            ),
        ]);

        final readStepStatuses = Map<String, Set<String>>.unmodifiable({
          for (final rs in pf.readSteps)
            rs.stepName: Set<String>.unmodifiable({
              for (final sid in rs.stepIds) stepsById[sid]!.spec.status,
            }),
        });

        final fTransitions = Map<String, TransitionSpec>.unmodifiable(
          transitionsByFormat[pf.id] ?? const <String, TransitionSpec>{},
        );

        versionSpecs[pf.formatNumber] = KindSpec(
          name: pk.id,
          prefix: pk.prefix,
          isRoot: pk.isRoot,
          allowedChildren: Set<String>.unmodifiable(pk.children),
          directoryName: pk.directory,
          initialStatus: initialStatus,
          bootstrapInitialStatuses: bootstrapInitialStatuses,
          liveStatuses: Set<String>.unmodifiable(liveStatuses),
          closedStatuses: Set<String>.unmodifiable(closedStatuses),
          doneStatus: doneStatus,
          droppedStatus: droppedStatus,
          activeStatus: activeStatus,
          blockedStatus: blockedStatus,
          canHaveChildrenIn: canHaveChildrenStatuses,
          sections: pf.sections,
          customFields: pf.customFields,
          stepsByStatus: Map<String, StepSpec>.unmodifiable(stepMapByStatus),
          formatId: pf.id,
          formatNumber: pf.formatNumber,
          descriptionSection: descSectionName,
          lockedSections: lockedSectionNames,
          hasOwner: pf.hasOwner,
          allowsAssignee: pf.allowsAssignee,
          allowsDepends: pf.allowsDepends,
          allowsDependencyTarget: pf.allowsDependencyTarget,
          allowsDesignRefs: pf.allowsDesignRefs,
          importableStatuses: importStatuses,
          importActor: pf.importSpec?.actor,
          importRequiredFields: importReqFields,
          editRules: editRules,
          transitions: fTransitions,
          allTransitions: List<TransitionSpec>.unmodifiable(
            allTransitionsByFormat[pf.id] ?? const <TransitionSpec>[],
          ),
          readStepStatuses: readStepStatuses,
          createFormat: pk.createFormat,
          designProfile: pf.designProfileId,
          ratingField: pf.ratingFieldId,
          testLock: pf.testLock,
          acceptanceMinimum: pf.acceptanceMinimum,
          minWork: pf.minWork,
          maxWork: pf.maxWork,
          generatedChildKind: pf.generatedChildKind,
          generatedChildFormat: pf.generatedChildFormat,
        );
      }

      final unmodifiableVersions = Map<int, KindSpec>.unmodifiable(
        versionSpecs,
      );
      // Base spec for this kind carries versions map and createFormat.
      final primary =
          versionSpecs[formatVersion] ?? versionSpecs[pk.createFormat]!;
      kindsMap[pk.id] = KindSpec(
        name: primary.name,
        prefix: primary.prefix,
        isRoot: primary.isRoot,
        allowedChildren: primary.allowedChildren,
        directoryName: primary.directoryName,
        initialStatus: primary.initialStatus,
        bootstrapInitialStatuses: primary.bootstrapInitialStatuses,
        liveStatuses: primary.liveStatuses,
        closedStatuses: primary.closedStatuses,
        doneStatus: primary.doneStatus,
        droppedStatus: primary.droppedStatus,
        activeStatus: primary.activeStatus,
        blockedStatus: primary.blockedStatus,
        canHaveChildrenIn: primary.canHaveChildrenIn,
        sections: primary.sections,
        customFields: primary.customFields,
        stepsByStatus: primary.stepsByStatus,
        formatId: primary.formatId,
        formatNumber: primary.formatNumber,
        descriptionSection: primary.descriptionSection,
        lockedSections: primary.lockedSections,
        hasOwner: primary.hasOwner,
        allowsAssignee: primary.allowsAssignee,
        allowsDepends: primary.allowsDepends,
        allowsDependencyTarget: primary.allowsDependencyTarget,
        allowsDesignRefs: primary.allowsDesignRefs,
        importableStatuses: primary.importableStatuses,
        importActor: primary.importActor,
        importRequiredFields: primary.importRequiredFields,
        editRules: primary.editRules,
        transitions: primary.transitions,
        allTransitions: primary.allTransitions,
        readStepStatuses: primary.readStepStatuses,
        versions: unmodifiableVersions,
        createFormat: pk.createFormat,
        designProfile: primary.designProfile,
        ratingField: primary.ratingField,
        testLock: primary.testLock,
        acceptanceMinimum: primary.acceptanceMinimum,
        minWork: primary.minWork,
        maxWork: primary.maxWork,
        generatedChildKind: primary.generatedChildKind,
        generatedChildFormat: primary.generatedChildFormat,
      );
    }

    final frozenScopedExtensions =
        Map<String, Map<String, Map<String, Object?>>>.unmodifiable({
          for (final modEntry in _scopedExtensions.entries)
            modEntry.key: Map<String, Map<String, Object?>>.unmodifiable({
              for (final keyEntry in modEntry.value.entries)
                keyEntry.key: Map<String, Object?>.unmodifiable(keyEntry.value),
            }),
        });
    final workflowExtensions = Map<String, Map<String, Object?>>.unmodifiable({
      for (final modEntry in frozenScopedExtensions.entries)
        modEntry.key: Map<String, Object?>.unmodifiable({
          for (final keyEntry in modEntry.value.entries)
            if (keyEntry.value.containsKey(''))
              keyEntry.key: keyEntry.value[''],
        }),
    });

    final workflow = Workflow(
      id: workflowId,
      formatVersion: formatVersion,
      summaryMaxScalarLength: summaryMaxScalarLength,
      summaryFieldName: summaryFieldName,
      fieldOrder: fieldOrder,
      cliChannel: cliChannel,
      bootstrapChannel: bootstrapChannel,
      terminalApprovalProvider: terminalApprovalProvider,
      createAction: createAction,
      editAction: editAction,
      editSectionField: editSectionField,
      importAction: importAction,
      lockExtraFields: lockExtraFields,
      titleLockKey: titleLockKey,
      identityLockKey: identityLockKey,
      identityLockFields: identityLockFields,
      evidenceFields: Map<String, EvidenceFieldSpec>.unmodifiable(
        evidenceFields,
      ),
      kinds: Map<String, KindSpec>.unmodifiable(kindsMap),
      readCommands: Map<String, String>.unmodifiable(readCommands),
      readCommandOptions: Map<String, List<String>>.unmodifiable(
        readCommandOptions,
      ),
      readCommandActorRoles: Map<String, String>.unmodifiable(
        readCommandActorRoles,
      ),
      roles: roles,
      gates: Map<String, GateSpec>.unmodifiable(gates),
      loops: Map<String, LoopSpec>.unmodifiable(loops),
      steps: Map<String, StepSpec>.unmodifiable({
        for (final entry in stepsById.entries) entry.key: entry.value.spec,
      }),
      reviewCycles: Map<String, ReviewCycleSpec>.unmodifiable(reviewCycles),
      providers: List<String>.unmodifiable(providers),
      skills: List<SkillSpec>.unmodifiable(skills),
      levels: List<LevelSpec>.unmodifiable(levels),
      triageTriggers: List<TriageTriggerSpec>.unmodifiable(triageTriggers),
      designProfiles: List<DesignProfileSpec>.unmodifiable(designProfiles),
      ratingScales: List<RatingScaleSpec>.unmodifiable(ratingScales),
      reviewers: List<ReviewerSpec>.unmodifiable(reviewers),
      raiseRules: List<RaiseRuleSpec>.unmodifiable(raiseRules),
      policySources: List<({String name, String sha256})>.unmodifiable(
        policySources,
      ),
      extensions: workflowExtensions,
      scopedExtensions: frozenScopedExtensions,
      fromYaml: true,
    );

    if (_pendingFragmentValidations.isNotEmpty) {
      final workflowView = workflowViewForModule(workflow);
      for (final item in _pendingFragmentValidations) {
        final fullPath = item.definitionPath.isEmpty
            ? item.binding.fragment.key
            : '${item.definitionPath}.${item.binding.fragment.key}';
        final Diagnostic? diag;
        try {
          diag = item.binding.fragment.validate!(
            workflowView,
            item.definitionPath,
            item.value,
          );
        } catch (error) {
          final msg = error is FormatException ? error.message : '$error';
          throw FormatException(
            '${item.location}: module "${item.binding.moduleId}" field "$fullPath": $msg',
          );
        }
        if (diag != null) {
          final diagLoc = diag.location == item.location
              ? item.location
              : '${item.location} (${diag.location})';
          final diagField =
              (diag.field == null || diag.field == item.binding.fragment.key)
              ? 'field "$fullPath"'
              : 'field "$fullPath" (${diag.field})';
          throw FormatException(
            '[${diag.rule}] $diagLoc: module "${item.binding.moduleId}" $diagField: ${diag.reason} Repair: ${diag.repair}',
          );
        }
      }
    }

    return _CompiledIntermediate(
      workflow: workflow,
      formatsById: formatsById,
      stepsById: stepsById,
      gateNodesById: gateNodes,
      transitions: parsedTransitions,
    );
  }

  void _dfsCheckUnboundedCycles(
    String start,
    Map<String, int> color,
    Map<String, List<({String to, YamlNode node})>> unmarkedAdj,
  ) {
    color[start] = 1;
    final outgoing = unmarkedAdj[start];
    if (outgoing != null) {
      for (final edge in outgoing) {
        final c = color[edge.to] ?? 0;
        if (c == 1) {
          _fail(
            edge.node,
            'Unbounded cycle detected reaching step "${edge.to}" without a loop limit.',
          );
        }
        if (c == 0) {
          _dfsCheckUnboundedCycles(edge.to, color, unmarkedAdj);
        }
      }
    }
    color[start] = 2;
  }

  /// Validates all local bindings that depend only on [workflow] and
  /// [baseRegistry] (core + selected modules), without requiring external
  /// providers. Runs in setup and before provider resolution in live load.
  void validateLocalBindings(
    Workflow workflow,
    _CompiledIntermediate parsed,
    CheckRegistry baseRegistry,
  ) {
    for (final entry in workflow.gates.entries) {
      final gate = entry.value;
      final gnode = parsed.gateNodesById[entry.key]!;
      for (final check in gate.checks) {
        final core = baseRegistry[check.name];
        if (core == null) continue;
        if (core.nonNegatable && check.negated) {
          _fail(
            gnode,
            'Safety check "${check.name}" in gate "${gate.id}" cannot be negated.',
          );
        }
        if (core.nonNegatable) {
          _fail(
            gnode,
            'Safety check "${check.name}" belongs in transition guards, not gate "${gate.id}".',
          );
        }
        if (core.snapshot == null) {
          final ownerText = core.moduleId == null
              ? ''
              : ' (module "${core.moduleId}")';
          _fail(
            gnode,
            '[modules.invalid_gate_check] Gate "${gate.id}" check "${check.id}" uses "${check.name}"$ownerText which has no snapshot callback.',
          );
        }
        if (check.params.isNotEmpty) {
          _fail(
            gnode,
            'Core check "${check.name}" in gate "${gate.id}" accepts no parameters.',
          );
        }
      }
    }

    for (final pt in parsed.transitions) {
      for (var i = 0; i < pt.spec.guards.length; i++) {
        final guard = pt.spec.guards[i];
        final gnode = pt.guardNodes[i];
        final core = baseRegistry[guard.name];
        if (core == null) {
          _fail(
            gnode,
            '[modules.unknown_check] Transition "${pt.id}" guards entry "${guard.id}" references unknown check "${guard.name}".',
          );
        }
        if (guard.params.isNotEmpty) {
          _fail(
            gnode,
            'Guard "${guard.id}" ("${guard.name}") accepts no parameters.',
          );
        }
        if (core.requiresCycleOnSourceStep) {
          for (final edge in pt.spec.edges) {
            final fromStep = parsed.stepsById[edge.fromStep];
            if (fromStep != null && fromStep.spec.cycle == null) {
              _fail(
                fromStep.node,
                'Step "${fromStep.spec.id}" requires a cycle binding for transition "${pt.id}" guard "${guard.id}".',
              );
            }
          }
        }
        if (core.requiresCycleOnTargetStep) {
          for (final edge in pt.spec.edges) {
            final toStepId = edge.toStep;
            if (toStepId != null) {
              final toStep = parsed.stepsById[toStepId];
              if (toStep != null && toStep.spec.cycle == null) {
                _fail(
                  toStep.node,
                  'Step "${toStep.spec.id}" requires a cycle binding for transition "${pt.id}" guard "${guard.id}".',
                );
              }
            }
          }
        }
      }
    }

    baseRegistry.validateWorkflow(workflow);
  }

  void validateHandlersAndContracts(
    Workflow workflow,
    _CompiledIntermediate parsed,
    CheckRegistry registry,
  ) {
    // 1. Validate every gate check reference (even if gate is unused).
    for (final entry in workflow.gates.entries) {
      final gate = entry.value;
      final gnode = parsed.gateNodesById[entry.key]!;
      for (final check in gate.checks) {
        final core = registry[check.name];
        final handler = registry.handler(check.name);
        if (core != null) {
          if (core.nonNegatable && check.negated) {
            _fail(
              gnode,
              'Safety check "${check.name}" in gate "${gate.id}" cannot be negated.',
            );
          }
          if (core.nonNegatable) {
            _fail(
              gnode,
              'Safety check "${check.name}" belongs in transition guards, not gate "${gate.id}".',
            );
          }
          if (core.snapshot == null) {
            final ownerText = core.moduleId == null
                ? ''
                : ' (module "${core.moduleId}")';
            _fail(
              gnode,
              '[modules.invalid_gate_check] Gate "${gate.id}" check "${check.id}" uses "${check.name}"$ownerText which has no snapshot callback.',
            );
          }
          if (check.params.isNotEmpty) {
            _fail(
              gnode,
              'Core check "${check.name}" in gate "${gate.id}" accepts no parameters.',
            );
          }
          continue;
        }
        if (handler == null) {
          _fail(
            gnode,
            'Gate "${gate.id}" check "${check.id}" references unknown handler "${check.name}".',
          );
        }
        if (handler.kind != 'check') {
          _fail(
            gnode,
            'Gate "${gate.id}" check "${check.id}" references "${check.name}" which is an "${handler.kind}", not a "check".',
          );
        }
        _validateCallParams(
          check.params,
          handler.params,
          gnode,
          'gate "${gate.id}" check "${check.id}" ("${check.name}")',
        );
      }
    }

    // 2. Validate every transition guard and trigger action binding.
    for (final pt in parsed.transitions) {
      final format = parsed.formatsById[pt.formatRef]!;
      for (var i = 0; i < pt.spec.guards.length; i++) {
        final guard = pt.spec.guards[i];
        final gnode = pt.guardNodes[i];
        final core = registry[guard.name];
        if (core == null) {
          _fail(
            gnode,
            '[modules.unknown_check] Transition "${pt.id}" guards entry "${guard.id}" references unknown check "${guard.name}".',
          );
        }
        if (guard.params.isNotEmpty) {
          _fail(
            gnode,
            'Guard "${guard.id}" ("${guard.name}") accepts no parameters.',
          );
        }
        if (core.requiresCycleOnSourceStep) {
          for (final edge in pt.spec.edges) {
            final fromStep = parsed.stepsById[edge.fromStep];
            if (fromStep != null && fromStep.spec.cycle == null) {
              _fail(
                fromStep.node,
                'Step "${fromStep.spec.id}" requires a cycle binding for transition "${pt.id}" guard "${guard.id}".',
              );
            }
          }
        }
        if (core.requiresCycleOnTargetStep) {
          for (final edge in pt.spec.edges) {
            final toStepId = edge.toStep;
            if (toStepId != null) {
              final toStep = parsed.stepsById[toStepId];
              if (toStep != null && toStep.spec.cycle == null) {
                _fail(
                  toStep.node,
                  'Step "${toStep.spec.id}" requires a cycle binding for transition "${pt.id}" guard "${guard.id}".',
                );
              }
            }
          }
        }
      }
      _validateTriggerList(
        triggers: pt.spec.triggers,
        triggerNodes: pt.triggerNodes,
        format: format,
        workflow: workflow,
        registry: registry,
        allowedWriteSectionIds: pt.writesSectionIds,
        allowedEvidenceIds: pt.spec.requiredFields,
        context: 'transition "${pt.id}"',
      );
    }

    // 3. Validate every step trigger action binding.
    for (final ps in parsed.stepsById.values) {
      final format = parsed.formatsById[ps.spec.formatRef]!;
      _validateTriggerList(
        triggers: ps.spec.triggers,
        triggerNodes: ps.triggerNodes,
        format: format,
        workflow: workflow,
        registry: registry,
        allowedWriteSectionIds: const {},
        allowedEvidenceIds: const {},
        context: 'step "${ps.spec.id}"',
      );
    }
    // 4. Validate transition approval providers against registered approval handlers.
    for (final kind in workflow.allKindSpecs) {
      for (final transition in kind.effectiveTransitions) {
        for (final binding in transition.approvals) {
          if (binding.provider == workflow.terminalApprovalProvider) continue;
          final handler = registry.handler(binding.provider);
          if (handler == null) {
            _fail(
              root,
              'Transition "${transition.id ?? transition.action}" approval channel "${binding.id}" '
              'references unknown approval provider "${binding.provider}".',
            );
          }
          if (handler.kind != 'approval') {
            _fail(
              root,
              'Transition "${transition.id ?? transition.action}" approval channel "${binding.id}" '
              'references handler "${binding.provider}" with kind "${handler.kind}", expected "approval".',
            );
          }
        }
      }
    }
  }

  void _validateTriggerList({
    required List<TriggerSpec> triggers,
    required List<YamlMapNode> triggerNodes,
    required _ParsedFormat format,
    required Workflow workflow,
    required CheckRegistry registry,
    required Set<String> allowedWriteSectionIds,
    required Set<String> allowedEvidenceIds,
    required String context,
  }) {
    for (var i = 0; i < triggers.length; i++) {
      final trigger = triggers[i];
      final tnode = triggerNodes[i];
      for (final binding in trigger.actions) {
        final handler = registry.handler(binding.name);
        if (handler == null) {
          _fail(
            tnode,
            'Trigger "${trigger.id}" action "${binding.id}" in $context references unknown handler "${binding.name}".',
          );
        }
        if (handler.kind != 'action') {
          _fail(
            tnode,
            'Trigger "${trigger.id}" action "${binding.id}" in $context references "${binding.name}" which is a "${handler.kind}", not an "action".',
          );
        }
        _validateCallParams(
          binding.params,
          handler.params,
          tnode,
          'trigger "${trigger.id}" action "${binding.id}" ("${binding.name}")',
        );
        for (final secId in binding.outputs.sections) {
          if (!format.sectionById.containsKey(secId)) {
            _fail(
              tnode,
              'Action "${binding.id}" in $context declares unknown section "$secId".',
            );
          }
          if (!handler.outputSections.contains(secId)) {
            _fail(
              tnode,
              'Action "${binding.id}" in $context declares section "$secId" not advertised by handler "${binding.name}".',
            );
          }
          if (trigger.on == TriggerPhase.transition &&
              !allowedWriteSectionIds.contains(secId)) {
            _fail(
              tnode,
              'Action "${binding.id}" in $context declares section "$secId" outside transition writesSections.',
            );
          }
          if (trigger.on != TriggerPhase.transition) {
            // Step enter/leave triggers only write sections declared on the
            // step's format; for now require empty unless permitted.
            if (!format.sectionById.containsKey(secId)) {
              _fail(
                tnode,
                'Action "${binding.id}" in $context declares unknown section "$secId".',
              );
            }
          }
        }
        for (final evId in binding.outputs.evidence) {
          final evSpec = workflow.evidenceFields[evId];
          if (isProtectedActionOutputField(workflow, evId)) {
            _fail(
              tnode,
              'workflow.protected_output: Action "${binding.id}" in $context cannot declare protected output field "$evId".',
            );
          }
          if (!handler.outputEvidence.contains(evId)) {
            _fail(
              tnode,
              'Action "${binding.id}" in $context declares evidence "$evId" not advertised by handler "${binding.name}".',
            );
          }
          if (evSpec == null) {
            _fail(
              tnode,
              'Action "${binding.id}" in $context declares undeclared evidence field "$evId".',
            );
          }
          if (trigger.on == TriggerPhase.transition &&
              allowedEvidenceIds.isNotEmpty &&
              !allowedEvidenceIds.contains(evId)) {
            // Allow evidence declared in workflow.evidenceFields; if transition
            // requires it, it matches.
          }
        }
      }
    }
  }

  void _validateCallParams(
    Map<String, Object?> actual,
    Map<String, ParamSpec> contract,
    YamlNode node,
    String context,
  ) {
    for (final entry in contract.entries) {
      if (entry.value.required && !actual.containsKey(entry.key)) {
        _fail(node, 'Missing required parameter "${entry.key}" in $context.');
      }
    }
    for (final entry in actual.entries) {
      final spec = contract[entry.key];
      if (spec == null) {
        _fail(node, 'Unknown parameter "${entry.key}" in $context.');
      }
      final val = entry.value;
      final ok = switch (spec.type) {
        'string' => val is String,
        'integer' => val is int,
        'boolean' => val is bool,
        _ => false,
      };
      if (!ok) {
        _fail(
          node,
          'Parameter "${entry.key}" in $context must be ${spec.type}, got ${val.runtimeType}.',
        );
      }
    }
  }
}
