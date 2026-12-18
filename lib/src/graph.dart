import '../dandori.dart';
import 'codec.dart';
import 'integrity.dart';
import 'workflow.dart';

class GraphSnapshot {
  GraphSnapshot({
    required this.codec,
    required this.byId,
    required this.replays,
    required this.rootPlanById,
    required this.childrenByParent,
    required this.designBlocksByPlan,
    required this.orderedIds,
    required this.kindCounts,
    required this.diagnostics,
  });

  final DocumentCodec codec;
  final Map<String, Stored> byId;
  final Map<String, ReplayResult> replays;
  final Map<String, String> rootPlanById;
  final Map<String, List<String>> childrenByParent;
  final Map<String, Map<String, DesignBlock>> designBlocksByPlan;
  final List<String> orderedIds;
  final Map<String, int> kindCounts;
  final List<Diagnostic> diagnostics;

  Workflow get workflow => codec.workflow;

  bool get isValid => diagnostics.isEmpty;

  KindSpec kindOf(String id) {
    final kindName = byId[id]!.item.fields['kind'] as String;
    return workflow.kinds[kindName]!;
  }

  String statusOf(String id) => byId[id]!.item.fields['status'] as String;

  String? parentOf(String id) => byId[id]!.item.fields['parent'] as String?;

  String effectiveOwnerOf(String id) {
    final rootId = rootPlanById[id] ?? id;
    return byId[rootId]!.item.fields['owner'] as String;
  }

  String effectiveAssigneeOf(String id) {
    final item = byId[id]!.item;
    final kindSpec = kindOf(id);
    if (kindSpec.hasOwner) {
      return item.fields['owner'] as String;
    }
    final explicit = item.fields['assignee'] as String?;
    return explicit ?? effectiveOwnerOf(id);
  }

  /// Ancestors from root plan down to immediate parent (excluding [id]).
  List<String> ancestorsOf(String id) {
    final chain = <String>[];
    var current = parentOf(id);
    final seen = <String>{id};
    while (current != null && byId.containsKey(current) && seen.add(current)) {
      chain.add(current);
      current = parentOf(current);
    }
    return chain.reversed.toList();
  }

  /// Siblings sharing the same parent, sorted by full ID, excluding [id].
  List<String> siblingsOf(String id) {
    final parent = parentOf(id);
    if (parent == null) {
      return [
        for (final other in byId.keys)
          if (other != id && parentOf(other) == null) other,
      ]..sort();
    }
    final siblings = childrenByParent[parent] ?? const <String>[];
    return [
      for (final s in siblings)
        if (s != id) s,
    ];
  }

  Map<String, int> childCountsOf(String id) {
    final children = childrenByParent[id] ?? const <String>[];
    final counts = <String, int>{};
    for (final childId in children) {
      final status = statusOf(childId);
      counts[status] = (counts[status] ?? 0) + 1;
    }
    return counts;
  }

  bool hasBlockedAncestor(String id) {
    for (final ancestorId in ancestorsOf(id)) {
      final kindSpec = kindOf(ancestorId);
      if (kindSpec.blockedStatus != null &&
          statusOf(ancestorId) == kindSpec.blockedStatus) {
        return true;
      }
    }
    return false;
  }

  /// Shared child completion check used by both graph validation, finish, and
  /// next guidance. Returns null if [id] satisfies parent completion rules, or
  /// a [Diagnostic] explaining the unmet prerequisite.
  Diagnostic? checkParentChildrenComplete(String id) {
    final kindSpec = kindOf(id);
    if (kindSpec.allowedChildren.isEmpty) return null;
    final children = childrenByParent[id] ?? const <String>[];
    if (children.isEmpty) {
      return Diagnostic(
        location: id,
        field: 'status',
        rule: 'graph.no_done_child',
        reason:
            '"${kindSpec.name}" "$id" has no children; finish requires at least one done child.',
        repair: 'Create and finish at least one child under "$id", or drop it.',
      );
    }
    var doneCount = 0;
    for (final childId in children) {
      final childKind = kindOf(childId);
      final childStatus = statusOf(childId);
      if (childKind.isLive(childStatus)) {
        return Diagnostic(
          location: id,
          field: 'status',
          rule: 'graph.live_child',
          reason:
              '"${kindSpec.name}" "$id" still has live child "$childId" (status "$childStatus").',
          repair:
              'Finish or drop live child "$childId" before finishing "$id".',
        );
      }
      if (childStatus == childKind.doneStatus) {
        doneCount++;
      }
    }
    if (doneCount == 0) {
      return Diagnostic(
        location: id,
        field: 'status',
        rule: 'graph.no_done_child',
        reason:
            'Every child of "${kindSpec.name}" "$id" was dropped; finish requires at least one done child.',
        repair: 'Add and finish a child under "$id", or drop "$id".',
      );
    }
    return null;
  }

  /// Shared check ensuring [id] has no live children before dropping.
  Diagnostic? checkNoLiveChildren(String id) {
    final kindSpec = kindOf(id);
    if (kindSpec.allowedChildren.isEmpty) return null;
    for (final childId in childrenByParent[id] ?? const <String>[]) {
      final childKind = kindOf(childId);
      final childStatus = statusOf(childId);
      if (childKind.isLive(childStatus)) {
        return Diagnostic(
          location: id,
          field: 'status',
          rule: 'graph.live_child',
          reason:
              '"${kindSpec.name}" "$id" still has live child "$childId" (status "$childStatus").',
          repair: 'Finish or drop live child "$childId" before dropping "$id".',
        );
      }
    }
    return null;
  }

  /// Shared check ensuring all dependencies of [id] are done before starting.
  Diagnostic? checkAllDependenciesDone(String id) {
    final deps = (byId[id]!.item.fields['depends'] as List).cast<String>();
    for (final depId in deps) {
      final depKind = kindOf(depId);
      final depStatus = statusOf(depId);
      if (depStatus != depKind.doneStatus) {
        return Diagnostic(
          location: id,
          field: 'depends',
          rule: 'graph.unfinished_dependency',
          reason:
              'Item "$id" depends on "$depId" which is "$depStatus", not "${depKind.doneStatus}".',
          repair: 'Finish "$depId" before starting "$id".',
        );
      }
    }
    return null;
  }

  /// Shared check ensuring no live task depends on [id] before dropping.
  Diagnostic? checkNoLiveDependants(String id) {
    final sortedIds = byId.keys.toList()..sort();
    for (final otherId in sortedIds) {
      if (otherId == id) continue;
      final otherKind = kindOf(otherId);
      if (!otherKind.isLive(statusOf(otherId))) continue;
      final deps = (byId[otherId]!.item.fields['depends'] as List)
          .cast<String>();
      if (deps.contains(id)) {
        return Diagnostic(
          location: id,
          field: 'depends',
          rule: 'graph.live_dependant',
          reason: 'Live item "$otherId" still depends on "$id".',
          repair: 'Drop or finish "$otherId" before dropping "$id".',
        );
      }
    }
    return null;
  }

  bool isInPlanSubtree(String id, String planId) =>
      id == planId || rootPlanById[id] == planId;

  List<({String address, DesignBlock block})> inheritedDesignBlocksOf(
    String id,
  ) {
    final rootId = rootPlanById[id];
    if (rootId == null) return const [];
    final blocks = designBlocksByPlan[rootId];
    if (blocks == null) return const [];

    final seen = <String>{};
    final result = <({String address, DesignBlock block})>[];
    final order = [...ancestorsOf(id), id];
    for (final itemId in order) {
      final refs = (byId[itemId]!.item.fields['design'] as List).cast<String>();
      for (final ref in refs) {
        if (!seen.add(ref)) continue;
        final hash = ref.indexOf('#');
        if (hash <= 0) continue;
        final key = ref.substring(hash + 1);
        final block = blocks[key];
        if (block != null) {
          result.add((address: ref, block: block));
        }
      }
    }
    return result;
  }
}

GraphSnapshot analyzeGraph(Iterable<Stored> records, DocumentCodec codec) {
  final workflow = codec.workflow;
  final byId = <String, Stored>{};
  final replays = <String, ReplayResult>{};
  final rootPlanById = <String, String>{};
  final childrenByParent = <String, List<String>>{};
  final designBlocksByPlan = <String, Map<String, DesignBlock>>{};
  final kindCounts = <String, int>{
    for (final kind in workflow.kinds.keys) kind: 0,
  };
  final diagnostics = <Diagnostic>[];

  // Pass 1: collect records, detect duplicates and unimported draft edits.
  var index = 0;
  for (final stored in records) {
    index++;
    final rawId = stored.item.fields['id'];
    if (rawId is! String || rawId.isEmpty) {
      diagnostics.add(
        Diagnostic(
          location: 'record#$index',
          field: 'id',
          rule: 'record.id',
          reason: 'Record is missing a valid string ID.',
          repair: 'Restore the record with a valid dandori ID.',
        ),
      );
      continue;
    }
    if (byId.containsKey(rawId)) {
      diagnostics.add(
        Diagnostic(
          location: rawId,
          field: 'id',
          rule: 'graph.duplicate_id',
          reason: 'Duplicate record ID "$rawId" found in store.',
          repair: 'Remove the duplicate file so "$rawId" exists only once.',
        ),
      );
      continue;
    }
    byId[rawId] = stored;

    if (stored.changed.isNotEmpty) {
      diagnostics.add(
        Diagnostic(
          location: rawId,
          field: 'seal',
          rule: 'seal.unimported_edits',
          reason:
              'Record "$rawId" has unimported edits in sections: ${stored.changed.join(', ')}.',
          repair:
              'Run "dandori import $rawId --person <person> --reason <reason>" or restore the sealed revision.',
        ),
      );
    }
  }

  final sortedIds = byId.keys.toList()..sort();

  // Pass 2: validate individual record schema, shapes, history, locks,
  // and parse design blocks for root kinds.
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final replay = inspectRecordIntegrity(stored.item, codec);
    replays[id] = replay;
    diagnostics.addAll(replay.diagnostics);

    final kindName = stored.item.fields['kind'];
    if (kindName is String && workflow.kinds.containsKey(kindName)) {
      kindCounts[kindName] = (kindCounts[kindName] ?? 0) + 1;
      final kindSpec = workflow.kinds[kindName]!;
      final designSpec = kindSpec.designSection;
      if (designSpec != null) {
        final designBody = stored.item.sections[designSpec.name];
        if (designBody != null) {
          try {
            final blocks = codec.parseDesignBlocks(designBody);
            designBlocksByPlan[id] = {for (final b in blocks) b.key: b};
          } on FormatException {
            // Already reported by inspectRecordIntegrity.
          }
        }
      }
    }
  }

  // Pass 3: parent links, allowed child kinds, root plan ownership, acceptance,
  // and plan-owner-aware history validation for work items.
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final kindName = stored.item.fields['kind'];
    if (kindName is! String || !workflow.kinds.containsKey(kindName)) continue;
    final kindSpec = workflow.kinds[kindName]!;

    if (kindSpec.isRoot) {
      rootPlanById[id] = id;
      continue;
    }

    final immediateParent = stored.item.fields['parent'];
    if (immediateParent is! String) continue;

    final parentStored = byId[immediateParent];
    if (parentStored == null) {
      diagnostics.add(
        Diagnostic(
          location: id,
          field: 'parent',
          rule: 'graph.missing_parent',
          reason: 'Parent "$immediateParent" of "$id" does not exist.',
          repair: 'Restore parent "$immediateParent" or remove orphaned "$id".',
        ),
      );
      continue;
    }

    final parentKindName = parentStored.item.fields['kind'];
    if (parentKindName is String &&
        workflow.kinds.containsKey(parentKindName)) {
      final parentKind = workflow.kinds[parentKindName]!;
      if (!parentKind.allowedChildren.contains(kindSpec.name)) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'parent',
            rule: 'graph.parent_kind',
            reason:
                'A "${kindSpec.name}" ("$id") cannot belong to "$immediateParent" of kind "$parentKindName".',
            repair:
                'Place "$id" under a parent kind that allows "${kindSpec.name}" children.',
          ),
        );
      }
    }

    childrenByParent.putIfAbsent(immediateParent, () => <String>[]).add(id);

    // Walk up to root plan.
    var cursor = immediateParent;
    final visited = <String>{id};
    String? foundRoot;
    while (true) {
      if (!visited.add(cursor)) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'parent',
            rule: 'graph.parent_cycle',
            reason: 'Parent chain for "$id" contains a cycle at "$cursor".',
            repair: 'Fix the parent links so every chain ends at a plan.',
          ),
        );
        break;
      }
      final node = byId[cursor];
      if (node == null) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'parent',
            rule: 'graph.missing_parent',
            reason: 'Ancestor "$cursor" of "$id" does not exist.',
            repair: 'Restore missing ancestor "$cursor".',
          ),
        );
        break;
      }
      final nodeKindName = node.item.fields['kind'];
      if (nodeKindName is! String ||
          !workflow.kinds.containsKey(nodeKindName)) {
        break;
      }
      final nodeKind = workflow.kinds[nodeKindName]!;
      if (nodeKind.isRoot) {
        foundRoot = cursor;
        break;
      }
      final nextParent = node.item.fields['parent'];
      if (nextParent is! String) break;
      cursor = nextParent;
    }

    if (foundRoot != null) {
      rootPlanById[id] = foundRoot;
      final rootReplay = replays[foundRoot];
      if (rootReplay != null && !rootReplay.hasAcceptedEvent) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'parent',
            rule: 'graph.before_acceptance',
            reason:
                'Work item "$id" exists under plan "$foundRoot" before that plan was accepted.',
            repair:
                'Accept plan "$foundRoot" before creating child work, or remove premature item "$id".',
          ),
        );
      }

      final rootOwner = byId[foundRoot]!.item.fields['owner'];
      if (rootOwner is String && (replays[id]?.diagnostics.isEmpty ?? false)) {
        final withOwner = inspectRecordIntegrity(
          stored.item,
          codec,
          planOwner: rootOwner,
        );
        replays[id] = withOwner;
        diagnostics.addAll(withOwner.diagnostics);
      }
    }
  }

  for (final children in childrenByParent.values) {
    children.sort();
  }

  // Pass 4: dependencies, active dependency state, and cycle detection.
  final depAdjacency = <String, List<String>>{};
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final kindName = stored.item.fields['kind'];
    if (kindName is! String || !workflow.kinds.containsKey(kindName)) continue;
    final kindSpec = workflow.kinds[kindName]!;
    final status = stored.item.fields['status'];
    final rawDeps = stored.item.fields['depends'];
    if (rawDeps is! List) continue;

    final seenDeps = <String>{};
    final validDeps = <String>[];

    for (final dep in rawDeps) {
      if (dep is! String) continue;
      if (!seenDeps.add(dep)) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'depends',
            rule: 'graph.duplicate_dependency',
            reason: 'Item "$id" lists duplicate dependency "$dep".',
            repair: 'Remove duplicate dependency "$dep" from "$id".',
          ),
        );
        continue;
      }
      if (dep == id) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'depends',
            rule: 'graph.self_dependency',
            reason: 'Item "$id" cannot depend on itself.',
            repair: 'Remove "$id" from its own depends list.',
          ),
        );
        continue;
      }
      final target = byId[dep];
      if (target == null) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'depends',
            rule: 'graph.missing_dependency',
            reason: 'Item "$id" depends on missing item "$dep".',
            repair:
                'Restore "$dep" or remove the broken dependency from "$id".',
          ),
        );
        continue;
      }
      final targetKindName = target.item.fields['kind'];
      final targetKind = targetKindName is String
          ? workflow.kinds[targetKindName]
          : null;
      if (targetKind == null || !targetKind.allowsDepends) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'depends',
            rule: 'graph.dependency_kind',
            reason:
                'Item "$id" depends on "$dep" of kind "$targetKindName", which cannot be a dependency target.',
            repair: 'Depend only on tasks within the same plan.',
          ),
        );
        continue;
      }

      final myRoot = rootPlanById[id];
      final targetRoot = rootPlanById[dep];
      if (myRoot != null && targetRoot != null && myRoot != targetRoot) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'depends',
            rule: 'graph.foreign_dependency',
            reason:
                'Item "$id" in plan "$myRoot" depends on "$dep" in different plan "$targetRoot".',
            repair: 'Depend only on tasks belonging to plan "$myRoot".',
          ),
        );
        continue;
      }

      validDeps.add(dep);

      final targetStatus = target.item.fields['status'];
      if (kindSpec.activeStatus != null &&
          status == kindSpec.activeStatus &&
          targetStatus != targetKind.doneStatus) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'depends',
            rule: 'graph.active_unfinished_dependency',
            reason:
                'Active task "$id" depends on "$dep" which is "$targetStatus", not "${targetKind.doneStatus}".',
            repair:
                'Finish "$dep" before starting "$id", or restore "$id" to open.',
          ),
        );
      }

      if (status is String &&
          kindSpec.isLive(status) &&
          targetStatus == targetKind.droppedStatus) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'depends',
            rule: 'graph.dropped_dependency',
            reason: 'Live task "$id" depends on dropped task "$dep".',
            repair: 'Drop dependent task "$id" or restore dependency "$dep".',
          ),
        );
      }
    }

    if (validDeps.isNotEmpty) {
      depAdjacency[id] = validDeps;
    }
  }

  _detectDependencyCycles(sortedIds, depAdjacency, diagnostics);

  // Pass 5: design references.
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final rawRefs = stored.item.fields['design'];
    if (rawRefs is! List) continue;
    final myRoot = rootPlanById[id];
    final seenRefs = <String>{};

    for (final ref in rawRefs) {
      if (ref is! String) continue;
      if (!seenRefs.add(ref)) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'design',
            rule: 'graph.duplicate_design_ref',
            reason: 'Item "$id" lists duplicate design reference "$ref".',
            repair: 'Remove duplicate reference "$ref" from "$id".',
          ),
        );
        continue;
      }
      final hash = ref.indexOf('#');
      if (hash <= 0) continue;
      final refPlanId = ref.substring(0, hash);
      final key = ref.substring(hash + 1);
      if (myRoot != null && refPlanId != myRoot) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'design',
            rule: 'graph.foreign_design_ref',
            reason:
                'Item "$id" in plan "$myRoot" references foreign plan block "$ref".',
            repair: 'Reference only design blocks belonging to plan "$myRoot".',
          ),
        );
        continue;
      }
      final planBlocks = designBlocksByPlan[refPlanId];
      if (planBlocks == null || !planBlocks.containsKey(key)) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'design',
            rule: 'graph.missing_design_block',
            reason:
                'Design reference "$ref" on "$id" points to missing block "$key".',
            repair:
                'Update "$id" to reference an existing block key in plan "$refPlanId".',
          ),
        );
      }
    }
  }

  // Pass 6: parent child state checks.
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final kindName = stored.item.fields['kind'];
    if (kindName is! String || !workflow.kinds.containsKey(kindName)) continue;
    final kindSpec = workflow.kinds[kindName]!;
    if (kindSpec.allowedChildren.isEmpty) continue;

    final status = stored.item.fields['status'];
    if (status is! String) continue;
    final children = childrenByParent[id] ?? const <String>[];

    if (status == kindSpec.doneStatus) {
      var doneCount = 0;
      for (final childId in children) {
        final childStored = byId[childId]!;
        final childKindName = childStored.item.fields['kind'];
        final childStatus = childStored.item.fields['status'];
        if (childKindName is! String ||
            !workflow.kinds.containsKey(childKindName) ||
            childStatus is! String) {
          continue;
        }
        final childKind = workflow.kinds[childKindName]!;
        if (childKind.isLive(childStatus)) {
          diagnostics.add(
            Diagnostic(
              location: id,
              field: 'status',
              rule: 'graph.live_child',
              reason:
                  'Finished "$kindName" "$id" still has live child "$childId" (status "$childStatus").',
              repair:
                  'Finish or drop live child "$childId" before finishing "$id".',
            ),
          );
        } else if (childStatus == childKind.doneStatus) {
          doneCount++;
        }
      }
      if (doneCount == 0) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'status',
            rule: 'graph.no_done_child',
            reason:
                'Finished "$kindName" "$id" has no done child (requires at least one done child).',
            repair:
                'Add and complete at least one child before finishing "$id", or drop "$id".',
          ),
        );
      }
    } else if (status == kindSpec.droppedStatus) {
      for (final childId in children) {
        final childStored = byId[childId]!;
        final childKindName = childStored.item.fields['kind'];
        final childStatus = childStored.item.fields['status'];
        if (childKindName is! String ||
            !workflow.kinds.containsKey(childKindName) ||
            childStatus is! String) {
          continue;
        }
        final childKind = workflow.kinds[childKindName]!;
        if (childKind.isLive(childStatus)) {
          diagnostics.add(
            Diagnostic(
              location: id,
              field: 'status',
              rule: 'graph.live_child',
              reason:
                  'Dropped "$kindName" "$id" still has live child "$childId" (status "$childStatus").',
              repair:
                  'Drop or finish live child "$childId" before dropping "$id".',
            ),
          );
        }
      }
    }
  }

  // Canonical tree order: root plans sorted by ID, then DFS preorder sorted by full ID.
  final orderedIds = <String>[];
  final visitedTree = <String>{};

  void visit(String id) {
    if (!visitedTree.add(id)) return;
    orderedIds.add(id);
    for (final childId in childrenByParent[id] ?? const <String>[]) {
      visit(childId);
    }
  }

  final rootIds = <String>[
    for (final id in sortedIds)
      if (byId[id]!.item.fields['parent'] == null) id,
  ];
  for (final rootId in rootIds) {
    visit(rootId);
  }
  for (final id in sortedIds) {
    if (!visitedTree.contains(id)) {
      visit(id);
    }
  }

  return GraphSnapshot(
    codec: codec,
    byId: byId,
    replays: replays,
    rootPlanById: rootPlanById,
    childrenByParent: childrenByParent,
    designBlocksByPlan: designBlocksByPlan,
    orderedIds: List<String>.unmodifiable(orderedIds),
    kindCounts: kindCounts,
    diagnostics: List<Diagnostic>.unmodifiable(diagnostics),
  );
}

void _detectDependencyCycles(
  List<String> sortedIds,
  Map<String, List<String>> adjacency,
  List<Diagnostic> diagnostics,
) {
  // 0 = unvisited, 1 = visiting, 2 = done
  final color = <String, int>{};
  final reported = <String>{};

  void dfs(String node) {
    color[node] = 1;
    for (final dep in adjacency[node] ?? const <String>[]) {
      final state = color[dep] ?? 0;
      if (state == 1) {
        if (reported.add('$node->$dep')) {
          diagnostics.add(
            Diagnostic(
              location: node,
              field: 'depends',
              rule: 'graph.dependency_cycle',
              reason: 'Dependency cycle detected from "$node" to "$dep".',
              repair:
                  'Remove one dependency in the cycle involving "$node" and "$dep".',
            ),
          );
        }
      } else if (state == 0) {
        dfs(dep);
      }
    }
    color[node] = 2;
  }

  for (final id in sortedIds) {
    if ((color[id] ?? 0) == 0 && adjacency.containsKey(id)) {
      dfs(id);
    }
  }
}
