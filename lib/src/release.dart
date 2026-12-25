/// Root-first generated child derivation, sealed release receipts, and
/// deterministic recovery for workflows that release tasks from a locked root.
library;

import 'dart:convert';

import 'codec.dart';
import 'core/checks.dart'
    show ChildProduction, freezeItemForModule, freezeModuleValue;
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
  var field = sourceKind.ratedWorkSection?.name ?? production.evidenceKey;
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

typedef PendingRelease = ({
  String rootId,
  List<({String id, String digest})> missing,
});

typedef IndexedReleaseRoot = ({
  String rootId,
  Fields event,
  Fields release,
  List<({String id, String digest})> entries,
  List<({String id, String digest})> missing,
  List<Diagnostic> errors,
});

typedef ReleaseIndex = ({
  Map<String, IndexedReleaseRoot> byRoot,
  Map<String, Set<String>> ownersByChildId,
  Set<String> reservedMissingIds,
});

/// Indexes all release receipts in [graph] once per view, checking receipt
/// shape, within-receipt and cross-receipt duplicate IDs, and parent ownership
/// of present children. Never mutates storage or runs derivation.
ReleaseIndex indexReleaseReceipts(GraphSnapshot graph) {
  final byRoot = <String, IndexedReleaseRoot>{};
  final ownersByChildId = <String, Set<String>>{};
  final errorsByRoot = <String, List<Diagnostic>>{};
  final entriesByRoot = <String, List<({String id, String digest})>>{};
  final missingByRoot = <String, List<({String id, String digest})>>{};
  final foundByRoot = <String, ({Fields event, Fields release})>{};

  for (final id in graph.orderedIds) {
    final stored = graph.byId[id]!;
    final found = findReleaseReceipt(stored.item);
    if (found == null) continue;
    foundByRoot[id] = found;
    final errors = <Diagnostic>[];
    final entries = <({String id, String digest})>[];
    final missing = <({String id, String digest})>[];
    errorsByRoot[id] = errors;
    entriesByRoot[id] = entries;
    missingByRoot[id] = missing;

    final event = found.event;
    final release = found.release;
    final person = event['person'];
    final agent = event['agent'];
    final at = release['at'];
    final rawChildren = release['children'];

    if (person is! String ||
        person.isEmpty ||
        (agent != null && agent is! String) ||
        at is! String ||
        at.isEmpty ||
        rawChildren is! List) {
      errors.add(
        Diagnostic(
          location: id,
          field: 'release',
          rule: 'release.invalid_receipt',
          reason: 'Root "$id" has a malformed release receipt.',
          repair: 'Restore the unmodified sealed root from a trusted checkout before retrying.',
        ),
      );
      continue;
    }

    var shapeInvalid = false;
    final seenInRoot = <String>{};
    for (final raw in rawChildren) {
      if (raw is! Map<String, Object?>) {
        shapeInvalid = true;
        break;
      }
      final cid = raw['id'];
      final digest = raw['digest'];
      if (cid is! String ||
          cid.isEmpty ||
          digest is! String ||
          digest.isEmpty) {
        shapeInvalid = true;
        break;
      }
      if (!seenInRoot.add(cid)) {
        errors.add(
          Diagnostic(
            location: id,
            field: 'release',
            rule: 'release.duplicate_id',
            reason:
                'Release receipt on "$id" lists duplicate generated child ID "$cid".',
            repair: 'Restore the unmodified sealed root from a trusted checkout before retrying.',
          ),
        );
        continue;
      }
      entries.add((id: cid, digest: digest));
      ownersByChildId.putIfAbsent(cid, () => <String>{}).add(id);
    }

    if (shapeInvalid) {
      errors.add(
        Diagnostic(
          location: id,
          field: 'release',
          rule: 'release.invalid_receipt',
          reason:
              'Root "$id" has a malformed child entry in its release receipt.',
          repair: 'Restore the unmodified sealed root from a trusted checkout before retrying.',
        ),
      );
      continue;
    }

    for (final entry in entries) {
      final existing = graph.byId[entry.id];
      if (existing != null) {
        final actualParent = existing.item.fields['parent'];
        if (actualParent != id) {
          errors.add(
            Diagnostic(
              location: id,
              field: 'release',
              rule: 'release.wrong_parent',
              reason:
                  'Release receipt on "$id" expects child "${entry.id}", but "${entry.id}" already exists under parent "$actualParent".',
              repair:
                  'Resolve the conflicting record "${entry.id}" without overwriting it, then retry.',
            ),
          );
        }
      } else {
        missing.add(entry);
      }
    }
  }

  for (final entry in ownersByChildId.entries) {
    if (entry.value.length > 1) {
      final owners = entry.value.toList()..sort();
      for (final ownerRoot in owners) {
        errorsByRoot[ownerRoot]!.add(
          Diagnostic(
            location: ownerRoot,
            field: 'release',
            rule: 'release.duplicate_id',
            reason:
                'Generated child ID "${entry.key}" is claimed by multiple release receipts: ${owners.join(', ')}.',
            repair: 'Resolve the conflicting release receipts before mutating these roots.',
          ),
        );
      }
    }
  }

  final reservedMissingIds = <String>{};
  for (final id in foundByRoot.keys) {
    final found = foundByRoot[id]!;
    final missing = missingByRoot[id]!;
    for (final m in missing) {
      reservedMissingIds.add(m.id);
    }
    byRoot[id] = (
      rootId: id,
      event: found.event,
      release: found.release,
      entries: entriesByRoot[id]!,
      missing: missing,
      errors: errorsByRoot[id]!,
    );
  }

  return (
    byRoot: byRoot,
    ownersByChildId: ownersByChildId,
    reservedMissingIds: reservedMissingIds,
  );
}

/// Inspects [graph] for any root carrying a sealed `release` receipt whose
/// generated children are not all present in [graph] (or whose receipt has
/// structural/ownership errors). Never mutates storage.
List<PendingRelease> inspectPendingReleases(GraphSnapshot graph) {
  final index = indexReleaseReceipts(graph);
  final pending = <PendingRelease>[];
  for (final id in graph.orderedIds) {
    final entry = index.byRoot[id];
    if (entry == null) continue;
    if (entry.missing.isNotEmpty || entry.errors.isNotEmpty) {
      pending.add((rootId: id, missing: entry.missing));
    }
  }
  return pending;
}

Diagnostic? _buildSourceDriftDiagnostic(
  GraphSnapshot graph,
  String rootId,
  Fields event,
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
  final releaseAt = event['at'];
  final releasePerson = event['person'];
  final releaseAgent = event['agent'];
  final actorDesc = releaseAgent != null
      ? '$releasePerson (agent: $releaseAgent)'
      : '$releasePerson';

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

/// Deterministically reconstructs only the missing generated children for
/// [rootId] from its sealed `release` receipt, verifying every reconstructed
/// digest against the receipt before returning.
({List<Item> missingChildren, List<Diagnostic> errors})
reconstructPendingRelease(
  GraphSnapshot graph,
  String rootId, {
  ReleaseIndex? index,
}) {
  final idx = index ?? indexReleaseReceipts(graph);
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
  final event = entry.event;
  final release = entry.release;
  final releaseAt = release['at'] as String;
  final releasePerson = event['person'] as String;
  final releaseAgent = event['agent'] as String?;
  final actorDesc = releaseAgent != null
      ? '$releasePerson (agent: $releaseAgent)'
      : releasePerson;

  final production = graph.registry.childProductionFor(
    graph.workflow,
    kindSpec,
    stored.item.fields,
  );
  if (production == null) {
    final drift = _buildSourceDriftDiagnostic(graph, rootId, event);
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
    actor: ActorPair(releasePerson, releaseAgent),
    sourceAuthor: graph.replays[rootId]?.createAuthor,
    timestamp: releaseAt,
    childIds: (_, _) => childIds,
  );
  if (derived.error != null) {
    final drift = _buildSourceDriftDiagnostic(graph, rootId, event);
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
      final drift = _buildSourceDriftDiagnostic(graph, rootId, event);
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
      final drift = _buildSourceDriftDiagnostic(graph, rootId, event);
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
