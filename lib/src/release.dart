/// Root-first generated child derivation, sealed release receipts, and
/// deterministic recovery for workflows that release tasks from a locked root.
library;

import 'dart:convert';

import 'codec.dart';
import 'core/checks.dart'
    show
        CheckRegistry,
        ChildEvidence,
        ChildProduction,
        ChildReceipt,
        ChildReceiptFailure,
        ChildReceipts,
        freezeItemForModule,
        freezeModuleValue,
        moduleCallbackRepair;
import 'graph.dart';
import 'integrity.dart';
import 'triage.dart';
import 'types.dart';
import 'core/workflow.dart';

const String releaseReceiptKey = 'release';

/// Finds the committed history event carrying a `release` receipt on [item].
({Fields event, Fields release})? findReleaseReceipt(Item item) {
  final rawHistory = item.fields['history'];
  if (rawHistory is! List) return null;
  for (final raw in rawHistory) {
    if (raw is Map<String, Object?>) {
      final rel = raw[releaseReceiptKey];
      if (rel is Map<String, Object?>) {
        return (event: raw, release: rel);
      }
    }
  }
  return null;
}

/// Returns the ordered child IDs recorded in [item]'s release receipt, or null
/// when [item] has no release receipt.
List<String>? releasedChildIdsOf(Item item) {
  final found = findReleaseReceipt(item);
  if (found == null) return null;
  final rawChildren = found.release['children'];
  if (rawChildren is! List) return null;
  final ids = <String>[];
  for (final entry in rawChildren) {
    if (entry is Map<String, Object?> && entry['id'] is String) {
      ids.add(entry['id'] as String);
    }
  }
  return ids;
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

const Set<String> _coreFields = {
  'format',
  'id',
  'kind',
  'status',
  'parent',
  'history',
  'locks',
};

/// Builds the children that [production] drafts from [source] and the evidence
/// for them, for a new release and for repair alike.
///
/// [childIds] gets the kind and the number of the new records and returns one ID
/// for each. Any failure comes back as [error], located at the source. [drafted]
/// is the number of drafts, also after a failure that left it known.
({List<Item> children, Fields receipt, int? drafted, Diagnostic? error})
buildGeneratedChildren({
  required Workflow workflow,
  required DocumentCodec codec,
  required KindSpec sourceKind,
  required ChildProduction production,
  required Item source,
  required String sourceId,
  required ActorPair actor,
  required ActorPair? sourceAuthor,
  required String timestamp,
  required List<String> Function(KindSpec target, int count) childIds,
}) {
  var field = production.sourceField;
  int? current, drafted;
  var sealing = false;
  ({List<Item> children, Fields receipt, int? drafted, Diagnostic? error})
  refuse(Diagnostic error) =>
      (children: const [], receipt: const {}, drafted: drafted, error: error);

  try {
    final kind = workflow.resolveKind(
      production.targetKind,
      production.targetFormat,
    );
    if (kind == null) {
      throw FormatException(
        'The format policy generates "${production.targetKind}" records of format ${production.targetFormat}, which the workflow does not declare.',
      );
    }
    final derived = production.derive(
      freezeItemForModule(source),
      actor,
      codec,
    );
    // The module may keep its list, so read it once.
    final drafts = [...derived.drafts];
    if (derived.error == null || drafts.isNotEmpty) drafted = drafts.length;
    if (derived.error != null) return refuse(derived.error!);
    if (drafts.isEmpty) {
      throw FormatException(
        'Format "${sourceKind.formatId ?? sourceKind.name}" generated no records. Another section may take the place of the one that lists them.',
      );
    }
    final ids = childIds(kind, drafts.length);
    if (ids.length != drafts.length) {
      throw FormatException(
        'The format generated ${drafts.length} records for ${ids.length} IDs.',
      );
    }

    final children = <Item>[];
    final entries = <({String id, String digest})>[];
    for (final (i, retained) in drafts.indexed) {
      current = i + 1;
      // The module may keep its draft, so the record needs its own copy.
      final draft = freezeItemForModule(retained);
      for (final key in draft.fields.keys) {
        if (_coreFields.contains(key)) {
          throw FormatException('A generated record cannot set "$key".');
        }
      }
      // Diagnostics and locks follow the field order, so keep `parent` first.
      final parent = {'parent': sourceId};
      final child = (
        fields: <String, Object?>{
          'format': production.targetFormat,
          'id': ids[i],
          'kind': production.targetKind,
          'status': kind.initialStatus,
          for (final MapEntry(:key, :value) in draft.fields.entries) ...{
            if (key == 'depends') ...parent,
            key: value,
          },
          if (!draft.fields.containsKey('depends')) ...parent,
          'history': <Fields>[
            {
              'action': workflow.createAction,
              'to': kind.initialStatus,
              'person': actor.person,
              'agent': actor.agent,
              'channel': workflow.cliChannel,
              'at': timestamp,
            },
          ],
        },
        title: draft.title,
        sections: draft.sections,
      );
      children.add(child);
      entries.add((id: ids[i], digest: codec.sha256Hex(codec.encode(child))));
    }

    current = null;
    sealing = true;
    field = production.evidenceKey;
    final receipt = production.seal(
      sourceAuthor,
      timestamp,
      List.unmodifiable(entries),
    );
    return (
      children: children,
      // The history stores JSON, and the module may keep its value.
      receipt: freezeModuleValue(jsonDecode(jsonEncode(receipt))) as Fields,
      drafted: drafted,
      error: null,
    );
  } catch (error) {
    final known = error is SectionDiagnosticException && !sealing
        ? error.diagnostic
        : null;
    if (known != null && current == null) return refuse(known);
    final cause = error is FormatException ? error.message : '$error';
    return refuse(
      Diagnostic(
        // A generated record has an ID that is not stored yet.
        location: sourceId,
        field: known == null ? field : known.field,
        rule: known?.rule ?? 'record.format',
        reason: current == null ? cause : 'Generated record $current: $cause',
        repair:
            known?.repair ??
            'Fix the record or the workflow format, then retry.',
        extra: known?.extra ?? const {},
      ),
    );
  }
}

/// Drafts one [target] record for each bullet in the [rated] section of
/// [source]. A missing workflow setting or section is named in the diagnostic.
///
/// [limits] are those of the caller's own policy, not those of [codec]. If a
/// bullet or the target cannot be used, the drafts are empty records, one for
/// each bullet, because repair reports a wrong count first.
({Diagnostic? error, List<Item> drafts}) draftRatedChildren({
  required Item source,
  required ActorPair actor,
  required DocumentCodec codec,
  required KindSpec sourceKind,
  required SectionSpec rated,
  required ({int? min, int? max}) limits,
  required String targetKind,
  required int targetFormat,
}) {
  final workflow = codec.workflow;
  final sourceId = source.fields['id'] as String;
  Never refuse(String reason, String repair, {String? missing}) =>
      throw SectionDiagnosticException(
        Diagnostic(
          location: sourceId,
          field: rated.name,
          rule: 'record.format',
          reason: reason,
          repair: repair,
          extra: {if (missing != null) 'missing': missing},
        ),
      );
  T need<T extends Object>(T? value, KindSpec kind, String name) =>
      value ??
      refuse(
        'Format "${kind.formatId ?? kind.name}" cannot generate records without a usable "$name".',
        'Add "$name" to the format, then retry.',
        missing: name,
      );

  final profile = need(
    workflow.designProfileById(
      need(sourceKind.designProfile, sourceKind, 'designProfile'),
    ),
    sourceKind,
    'designProfile',
  );
  final triage = need(
    evaluateItemTriage(source, codec, limits: limits),
    sourceKind,
    'designBlocks',
  );
  final bullets = triage.ratedBullets;
  if (bullets.isEmpty) return (error: null, drafts: const []);

  try {
    final design = need(sourceKind.designSection, sourceKind, 'designBlocks');
    final target = workflow.resolveKind(targetKind, targetFormat)!;
    final checklist = need(
      target.triageChecklistSection,
      target,
      'triageChecklist',
    );
    final detail = need(target.designDetailSection, target, 'designDetail');
    final description = need(
      target.descriptionSection,
      target,
      'descriptionSection',
    );
    final ratingField = need(target.ratingField, target, 'ratingField');
    final criteria = sourceKind.sectionByRole('criteria');
    final triageBody = codec
        .parseDesignBlocks(source.sections[design.name]!)
        .firstWhere((block) => block.key == profile.triageBlock)
        .body;
    final detailBody = [
      for (final key in triage.requiredBlocks) '$key: $sourceId#$key',
    ].join('\n');
    final assignee =
        (source.fields['assignee'] as String?) ??
        (source.fields['owner'] as String?) ??
        actor.person;

    final drafts = <Item>[];
    for (final (i, bullet) in bullets.indexed) {
      if (bullet.scope.runes.length > workflow.summaryMaxScalarLength) {
        refuse(
          'Bullet ${i + 1} exceeds ${workflow.summaryMaxScalarLength} Unicode scalar values.',
          'Shorten the bullet, then retry.',
        );
      }
      drafts.add((
        fields: {
          workflow.summaryFieldName: bullet.scope,
          if (target.allowsAssignee) 'assignee': assignee,
          'depends': const <String>[],
          'design': [for (final key in triage.requiredBlocks) '$sourceId#$key'],
          ratingField: bullet.rating,
        },
        title: bullet.scope,
        sections: {
          for (final section in target.sections)
            section.name: section.name == checklist.name
                ? triageBody
                : section.name == detail.name
                ? detailBody
                : section.name == description
                ? bullet.scope
                : section.role == 'criteria'
                ? source.sections[need(criteria, sourceKind, 'criteria').name]!
                : section.defaultText ??
                      refuse(
                        'Section "${section.name}" of format "${target.formatId ?? target.name}" has no generation source or defaultText.',
                        'Give the section a defaultText, then retry.',
                        missing: section.name,
                      ),
        },
      ));
    }
    if (drafts.length != bullets.length) {
      refuse(
        'Section "${rated.name}" has ${bullets.length} bullets, but the format generated ${drafts.length} records.',
        'Restore the shipped format policy, then retry.',
      );
    }
    return (error: null, drafts: drafts);
  } catch (error) {
    return (
      error: error is SectionDiagnosticException
          ? error.diagnostic
          : Diagnostic(
              location: sourceId,
              field: rated.name,
              rule: 'record.format',
              reason: error is FormatException ? error.message : '$error',
              repair: 'Fix the record or the workflow format, then retry.',
            ),
      drafts: [
        for (final bullet in bullets)
          (fields: const {}, title: bullet.scope, sections: const {}),
      ],
    );
  }
}

/// The receipt for released children, in the order of [entries].
Fields sealReleaseReceipt(
  ActorPair? sourceAuthor,
  String timestamp,
  List<({String id, String digest})> entries,
) => {
  if (sourceAuthor != null)
    'sourceAuthor': <String, Object?>{
      'person': sourceAuthor.person,
      if (sourceAuthor.agent != null) 'agent': sourceAuthor.agent,
    },
  'at': timestamp,
  'children': <Fields>[
    for (final entry in entries) {'id': entry.id, 'digest': entry.digest},
  ],
};

/// How the shipped format policy reads the evidence of [sealReleaseReceipt].
const ChildReceipts releaseReceipts = (
  read: _readReleaseReceipt,
  validateParent: _validateReleasedParent,
  incomplete: _missingReleasedChildren,
  pendingKey: 'releasePending',
  pendingLabel: 'Release',
);

/// Reads the first map under the key, even an invalid one, so that a later
/// event cannot replace it.
ChildReceipt? _readReleaseReceipt(String id, List<ChildEvidence> events) {
  for (final event in events) {
    if (event.value case final Map<String, Object?> release) {
      return _parseReleaseReceipt(id, event, release);
    }
  }
  return null;
}

ChildReceipt _parseReleaseReceipt(
  String id,
  ChildEvidence event,
  Fields release,
) {
  final (:value, :person, :agent, at: eventAt) = event;
  final at = release['at'];
  final children = release['children'];
  final ids = children is! List
      ? null
      : [
          for (final entry in children)
            if (entry case {'id': final String childId}) childId,
        ];
  final entries = <({String id, String digest})>[];
  final diagnostics = <Diagnostic>[];
  void report(String rule, String reason) => diagnostics.add(
    Diagnostic(
      location: id,
      field: releaseReceiptKey,
      rule: rule,
      reason: reason,
      repair: 'Restore the unmodified sealed root from a trusted checkout before retrying.',
    ),
  );
  ChildReceipt result(ActorPair? actor) => (
    ids: ids,
    entries: entries,
    diagnostics: diagnostics,
    origin: actor == null
        ? null
        : (actor: actor, at: at as String, eventAt: eventAt),
  );

  if (person is! String ||
      person.isEmpty ||
      agent is! String? ||
      at is! String ||
      at.isEmpty ||
      children is! List) {
    report(
      'release.invalid_receipt',
      'Root "$id" has a malformed release receipt.',
    );
    return result(null);
  }
  final seen = <String>{};
  for (final entry in children) {
    if (entry case {'id': final String childId, 'digest': final String digest}
        when childId.isNotEmpty && digest.isNotEmpty) {
      if (seen.add(childId)) {
        entries.add((id: childId, digest: digest));
      } else {
        report(
          'release.duplicate_id',
          'Release receipt on "$id" lists duplicate generated child ID "$childId".',
        );
      }
    } else {
      report(
        'release.invalid_receipt',
        'Root "$id" has a malformed child entry in its release receipt.',
      );
      return result(null);
    }
  }
  return result(ActorPair(person, agent));
}

List<Diagnostic> _validateReleasedParent({
  required String id,
  required String kind,
  required String? status,
  required Set<String> childStatuses,
  required List<String> children,
  required List<String>? ids,
}) => [
  if (ids == null) ...[
    if (childStatuses.contains(status) || children.isNotEmpty)
      Diagnostic(
        location: id,
        field: 'history',
        rule: 'release.missing_receipt',
        reason:
            '"$kind" "$id" has released scope without a sealed release receipt in history.',
        repair: 'Restore the release event that generated the child tasks.',
      ),
  ] else
    for (final child in children)
      if (!ids.contains(child))
        Diagnostic(
          location: child,
          field: 'parent',
          rule: 'release.unexpected_child',
          reason:
              'Child "$child" under "$id" is not listed in the sealed release receipt.',
          repair: 'Remove manual children under a generated-task root.',
        ),
];

Diagnostic _missingReleasedChildren({
  required String id,
  required String kind,
  required String action,
  required List<String> missing,
}) => Diagnostic(
  location: id,
  field: 'status',
  rule: 'graph.missing_released_child',
  reason:
      '"$kind" "$id" is missing released child task(s): ${missing.join(', ')}.',
  repair:
      'Recover the missing released children before running "$action" on "$id".',
);

Diagnostic? _buildSourceDriftDiagnostic(
  GraphSnapshot graph,
  String rootId,
  ({ActorPair actor, String at, Object? eventAt}) origin,
) {
  final pinned =
      graph.replays[rootId]?.state.values
          .whereType<PinnedWorkflowSources>()
          .firstOrNull
          ?.pinnedWorkflowSources ??
      const [];
  if (pinned.isEmpty) return null;

  final loaded = graph.workflow.policySources;
  if (loaded.isEmpty) return null;

  var identical = pinned.length == loaded.length;
  if (identical) {
    for (var i = 0; i < pinned.length; i++) {
      if (pinned[i].name != loaded[i].name ||
          pinned[i].sha256 != loaded[i].sha256) {
        identical = false;
        break;
      }
    }
  }
  if (identical) return null;

  final pinnedByName = {for (final s in pinned) s.name: s.sha256};
  final loadedByName = {for (final s in loaded) s.name: s.sha256};
  final changes = <String>[];
  for (final s in loaded) {
    final prev = pinnedByName[s.name];
    if (prev == null) {
      changes.add('added ${s.name} (${s.sha256})');
    } else if (prev != s.sha256) {
      changes.add('changed ${s.name} ($prev -> ${s.sha256})');
    }
  }
  for (final s in pinned) {
    if (!loadedByName.containsKey(s.name)) {
      changes.add('missing ${s.name} (${s.sha256})');
    }
  }
  if (changes.isEmpty) {
    changes.add('reordered layers');
  }

  final pinnedList = pinned.map((s) => '${s.name}=${s.sha256}').join(', ');
  final loadedList = loaded.map((s) => '${s.name}=${s.sha256}').join(', ');
  final releaseAt = origin.eventAt;
  final actorDesc = _describeActor(origin.actor);

  return Diagnostic(
    location: rootId,
    field: 'release',
    rule: 'release.source_drift',
    reason:
        'Loaded workflow sources differ from submit-pinned sources for "$rootId" '
        '(released at $releaseAt by $actorDesc): ${changes.join('; ')}. '
        'Submit sources: [$pinnedList]. Loaded sources: [$loadedList].',
    repair:
        'Restore the workflow files, patches, and compatible Dandori build used at release ($releaseAt by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
  );
}

String _describeActor(ActorPair actor) => actor.agent == null
    ? actor.person
    : '${actor.person} (agent: ${actor.agent})';

/// Deterministically reconstructs only the missing generated children for
/// [rootId] from its sealed `release` receipt, verifying every reconstructed
/// digest against the receipt before returning.
({List<Item> missingChildren, List<Diagnostic> errors})
reconstructPendingRelease(
  GraphSnapshot graph,
  String rootId, {
  ChildIndex? index,
}) {
  final idx = index ?? indexChildClaims(graph);
  final entry = idx.byRoot[rootId];
  if (entry == null) {
    return (missingChildren: const <Item>[], errors: const <Diagnostic>[]);
  }
  if (entry.errors.isNotEmpty) {
    return (missingChildren: const <Item>[], errors: entry.errors);
  }
  if (entry.missing.isEmpty) {
    return (missingChildren: const <Item>[], errors: const <Diagnostic>[]);
  }

  final stored = graph.byId[rootId]!;
  final kindSpec = graph.kindOf(rootId);
  final origin = entry.origin!;
  final releaseAt = origin.at;
  final actorDesc = _describeActor(origin.actor);

  final production = graph.registry.childProductionFor(
    graph.workflow,
    kindSpec,
    stored.item.fields,
  );
  if (production == null) {
    final drift = _buildSourceDriftDiagnostic(graph, rootId, origin);
    return (
      missingChildren: const <Item>[],
      errors: [
        Diagnostic(
          location: rootId,
          field: 'release',
          rule: 'release.derivation_failed',
          reason:
              'Kind "${kindSpec.name}" on "$rootId" (released at $releaseAt by $actorDesc) has no generated child specification in the loaded workflow.',
          repair:
              'Restore the workflow files, patches, and compatible Dandori build used at release ($releaseAt by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
        ),
        if (drift != null) drift,
      ],
    );
  }

  final childIds = [for (final c in entry.entries) c.id];
  final expectedDigests = {for (final c in entry.entries) c.id: c.digest};
  final derived = buildGeneratedChildren(
    workflow: graph.workflow,
    codec: graph.codec,
    sourceKind: kindSpec,
    production: production,
    source: stored.item,
    sourceId: rootId,
    actor: origin.actor,
    sourceAuthor: graph.replays[rootId]?.createAuthor,
    timestamp: releaseAt,
    childIds: (_, _) => childIds,
  );
  if (derived.error != null) {
    final drift = _buildSourceDriftDiagnostic(graph, rootId, origin);
    final drafted = derived.drafted;
    final wrongCount = drafted != null && drafted != childIds.length;
    return (
      missingChildren: const <Item>[],
      errors: [
        Diagnostic(
          location: rootId,
          field: 'release',
          rule: wrongCount
              ? 'release.count_mismatch'
              : 'release.derivation_failed',
          reason: wrongCount
              ? 'Release receipt on "$rootId" (released at $releaseAt by $actorDesc) records ${childIds.length} children, but rated work has $drafted bullets.'
              : 'Failed to derive generated children for "$rootId" (released at $releaseAt by $actorDesc): ${derived.error!.reason}',
          repair:
              'Restore the workflow files, patches, and compatible Dandori build used at release ($releaseAt by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
        ),
        if (drift != null) drift,
      ],
    );
  }

  final toCreate = <Item>[];
  for (final child in derived.children) {
    final cid = child.fields['id'] as String;
    final String actualDigest;
    try {
      actualDigest = graph.codec.sha256Hex(graph.codec.encode(child));
    } catch (error) {
      final drift = _buildSourceDriftDiagnostic(graph, rootId, origin);
      return (
        missingChildren: const <Item>[],
        errors: [
          Diagnostic(
            location: rootId,
            field: 'release',
            rule: 'release.derivation_failed',
            reason:
                'Failed to encode derived child "$cid" for "$rootId" (released at $releaseAt by $actorDesc): $error',
            repair:
                'Restore the workflow files, patches, and compatible Dandori build used at release ($releaseAt by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
          ),
          if (drift != null) drift,
        ],
      );
    }
    if (actualDigest != expectedDigests[cid]) {
      final drift = _buildSourceDriftDiagnostic(graph, rootId, origin);
      return (
        missingChildren: const <Item>[],
        errors: [
          Diagnostic(
            location: rootId,
            field: 'release',
            rule: 'release.digest_mismatch',
            reason:
                'Reconstructed generated child "$cid" for "$rootId" (released at $releaseAt by $actorDesc) has digest "$actualDigest", expected "${expectedDigests[cid]}".',
            repair:
                'Restore the workflow files, patches, and compatible Dandori build used at release ($releaseAt by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
          ),
          if (drift != null) drift,
        ],
      );
    }
    if (!graph.byId.containsKey(cid)) {
      toCreate.add(child);
    }
  }
  return (missingChildren: toCreate, errors: const <Diagnostic>[]);
}

/// Legacy single-error wrapper for callers expecting one diagnostic.
({List<Item> missingChildren, Diagnostic? error}) reconstructMissingChildren(
  GraphSnapshot graph,
  String rootId,
) {
  final res = reconstructPendingRelease(graph, rootId);
  return (
    missingChildren: res.missingChildren,
    error: res.errors.isEmpty ? null : res.errors.first,
  );
}
