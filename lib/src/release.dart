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

/// Inspects [graph] for any root carrying a sealed `release` receipt whose
/// generated children are not all present in [graph]. Never mutates storage.
List<PendingRelease> inspectPendingReleases(GraphSnapshot graph) {
  final pending = <PendingRelease>[];
  for (final id in graph.orderedIds) {
    final stored = graph.byId[id]!;
    final kindSpec = graph.kindOf(id);
    if (kindSpec.generatedChildKind == null) continue;
    final found = findReleaseReceipt(stored.item);
    if (found == null) continue;
    final rawChildren = found.release['children'];
    if (rawChildren is! List) continue;
    final missing = <({String id, String digest})>[];
    for (final entry in rawChildren) {
      if (entry is Map<String, Object?> &&
          entry['id'] is String &&
          entry['digest'] is String) {
        final cid = entry['id'] as String;
        if (!graph.byId.containsKey(cid)) {
          missing.add((id: cid, digest: entry['digest'] as String));
        }
      }
    }
    if (missing.isNotEmpty) {
      pending.add((rootId: id, missing: missing));
    }
  }
  return pending;
}

/// Deterministically reconstructs only the missing generated children for
/// [rootId] from its sealed `release` receipt, verifying every reconstructed
/// digest against the receipt before returning.
({List<Item> missingChildren, Diagnostic? error}) reconstructMissingChildren(
  GraphSnapshot graph,
  String rootId,
) {
  final stored = graph.byId[rootId]!;
  final kindSpec = graph.kindOf(rootId);
  final found = findReleaseReceipt(stored.item);
  if (found == null) {
    return (missingChildren: const <Item>[], error: null);
  }
  final event = found.event;
  final release = found.release;
  final rawChildren = release['children'] as List;
  final childIds = <String>[
    for (final entry in rawChildren.cast<Fields>()) entry['id'] as String,
  ];
  final expectedDigests = <String, String>{
    for (final entry in rawChildren.cast<Fields>())
      entry['id'] as String: entry['digest'] as String,
  };
  final releasingActor = ActorPair(
    event['person'] as String,
    event['agent'] as String?,
  );
  final timestamp = release['at'] as String;
  final replay = graph.replays[rootId];
  final derived = deriveGeneratedChildren(
    workflow: graph.workflow,
    codec: graph.codec,
    rootKind: kindSpec,
    rootItem: stored.item,
    rootId: rootId,
    releasingActor: releasingActor,
    sourceAuthor: replay?.createAuthor,
    timestamp: timestamp,
    childIds: childIds,
  );

  final toCreate = <Item>[];
  for (final child in derived.children) {
    final cid = child.fields['id'] as String;
    final actualDigest = graph.codec.sha256Hex(graph.codec.encode(child));
    if (actualDigest != expectedDigests[cid]) {
      return (
        missingChildren: const <Item>[],
        error: Diagnostic(
          location: rootId,
          field: 'release',
          rule: 'release.digest_mismatch',
          reason:
              'Reconstructed generated child "$cid" digest "$actualDigest" does not match sealed release receipt "${expectedDigests[cid]}".',
          repair: 'Restore the unmodified root release receipt.',
        ),
      );
    }
    if (!graph.byId.containsKey(cid)) {
      toCreate.add(child);
    }
  }
  return (missingChildren: toCreate, error: null);
}
