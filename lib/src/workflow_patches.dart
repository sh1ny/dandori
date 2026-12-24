/// Ordered, atomic ID-based patch composition for workflow YAML AST nodes.
library;

import 'core/modules.dart'
    show ModuleField, ModuleFragmentBinding, ModuleScope, settingOwnerAndRepair;
import 'workflow_loader.dart' show validWorkflowIdPattern;
import 'yaml_subset.dart';

const Set<String> _patchTopLevelKeys = {'schema', 'type', 'operations'};
const Set<String> _operationKeys = {'op', 'path', 'value'};
const Set<String> _immutableScalarKeys = {'id', 'type', 'schema'};

/// Known optional or required ID-bearing list fields per containing schema
/// context, used to safely materialize omitted lists on `append` while
/// rejecting illegal `append` on scalars or non-ID lists.
const Set<String> _knownIdListFields = {
  'kinds',
  'formats',
  'fields',
  'sections',
  'editRules',
  'readSteps',
  'steps',
  'gates',
  'checks',
  'transitions',
  'edges',
  'guards',
  'approvals',
  'triggers',
  'actions',
  'loops',
  'providers',
  'skills',
  'choices',
  'raiseRules',
  'evidenceFields',
  'readCommands',
  'levels',
  'triageTriggers',
  'designProfiles',
  'ratingScales',
  'values',
};

final RegExp _keySegmentPattern = RegExp(r'^[A-Za-z][A-Za-z0-9]*$');
final RegExp _selectorSegmentPattern = RegExp(
  r'^([A-Za-z][A-Za-z0-9]*)\[id=([a-z][a-z0-9]*(?:-[a-z0-9]+)*)\]$',
);

typedef _PathSegment = ({String key, String? idSelector});

typedef AppliedPatchSummary = ({
  YamlMapNode document,
  String? lastLayerName,
  int? lastOperationIndex,
  int? lastOperationLine,
});

/// Deeply clones a [YamlNode] tree into fresh mutable collections so patch
/// application never mutates the caller's parsed base.
YamlNode cloneYamlNode(YamlNode node) => switch (node) {
  YamlScalarNode() => YamlScalarNode(
    sourceName: node.sourceName,
    line: node.line,
    value: node.value,
    quoted: node.quoted,
  ),
  YamlListNode() => YamlListNode(
    sourceName: node.sourceName,
    line: node.line,
    items: [for (final item in node.items) cloneYamlNode(item)],
  ),
  YamlMapNode() => YamlMapNode(
    sourceName: node.sourceName,
    line: node.line,
    entries: {
      for (final entry in node.entries.entries)
        entry.key: cloneYamlNode(entry.value),
    },
    keyLines: Map<String, int>.from(node.keyLines),
  ),
};

/// Validates [patchDoc] as a schema 1 `type: patch` document and applies its
/// operations in order to a private copy of [base].
AppliedPatchSummary applyPatchLayers(
  YamlMapNode base,
  List<YamlMapNode> patchDocs, {
  Map<ModuleScope, Map<String, ModuleFragmentBinding>> moduleFragments =
      const {},
}) {
  final working = cloneYamlNode(base) as YamlMapNode;
  String? lastLayer;
  int? lastOpIndex;
  int? lastOpLine;

  for (final patchDoc in patchDocs) {
    _validatePatchHeader(patchDoc);
    final opsNode = patchDoc['operations'] as YamlListNode;
    for (var i = 0; i < opsNode.items.length; i++) {
      final rawOp = opsNode.items[i];
      if (rawOp is! YamlMapNode) {
        throw FormatException(
          '${patchDoc.sourceName}:${rawOp.line}: operation [$i] must be a mapping.',
        );
      }
      _applyOperation(
        working,
        patchDoc.sourceName,
        i,
        rawOp,
        moduleFragments: moduleFragments,
      );
      lastLayer = patchDoc.sourceName;
      lastOpIndex = i;
      lastOpLine = rawOp.line;
    }
  }

  return (
    document: working,
    lastLayerName: lastLayer,
    lastOperationIndex: lastOpIndex,
    lastOperationLine: lastOpLine,
  );
}

void _validatePatchHeader(YamlMapNode doc) {
  for (final key in doc.entries.keys) {
    if (!_patchTopLevelKeys.contains(key)) {
      throw FormatException(
        '${doc.sourceName}:${doc.lineOf(key)}: Unknown key "$key" in patch document.',
      );
    }
  }
  final schema = doc['schema'];
  if (schema is! YamlScalarNode || schema.value != 1) {
    throw FormatException(
      '${doc.sourceName}:${schema?.line ?? doc.line}: Patch schema must be integer 1.',
    );
  }
  final type = doc['type'];
  if (type is! YamlScalarNode || type.value != 'patch') {
    throw FormatException(
      '${doc.sourceName}:${type?.line ?? doc.line}: Patch document must declare "type: patch".',
    );
  }
  final ops = doc['operations'];
  if (ops is! YamlListNode) {
    throw FormatException(
      '${doc.sourceName}:${ops?.line ?? doc.line}: Patch document requires an "operations" list.',
    );
  }
}

ModuleScope? _scopeForPrefix(List<_PathSegment> prefix) {
  if (prefix.isEmpty) return ModuleScope.workflow;
  if (prefix.length == 1 &&
      prefix[0].key == 'kinds' &&
      prefix[0].idSelector != null) {
    return ModuleScope.kind;
  }
  if (prefix.length == 2 &&
      prefix[0].key == 'kinds' &&
      prefix[0].idSelector != null &&
      prefix[1].key == 'formats' &&
      prefix[1].idSelector != null) {
    return ModuleScope.format;
  }
  if (prefix.length == 3 &&
      prefix[0].key == 'kinds' &&
      prefix[0].idSelector != null &&
      prefix[1].key == 'formats' &&
      prefix[1].idSelector != null &&
      prefix[2].key == 'sections' &&
      prefix[2].idSelector != null) {
    return ModuleScope.section;
  }
  if (prefix.length == 1 &&
      prefix[0].key == 'steps' &&
      prefix[0].idSelector != null) {
    return ModuleScope.step;
  }
  if (prefix.length == 1 &&
      prefix[0].key == 'transitions' &&
      prefix[0].idSelector != null) {
    return ModuleScope.transition;
  }
  return null;
}

({ModuleFragmentBinding binding, int entryIndex})? _findModuleFragmentEntry(
  List<_PathSegment> segments,
  Map<ModuleScope, Map<String, ModuleFragmentBinding>> moduleFragments,
) {
  if (moduleFragments.isEmpty) return null;
  for (var i = 0; i < segments.length; i++) {
    final scope = _scopeForPrefix(segments.sublist(0, i));
    if (scope == null) continue;
    final binding = moduleFragments[scope]?[segments[i].key];
    if (binding != null) {
      return (binding: binding, entryIndex: i);
    }
  }
  return null;
}

void _applyOperation(
  YamlMapNode root,
  String layerName,
  int opIndex,
  YamlMapNode opMap, {
  Map<ModuleScope, Map<String, ModuleFragmentBinding>> moduleFragments =
      const {},
}) {
  Never fail(String message, [int? line]) {
    throw FormatException(
      '$layerName:${line ?? opMap.line}: Patch operation [$opIndex]: $message',
    );
  }

  for (final key in opMap.entries.keys) {
    if (!_operationKeys.contains(key)) {
      fail('Unknown key "$key" in patch operation.', opMap.lineOf(key));
    }
  }

  final opNode = opMap['op'];
  if (opNode is! YamlScalarNode || opNode.value is! String) {
    fail('Operation requires a string "op" ("set", "append", or "remove").');
  }
  final op = opNode.value as String;
  if (op != 'set' && op != 'append' && op != 'remove') {
    fail('Unsupported patch op "$op"; expected "set", "append", or "remove".');
  }

  final pathNode = opMap['path'];
  if (pathNode is! YamlScalarNode || pathNode.value is! String) {
    fail('Operation "$op" requires a string "path".');
  }
  final rawPath = pathNode.value as String;
  final segments = _parsePath(rawPath, fail);

  final valueNode = opMap['value'];
  if (op == 'remove') {
    if (valueNode != null) {
      fail('Operation "remove" must not specify a "value".');
    }
  } else {
    if (valueNode == null) {
      fail('Operation "$op" requires a "value".');
    }
  }

  // Navigate to parent mapping of the final segment.
  YamlMapNode current = root;
  for (var i = 0; i < segments.length - 1; i++) {
    final seg = segments[i];
    final next = current.entries[seg.key];
    if (next == null) {
      fail('Path segment "${seg.key}" in "$rawPath" does not exist.');
    }
    if (seg.idSelector != null) {
      if (next is! YamlListNode) {
        fail('Path segment "${seg.key}" in "$rawPath" is not a list.');
      }
      final matched = _selectById(next, seg.idSelector!, rawPath, fail);
      current = matched.node;
    } else {
      if (next is! YamlMapNode) {
        fail('Path segment "${seg.key}" in "$rawPath" is not a mapping.');
      }
      current = next;
    }
  }

  final leaf = segments.last;

  if (segments.first.key == 'roles') {
    fail('Role declarations are immutable; "$op" cannot change "$rawPath".');
  }

  if (segments.length == 1 && leaf.key == 'modules') {
    fail(
      '[modules.immutable] Field "modules" is immutable and cannot be modified by "$op".',
    );
  }

  // Once a path enters a key owned by a module fragment at any scope, refuse
  // set, append, and remove unless the target is a declared patchable leaf or
  // the fragment opts into generic ID-list edits.
  // Legacy workflowFields keep their existing patch behavior.
  final fragmentEntry = _findModuleFragmentEntry(segments, moduleFragments);
  final patchableIdList =
      fragmentEntry?.binding.fragment.patchableIdList ?? false;
  if (fragmentEntry != null && !patchableIdList) {
    final binding = fragmentEntry.binding;
    final entryIndex = fragmentEntry.entryIndex;
    final remaining = segments.length - 1 - entryIndex;
    if (binding.invokeWhenAbsent) {
      if (remaining == 0 && op == 'set' && leaf.idSelector == null) {
        final existing = current.entries[leaf.key];
        if (existing != null && existing is! YamlScalarNode) {
          fail(
            'Target "$rawPath" is not a scalar and cannot be replaced by "set".${settingOwnerAndRepair(binding.moduleId, 'Fix the value that "$rawPath" has before this patch.')}',
          );
        }
        if (valueNode is! YamlScalarNode) {
          fail(
            'Operation "set" on "$rawPath" requires a scalar value.${settingOwnerAndRepair(binding.moduleId, 'Set "$rawPath" to a scalar.')}',
          );
        }
        current.entries[leaf.key] = cloneYamlNode(valueNode);
        current.keyLines[leaf.key] = opMap.line;
        return;
      }
      // Fall through to generic patch operations for nested workflowFields
      // mappings and lists.
    } else {
      if (op != 'set') {
        fail(
          '[modules.immutable] Field "$rawPath" is owned by module fragment "${binding.fragment.key}" and cannot be modified by "$op".',
        );
      }
      if (segments[entryIndex].idSelector != null || leaf.idSelector != null) {
        fail('[modules.immutable] Field "$rawPath" is not patchable.');
      }
      if (remaining == 0 && binding.fragment.scalar != null) {
        final fieldSpec = binding.fragment.scalar!;
        if (!fieldSpec.patchable) {
          fail('[modules.immutable] Field "$rawPath" is not patchable.');
        }
        final existing = current.entries[leaf.key];
        if (existing != null && existing is! YamlScalarNode) {
          fail(
            'Target "$rawPath" is not a scalar and cannot be replaced by "set".${settingOwnerAndRepair(binding.moduleId, 'Fix the value that "$rawPath" has before this patch.')}',
          );
        }
        if (valueNode is! YamlScalarNode) {
          fail(
            'Operation "set" on "$rawPath" requires a scalar value.${settingOwnerAndRepair(binding.moduleId, 'Set "$rawPath" to a scalar.')}',
          );
        }
        if (valueNode.value.runtimeType != fieldSpec.type) {
          fail(
            '[modules.type] Type mismatch for "set" on "$rawPath": expected ${fieldSpec.type}, got ${valueNode.value.runtimeType}.${settingOwnerAndRepair(binding.moduleId, 'Set "$rawPath" to a ${fieldSpec.type}.')}',
          );
        }
        current.entries[leaf.key] = cloneYamlNode(valueNode);
        current.keyLines[leaf.key] = opMap.line;
        return;
      }
      final Map<String, ModuleField>? declaredFields;
      if (remaining == 1 && binding.fragment.fields.isNotEmpty) {
        declaredFields = binding.fragment.fields;
      } else if (remaining == 2 &&
          binding.fragment.entryFields.isNotEmpty &&
          segments[entryIndex + 1].idSelector == null) {
        declaredFields = binding.fragment.entryFields;
      } else {
        declaredFields = null;
      }
      if (declaredFields != null) {
        final fieldSpec = declaredFields[leaf.key];
        if (fieldSpec == null) {
          fail(
            '[modules.unknown_field] Unknown field "${leaf.key}" in "$rawPath".',
          );
        }
        if (!fieldSpec.patchable) {
          fail(
            '[modules.immutable] Field "${leaf.key}" in "$rawPath" is not patchable.',
          );
        }
        final existing = current.entries[leaf.key];
        if (existing != null && existing is! YamlScalarNode) {
          fail(
            'Target "$rawPath" is not a scalar and cannot be replaced by "set".${settingOwnerAndRepair(binding.moduleId, 'Fix the value that "$rawPath" has before this patch.')}',
          );
        }
        if (valueNode is! YamlScalarNode) {
          fail(
            'Operation "set" on "$rawPath" requires a scalar value.${settingOwnerAndRepair(binding.moduleId, 'Set "$rawPath" to a scalar.')}',
          );
        }
        if (valueNode.value.runtimeType != fieldSpec.type) {
          fail(
            '[modules.type] Type mismatch for "set" on "$rawPath": expected ${fieldSpec.type}, got ${valueNode.value.runtimeType}.${settingOwnerAndRepair(binding.moduleId, 'Set "$rawPath" to a ${fieldSpec.type}.')}',
          );
        }
        current.entries[leaf.key] = cloneYamlNode(valueNode);
        current.keyLines[leaf.key] = opMap.line;
        return;
      }
      fail('[modules.immutable] Field "$rawPath" is not patchable.');
    }
  }

  switch (op) {
    case 'set':
      if (leaf.idSelector != null) {
        fail(
          'Operation "set" cannot target list member "${leaf.key}[id=${leaf.idSelector}]"; set replaces a scalar field.',
        );
      }
      if (_immutableScalarKeys.contains(leaf.key)) {
        fail(
          'Field "${leaf.key}" is immutable and cannot be modified by "set".',
        );
      }
      final existing = current.entries[leaf.key];
      if (existing == null) {
        fail(
          'Target scalar "$rawPath" does not exist; "set" only replaces existing scalars.',
        );
      } else {
        if (existing is! YamlScalarNode) {
          fail(
            'Target "$rawPath" is not a scalar and cannot be replaced by "set".',
          );
        }
        if (valueNode is! YamlScalarNode) {
          fail('Operation "set" on "$rawPath" requires a scalar value.');
        }
        if (existing.value.runtimeType != valueNode.value.runtimeType) {
          fail(
            'Type mismatch for "set" on "$rawPath": expected ${existing.value.runtimeType}, got ${valueNode.value.runtimeType}.',
          );
        }
        current.entries[leaf.key] = cloneYamlNode(valueNode);
        current.keyLines[leaf.key] = opMap.line;
      }

    case 'append':
      if (leaf.idSelector != null) {
        fail(
          'Operation "append" must target a list field, not a selected member.',
        );
      }
      if (!patchableIdList && !_knownIdListFields.contains(leaf.key)) {
        fail('Target "$rawPath" is not an appendable ID list.');
      }
      final existing = current.entries[leaf.key];
      final YamlListNode targetList;
      if (existing == null) {
        targetList = YamlListNode(
          sourceName: layerName,
          line: opMap.line,
          items: <YamlNode>[],
        );
        current.entries[leaf.key] = targetList;
        current.keyLines[leaf.key] = opMap.line;
      } else if (existing is YamlListNode) {
        targetList = existing;
      } else {
        fail('Target "$rawPath" is not a list.');
      }
      if (valueNode is! YamlMapNode) {
        fail(
          'Operation "append" on "$rawPath" requires a mapping with an "id".',
        );
      }
      final idNode = valueNode['id'];
      if (idNode is! YamlScalarNode ||
          idNode.value is! String ||
          !validWorkflowIdPattern.hasMatch(idNode.value as String)) {
        fail('Appended member in "$rawPath" must declare a valid string "id".');
      }
      final newId = idNode.value as String;
      for (final item in targetList.items) {
        if (item is YamlMapNode) {
          final existingId = item['id'];
          if (existingId is YamlScalarNode && existingId.value == newId) {
            fail('Duplicate ID "$newId" when appending to "$rawPath".');
          }
        }
      }
      targetList.items.add(cloneYamlNode(valueNode));

    case 'remove':
      if (leaf.idSelector == null) {
        fail(
          'Operation "remove" must select a single list member with [id=...], got "$rawPath".',
        );
      }
      final existing = current.entries[leaf.key];
      if (existing is! YamlListNode) {
        fail(
          'Target list "${leaf.key}" in "$rawPath" does not exist or is not a list.',
        );
      }
      final matched = _selectById(existing, leaf.idSelector!, rawPath, fail);
      existing.items.removeAt(matched.index);
  }
}

List<_PathSegment> _parsePath(
  String rawPath,
  Never Function(String message, [int? line]) fail,
) {
  if (rawPath.isEmpty || rawPath.startsWith('.') || rawPath.endsWith('.')) {
    fail('Invalid patch path "$rawPath".');
  }
  final parts = rawPath.split('.');
  final segments = <_PathSegment>[];
  for (final part in parts) {
    if (part.isEmpty) {
      fail('Empty path segment in "$rawPath".');
    }
    if (part.contains('[')) {
      final match = _selectorSegmentPattern.firstMatch(part);
      if (match == null) {
        fail(
          'Invalid selector "$part" in "$rawPath"; only literal [id=<valid-id>] selectors are allowed.',
        );
      }
      segments.add((key: match.group(1)!, idSelector: match.group(2)!));
    } else {
      if (!_keySegmentPattern.hasMatch(part)) {
        fail('Invalid path key "$part" in "$rawPath".');
      }
      segments.add((key: part, idSelector: null));
    }
  }
  return segments;
}

({int index, YamlMapNode node}) _selectById(
  YamlListNode list,
  String id,
  String rawPath,
  Never Function(String message, [int? line]) fail,
) {
  int? foundIndex;
  YamlMapNode? foundNode;
  for (var i = 0; i < list.items.length; i++) {
    final item = list.items[i];
    if (item is YamlMapNode) {
      final idNode = item['id'];
      if (idNode is YamlScalarNode && idNode.value == id) {
        if (foundNode != null) {
          fail('Selector [id=$id] in "$rawPath" matched multiple items.');
        }
        foundIndex = i;
        foundNode = item;
      }
    }
  }
  if (foundNode == null) {
    fail('Selector [id=$id] in "$rawPath" matched no item.');
  }
  return (index: foundIndex!, node: foundNode);
}
