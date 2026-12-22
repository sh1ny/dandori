/// Public workflow module registration contracts and immutable views.
library;

import '../integrity.dart' show ActorPair, Diagnostic;
import '../types.dart';
import '../yaml_subset.dart';

/// Supported output targets for [ModuleDescription] projections.
enum ModuleTarget { show, next, waiting, prime }

/// Narrow, read-only view of a compiled workflow exposed to module callbacks.
abstract interface class ModuleWorkflowView {
  String get id;

  /// Returns the decoded plain JSON-like value for [key] under [moduleId], or
  /// `null` when absent.
  Object? extension(String moduleId, String key);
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
  });

  final Object? value;
  final String location;
  final String path;
  final String sourceName;
  final int line;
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
    this.actor,
  });

  final ModuleGraphView graph;
  final String id;
  final String action;
  final ActorPair? actor;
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
class ModuleCheck {
  const ModuleCheck({
    this.snapshot,
    this.replay,
    this.stateInvariant = false,
    this.nonNegatable = false,
  });

  final Diagnostic? Function(ModuleSnapshotContext ctx)? snapshot;
  final Diagnostic? Function(ModuleReplayContext ctx)? replay;
  final bool stateInvariant;
  final bool nonNegatable;
}

/// A module-registered workflow read step.
class ModuleReadStep {
  const ModuleReadStep({required this.run, this.description});

  final ModuleReadOutput Function(ModuleReadContext ctx) run;
  final String? description;
}

/// A module-registered display projection for one [ModuleTarget].
class ModuleDescription {
  const ModuleDescription({
    required this.target,
    this.topLevel = const [],
    this.namespaced = const [],
    required this.describe,
  });

  final ModuleTarget target;
  final List<String> topLevel;
  final List<String> namespaced;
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
    this.workflowFields = const {},
    this.sectionValidators = const {},
    this.checks = const {},
    this.readSteps = const {},
    this.descriptions = const [],
    this.primeRules = const [],
  });

  final String id;
  final Map<String, Object? Function(ModuleSchemaNode node)> workflowFields;
  final Map<String, Object? Function(ModuleSectionContext context)>
  sectionValidators;
  final Map<String, ModuleCheck> checks;
  final Map<String, ModuleReadStep> readSteps;
  final List<ModuleDescription> descriptions;
  final List<ModuleRule> primeRules;
}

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

  return List<WorkflowModule>.unmodifiable(selected);
}
