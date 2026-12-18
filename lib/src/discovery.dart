import '../dandori.dart';
import 'codec.dart';
import 'graph.dart';
import 'integrity.dart';

final RegExp _idPrefixPattern = RegExp(r'^(?:([a-z])-)?([0-9a-f]{8,32})$');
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

  final allIds = graph.byId.keys.toList()..sort();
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
          repair: 'Reference a plan ID that defines a Design section.',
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
          reason: 'Design block "$key" was not found in plan "$fullPlanId".',
          repair:
              'Inspect plan "$fullPlanId" to choose an existing design block key.',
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
}) {
  final rows = <Map<String, Object?>>[];
  for (final id in graph.orderedIds) {
    if (planId != null && !graph.isInPlanSubtree(id, planId)) continue;
    final item = graph.byId[id]!.item;
    final itemKind = item.fields['kind'] as String;
    final itemStatus = item.fields['status'] as String;
    if (kind != null && itemKind != kind) continue;
    if (status != null && itemStatus != status) continue;
    if (matchWords != null && matchWords.isNotEmpty) {
      final words = <String>{
        ...extractMatchWords(item.title),
        ...extractMatchWords(item.fields['summary'] as String),
      };
      if (!matchWords.every(words.contains)) continue;
    }
    rows.add({
      'id': id,
      'kind': itemKind,
      'status': itemStatus,
      'title': item.title,
      'parent': item.fields['parent'],
    });
  }
  return rows;
}

String renderListPlain(List<Map<String, Object?>> items) {
  final buffer = StringBuffer();
  for (final row in items) {
    buffer.writeln(
      '${row['id']}  ${row['kind']}  ${row['status']}  ${row['title']}',
    );
  }
  return buffer.toString();
}

bool isTaskReady(GraphSnapshot graph, String id) {
  final kindSpec = graph.kindOf(id);
  if (kindSpec.activeStatus == null) return false;
  if (graph.statusOf(id) != kindSpec.initialStatus) return false;

  final rootId = graph.rootPlanById[id];
  if (rootId == null) return false;
  final rootKind = graph.kindOf(rootId);
  if (!rootKind.canHaveChildrenIn.contains(graph.statusOf(rootId))) {
    return false;
  }

  for (final ancestorId in graph.ancestorsOf(id)) {
    final ancKind = graph.kindOf(ancestorId);
    final ancStatus = graph.statusOf(ancestorId);
    if (!ancKind.isLive(ancStatus)) return false;
    if (ancKind.blockedStatus != null && ancStatus == ancKind.blockedStatus) {
      return false;
    }
  }

  final deps = (graph.byId[id]!.item.fields['depends'] as List).cast<String>();
  for (final depId in deps) {
    final depKind = graph.kindOf(depId);
    if (graph.statusOf(depId) != depKind.doneStatus) {
      return false;
    }
  }
  return true;
}

Map<String, Object?> buildItemPayload(GraphSnapshot graph, String id) {
  final stored = graph.byId[id]!;
  final item = stored.item;
  final text = graph.codec.renderBody(item);
  final assignee = graph.effectiveAssigneeOf(id);

  final ancestors = [
    for (final ancId in graph.ancestorsOf(id))
      {
        'id': ancId,
        'kind': graph.byId[ancId]!.item.fields['kind'],
        'status': graph.byId[ancId]!.item.fields['status'],
        'title': graph.byId[ancId]!.item.title,
        'summary': graph.byId[ancId]!.item.fields['summary'],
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

  return {
    'id': id,
    'revision': stored.revision,
    'text': text,
    'context': context,
    'next': computeNextGuidance(graph, id),
  };
}

String computeNextGuidance(GraphSnapshot graph, String id) {
  final stored = graph.byId[id]!;
  final rev = stored.revision;
  final kindSpec = graph.kindOf(id);
  final status = graph.statusOf(id);
  final assignee = graph.effectiveAssigneeOf(id);
  final owner = graph.effectiveOwnerOf(id);

  if (kindSpec.isClosed(status)) {
    return 'Item is $status; no further action.';
  }

  if (kindSpec.isRoot) {
    if (kindSpec.transitions.containsKey('submit') &&
        kindSpec.transitions['submit']!.from.contains(status)) {
      return 'dandori submit $id --person $owner --revision $rev';
    }
    if (kindSpec.transitions.containsKey('pass') &&
        kindSpec.transitions['pass']!.from.contains(status)) {
      return 'dandori pass $id --person <reviewer> --revision $rev --review REVIEW';
    }
    if (kindSpec.transitions.containsKey('accept') &&
        kindSpec.transitions['accept']!.from.contains(status)) {
      return 'Owner $owner must confirm at a terminal: dandori accept $id --person $owner --revision $rev';
    }
  }

  if (kindSpec.blockedStatus != null && status == kindSpec.blockedStatus) {
    if (graph.hasBlockedAncestor(id)) {
      return 'Blocked under a blocked ancestor; resume the ancestor before resuming $id.';
    }
    return 'dandori resume $id --person $assignee --revision $rev';
  }

  if (kindSpec.activeStatus != null) {
    if (status == kindSpec.activeStatus) {
      if (graph.hasBlockedAncestor(id)) {
        return 'Blocked under a blocked ancestor; resume the ancestor before finishing $id.';
      }
      return 'dandori finish $id --person $assignee --revision $rev --reason EVIDENCE';
    }
    if (isTaskReady(graph, id)) {
      return 'dandori start $id --person $assignee --revision $rev';
    }
    if (graph.hasBlockedAncestor(id)) {
      return 'Waiting for a blocked ancestor to resume before starting $id.';
    }
    return 'Waiting for dependencies to finish before starting $id.';
  }

  // Live parent kind (accepted plan, open epic, open story).
  final children = graph.childrenByParent[id] ?? const <String>[];
  if (children.isEmpty) {
    return 'No children yet; create work under $id.';
  }
  final hasLiveChild = children.any(
    (c) => graph.kindOf(c).isLive(graph.statusOf(c)),
  );
  if (hasLiveChild) {
    return 'Work on live children under $id before finishing it.';
  }
  final hasDoneChild = children.any(
    (c) => graph.statusOf(c) == graph.kindOf(c).doneStatus,
  );
  final responsible = kindSpec.hasOwner ? owner : assignee;
  final finishCmd =
      'dandori finish $id --person $responsible --revision $rev --reason EVIDENCE';
  if (!hasDoneChild) {
    return 'All children were dropped; finish requires at least one done child ($finishCmd).';
  }
  if (graph.hasBlockedAncestor(id)) {
    return 'Blocked under a blocked ancestor; finish is unavailable until resume ($finishCmd).';
  }
  return finishCmd;
}

String renderItemPlain(Map<String, Object?> payload, GraphSnapshot graph) {
  final id = payload['id'] as String;
  final item = graph.byId[id]!.item;
  final context = payload['context'] as Map<String, Object?>;
  final buffer = StringBuffer();

  buffer.writeln('ID: $id');
  buffer.writeln('Kind: ${item.fields['kind']}');
  buffer.writeln('Status: ${item.fields['status']}');
  buffer.writeln('Assignee: ${context['assignee']}');
  buffer.writeln('Revision: ${payload['revision']}');

  final ancestors = (context['ancestors'] as List).cast<Map<String, Object?>>();
  if (ancestors.isNotEmpty) {
    buffer.writeln();
    buffer.writeln('Ancestors:');
    for (final anc in ancestors) {
      buffer.writeln(
        '- ${anc['id']} (${anc['kind']}, ${anc['status']}) ${anc['title']}: ${anc['summary']}',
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

  final children = (context['children'] as Map<String, Object?>);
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
    buffer.writeln('Design blocks:');
    for (final block in design) {
      buffer.writeln();
      buffer.writeln(block['address']);
      buffer.writeln(block['heading']);
      buffer.writeln();
      buffer.writeln(block['body']);
    }
  }

  final next = payload['next'] as String?;
  if (next != null) {
    buffer.writeln();
    buffer.writeln('Next: $next');
  }
  return buffer.toString();
}
