/// Public workflow module registration contracts and immutable views.
library;

import '../integrity.dart' show ActorPair, Diagnostic;
import '../types.dart';
import '../yaml_subset.dart';

/// Supported output targets for [ModuleDescription] projections.
enum ModuleTarget { show, next, waiting, prime }

/// Supported definition scopes for [ModuleFragment] schema declarations.
enum ModuleScope { workflow, kind, format, section, step, transition }

/// Narrow, read-only view of a compiled workflow exposed to module callbacks.
abstract interface class ModuleWorkflowView {
  String get id;

  /// Returns the decoded plain JSON-like value for [key] under [moduleId] at
  /// optional definition [path], or `null` when absent.
  Object? extension(String moduleId, String key, {String? path});
}

/// Child field schema declaration inside a [ModuleFragment].
class ModuleField {
  const ModuleField({
    required this.type,
    this.required = false,
    this.patchable = false,
  });

  final Type type;
  final bool required;
  final bool patchable;
}

/// Scoped schema fragment contributed by a [WorkflowModule].
///
/// Declare at most one of:
/// - [scalar] for a typed scalar leaf directly at [key],
/// - [fields] for a closed mapping directly under [key], or
/// - [entryFields] for an open map whose entries are closed mappings with those
///   fields (e.g. `<key>.<entryId>.<field>`).
/// Leave all three unset for an opaque fragment. Patches cannot edit it unless
/// it sets [patchableIdList].
class ModuleFragment {
  const ModuleFragment({
    required this.scope,
    required this.key,
    this.scalar,
    this.fields = const {},
    this.entryFields = const {},
    this.patchableIdList = false,
    this.depends = const [],
    required this.decode,
    this.validate,
  });

  final ModuleScope scope;
  final String key;
  final ModuleField? scalar;
  final Map<String, ModuleField> fields;
  final Map<String, ModuleField> entryFields;

  /// Lets patches edit this field and everything inside it with the generic
  /// `set`, `append` and `remove` operations. Cannot be combined with [scalar],
  /// [fields] or [entryFields]. [decode] checks the patched result.
  final bool patchableIdList;

  /// IDs of the modules this field needs when a workflow supplies it.
  final List<String> depends;
  final Object? Function(ModuleSchemaNode node) decode;
  final Diagnostic? Function(
    ModuleWorkflowView workflow,
    String path,
    Object? value,
  )?
  validate;
}

/// Narrow, read-only graph entry exposed to module callbacks.
class ModuleGraphNode {
  const ModuleGraphNode({required this.item});

  final Item item;
}

/// Narrow, read-only graph view exposed to module callbacks.
abstract interface class ModuleGraphView {
  Map<String, ModuleGraphNode> get byId;
  ModuleWorkflowView get workflow;
}

/// Bounded YAML source node passed to module schema field decoders.
class ModuleSchemaNode {
  const ModuleSchemaNode({
    required this.value,
    required this.location,
    required this.path,
    required this.sourceName,
    required this.line,
    this.present = true,
  });

  final Object? value;
  final String location;
  final String path;
  final String sourceName;
  final int line;
  final bool present;
}

/// Pure validation input passed to module section validators.
class ModuleSectionContext {
  const ModuleSectionContext({
    required this.body,
    required this.location,
    required this.sectionName,
    required this.shapeId,
  });

  final String body;
  final String location;
  final String sectionName;
  final String shapeId;
}

/// Read-only live-check input passed to [ModuleCheck.snapshot].
class ModuleSnapshotContext {
  const ModuleSnapshotContext({
    required this.graph,
    required this.id,
    required this.action,
    ActorPair? actor,
  }) : _actor = actor;

  final ModuleGraphView graph;
  final String id;
  final String action;
  final ActorPair? _actor;

  ActorPair? get actor => _actor;
}

/// Read-only history-replay input passed to [ModuleCheck.replay].
class ModuleReplayContext {
  const ModuleReplayContext({
    required this.id,
    required this.position,
    required this.action,
    required this.actor,
    required this.event,
    required this.item,
    required this.workflow,
  });

  final String id;
  final int position;
  final String action;
  final ActorPair actor;
  final Fields event;
  final Item item;
  final ModuleWorkflowView workflow;
}

/// Read-only input passed to [ModuleReadStep.run].
class ModuleReadContext {
  const ModuleReadContext({
    required this.graph,
    required this.id,
    required this.command,
    this.options = const {},
  });

  final ModuleGraphView graph;
  final String id;
  final String command;
  final Map<String, String> options;
}

/// Output returned by [ModuleReadStep.run].
typedef ModuleReadOutput = ({
  Fields data,
  String? plain,
  List<Diagnostic> diagnostics,
});

/// Read-only input passed to [ModuleDescription.describe].
class ModuleDescribeContext {
  const ModuleDescribeContext({
    required this.target,
    required this.item,
    required this.workflow,
  });

  final ModuleTarget target;
  final Item item;
  final ModuleWorkflowView workflow;
}

/// Output returned by [ModuleDescription.describe].
typedef ModuleDescriptionOutput = ({Fields topLevel, Fields namespaced});

/// A module-registered workflow check.
///
/// Gates execute [snapshot] only and are not replayed; transition guards may
/// use [snapshot], [replay], or both. At least one callback must be supplied.
/// A [stateInvariant] or [replay] check that crashes or refuses on a saved
/// item makes the whole store invalid, so `next`, `prime`, and other writes
/// stop until it is fixed.
class ModuleCheck {
  const ModuleCheck({
    this.depends = const [],
    this.snapshot,
    this.replay,
    this.stateInvariant = false,
    this.nonNegatable = false,
  });

  /// IDs of the modules this check needs when a guard or gate names it.
  final List<String> depends;
  final Diagnostic? Function(ModuleSnapshotContext ctx)? snapshot;
  final Diagnostic? Function(ModuleReplayContext ctx)? replay;
  final bool stateInvariant;
  final bool nonNegatable;
}

/// A module-registered workflow read step.
class ModuleReadStep {
  const ModuleReadStep({
    required this.run,
    this.description,
    this.depends = const [],
  });

  /// IDs of the modules this step needs when a workflow names it.
  final List<String> depends;
  final ModuleReadOutput Function(ModuleReadContext ctx) run;
  final String? description;
}

/// A module-registered display projection for one [ModuleTarget].
class ModuleDescription {
  const ModuleDescription({
    required this.target,
    this.topLevel = const [],
    this.namespaced = const [],
    this.after,
    required this.describe,
  });

  final ModuleTarget target;
  final List<String> topLevel;
  final List<String> namespaced;
  final String? after;
  final ModuleDescriptionOutput Function(ModuleDescribeContext ctx) describe;
}

/// A module-registered workflow-wide prime rule.
class ModuleRule {
  const ModuleRule({
    required this.id,
    required this.after,
    required this.text,
    required this.applies,
  });

  final String id;
  final String after;
  final String text;
  final bool Function(ModuleWorkflowView workflow) applies;
}

/// Immutable registration unit contributed by trusted Dart code.
class WorkflowModule {
  const WorkflowModule({
    required this.id,
    this.depends = const [],
    this.workflowFields = const {},
    this.fragments = const [],
    this.sectionValidators = const {},
    this.checks = const {},
    this.readSteps = const {},
    this.descriptions = const [],
    this.primeRules = const [],
  });

  final String id;

  /// IDs of the modules this module always needs.
  final List<String> depends;
  final Map<String, Object? Function(ModuleSchemaNode node)> workflowFields;
  final List<ModuleFragment> fragments;
  final Map<String, Object? Function(ModuleSectionContext context)>
  sectionValidators;
  final Map<String, ModuleCheck> checks;
  final Map<String, ModuleReadStep> readSteps;
  final List<ModuleDescription> descriptions;
  final List<ModuleRule> primeRules;
}

/// Compiled ownership entry for one scoped module fragment.
typedef ModuleFragmentBinding = ({
  String moduleId,
  ModuleFragment fragment,
  bool invokeWhenAbsent,
});

/// Builds a scope-indexed lookup of module fragments (including legacy
/// [WorkflowModule.workflowFields] mapped to [ModuleScope.workflow]),
/// rejecting duplicate owners and collisions with [coreKeysByScope].
Map<ModuleScope, Map<String, ModuleFragmentBinding>> buildModuleFragmentIndex(
  List<WorkflowModule> selected, {
  Map<ModuleScope, Set<String>> coreKeysByScope = const {},
  String? locationPrefix,
}) {
  final byScope = <ModuleScope, Map<String, ModuleFragmentBinding>>{
    for (final scope in ModuleScope.values)
      scope: <String, ModuleFragmentBinding>{},
  };
  void register(
    String moduleId,
    ModuleFragment fragment, {
    required bool invokeWhenAbsent,
  }) {
    final shapeCount =
        (fragment.scalar != null ? 1 : 0) +
        (fragment.fields.isNotEmpty ? 1 : 0) +
        (fragment.entryFields.isNotEmpty ? 1 : 0);
    if (shapeCount > 1) {
      final prefix = locationPrefix == null ? '' : '$locationPrefix: ';
      throw FormatException(
        '$prefix[modules.invalid_fragment] Fragment "${fragment.key}" in module "$moduleId" may declare at most one of scalar, fields, or entryFields.',
      );
    }
    if (fragment.patchableIdList && shapeCount > 0) {
      final prefix = locationPrefix == null ? '' : '$locationPrefix: ';
      throw FormatException(
        '$prefix[modules.invalid_fragment] Fragment "${fragment.key}" in module "$moduleId" cannot combine patchableIdList with scalar, fields, or entryFields.',
      );
    }
    final coreKeys = coreKeysByScope[fragment.scope] ?? const <String>{};
    final scopeMap = byScope[fragment.scope]!;
    if (coreKeys.contains(fragment.key) || scopeMap.containsKey(fragment.key)) {
      final prefix = locationPrefix == null ? '' : '$locationPrefix: ';
      throw FormatException(
        '$prefix[modules.duplicate_owner] Duplicate ${fragment.scope.name} field "${fragment.key}" registered by module "$moduleId".',
      );
    }
    scopeMap[fragment.key] = (
      moduleId: moduleId,
      fragment: fragment,
      invokeWhenAbsent: invokeWhenAbsent,
    );
  }

  for (final module in selected) {
    for (final entry in module.workflowFields.entries) {
      register(
        module.id,
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: entry.key,
          decode: entry.value,
        ),
        invokeWhenAbsent: true,
      );
    }
    for (final fragment in module.fragments) {
      register(module.id, fragment, invokeWhenAbsent: false);
    }
  }

  return Map<ModuleScope, Map<String, ModuleFragmentBinding>>.unmodifiable({
    for (final entry in byScope.entries)
      entry.key: Map<String, ModuleFragmentBinding>.unmodifiable(entry.value),
  });
}

/// Ends a load message about a bad module setting with its owner and [repair].
String settingOwnerAndRepair(String moduleId, String repair) =>
    ' Module "$moduleId" owns this field. Repair: $repair';

/// Strict module identifier pattern (lowercase kebab-case).
final RegExp validModuleIdPattern = RegExp(r'^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$');

/// Validates the syntax and uniqueness of [baseDocument]'s optional `modules`
/// list without resolving against a catalog. Returns null when omitted.
List<String>? validateModuleSelectionSyntax(YamlMapNode baseDocument) {
  final modulesNode = baseDocument['modules'];
  if (modulesNode == null) return null;
  if (modulesNode is! YamlListNode) {
    throw FormatException(
      '${modulesNode.sourceName}:${modulesNode.line}: [modules.type] Field "modules" must be a list of module IDs.',
    );
  }
  final ids = <String>[];
  final seen = <String>{};
  for (final item in modulesNode.items) {
    if (item is! YamlScalarNode || item.value is! String) {
      throw FormatException(
        '${item.sourceName}:${item.line}: [modules.type] Entry in "modules" must be a string module ID.',
      );
    }
    final id = item.value as String;
    if (!validModuleIdPattern.hasMatch(id)) {
      throw FormatException(
        '${item.sourceName}:${item.line}: [modules.invalid_id] Invalid module ID "$id" in "modules".',
      );
    }
    if (!seen.add(id)) {
      throw FormatException(
        '${item.sourceName}:${item.line}: [modules.duplicate] Duplicate module ID "$id" in "modules".',
      );
    }
    ids.add(id);
  }
  return List<String>.unmodifiable(ids);
}

/// Resolves the closed, ordered module selection from [baseDocument]'s
/// top-level `modules` list against [catalog].
///
/// When `modules` is omitted, [defaultSelection] is resolved instead.
/// An explicit empty list `modules: []` selects no modules.
List<WorkflowModule> resolveModuleSelection({
  required YamlMapNode baseDocument,
  required List<WorkflowModule> catalog,
  List<String> defaultSelection = const [],
}) {
  final byId = <String, WorkflowModule>{};
  for (final module in catalog) {
    if (!validModuleIdPattern.hasMatch(module.id)) {
      throw FormatException(
        '[modules.invalid_id] Invalid module ID "${module.id}" in catalog.',
      );
    }
    if (byId.containsKey(module.id)) {
      throw FormatException(
        '[modules.duplicate] Duplicate module ID "${module.id}" in catalog.',
      );
    }
    byId[module.id] = module;
  }

  void checkDependencies(List<WorkflowModule> selected) {
    final selectedIds = {for (final m in selected) m.id};
    void checkList(String owner, String user, List<String> depends) {
      final seen = <String>{};
      for (final dep in depends) {
        final problem = !validModuleIdPattern.hasMatch(dep)
            ? '[modules.invalid_id] $user requires invalid module ID "$dep".'
            : dep == owner
            ? '[modules.invalid_id] $user cannot require its own module.'
            : !seen.add(dep)
            ? '[modules.duplicate] $user requires module "$dep" more than once.'
            : null;
        if (problem != null) {
          throw FormatException(
            '${baseDocument.sourceName}:${baseDocument.line}: $problem',
          );
        }
      }
    }

    for (final module in selected) {
      final owner = 'Module "${module.id}"';
      checkList(module.id, owner, module.depends);
      for (final entry in module.checks.entries) {
        final user = '$owner check "${entry.key}"';
        checkList(module.id, user, entry.value.depends);
      }
      for (final entry in module.readSteps.entries) {
        final user = '$owner read step "${entry.key}"';
        checkList(module.id, user, entry.value.depends);
      }
      for (final fragment in module.fragments) {
        final user = '$owner ${fragment.scope.name} field "${fragment.key}"';
        checkList(module.id, user, fragment.depends);
      }
      for (final dep in module.depends) {
        if (!selectedIds.contains(dep)) {
          throw FormatException(
            '${baseDocument.sourceName}:${baseDocument.line}: [modules.missing_dependency] Module "${module.id}" requires unselected module "$dep" in "modules".',
          );
        }
      }
    }
  }

  final modulesNode = baseDocument['modules'];
  if (modulesNode == null) {
    final selected = <WorkflowModule>[];
    final seen = <String>{};
    for (final id in defaultSelection) {
      if (!seen.add(id)) {
        throw FormatException(
          '[modules.duplicate] Duplicate module ID "$id" in default selection.',
        );
      }
      final module = byId[id];
      if (module == null) {
        throw FormatException(
          '[modules.unknown] Unknown module ID "$id" in default selection.',
        );
      }
      selected.add(module);
    }
    checkDependencies(selected);
    return List<WorkflowModule>.unmodifiable(selected);
  }

  if (modulesNode is! YamlListNode) {
    throw FormatException(
      '${modulesNode.sourceName}:${modulesNode.line}: [modules.type] Field "modules" must be a list of module IDs.',
    );
  }

  final selected = <WorkflowModule>[];
  final seen = <String>{};
  for (final item in modulesNode.items) {
    if (item is! YamlScalarNode || item.value is! String) {
      throw FormatException(
        '${item.sourceName}:${item.line}: [modules.type] Entry in "modules" must be a string module ID.',
      );
    }
    final id = item.value as String;
    if (!validModuleIdPattern.hasMatch(id)) {
      throw FormatException(
        '${item.sourceName}:${item.line}: [modules.invalid_id] Invalid module ID "$id" in "modules".',
      );
    }
    if (!seen.add(id)) {
      throw FormatException(
        '${item.sourceName}:${item.line}: [modules.duplicate] Duplicate module ID "$id" in "modules".',
      );
    }
    final module = byId[id];
    if (module == null) {
      throw FormatException(
        '${item.sourceName}:${item.line}: [modules.unknown] Unknown module ID "$id" in "modules".',
      );
    }
    selected.add(module);
  }

  checkDependencies(selected);
  return List<WorkflowModule>.unmodifiable(selected);
}
