/// Root-first generated child derivation, sealed release receipts, and
/// deterministic recovery for workflows that release tasks from a locked root.
library;

import 'checks.dart';
import 'codec.dart';
import 'graph.dart';
import 'integrity.dart';
import 'review.dart';
import 'triage.dart';
import 'types.dart';
import 'workflow.dart';

const String releaseReceiptKey = 'release';

/// Gate check `belowAcceptanceMinimum`: passes when the submitted proposal's
/// effective risk rank is strictly below the pinned acceptanceMinimum rank.
Diagnostic? checkBelowAcceptanceMinimum(SnapshotCheckContext ctx) {
  final kindSpec = ctx.graph.kindOf(ctx.id);
  final policyState = proposalPolicyStateOf(ctx.graph, ctx.id);
  if (policyState == null || policyState.pinnedPolicy == null) {
    return Diagnostic(
      location: ctx.id,
      rule: 'proposal.policy_missing',
      reason: 'Item "${ctx.id}" has no pinned proposal policy.',
      repair: 'Submit the proposal before passing.',
    );
  }
  final minRank = policyState.pinnedPolicy!['acceptanceMinimumRank'] as int;
  if (policyState.maxRank < minRank) {
    return null;
  }
  return Diagnostic(
    location: ctx.id,
    rule: 'proposal.acceptance_required',
    reason:
        '"${kindSpec.name}" "${ctx.id}" risk "${policyState.maxLevel}" (rank ${policyState.maxRank}) reaches acceptanceMinimum "${policyState.pinnedPolicy!['acceptanceMinimum']}" (rank $minRank) and requires owner acceptance.',
    repair: 'Pass into owner acceptance and confirm as owner.',
  );
}

/// Prompt augmentation for owner acceptance of a rated proposal: displays the
/// effective risk, pinned acceptance minimum, and ordered workflow sources.
PromptAugmentResult augmentAcceptWithProposalPolicy(PromptAugmentContext ctx) {
  final policyState = proposalPolicyStateOf(ctx.graph, ctx.id);
  if (policyState == null || policyState.pinnedPolicy == null) {
    return (promptSection: null, extraResultData: const <String, Object?>{});
  }
  final ap = policyState.pinnedPolicy!;
  final buf = StringBuffer()
    ..writeln(
      'Proposal risk: ${policyState.maxLevel} (rank ${policyState.maxRank})',
    )
    ..writeln(
      'Pinned acceptance minimum: ${ap['acceptanceMinimum']} (rank ${ap['acceptanceMinimumRank']})',
    );
  final sources = (ap['sources'] as List?)?.whereType<Fields>().toList();
  if (sources != null && sources.isNotEmpty) {
    buf.writeln('Policy sources:');
    for (final s in sources) {
      buf.writeln('  - ${s['name']} (${s['sha256']})');
    }
  }
  return (
    promptSection: buf.toString(),
    extraResultData: <String, Object?>{'acceptancePolicy': ap},
  );
}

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

/// Deterministically derives generated child records and the sealed `release`
/// receipt from a locked root [rootItem], [releasingActor], [timestamp], and
/// pre-assigned [childIds] (one per bullet in the root's `ratedWorkSection`).
({List<Item> children, Fields receipt}) deriveGeneratedChildren({
  required Workflow workflow,
  required DocumentCodec codec,
  required KindSpec rootKind,
  required Item rootItem,
  required String rootId,
  required ActorPair releasingActor,
  required ActorPair? sourceAuthor,
  required String timestamp,
  required List<String> childIds,
}) {
  final childKindName = rootKind.generatedChildKind!;
  final childFormat = rootKind.generatedChildFormat!;
  final childKind = workflow.resolveKind(childKindName, childFormat)!;

  final triageEval = evaluateItemTriage(rootItem, codec)!;
  final bullets = triageEval.ratedBullets;
  if (childIds.length != bullets.length) {
    throw StateError(
      'Expected ${bullets.length} child IDs for "$rootId", got ${childIds.length}.',
    );
  }

  final designSection = rootKind.designSection!;
  final profile = workflow.designProfileById(rootKind.designProfile!)!;
  final designBlocks = codec.parseDesignBlocks(
    rootItem.sections[designSection.name]!,
  );
  final triageBlockBody = designBlocks
      .firstWhere((b) => b.key == profile.triageBlock)
      .body;

  final rootCriteriaSec = rootKind.sectionByRole('criteria');

  final childTriageSec = childKind.triageChecklistSection!;
  final childDetailSec = childKind.designDetailSection!;
  final childDescSec = childKind.descriptionSection!;
  final childRatingField = childKind.ratingField!;

  final designRefs = [
    for (final key in triageEval.requiredBlocks) '$rootId#$key',
  ];
  final designDetailBody = [
    for (final key in triageEval.requiredBlocks) '$key: $rootId#$key',
  ].join('\n');

  final effectiveAssignee =
      (rootItem.fields['assignee'] as String?) ??
      (rootItem.fields['owner'] as String?) ??
      releasingActor.person;

  final children = <Item>[];
  final receiptEntries = <Fields>[];

  for (var i = 0; i < bullets.length; i++) {
    final bullet = bullets[i];
    final childId = childIds[i];
    final sections = <String, String>{};
    for (final sec in childKind.sections) {
      if (sec.name == childTriageSec.name) {
        sections[sec.name] = triageBlockBody;
      } else if (sec.name == childDetailSec.name) {
        sections[sec.name] = designDetailBody;
      } else if (sec.name == childDescSec) {
        sections[sec.name] = bullet.scope;
      } else if (sec.role == 'criteria') {
        if (rootCriteriaSec == null) {
          throw StateError(
            'Root "${rootKind.name}" has no criteria section to populate generated child section "${sec.name}".',
          );
        }
        sections[sec.name] = rootItem.sections[rootCriteriaSec.name]!;
      } else if (sec.defaultText != null) {
        sections[sec.name] = sec.defaultText!;
      } else {
        throw StateError(
          'Generated child "${childKind.name}" section "${sec.name}" has no generation source or defaultText.',
        );
      }
    }

    final childItem = (
      fields: <String, Object?>{
        'format': childFormat,
        'id': childId,
        'kind': childKindName,
        'status': childKind.initialStatus,
        workflow.summaryFieldName: bullet.scope,
        if (childKind.allowsAssignee) 'assignee': effectiveAssignee,
        'parent': rootId,
        'depends': const <String>[],
        'design': designRefs,
        childRatingField: bullet.rating,
        'history': <Fields>[
          {
            'action': workflow.createAction,
            'to': childKind.initialStatus,
            'person': releasingActor.person,
            'agent': releasingActor.agent,
            'channel': workflow.cliChannel,
            'at': timestamp,
          },
        ],
      },
      title: bullet.scope,
      sections: sections,
    );

    final encoded = codec.encode(childItem);
    final childDigest = codec.sha256Hex(encoded);
    children.add(childItem);
    receiptEntries.add(<String, Object?>{'id': childId, 'digest': childDigest});
  }

  final receipt = <String, Object?>{
    if (sourceAuthor != null)
      'sourceAuthor': <String, Object?>{
        'person': sourceAuthor.person,
        if (sourceAuthor.agent != null) 'agent': sourceAuthor.agent,
      },
    'at': timestamp,
    'children': receiptEntries,
  };

  return (children: children, receipt: receipt);
}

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
  final policyState = proposalPolicyStateOf(graph, rootId);
  final rawPinned = policyState?.pinnedPolicy?['sources'];
  if (rawPinned is! List || rawPinned.isEmpty) return null;

  final pinned = <({String name, String sha256})>[];
  for (final raw in rawPinned) {
    if (raw is Map<String, Object?> &&
        raw['name'] is String &&
        raw['sha256'] is String) {
      pinned.add((
        name: raw['name'] as String,
        sha256: raw['sha256'] as String,
      ));
    }
  }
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

  if (kindSpec.generatedChildKind == null ||
      kindSpec.generatedChildFormat == null) {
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

  final triageEval = evaluateItemTriage(stored.item, graph.codec);
  if (triageEval == null) {
    final drift = _buildSourceDriftDiagnostic(graph, rootId, event);
    return (
      missingChildren: const <Item>[],
      errors: [
        Diagnostic(
          location: rootId,
          field: 'release',
          rule: 'release.derivation_failed',
          reason:
              'Could not evaluate rated work bullets on "$rootId" (released at $releaseAt by $actorDesc).',
          repair:
              'Restore the workflow files, patches, and compatible Dandori build used at release ($releaseAt by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
        ),
        if (drift != null) drift,
      ],
    );
  }

  if (entry.entries.length != triageEval.ratedBullets.length) {
    final drift = _buildSourceDriftDiagnostic(graph, rootId, event);
    return (
      missingChildren: const <Item>[],
      errors: [
        Diagnostic(
          location: rootId,
          field: 'release',
          rule: 'release.count_mismatch',
          reason:
              'Release receipt on "$rootId" (released at $releaseAt by $actorDesc) records ${entry.entries.length} children, but rated work has ${triageEval.ratedBullets.length} bullets.',
          repair:
              'Restore the workflow files, patches, and compatible Dandori build used at release ($releaseAt by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
        ),
        if (drift != null) drift,
      ],
    );
  }

  final childIds = [for (final c in entry.entries) c.id];
  final expectedDigests = {for (final c in entry.entries) c.id: c.digest};
  final releasingActor = ActorPair(releasePerson, releaseAgent);
  final replay = graph.replays[rootId];

  final ({List<Item> children, Fields receipt}) derived;
  try {
    derived = deriveGeneratedChildren(
      workflow: graph.workflow,
      codec: graph.codec,
      rootKind: kindSpec,
      rootItem: stored.item,
      rootId: rootId,
      releasingActor: releasingActor,
      sourceAuthor: replay?.createAuthor,
      timestamp: releaseAt,
      childIds: childIds,
    );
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
              'Failed to derive generated children for "$rootId" (released at $releaseAt by $actorDesc): $error',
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
