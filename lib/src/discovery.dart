import 'dart:convert';

import 'codec.dart';
import 'core/checks.dart';
import 'core/modules.dart';
import 'graph.dart';
import 'graph_eval.dart';
import 'integrity.dart';
import 'release.dart' show releasedChildIdsOf;
import 'skills.dart' show setupInstallHint;
import 'types.dart';
import 'core/workflow.dart';

final RegExp _idPrefixPattern = RegExp(r'^(?:([a-z])-)?([0-9a-f]{8,32})$');

/// Matches a value that a shell reads as one word without quotes.
final RegExp safeShellTokenPattern = RegExp(r'^[A-Za-z0-9_./:@=+-]+$');
final RegExp _wordSplitPattern = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

class ResolutionFailure {
  const ResolutionFailure({required this.code, required this.diagnostic});

  final int code;
  final Diagnostic diagnostic;
}

class IdResolution {
  const IdResolution.ok(this.id) : failure = null;
  const IdResolution.fail(this.failure) : id = null;

  final String? id;
  final ResolutionFailure? failure;

  bool get isOk => id != null;
}

class DesignAddressResolution {
  const DesignAddressResolution.ok({
    required this.planId,
    required this.stored,
    required this.key,
    required this.address,
    required this.block,
  }) : failure = null;

  const DesignAddressResolution.fail(this.failure)
    : planId = null,
      stored = null,
      key = null,
      address = null,
      block = null;

  final String? planId;
  final Stored? stored;
  final String? key;
  final String? address;
  final DesignBlock? block;
  final ResolutionFailure? failure;

  bool get isOk => block != null;
}

/// Splits text into lowercase Unicode letter/number words.
List<String> extractMatchWords(String text) => [
  for (final part in text.toLowerCase().split(_wordSplitPattern))
    if (part.isNotEmpty) part,
];

/// Resolves a full ID or unique 8..32 lowercase hex prefix (optionally
/// preceded by its kind prefix) globally across [graph].
IdResolution resolveGlobalId(
  GraphSnapshot graph,
  String raw, {
  String field = 'id',
  Iterable<String> extraIds = const [],
}) {
  final match = _idPrefixPattern.firstMatch(raw);
  if (match == null) {
    return IdResolution.fail(
      ResolutionFailure(
        code: 2,
        diagnostic: Diagnostic(
          location: raw,
          field: field,
          rule: 'discovery.prefix_syntax',
          reason:
              'Invalid ID or prefix "$raw"; expected 8 to 32 lowercase hex digits optionally prefixed with a kind marker.',
          repair: 'Provide a full ID or at least 8 lowercase hex digits.',
        ),
      ),
    );
  }

  final marker = match.group(1);
  final hex = match.group(2)!;
  if (marker != null && graph.workflow.kindForPrefix(marker) == null) {
    return IdResolution.fail(
      ResolutionFailure(
        code: 2,
        diagnostic: Diagnostic(
          location: raw,
          field: field,
          rule: 'discovery.prefix_kind',
          reason: 'Unknown kind marker "$marker-" in "$raw".',
          repair: 'Use one of the workflow kind prefixes or omit the marker.',
        ),
      ),
    );
  }

  final allIds = <String>{...graph.byId.keys, ...extraIds}.toList()..sort();
  final matches = <String>[];
  for (final id in allIds) {
    if (marker != null) {
      if (id.startsWith('$marker-$hex')) {
        matches.add(id);
      }
    } else if (id.length > 2 && id.substring(2).startsWith(hex)) {
      matches.add(id);
    }
  }

  if (matches.isEmpty) {
    return IdResolution.fail(
      ResolutionFailure(
        code: 1,
        diagnostic: Diagnostic(
          location: raw,
          field: field,
          rule: 'discovery.not_found',
          reason: 'No item matches "$raw".',
          repair: 'Run "dandori list" to inspect available item IDs.',
        ),
      ),
    );
  }

  if (matches.length > 1) {
    return IdResolution.fail(
      ResolutionFailure(
        code: 1,
        diagnostic: Diagnostic(
          location: raw,
          field: field,
          rule: 'discovery.ambiguous_id',
          reason:
              'Prefix "$raw" is ambiguous and matches: ${matches.join(', ')}.',
          repair: 'Supply a longer prefix or one of the full IDs listed above.',
        ),
      ),
    );
  }

  return IdResolution.ok(matches.single);
}

DesignAddressResolution resolveDesignAddress(
  GraphSnapshot graph,
  String raw, {
  String field = 'design',
}) {
  final hash = raw.indexOf('#');
  if (hash <= 0 || hash != raw.lastIndexOf('#')) {
    return DesignAddressResolution.fail(
      ResolutionFailure(
        code: 2,
        diagnostic: Diagnostic(
          location: raw,
          field: field,
          rule: 'discovery.design_address',
          reason: 'Invalid design block address "$raw"; expected PLAN_ID#key.',
          repair:
              'Specify a plan ID or prefix followed by "#" and a block key.',
        ),
      ),
    );
  }

  final planRef = raw.substring(0, hash);
  final key = raw.substring(hash + 1);
  if (!designKeyPattern.hasMatch(key)) {
    return DesignAddressResolution.fail(
      ResolutionFailure(
        code: 2,
        diagnostic: Diagnostic(
          location: raw,
          field: field,
          rule: 'discovery.design_key',
          reason: 'Invalid design block key "$key" in "$raw".',
          repair: 'Use a lowercase alphanumeric hyphenated design block key.',
        ),
      ),
    );
  }

  final resolved = resolveGlobalId(graph, planRef, field: field);
  if (!resolved.isOk) {
    return DesignAddressResolution.fail(resolved.failure!);
  }
  final fullPlanId = resolved.id!;
  final kindSpec = graph.kindOf(fullPlanId);
  if (kindSpec.designSection == null) {
    return DesignAddressResolution.fail(
      ResolutionFailure(
        code: 1,
        diagnostic: Diagnostic(
          location: fullPlanId,
          field: field,
          rule: 'discovery.not_a_plan',
          reason:
              'Item "$fullPlanId" (${kindSpec.name}) does not define design blocks.',
          repair: 'Reference a root item ID that defines a Design section.',
        ),
      ),
    );
  }

  final blocks = graph.designBlocksByPlan[fullPlanId];
  final block = blocks?[key];
  if (block == null) {
    return DesignAddressResolution.fail(
      ResolutionFailure(
        code: 1,
        diagnostic: Diagnostic(
          location: '$fullPlanId#$key',
          field: field,
          rule: 'discovery.missing_design_block',
          reason: 'Design block "$key" was not found in "$fullPlanId".',
          repair:
              'Inspect "$fullPlanId" to choose an existing design block key.',
        ),
      ),
    );
  }

  return DesignAddressResolution.ok(
    planId: fullPlanId,
    stored: graph.byId[fullPlanId]!,
    key: key,
    address: '$fullPlanId#$key',
    block: block,
  );
}

List<Map<String, Object?>> filterTreeItems(
  GraphSnapshot graph, {
  String? planId,
  String? kind,
  String? status,
  List<String>? matchWords,
  bool includeDiagnostics = false,
}) {
  final summaryField = graph.workflow.summaryFieldName;
  final rows = <Map<String, Object?>>[];
  for (final id in graph.orderedIds) {
    if (planId != null && !graph.isInPlanSubtree(id, planId)) continue;
    final stored = graph.byId[id]!;
    final item = stored.item;
    final itemKind = item.fields['kind'] as String?;
    final itemStatus = item.fields['status'] as String?;
    if (kind != null && itemKind != kind) continue;
    if (status != null && itemStatus != status) continue;
    if (matchWords != null && matchWords.isNotEmpty) {
      final summary = item.fields[summaryField];
      final words = <String>{
        ...extractMatchWords(item.title),
        if (summary is String) ...extractMatchWords(summary),
      };
      if (!matchWords.every(words.contains)) continue;
    }
    final itemErrors = includeDiagnostics
        ? graph.diagnosticsFor(id)
        : const <Diagnostic>[];
    rows.add({
      'id': id,
      'kind': itemKind,
      'status': itemStatus,
      'title': item.title,
      'parent': item.fields['parent'],
      'revision': stored.revision,
      if (itemErrors.isNotEmpty)
        'errors': [for (final d in itemErrors) d.toJson()],
    });
  }
  return rows;
}

bool _isBidiControl(int rune) =>
    (rune >= 0x202A && rune <= 0x202E) ||
    (rune >= 0x2066 && rune <= 0x2069) ||
    rune == 0x200E ||
    rune == 0x200F ||
    rune == 0x061C;

String _escapeListControls(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    if (rune == 0x5C) {
      buffer.write(r'\\');
    } else if (rune == 0x0A) {
      buffer.write(r'\n');
    } else if (rune == 0x0D) {
      buffer.write(r'\r');
    } else if (rune == 0x09) {
      buffer.write(r'\t');
    } else if (rune < 0x20 || (rune >= 0x7F && rune <= 0x9F)) {
      buffer.write(r'\x');
      buffer.write(rune.toRadixString(16).padLeft(2, '0'));
    } else if (_isBidiControl(rune)) {
      buffer.write(r'\u');
      buffer.write(rune.toRadixString(16).padLeft(4, '0'));
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

int _displayWidth(String value) => value.runes.length;

String _padColumn(String value, int width) {
  final missing = width - _displayWidth(value);
  return missing <= 0 ? value : '$value${' ' * missing}';
}

String renderListPlain(List<Map<String, Object?>> items) {
  const idHeader = 'ID';
  const kindHeader = 'KIND';
  const statusHeader = 'STATUS';
  const titleHeader = 'TITLE';

  final sanitized =
      <
        ({String id, String kind, String status, String title, String suffix})
      >[];
  var idWidth = _displayWidth(idHeader);
  var kindWidth = _displayWidth(kindHeader);
  var statusWidth = _displayWidth(statusHeader);

  for (final row in items) {
    final id = _escapeListControls('${row['id'] ?? ''}');
    final kind = _escapeListControls('${row['kind'] ?? ''}');
    final status = _escapeListControls('${row['status'] ?? ''}');
    final title = _escapeListControls('${row['title'] ?? ''}');
    final errors = row['errors'] as List?;
    final suffix = (errors != null && errors.isNotEmpty)
        ? '  [INVALID: ${_escapeListControls('${(errors.first as Map)['rule'] ?? ''}')}]'
        : '';
    final wId = _displayWidth(id);
    final wKind = _displayWidth(kind);
    final wStatus = _displayWidth(status);
    if (wId > idWidth) idWidth = wId;
    if (wKind > kindWidth) kindWidth = wKind;
    if (wStatus > statusWidth) statusWidth = wStatus;
    sanitized.add((
      id: id,
      kind: kind,
      status: status,
      title: title,
      suffix: suffix,
    ));
  }

  final buffer = StringBuffer()
    ..writeln(
      '${_padColumn(idHeader, idWidth)}  '
      '${_padColumn(kindHeader, kindWidth)}  '
      '${_padColumn(statusHeader, statusWidth)}  '
      '$titleHeader',
    );
  for (final row in sanitized) {
    buffer.writeln(
      '${_padColumn(row.id, idWidth)}  '
      '${_padColumn(row.kind, kindWidth)}  '
      '${_padColumn(row.status, statusWidth)}  '
      '${row.title}${row.suffix}',
    );
  }
  return buffer.toString();
}

/// Evaluates whether [id] can legally execute its workflow transition into
/// [KindSpec.activeStatus] right now, using the workflow table and check
/// registry rather than hard-coded status or dependency logic.
bool isTaskReady(GraphSnapshot graph, String id) {
  final kindSpec = graph.kindOf(id);
  final transition = kindSpec.activationTransition;
  if (transition == null) return false;
  final status = graph.statusOf(id);
  if (!transition.from.contains(status)) return false;

  final rootId = graph.rootPlanById[id];
  if (rootId == null) return false;
  final rootKind = graph.kindOf(rootId);
  if (!rootKind.canHaveChildrenIn.contains(graph.statusOf(rootId))) {
    return false;
  }

  for (final ancestorId in graph.ancestorsOf(id)) {
    final ancKind = graph.kindOf(ancestorId);
    if (!ancKind.isLive(graph.statusOf(ancestorId))) return false;
  }
  if (graph.refusalForEveryone(id, transition) != null) return false;

  for (final checkName in transition.checks) {
    final reg = graph.registry.lookup(checkName);
    if (reg.snapshot != null) {
      final diag = runSnapshotForRead(
        reg,
        SnapshotCheckContext(graph: graph, id: id, action: transition.action),
      );
      if (diag != null) return false;
    }
  }
  return true;
}

Map<String, Object?>? buildStepSkillPayload(GraphSnapshot graph, String id) {
  final kindSpec = graph.kindOf(id);
  final status = graph.statusOf(id);
  final step = kindSpec.stepsByStatus[status];
  final skillId = step?.skill;
  if (skillId == null) return null;
  final skill = graph.workflow.skillById(skillId);
  if (skill == null) return null;
  return {'id': skill.id, 'version': skill.version, 'hint': setupInstallHint};
}

/// The payload of one item and the warnings that belong next to it.
({Map<String, Object?> payload, List<Fields> warnings}) buildItemPayload(
  GraphSnapshot graph,
  String id, {
  ModuleTarget target = ModuleTarget.show,
}) {
  final stored = graph.byId[id]!;
  final item = stored.item;
  final kindSpec = graph.kindOf(id);
  final text = graph.codec.renderBody(item);
  final assignee = graph.effectiveAssigneeOf(id);
  final summaryField = graph.workflow.summaryFieldName;
  final customFields = <String, Object?>{
    for (final cf in kindSpec.customFields)
      if (item.fields.containsKey(cf.id)) cf.id: item.fields[cf.id],
  };

  final ancestors = [
    for (final ancId in graph.ancestorsOf(id))
      {
        'id': ancId,
        'kind': graph.byId[ancId]!.item.fields['kind'],
        'status': graph.byId[ancId]!.item.fields['status'],
        'title': graph.byId[ancId]!.item.title,
        summaryField: graph.byId[ancId]!.item.fields[summaryField],
      },
  ];

  final siblings = [
    for (final sibId in graph.siblingsOf(id))
      {
        'id': sibId,
        'kind': graph.byId[sibId]!.item.fields['kind'],
        'status': graph.byId[sibId]!.item.fields['status'],
        'title': graph.byId[sibId]!.item.title,
      },
  ];

  final dependencies = [
    for (final depId in (item.fields['depends'] as List).cast<String>())
      {
        'id': depId,
        'kind': graph.byId[depId]!.item.fields['kind'],
        'status': graph.byId[depId]!.item.fields['status'],
        'title': graph.byId[depId]!.item.title,
      },
  ];

  final design = [
    for (final entry in graph.inheritedDesignBlocksOf(id))
      {
        'address': entry.address,
        'key': entry.block.key,
        'heading': entry.block.heading,
        'body': entry.block.body,
      },
  ];

  final context = <String, Object?>{
    'assignee': assignee,
    'ancestors': ancestors,
    'siblings': siblings,
    'dependencies': dependencies,
    'children': graph.childCountsOf(id),
    'design': design,
  };

  final guidance = computeNextGuidanceDetails(graph, id);
  final skill = buildStepSkillPayload(graph, id);

  final payload = <String, Object?>{
    'id': id,
    'revision': stored.revision,
    if (customFields.isNotEmpty) 'fields': customFields,
    if (graph.workflow.skills.isNotEmpty) 'skill': skill,
    'text': text,
    'context': context,
    'next': guidance.text,
    if (guidance.command != null) 'command': guidance.command,
  };
  assert(
    payload.keys.every(coreItemPayloadKeys.contains),
    'Core item payload emitted key outside coreItemPayloadKeys: '
    '${payload.keys.where((k) => !coreItemPayloadKeys.contains(k)).join(', ')}',
  );
  applyModuleDescriptions(
    payload: payload,
    graph: graph,
    item: item,
    id: id,
    target: target,
  );
  return (payload: payload, warnings: [?guidance.warning?.toJson()]);
}

class ModuleProjectionException implements Exception {
  const ModuleProjectionException(this.diagnostic);

  final Diagnostic diagnostic;
}

bool _isValidJsonValue(Object? value) {
  if (value == null || value is bool || value is String) return true;
  if (value is num) return value.isFinite;
  if (value is List) {
    for (final item in value) {
      if (!_isValidJsonValue(item)) return false;
    }
    return true;
  }
  if (value is Map) {
    for (final entry in value.entries) {
      if (entry.key is! String || !_isValidJsonValue(entry.value)) return false;
    }
    return true;
  }
  return false;
}

void applyModuleDescriptions({
  required Map<String, Object?> payload,
  required GraphSnapshot graph,
  required Item item,
  required String id,
  required ModuleTarget target,
}) {
  final registered = graph.registry.descriptionsFor(target);
  if (registered.isEmpty) return;
  final reserved = reservedSlotsForTarget(target);
  final extensions = <String, Map<String, Object?>>{};
  final anchoredTopLevel = <String, List<MapEntry<String, Object?>>>{};
  final trailingTopLevel = <MapEntry<String, Object?>>[];
  final emittedTopKeys = <String>{};

  for (final entry in registered) {
    final ModuleDescriptionOutput output;
    try {
      output = entry.describe(graph, item, id, target);
    } catch (error) {
      throw ModuleProjectionException(
        markUndeclaredRead(
          error,
          Diagnostic(
            location: target.name,
            field: entry.moduleId,
            rule: 'modules.projection_failed',
            reason:
                'Module "${entry.moduleId}" description failed for target "${target.name}": $error',
            repair: moduleCallbackRepair(
              error,
              'Fix the module description hook.',
            ),
          ),
        ),
      );
    }
    final allowedTop = entry.topLevel.toSet();
    final allowedNs = entry.namespaced.toSet();
    for (final kv in output.topLevel.entries) {
      if (reserved.contains(kv.key) ||
          !allowedTop.contains(kv.key) ||
          payload.containsKey(kv.key) ||
          !emittedTopKeys.add(kv.key)) {
        throw ModuleProjectionException(
          Diagnostic(
            location: target.name,
            field: kv.key,
            rule: 'modules.undeclared_slot',
            reason:
                'Module "${entry.moduleId}" emitted undeclared, reserved, or duplicate top-level key "${kv.key}" for target "${target.name}".',
            repair: 'Declare top-level slots on ModuleDescription and never overwrite core or prior fields.',
          ),
        );
      }
      if (!_isValidJsonValue(kv.value)) {
        throw ModuleProjectionException(
          Diagnostic(
            location: target.name,
            field: kv.key,
            rule: 'modules.invalid_projection',
            reason:
                'Module "${entry.moduleId}" emitted non-JSON value for key "${kv.key}" on target "${target.name}".',
            repair: 'Return JSON-compatible values from ModuleDescription.',
          ),
        );
      }
      final anchor = entry.after;
      if (anchor != null) {
        anchoredTopLevel.putIfAbsent(anchor, () => []).add(kv);
      } else {
        trailingTopLevel.add(kv);
      }
    }
    if (output.namespaced.isNotEmpty) {
      final nsMap = extensions.putIfAbsent(
        entry.moduleId,
        () => <String, Object?>{},
      );
      for (final kv in output.namespaced.entries) {
        if (!allowedNs.contains(kv.key) || nsMap.containsKey(kv.key)) {
          throw ModuleProjectionException(
            Diagnostic(
              location: target.name,
              field: kv.key,
              rule: 'modules.undeclared_slot',
              reason:
                  'Module "${entry.moduleId}" emitted undeclared or duplicate namespaced key "${kv.key}" for target "${target.name}".',
              repair: 'Declare namespaced slots on ModuleDescription.',
            ),
          );
        }
        if (!_isValidJsonValue(kv.value)) {
          throw ModuleProjectionException(
            Diagnostic(
              location: target.name,
              field: kv.key,
              rule: 'modules.invalid_projection',
              reason:
                  'Module "${entry.moduleId}" emitted non-JSON value for namespaced key "${kv.key}" on target "${target.name}".',
              repair: 'Return JSON-compatible values from ModuleDescription.',
            ),
          );
        }
        nsMap[kv.key] = kv.value;
      }
    }
  }

  if (anchoredTopLevel.isNotEmpty) {
    final originalEntries = payload.entries.toList();
    final orderedCore = orderedCoreKeysForTarget(target);
    final rebuilt = <String, Object?>{};
    final insertedAnchors = <String>{};
    for (final coreKey in orderedCore) {
      if (payload.containsKey(coreKey)) {
        rebuilt[coreKey] = payload[coreKey];
      }
      final attached = anchoredTopLevel[coreKey];
      if (attached != null && insertedAnchors.add(coreKey)) {
        for (final kv in attached) {
          rebuilt[kv.key] = kv.value;
        }
      }
    }
    for (final orig in originalEntries) {
      rebuilt.putIfAbsent(orig.key, () => orig.value);
    }
    for (final kv in trailingTopLevel) {
      rebuilt[kv.key] = kv.value;
    }
    payload
      ..clear()
      ..addAll(rebuilt);
  } else {
    for (final kv in trailingTopLevel) {
      payload[kv.key] = kv.value;
    }
  }

  if (extensions.isNotEmpty) {
    payload['extensions'] = extensions;
  }
}

/// Escapes a module-provided plain-text value so it cannot inject newlines or
/// terminal escape sequences into human-readable output.
String escapePlainModuleValue(Object? value) {
  final raw = value is String ? value : '$value';
  final buf = StringBuffer();
  for (final code in raw.codeUnits) {
    if (code == 0x5C) {
      buf.write(r'\\');
    } else if (code == 0x0A) {
      buf.write(r'\n');
    } else if (code == 0x0D) {
      buf.write(r'\r');
    } else if (code == 0x09) {
      buf.write(r'\t');
    } else if (code < 0x20 || (code >= 0x7F && code <= 0x9F)) {
      buf.write(r'\u');
      buf.write(code.toRadixString(16).padLeft(4, '0'));
    } else {
      buf.writeCharCode(code);
    }
  }
  return buf.toString();
}

/// Active read command declared for an item's current format and status.
class ActiveReadOption {
  const ActiveReadOption({
    required this.command,
    required this.step,
    required this.options,
    required this.choiceOption,
    required this.choiceValues,
    required this.hasProjectedChoices,
    this.choiceLabel,
    this.choicePlaceholder,
    this.actorRole,
  });

  final String command;
  final String step;
  final List<String> options;
  final String? choiceOption;
  final List<String> choiceValues;
  final bool hasProjectedChoices;
  final String? choiceLabel;
  final String? choicePlaceholder;
  final String? actorRole;
}

/// Required CLI input metadata derived from a transition's evidence fields.
class RequiredInputSpec {
  const RequiredInputSpec({
    required this.field,
    required this.kind,
    this.cliOption,
    this.placeholder,
  });

  final String field;
  final EvidenceKind kind;
  final String? cliOption;
  final String? placeholder;
}

/// Evaluated outgoing transition candidate in workflow declaration order.
class NextTransitionCandidate {
  const NextTransitionCandidate({
    required this.transition,
    required this.unmet,
    required this.undeclaredRead,
    required this.needsTerminal,
    required this.conditional,
    required this.blockedForMissingChildren,
    required this.requiredInputs,
  });

  final TransitionSpec transition;
  final Diagnostic? unmet;
  final Diagnostic? undeclaredRead;
  final bool needsTerminal;
  final bool conditional;
  final bool blockedForMissingChildren;
  final List<RequiredInputSpec> requiredInputs;

  bool get isViable => unmet == null;
}

/// Structured next-step analysis shared by `show` and `prime`.
class NextGuidanceChoice {
  const NextGuidanceChoice({
    required this.isClosed,
    required this.status,
    required this.activeReads,
    required this.candidates,
  });

  final bool isClosed;
  final String status;
  final List<ActiveReadOption> activeReads;
  final List<NextTransitionCandidate> candidates;

  NextTransitionCandidate? get firstViable {
    for (final c in candidates) {
      if (c.isViable) return c;
    }
    return null;
  }

  NextTransitionCandidate? get firstBlocked {
    for (final c in candidates) {
      if (!c.isViable) return c;
    }
    return null;
  }
}

/// `undeclaredRead` comes from a gate check that runs, or runs if the undecided
/// checks before it hold. It is the reason when no edge works, else a warning.
typedef _TransitionSnapshotEvaluation = ({
  Diagnostic? unmet,
  Diagnostic? undeclaredRead,
  bool needsTerminal,
  bool conditional,
  bool guardFailed,
  String? definiteTargetStatus,
});

/// Whether `show` would call [transition] on [id] not ready yet.
bool waitsOn(GraphSnapshot graph, String id, TransitionSpec transition) {
  final counts = countCommittedLoopCrossings(
    graph.byId[id]!.item,
    graph.workflow,
    graph.kindOf(id),
  );
  return _evaluateTransitionSnapshot(graph, id, transition, counts).unmet !=
      null;
}

/// Evaluates [transition] for [id] read-only from [graph]'s current snapshot
/// and [loopCounts], following [selectTransitionEdge]'s guard, gate, negation,
/// crash, unknown-check, and loop-budget rules without invoking handlers.
_TransitionSnapshotEvaluation _evaluateTransitionSnapshot(
  GraphSnapshot graph,
  String id,
  TransitionSpec transition,
  Map<String, int> loopCounts,
) {
  final kindSpec = graph.kindOf(id);
  final status = graph.statusOf(id);
  final replay = graph.replays[id];
  // A write on an external channel skips every terminal prompt.
  final usesTerminal = graph.hintedChannelFor(id, transition) == null;
  var needsTerminal =
      usesTerminal &&
      transition.approvals.any(
        (a) => a.provider == graph.workflow.terminalApprovalProvider,
      );
  var conditional = false;
  Diagnostic? undeclaredRead;
  _TransitionSnapshotEvaluation result(
    Diagnostic? unmet, {
    bool guardFailed = false,
    String? target,
  }) => (
    unmet: unmet == null ? null : undeclaredRead ?? unmet,
    undeclaredRead: undeclaredRead,
    needsTerminal: needsTerminal,
    conditional: conditional,
    guardFailed: guardFailed,
    definiteTargetStatus: target,
  );

  final nobody = graph.refusalForEveryone(id, transition);
  if (nobody != null) return result(nobody, guardFailed: true);

  for (final checkName in transition.checks) {
    final reg = graph.registry.lookup(checkName);
    if (reg.requiresInteractiveTerminal) {
      needsTerminal = usesTerminal;
      continue;
    }
    if (reg.snapshot != null) {
      final diag = runSnapshotForRead(
        reg,
        SnapshotCheckContext(graph: graph, id: id, action: transition.action),
      );
      if (diag != null) {
        return result(diag, guardFailed: true);
      }
    } else {
      conditional = true;
    }
  }

  if (transition.edges.isEmpty) {
    return result(null);
  }

  final fromEdges = transition.edgesFromStatus(status);
  if (fromEdges.isEmpty) {
    return result(
      Diagnostic(
        location: id,
        field: 'status',
        rule: 'states.transition',
        reason:
            'Action "${transition.action}" is not allowed on "${kindSpec.name}" "$id" in status "$status".',
        repair:
            'Transition "${transition.action}" requires status in: ${transition.from.join(', ')}.',
      ),
    );
  }

  final hasMultipleEdges = fromEdges.length > 1;
  if (hasMultipleEdges) {
    conditional = true;
  }

  Diagnostic? firstMiss;
  for (final edge in fromEdges) {
    String? resolvedToStatus;
    String? resolvedToStepId;
    if (edge.restoreBeforeBlock) {
      resolvedToStatus = replay?.statusBeforeLatestBlock;
      if (resolvedToStatus == null) {
        return result(
          Diagnostic(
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

    var edgeUnknown = false;
    Diagnostic? edgeMiss;

    for (final gateId in edge.gates) {
      final gate = graph.workflow.gates[gateId];
      if (gate == null) continue;
      for (final checkRef in gate.checks) {
        if (!graph.registry.contains(checkRef.name)) {
          edgeUnknown = true;
          conditional = true;
          continue;
        }
        final reg = graph.registry.lookup(checkRef.name);
        if (reg.requiresInteractiveTerminal) {
          needsTerminal = usesTerminal;
          continue;
        }
        if (reg.snapshot == null) {
          edgeUnknown = true;
          conditional = true;
          continue;
        }
        if (checkRef.negated) {
          conditional = true;
        }
        var readMissingActor = false;
        final Diagnostic? diag;
        try {
          diag = reg.snapshot!(
            SnapshotCheckContext(
              graph: graph,
              id: id,
              action: transition.action,
              edgeDestinationStepId: resolvedToStepId,
              onMissingActorRead: () => readMissingActor = true,
            ),
          );
        } on ChildReceiptFailure {
          rethrow;
        } on ModuleCheckFailure catch (failure) {
          final undeclared = isUndeclaredRead(failure.diagnostic);
          if (!undeclared && readMissingActor && hasMultipleEdges) {
            edgeUnknown = true;
            conditional = true;
            continue;
          }
          if (undeclared) undeclaredRead ??= failure.diagnostic;
          if (!edgeUnknown) {
            return result(failure.diagnostic);
          }
          edgeMiss = failure.diagnostic;
          break;
        }
        if (readMissingActor && (checkRef.negated || hasMultipleEdges)) {
          edgeUnknown = true;
          conditional = true;
          continue;
        }
        final rawBool = diag == null;
        final effective = checkRef.negated ? !rawBool : rawBool;
        if (!effective) {
          edgeMiss = checkRef.negated
              ? Diagnostic(
                  location: id,
                  rule: 'workflow.gate_unmet',
                  reason:
                      'Negated check "${checkRef.name}" in gate "${gate.id}" did not hold.',
                  repair: 'Satisfy the unmet gate conditions and retry.',
                )
              : diag!;
          break;
        }
      }
      if (edgeMiss != null) break;
    }

    if (edgeMiss == null && edge.loop != null) {
      final loopSpec = graph.workflow.loops[edge.loop!];
      if (loopSpec != null) {
        final used = loopCounts[loopSpec.id] ?? 0;
        if (used >= loopSpec.limit) {
          final loopDiag = Diagnostic(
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
          );
          if (!edgeUnknown) {
            return result(loopDiag);
          }
          edgeMiss = loopDiag;
        }
      }
    }

    if (edgeMiss == null) {
      return result(null, target: edgeUnknown ? null : resolvedToStatus);
    }

    firstMiss ??= edgeMiss;
  }

  return result(
    firstMiss ??
        Diagnostic(
          location: id,
          rule: 'workflow.gate_unmet',
          reason: 'No edge matched for "${transition.action}" on "$id".',
          repair: 'Satisfy the unmet gate conditions and retry.',
        ),
  );
}

/// Builds active read-step options for [id] from [graph]'s workflow tables
/// without evaluating transition guards or gates. Returns an empty list for
/// closed items.
List<ActiveReadOption> selectActiveReadOptions(GraphSnapshot graph, String id) {
  final kindSpec = graph.kindOf(id);
  final status = graph.statusOf(id);
  if (kindSpec.isClosed(status)) {
    return const [];
  }

  final activeReads = <ActiveReadOption>[];
  for (final entry in graph.workflow.readCommands.entries) {
    final allowed = kindSpec.readStepStatuses[entry.value];
    if (allowed != null && allowed.contains(status)) {
      final opts =
          graph.workflow.readCommandOptions[entry.key] ?? const <String>[];
      final regStep = graph.registry.readStep(entry.value);
      final declaredChoiceOpt = regStep?.choiceOption;
      final choiceOption =
          declaredChoiceOpt != null && opts.contains(declaredChoiceOpt)
          ? declaredChoiceOpt
          : null;
      final projectedChoices = regStep?.optionChoices?.call(graph, id);
      activeReads.add(
        ActiveReadOption(
          command: entry.key,
          step: entry.value,
          options: opts,
          choiceOption: choiceOption,
          choiceValues: choiceOption != null && projectedChoices != null
              ? projectedChoices
              : const <String>[],
          hasProjectedChoices: projectedChoices != null,
          choiceLabel: regStep?.choiceLabel,
          choicePlaceholder: regStep?.choicePlaceholder,
          actorRole:
              graph.workflow.readCommandActorRoles[entry.key] ??
              regStep?.actorRole,
        ),
      );
    }
  }
  return activeReads;
}

/// Evaluates active read steps and suggested outgoing transitions for [id]
/// purely from [graph]'s workflow tables, loop counters, and snapshot checks.
NextGuidanceChoice selectNextGuidanceChoice(GraphSnapshot graph, String id) {
  final stored = graph.byId[id]!;
  final kindSpec = graph.kindOf(id);
  final status = graph.statusOf(id);

  if (kindSpec.isClosed(status)) {
    return NextGuidanceChoice(
      isClosed: true,
      status: status,
      activeReads: const [],
      candidates: const [],
    );
  }

  final activeReads = selectActiveReadOptions(graph, id);

  final loopCounts = countCommittedLoopCrossings(
    stored.item,
    graph.workflow,
    kindSpec,
  );
  final rawCandidates = _suggestedFrom(graph, id, status, loopCounts);

  final candidates = <NextTransitionCandidate>[];
  for (final transition in rawCandidates) {
    final eval = _evaluateTransitionSnapshot(graph, id, transition, loopCounts);
    final unmet = eval.unmet;
    final needsTerminal = eval.needsTerminal;
    final conditional = eval.conditional;

    final requiredInputs = <RequiredInputSpec>[
      for (final fieldName in transition.requiredFields)
        if (graph.workflow.evidenceFields[fieldName] case final spec?)
          RequiredInputSpec(
            field: fieldName,
            kind: spec.kind,
            cliOption: spec.cliOption,
            placeholder: spec.placeholder,
          ),
    ];

    final blockedForMissingChildren =
        unmet != null &&
        !isUndeclaredRead(unmet) &&
        _isBlockedForMissingChildren(
          graph: graph,
          id: id,
          kindSpec: kindSpec,
          status: status,
          transition: transition,
        );

    candidates.add(
      NextTransitionCandidate(
        transition: transition,
        unmet: unmet,
        undeclaredRead: eval.undeclaredRead,
        needsTerminal: needsTerminal,
        conditional: conditional,
        blockedForMissingChildren: blockedForMissingChildren,
        requiredInputs: requiredInputs,
      ),
    );
  }

  return NextGuidanceChoice(
    isClosed: false,
    status: status,
    activeReads: activeReads,
    candidates: candidates,
  );
}

bool _isBlockedForMissingChildren({
  required GraphSnapshot graph,
  required String id,
  required KindSpec kindSpec,
  required String status,
  required TransitionSpec transition,
}) {
  if (kindSpec.allowedChildren.isEmpty) return false;
  if (!kindSpec.canHaveChildrenIn.contains(status)) return false;
  if (kindSpec.doneStatus == null ||
      !transition.targetStatuses.contains(kindSpec.doneStatus)) {
    return false;
  }
  final stored = graph.byId[id];
  if (stored != null) {
    if (graph.registry.childProductionFor(
          graph.workflow,
          kindSpec,
          stored.item.fields,
        ) !=
        null) {
      return false;
    }
    final released = releasedChildIdsOf(stored.item);
    if (released != null &&
        released.any((cid) => !graph.byId.containsKey(cid))) {
      return false;
    }
  }
  final children = graph.childrenByParent[id] ?? const <String>[];
  for (final childId in children) {
    if (!graph.byId.containsKey(childId)) continue;
    final childKind = graph.kindOf(childId);
    final childStatus = graph.statusOf(childId);
    if (childKind.isLive(childStatus)) return false;
    if (childKind.doneStatus != null && childStatus == childKind.doneStatus) {
      return false;
    }
  }
  return true;
}

/// Computes the suggested next guidance text and runnable command purely from
/// the workflow's transition table, actor roles, evidence field options, and
/// check registry. The command is null when nobody can run the next step.
({String text, String? command, Diagnostic? warning})
computeNextGuidanceDetails(GraphSnapshot graph, String id) {
  final stored = graph.byId[id]!;
  final choice = selectNextGuidanceChoice(graph, id);

  if (choice.isClosed) {
    return (
      text: 'Item is ${choice.status}; no further action.',
      command: null,
      warning: null,
    );
  }
  if (choice.candidates.isEmpty) {
    return (
      text: 'No further transition from status "${choice.status}".',
      command: null,
      warning: null,
    );
  }

  final viable = choice.firstViable;
  if (viable != null) {
    final transition = viable.transition;
    final command = formatTransitionCommand(
      graph: graph,
      id: id,
      transition: transition,
      revision: stored.revision,
    )!;
    final formatted = _formatTransitionGuidance(
      role: transition.actor,
      person: _suggestedPersonFor(graph, id, transition),
      creator: graph.exactCreatorFor(id, transition),
      command: command,
      needsTerminal: viable.needsTerminal,
    );
    final readHint = formatActiveReadStepHint(id, choice.activeReads);
    final text = readHint == null ? formatted : '$readHint; then $formatted';
    return (text: text, command: command, warning: viable.undeclaredRead);
  }

  final blocked = choice.firstBlocked!;
  final transition = blocked.transition;
  final command = formatTransitionCommand(
    graph: graph,
    id: id,
    transition: transition,
    revision: stored.revision,
  );
  if (command == null) {
    return (text: blocked.unmet!.reason, command: null, warning: null);
  }
  final formatted = _formatTransitionGuidance(
    role: transition.actor,
    person: _suggestedPersonFor(graph, id, transition),
    creator: graph.exactCreatorFor(id, transition),
    command: command,
    needsTerminal: blocked.needsTerminal,
  );
  return (
    text: '${blocked.unmet!.reason} ($formatted)',
    command: command,
    warning: null,
  );
}

/// Formats a read-step command hint from already-validated [activeReads]
/// metadata without parsing hints back into commands.
String? formatActiveReadStepHint(
  String id,
  List<ActiveReadOption> activeReads,
) {
  for (final option in activeReads) {
    if (!option.hasProjectedChoices) continue;
    if (option.choiceValues.isNotEmpty && option.choiceOption != null) {
      final choices = option.choiceValues.join(', ');
      final placeholder =
          option.choicePlaceholder ?? '<${option.choiceOption}>';
      final suffix = option.choiceLabel != null
          ? ' (${option.choiceLabel}: $choices)'
          : ' ($choices)';
      return 'dandori ${option.command} $id --${option.choiceOption} $placeholder$suffix';
    }
    return 'dandori ${option.command} $id';
  }
  return null;
}

/// Computes the suggested next command or unmet prerequisite purely from the
/// workflow's transition table, actor roles, evidence field options, and check
/// registry.
String computeNextGuidance(GraphSnapshot graph, String id) =>
    computeNextGuidanceDetails(graph, id).text;

String _formatTransitionGuidance({
  required ActingRole role,
  required String person,
  required ActorPair? creator,
  required String command,
  required bool needsTerminal,
}) {
  final terminalNote = needsTerminal ? '; must confirm at a terminal' : '';
  if (creator != null) {
    return '${role.label} only (${describeCreator(creator)}$terminalNote): $command';
  }
  return switch (role.identity) {
    ActorIdentity.rootOwner =>
      '${role.title}-only ($person; --agent is forbidden$terminalNote): $command',
    ActorIdentity.directPerson =>
      'Direct ${role.label} only ($person; --agent is forbidden$terminalNote): $command',
    ActorIdentity.effectiveAssignee =>
      needsTerminal
          ? '${role.title} $person must confirm at a terminal: $command (optional [--agent AGENT] when acting for $person)'
          : '$command (${role.label}: $person acting directly, or add [--agent AGENT] when acting for $person)',
    ActorIdentity.any ||
    ActorIdentity.creatorPair ||
    ActorIdentity.creatorOrOwner =>
      needsTerminal
          ? '${role.title} $person must confirm at a terminal: $command (optional [--agent AGENT])'
          : '$command (optional [--agent AGENT])',
  };
}

/// The arguments a hinted command needs to approve on external [channel].
List<String> approvalChannelArguments(String channel) => [
  '--approval-channel',
  channel,
  '--approval-ref',
  approvalRefPlaceholder,
];

const String approvalRefPlaceholder = '<reference>';

/// How a hint names the only [creator] who may act.
String describeCreator(ActorPair creator) => creator.agent == null
    ? '${creator.person}; --agent is forbidden'
    : '${creator.person} through agent ${jsonEncode(creator.agent)}';

/// The person a hint for [transition] on [id] can name, or null when it has to
/// print a placeholder.
String? _namedPersonFor(
  GraphSnapshot graph,
  String id,
  TransitionSpec transition,
) => switch (transition.actor.identity) {
  ActorIdentity.any ||
  ActorIdentity.directPerson => graph.terminalApproverFor(id, transition),
  ActorIdentity.creatorPair => graph.replays[id]?.createAuthor?.person,
  ActorIdentity.rootOwner => graph.effectiveOwnerOf(id),
  ActorIdentity.creatorOrOwner =>
    graph.effectiveOwnerOf(id) ?? graph.exactCreatorFor(id, transition)?.person,
  ActorIdentity.effectiveAssignee => graph.effectiveAssigneeOf(id),
};

String _suggestedPersonFor(
  GraphSnapshot graph,
  String id,
  TransitionSpec transition,
) => _namedPersonFor(graph, id, transition) ?? transition.actor.placeholder;

/// The command that runs [transition] on [id], or null when nobody can run it.
String? formatTransitionCommand({
  required GraphSnapshot graph,
  required String id,
  required TransitionSpec transition,
  required String revision,
}) {
  if (graph.refusalForEveryone(id, transition) != null) return null;
  final person = _namedPersonFor(graph, id, transition);
  final quoted =
      person != null &&
      graph.quotesNamesFor(id, transition) &&
      !safeShellTokenPattern.hasMatch(person);
  final creator = graph.exactCreatorFor(id, transition);
  final channel = graph.hintedChannelFor(id, transition);
  final parts = <String>[
    'dandori',
    transition.action,
    id,
    '--person',
    quoted ? jsonEncode(person) : person ?? transition.actor.placeholder,
    if (creator?.agent case final agent?) ...['--agent', jsonEncode(agent)],
    '--revision',
    revision,
  ];
  for (final fieldName in transition.requiredFields) {
    final spec = graph.workflow.evidenceFields[fieldName];
    if (spec != null && spec.cliOption != null) {
      parts.add('--${spec.cliOption}');
      parts.add(spec.placeholder ?? fieldName.toUpperCase());
    }
  }
  if (channel != null) parts.addAll(approvalChannelArguments(channel));
  return parts.join(' ');
}

String _formatPlainModuleValue(Object? value) {
  if (value is List || value is Map) {
    final encoded = jsonEncode(value);
    final buf = StringBuffer();
    for (final code in encoded.codeUnits) {
      if (code >= 0x7F && code <= 0x9F) {
        buf.write(r'\u');
        buf.write(code.toRadixString(16).padLeft(4, '0'));
      } else {
        buf.writeCharCode(code);
      }
    }
    return buf.toString();
  }
  return escapePlainModuleValue(value);
}

void appendPlainModuleDescriptions({
  required StringBuffer buffer,
  required Map<String, Object?> payload,
  required List<RegisteredDescription> descriptions,
  String indent = '',
}) {
  final extensions = payload['extensions'] as Map<String, Object?>?;
  for (final desc in descriptions) {
    final labels = desc.plainLabels;
    for (final key in desc.topLevel) {
      final value = payload[key];
      if (value == null) continue;
      if (labels != null) {
        final label = labels[key];
        if (label == null) continue;
        buffer.writeln(
          '$indent${escapePlainModuleValue(label)}: ${_formatPlainModuleValue(value)}',
        );
      } else {
        buffer.writeln(
          '$indent${escapePlainModuleValue(key)}: ${_formatPlainModuleValue(value)}',
        );
      }
    }
    if (desc.namespaced.isNotEmpty && extensions != null) {
      final nsMap = extensions[desc.moduleId] as Map<String, Object?>?;
      if (nsMap != null) {
        for (final key in desc.namespaced) {
          final value = nsMap[key];
          if (value == null) continue;
          buffer.writeln(
            '$indent${escapePlainModuleValue('${desc.moduleId}.$key')}: ${_formatPlainModuleValue(value)}',
          );
        }
      }
    }
  }
}

String renderItemPlain(
  Map<String, Object?> payload,
  GraphSnapshot graph, {
  bool includeDesignBodies = true,
  ModuleTarget target = ModuleTarget.show,
}) {
  final id = payload['id'] as String;
  final item = graph.byId[id]!.item;
  final context = payload['context'] as Map<String, Object?>;
  final summaryField = graph.workflow.summaryFieldName;
  final buffer = StringBuffer();

  buffer.writeln('ID: $id');
  buffer.writeln('Kind: ${item.fields['kind']}');
  buffer.writeln('Status: ${item.fields['status']}');
  buffer.writeln('Assignee: ${context['assignee'] ?? 'none'}');
  buffer.writeln('Revision: ${payload['revision']}');
  appendPlainModuleDescriptions(
    buffer: buffer,
    payload: payload,
    descriptions: graph.registry.descriptionsFor(target),
  );
  if (payload.containsKey('skill')) {
    final skill = payload['skill'] as Map<String, Object?>?;
    if (skill != null) {
      buffer.writeln(
        'Skill: ${skill['id']}@${skill['version']} (${skill['hint']})',
      );
    } else {
      buffer.writeln('Skill: none');
    }
  }
  final customFields = payload['fields'] as Map<String, Object?>?;
  if (customFields != null && customFields.isNotEmpty) {
    for (final entry in customFields.entries) {
      buffer.writeln('${entry.key}: ${entry.value}');
    }
  }

  final ancestors = (context['ancestors'] as List).cast<Map<String, Object?>>();
  if (ancestors.isNotEmpty) {
    buffer.writeln();
    buffer.writeln('Ancestors:');
    for (final anc in ancestors) {
      buffer.writeln(
        '- ${anc['id']} (${anc['kind']}, ${anc['status']}) ${anc['title']}: ${anc[summaryField]}',
      );
    }
  }

  buffer.writeln();
  buffer.write(payload['text'] as String);

  final siblings = (context['siblings'] as List).cast<Map<String, Object?>>();
  if (siblings.isNotEmpty) {
    buffer.writeln();
    buffer.writeln('Siblings:');
    for (final sib in siblings) {
      buffer.writeln(
        '- ${sib['id']} (${sib['kind']}, ${sib['status']}) ${sib['title']}',
      );
    }
  }

  final deps = (context['dependencies'] as List).cast<Map<String, Object?>>();
  if (deps.isNotEmpty) {
    buffer.writeln();
    buffer.writeln('Dependencies:');
    for (final dep in deps) {
      buffer.writeln(
        '- ${dep['id']} (${dep['kind']}, ${dep['status']}) ${dep['title']}',
      );
    }
  }

  final children = context['children'] as Map<String, Object?>;
  if (children.isNotEmpty) {
    buffer.writeln();
    final parts = [
      for (final entry in children.entries) '${entry.key}=${entry.value}',
    ];
    buffer.writeln('Children: ${parts.join(', ')}');
  }

  final design = (context['design'] as List).cast<Map<String, Object?>>();
  if (design.isNotEmpty) {
    buffer.writeln();
    if (includeDesignBodies) {
      buffer.writeln('Design blocks:');
      for (final block in design) {
        buffer.writeln();
        buffer.writeln(block['address']);
        buffer.writeln(block['heading']);
        buffer.writeln();
        buffer.writeln(block['body']);
      }
    } else {
      buffer.writeln('Design blocks (run "dandori show <ADDRESS>" to read):');
      for (final block in design) {
        buffer.writeln('- ${block['address']}');
      }
    }
  }

  final next = payload['next'] as String?;
  if (next != null) {
    buffer.writeln();
    buffer.writeln('Next: $next');
  }
  return buffer.toString();
}

/// Folded non-readiness summary gathered during [selectNextReadyTaskAsync]
/// so [buildNoReadyDetails] reuses preview results without repeating them.
typedef NoReadyScanSummary = ({
  bool hasActive,
  bool hasBlocked,
  bool hasWaitingOnDeps,
  ({int index, String reason})? firstRefusal,
  ({int index, String id})? firstLiveExecutable,
  bool hasAnyExecutable,
});

Diagnostic? _firstSnapshotGuardFailure(
  GraphSnapshot graph,
  String id,
  TransitionSpec transition,
) {
  for (final checkName in transition.checks) {
    final reg = graph.registry.lookup(checkName);
    if (reg.snapshot != null) {
      final diag = runSnapshotForRead(
        reg,
        SnapshotCheckContext(graph: graph, id: id, action: transition.action),
      );
      if (diag != null) return diag;
    }
  }
  return null;
}

class _NoReadyAccumulator {
  _NoReadyAccumulator([NoReadyScanSummary? seed])
    : hasActive = seed?.hasActive ?? false,
      hasBlocked = seed?.hasBlocked ?? false,
      hasWaitingOnDeps = seed?.hasWaitingOnDeps ?? false,
      firstRefusal = seed?.firstRefusal,
      firstLiveExecutable = seed?.firstLiveExecutable,
      hasAnyExecutable = seed?.hasAnyExecutable ?? false;

  bool readyForOther = false;
  bool hasActive;
  bool hasBlocked;
  bool hasWaitingOnDeps;
  ({int index, String reason})? firstRefusal;
  ({int index, String id})? firstLiveExecutable;
  bool hasAnyExecutable;

  void _recordRefusal(int index, String reason) {
    if (firstRefusal == null || index < firstRefusal!.index) {
      firstRefusal = (index: index, reason: reason);
    }
  }

  void _classifyNotStartableOrGuardFailed(
    GraphSnapshot graph,
    int index,
    String id,
    KindSpec kindSpec,
    String status,
    TransitionSpec act,
    Diagnostic? knownGuardFailure,
  ) {
    if (kindSpec.activeStatus != null && status == kindSpec.activeStatus) {
      hasActive = true;
      return;
    }
    if ((kindSpec.blockedStatus != null && status == kindSpec.blockedStatus) ||
        graph.hasBlockedAncestor(id)) {
      hasBlocked = true;
      return;
    }
    final guardFailure =
        knownGuardFailure ?? _firstSnapshotGuardFailure(graph, id, act);
    if (guardFailure != null) {
      if (guardFailure.rule == 'graph.dependency_incomplete') {
        hasWaitingOnDeps = true;
      } else {
        _recordRefusal(index, guardFailure.reason);
      }
    }
  }

  void recordPreviewed(
    GraphSnapshot graph,
    int index,
    String id,
    TaskReadinessResult res,
  ) {
    final kindSpec = graph.kindOf(id);
    final act = graph.activationOf(id);
    if (act == null) return;
    hasAnyExecutable = true;
    final status = graph.statusOf(id);
    if (!kindSpec.isLive(status)) return;
    if (firstLiveExecutable == null || index < firstLiveExecutable!.index) {
      firstLiveExecutable = (index: index, id: id);
    }

    if (res.refusal != null) {
      switch (res.refusalSource!) {
        case TaskReadinessRefusalSource.gate:
          _recordRefusal(
            index,
            'Open item "$id" is not ready: ${res.refusal!.reason}',
          );
          return;
        case TaskReadinessRefusalSource.nonActiveDestination:
          _recordRefusal(index, res.refusal!.reason);
          return;
        case TaskReadinessRefusalSource.guard:
          _classifyNotStartableOrGuardFailed(
            graph,
            index,
            id,
            kindSpec,
            status,
            act,
            res.refusal,
          );
          return;
      }
    }

    _classifyNotStartableOrGuardFailed(
      graph,
      index,
      id,
      kindSpec,
      status,
      act,
      null,
    );
  }

  void recordSnapshot(
    GraphSnapshot graph,
    int index,
    String id, {
    String? person,
  }) {
    final kindSpec = graph.kindOf(id);
    final act = graph.activationOf(id);
    if (act == null) return;
    hasAnyExecutable = true;
    final status = graph.statusOf(id);
    if (!kindSpec.isLive(status)) return;
    if (firstLiveExecutable == null || index < firstLiveExecutable!.index) {
      firstLiveExecutable = (index: index, id: id);
    }

    final rootId = graph.rootPlanById[id];
    final rootReady =
        rootId != null &&
        graph.kindOf(rootId).canHaveChildrenIn.contains(graph.statusOf(rootId));
    final ancestorsLive = graph
        .ancestorsOf(id)
        .every((ancId) => graph.kindOf(ancId).isLive(graph.statusOf(ancId)));

    if (rootReady && ancestorsLive && act.from.contains(status)) {
      final stored = graph.byId[id]!;
      final loopCounts = countCommittedLoopCrossings(
        stored.item,
        graph.workflow,
        kindSpec,
      );
      final eval = _evaluateTransitionSnapshot(graph, id, act, loopCounts);
      if (eval.unmet == null) {
        if (eval.definiteTargetStatus != null &&
            eval.definiteTargetStatus != kindSpec.activeStatus) {
          _recordRefusal(index, 'Open item "$id" is not ready.');
        } else if (graph.isAssignedToOther(id, person)) {
          readyForOther = true;
        }
        return;
      }
      if (!eval.guardFailed) {
        _recordRefusal(
          index,
          'Open item "$id" is not ready: ${eval.unmet!.reason}',
        );
        return;
      }
      _classifyNotStartableOrGuardFailed(
        graph,
        index,
        id,
        kindSpec,
        status,
        act,
        eval.unmet,
      );
      return;
    }

    _classifyNotStartableOrGuardFailed(
      graph,
      index,
      id,
      kindSpec,
      status,
      act,
      null,
    );
  }

  NoReadyScanSummary toSummary() => (
    hasActive: hasActive,
    hasBlocked: hasBlocked,
    hasWaitingOnDeps: hasWaitingOnDeps,
    firstRefusal: firstRefusal,
    firstLiveExecutable: firstLiveExecutable,
    hasAnyExecutable: hasAnyExecutable,
  );

  String formatReason(String? person) {
    if (readyForOther) {
      return 'Ready work is assigned to another person (not "$person").';
    }
    if (hasActive) {
      return 'Remaining live work is currently active.';
    }
    if (hasBlocked) {
      return 'Remaining live work is blocked.';
    }
    if (firstRefusal != null) {
      return firstRefusal!.reason;
    }
    if (hasWaitingOnDeps) {
      return 'Remaining open work is waiting on unfinished dependencies.';
    }
    if (firstLiveExecutable != null) {
      return 'Open item "${firstLiveExecutable!.id}" is not ready.';
    }
    if (!hasAnyExecutable) {
      return 'No tasks exist in the selected scope; create work first.';
    }
    return 'All tasks in the selected scope are closed.';
  }
}

/// Selects the first ready executable item in tree order matching optional
/// [planId] and [person] filters, surfacing any handler evaluation error
/// instead of skipping the item.
Future<({String? id, Diagnostic? error, NoReadyScanSummary? noReadySummary})>
selectNextReadyTaskAsync(
  GraphSnapshot graph, {
  String? planId,
  String? person,
}) async {
  final acc = _NoReadyAccumulator();

  for (var index = 0; index < graph.orderedIds.length; index++) {
    final id = graph.orderedIds[index];
    if (planId != null && !graph.isInPlanSubtree(id, planId)) continue;
    if (graph.isAssignedToOther(id, person)) continue;
    final res = await evaluateTaskReadiness(graph, id);
    if (res.error != null) {
      return (id: null, error: res.error, noReadySummary: null);
    }
    if (res.ready) {
      return (id: id, error: null, noReadySummary: null);
    }
    acc.recordPreviewed(graph, index, id, res);
  }
  return (id: null, error: null, noReadySummary: acc.toSummary());
}

typedef ParentGuidance = ({
  Map<String, Object?> data,
  ActingRole actorRole,
  ActorPair? creator,
  Diagnostic? warning,
});

/// The first transition of [kindSpec] that one of its own checks puts ahead of
/// completing the children of [id], or null when none does.
TransitionSpec? _waitingPriorityTransitionOf(
  GraphSnapshot graph,
  String id,
  KindSpec kindSpec,
) {
  for (final transition in kindSpec.effectiveTransitions) {
    final checks = {
      for (final name in transition.checks) graph.registry.lookup(name),
    };
    for (final check in checks) {
      if (check.waitingPriority?.call(graph, id, transition) ?? false) {
        return transition;
      }
    }
  }
  return null;
}

/// Resolves the target transition for a waiting parent [id], or returns null
/// if [id] awaits neither a prioritized action nor its own completion.
TransitionSpec? waitingTargetTransitionOf(GraphSnapshot graph, String id) {
  final kindSpec = graph.kindOf(id);
  if (kindSpec.allowedChildren.isEmpty) return null;
  final status = graph.statusOf(id);
  if (!kindSpec.isLive(status)) return null;
  if (kindSpec.isRoot && !kindSpec.canHaveChildrenIn.contains(status)) {
    return null;
  }

  final priority = _waitingPriorityTransitionOf(graph, id, kindSpec);
  if (priority != null) return priority;

  final children = graph.childrenByParent[id] ?? const <String>[];
  final hasLiveChild = children.any(
    (childId) => graph.kindOf(childId).isLive(graph.statusOf(childId)),
  );
  if (children.isEmpty) return null;
  if (hasLiveChild) return null;

  final stored = graph.byId[id]!;
  final loopCounts = countCommittedLoopCrossings(
    stored.item,
    graph.workflow,
    kindSpec,
  );
  return status == kindSpec.blockedStatus
      ? _completionTransitionOf(graph, id)
      : (_suggestedFrom(graph, id, status, loopCounts).firstOrNull ??
            _completionTransitionOf(graph, id));
}

/// Builds completion guidance and its bound [ActingRole] for [id] if it is a
/// live parent whose children are all closed and that declares a completion
/// transition somebody can run; otherwise returns null.
ParentGuidance? buildWaitingParentGuidanceDetails(
  GraphSnapshot graph,
  String id,
) {
  final targetTransition = waitingTargetTransitionOf(graph, id);
  if (targetTransition == null) return null;

  final kindSpec = graph.kindOf(id);
  final status = graph.statusOf(id);
  final stored = graph.byId[id]!;

  final responsible = _suggestedPersonFor(graph, id, targetTransition);
  final command = formatTransitionCommand(
    graph: graph,
    id: id,
    transition: targetTransition,
    revision: stored.revision,
  );
  if (command == null) return null;

  String? prerequisite;
  Diagnostic? warning;
  if (!targetTransition.from.contains(status)) {
    prerequisite =
        '"${kindSpec.name}" "$id" is "$status"; "${targetTransition.action}" is unavailable until it resumes to ${targetTransition.from.join(' or ')}.';
  } else {
    final loopCounts = countCommittedLoopCrossings(
      stored.item,
      graph.workflow,
      kindSpec,
    );
    final eval = _evaluateTransitionSnapshot(
      graph,
      id,
      targetTransition,
      loopCounts,
    );
    prerequisite = eval.unmet?.reason;
    if (eval.unmet == null) warning = eval.undeclaredRead;
  }

  final parentSkill = buildStepSkillPayload(graph, id);
  final data = <String, Object?>{
    'id': id,
    'title': stored.item.title,
    'kind': kindSpec.name,
    'revision': stored.revision,
    'person': responsible,
    'role': targetTransition.actor.label,
    'command': command,
    'prerequisite': prerequisite,
    if (graph.workflow.skills.isNotEmpty) 'skill': parentSkill,
  };
  applyModuleDescriptions(
    payload: data,
    graph: graph,
    item: stored.item,
    id: id,
    target: ModuleTarget.waiting,
  );
  return (
    data: data,
    actorRole: targetTransition.actor,
    creator: graph.exactCreatorFor(id, targetTransition),
    warning: warning,
  );
}

/// Builds completion guidance for [id] if it is a live parent whose children
/// are all closed and that declares a completion transition; otherwise returns
/// null.
Map<String, Object?>? buildWaitingParentGuidance(
  GraphSnapshot graph,
  String id,
) => buildWaitingParentGuidanceDetails(graph, id)?.data;

/// Builds the no-ready-task payload with explanation reason and waiting
/// parents evaluated through the workflow's completion transition and
/// [CheckRegistry].
({
  Map<String, Object?> payload,
  List<ParentGuidance> parents,
  List<Fields> warnings,
})
buildNoReadyDetails(
  GraphSnapshot graph, {
  String? planId,
  String? person,
  NoReadyScanSummary? previewSummary,
}) {
  final reason = _explainNoReadyTask(
    graph,
    planId: planId,
    person: person,
    previewSummary: previewSummary,
  );
  final parents = <ParentGuidance>[];

  for (final id in graph.orderedIds) {
    if (planId != null && !graph.isInPlanSubtree(id, planId)) continue;
    final guidance = buildWaitingParentGuidanceDetails(graph, id);
    if (guidance != null) {
      parents.add(guidance);
    }
  }

  return (
    payload: {
      'item': null,
      'reason': reason,
      'parents': [for (final p in parents) p.data],
    },
    parents: parents,
    warnings: [for (final parent in parents) ?parent.warning?.toJson()],
  );
}

Map<String, Object?> buildNoReadyPayload(
  GraphSnapshot graph, {
  String? planId,
  String? person,
}) => buildNoReadyDetails(graph, planId: planId, person: person).payload;

String _formatActorRoleSummary(
  ActingRole role,
  String person,
) => switch (role.identity) {
  ActorIdentity.rootOwner =>
    '${role.label}-only ($person; --agent is forbidden)',
  ActorIdentity.directPerson =>
    'direct ${role.label} only ($person; --agent is forbidden)',
  ActorIdentity.effectiveAssignee =>
    '${role.label} ($person acting directly, or with optional [--agent AGENT])',
  ActorIdentity.any ||
  ActorIdentity.creatorPair ||
  ActorIdentity.creatorOrOwner =>
    '${role.label} ($person; optional [--agent AGENT])',
};

String renderParentGuidancePlain(
  ParentGuidance guidance, {
  String indent = '',
  CheckRegistry? registry,
}) {
  final parent = guidance.data;
  final buffer = StringBuffer();
  final person = parent['person'] as String;
  final command = parent['command'] as String;
  final prereq = parent['prerequisite'] as String?;
  final creator = guidance.creator;
  final roleNote = creator == null
      ? _formatActorRoleSummary(guidance.actorRole, person)
      : '${guidance.actorRole.label} only (${describeCreator(creator)})';
  buffer.writeln(
    '$indent- ${parent['title']} (${parent['id']}, ${parent['kind']}, revision: ${parent['revision']}), $roleNote',
  );
  if (parent.containsKey('skill')) {
    final parentSkill = parent['skill'] as Map<String, Object?>?;
    if (parentSkill != null) {
      buffer.writeln(
        '$indent  Skill: ${parentSkill['id']}@${parentSkill['version']} (${parentSkill['hint']})',
      );
    } else {
      buffer.writeln('$indent  Skill: none');
    }
  }
  if (registry != null) {
    for (final desc in registry.descriptionsFor(ModuleTarget.waiting)) {
      if (desc.formatPlain != null) {
        desc.formatPlain!(buffer, parent, indent);
      } else {
        appendPlainModuleDescriptions(
          buffer: buffer,
          payload: parent,
          descriptions: [desc],
          indent: '$indent  ',
        );
      }
    }
  }
  if (prereq != null) {
    buffer.writeln('$indent  Prerequisite: $prereq');
    buffer.writeln('$indent  Command (unavailable until cleared): $command');
  } else {
    buffer.writeln('$indent  Check the acceptance criteria and run: $command');
  }
  return buffer.toString();
}

String renderNoReadyPlain(
  Map<String, Object?> payload, {
  List<ParentGuidance> parents = const [],
  CheckRegistry? registry,
}) {
  final buffer = StringBuffer();
  buffer.writeln('No ready task: ${payload['reason']}');
  if (parents.isNotEmpty) {
    buffer.writeln();
    buffer.writeln('Parents awaiting completion:');
    for (final parent in parents) {
      buffer.write(renderParentGuidancePlain(parent, registry: registry));
    }
  }
  return buffer.toString();
}

bool _isTransitionLoopExhausted(
  Workflow workflow,
  TransitionSpec transition,
  String status,
  Map<String, int> loopCounts,
) {
  final edges = transition.edgesFromStatus(status);
  if (edges.isEmpty) return false;
  for (final edge in edges) {
    final loopId = edge.loop;
    if (loopId == null) return false;
    final spec = workflow.loops[loopId];
    if (spec == null) return false;
    if ((loopCounts[loopId] ?? 0) < spec.limit) return false;
  }
  return true;
}

List<TransitionSpec> _suggestedFrom(
  GraphSnapshot graph,
  String id,
  String status,
  Map<String, int> loopCounts,
) => graph.runnable(id, [
  for (final t in graph.kindOf(id).effectiveTransitions)
    if (t.from.contains(status) &&
        t.suggest &&
        !_isTransitionLoopExhausted(graph.workflow, t, status, loopCounts))
      t,
]);

TransitionSpec? _completionTransitionOf(GraphSnapshot graph, String id) {
  final kindSpec = graph.kindOf(id);
  return graph.runnable(id, [
    for (final t in kindSpec.effectiveTransitions)
      if (t.targetStatuses.contains(kindSpec.doneStatus)) t,
  ]).firstOrNull;
}

String _explainNoReadyTask(
  GraphSnapshot graph, {
  String? planId,
  String? person,
  NoReadyScanSummary? previewSummary,
}) {
  final acc = _NoReadyAccumulator(previewSummary);

  if (previewSummary == null || person != null) {
    for (var index = 0; index < graph.orderedIds.length; index++) {
      final id = graph.orderedIds[index];
      if (planId != null && !graph.isInPlanSubtree(id, planId)) continue;
      if (previewSummary != null && !graph.isAssignedToOther(id, person)) {
        continue;
      }
      acc.recordSnapshot(graph, index, id, person: person);
    }
  }

  return acc.formatReason(person);
}
