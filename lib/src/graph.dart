import 'core/checks.dart';
import 'codec.dart';
import 'discovery.dart' show waitsOn;
import 'integrity.dart';
import 'release.dart';
import 'types.dart';
import 'core/workflow.dart';

class GraphSnapshot {
  GraphSnapshot({
    required this.codec,
    required this.registry,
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
  final CheckRegistry registry;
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
    final fields = byId[id]!.item.fields;
    return workflow.resolveKindForItem(fields) ??
        workflow.kinds[fields['kind'] as String]!;
  }

  String statusOf(String id) => byId[id]!.item.fields['status'] as String;

  String? parentOf(String id) => byId[id]!.item.fields['parent'] as String?;

  /// The owner of the root record above [id], or null when it has none.
  String? effectiveOwnerOf(String id) {
    final rootId = rootPlanById[id] ?? id;
    return byId[rootId]!.item.fields['owner'] as String?;
  }

  String? effectiveAssigneeOf(String id) =>
      resolveEffectiveAssignee(byId[id]!.item.fields, effectiveOwnerOf(id));

  /// Whether [id] is assigned to somebody other than [person].
  bool isAssignedToOther(String id, String? person) {
    final assignee = effectiveAssigneeOf(id);
    return person != null && assignee != null && assignee != person;
  }

  /// Whether [transition] on [id] asks the root owner to approve a child.
  /// An approval purpose brings its own subject and owner rules.
  bool _rootOwnerApproves(String id, TransitionSpec transition) =>
      transition.approvals.isNotEmpty &&
      transition.approvalPurpose == null &&
      !kindOf(id).isRoot;

  /// The one person [role] accepts on [id], or null when it accepts others too
  /// or already means the root owner.
  String? _fixedPersonFor(String id, ActingRole role) =>
      switch (role.identity) {
        ActorIdentity.creatorPair => replays[id]?.createAuthor?.person,
        ActorIdentity.effectiveAssignee => effectiveAssigneeOf(id),
        ActorIdentity.any ||
        ActorIdentity.directPerson ||
        ActorIdentity.rootOwner ||
        ActorIdentity.creatorOrOwner => null,
      };

  /// The only person who may approve [transition] on [id] at a terminal, or
  /// null when its role alone decides.
  String? terminalApproverFor(String id, TransitionSpec transition) =>
      _rootOwnerApproves(id, transition) &&
          transition.approvals.any(_isTerminal)
      ? effectiveOwnerOf(id)
      : null;

  bool _isTerminal(ApprovalChannelSpec channel) =>
      channel.provider == workflow.terminalApprovalProvider;

  /// Whether the terminal of [transition] is closed to everyone its role
  /// accepts, because only somebody else may approve there.
  bool _terminalIsClosed(String id, TransitionSpec transition) {
    final approver = terminalApproverFor(id, transition);
    if (approver == null) return false;
    final person = _fixedPersonFor(id, transition.actor);
    return person != null && person != approver;
  }

  /// The channel a hint for [transition] on [id] has to name because its
  /// terminal is closed, or null when the default channel works.
  String? hintedChannelFor(String id, TransitionSpec transition) {
    if (!_terminalIsClosed(id, transition)) return null;
    for (final channel in transition.approvals) {
      if (!_isTerminal(channel)) return channel.id;
    }
    return null;
  }

  /// Whether a hint for [transition] on [id] quotes a name that is not one
  /// simple word. Every other hint prints names as they are.
  bool quotesNamesFor(String id, TransitionSpec transition) =>
      effectiveOwnerOf(id) == null || _rootOwnerApproves(id, transition);

  /// The creator of [id] when a hint for [transition] has to name exactly that
  /// person and agent, otherwise null.
  ActorPair? exactCreatorFor(String id, TransitionSpec transition) {
    final exact = switch (transition.actor.identity) {
      ActorIdentity.creatorPair => quotesNamesFor(id, transition),
      ActorIdentity.creatorOrOwner => effectiveOwnerOf(id) == null,
      _ => false,
    };
    return exact ? replays[id]?.createAuthor : null;
  }

  /// Why nobody can run [transition] on [id], or null when somebody can.
  Diagnostic? refusalForEveryone(String id, TransitionSpec transition) {
    // A record has no assignee only under a root without an owner, where an
    // assignee does not help a step with approvals.
    final unassigned =
        transition.actor.identity == ActorIdentity.effectiveAssignee &&
        transition.approvals.isEmpty &&
        effectiveAssigneeOf(id) == null;
    final missing = unassigned
        ? 'the record has no effective ${transition.actor.label}'
        : effectiveOwnerOf(id) == null &&
              (transition.actor.identity == ActorIdentity.rootOwner ||
                  transition.approvals.isNotEmpty)
        ? 'the root record has no owner'
        : null;
    if (missing != null) {
      return Diagnostic(
        location: id,
        field: 'person',
        rule: 'states.actor',
        reason: 'Nobody can run "${transition.action}" on "$id": $missing.',
        repair: unassigned
            ? 'Use a record created with an assignee, if its kind allows one, or give the step a role that works without an owner.'
            : 'Change the workflow so that the root has an owner or the step needs none.',
      );
    }
    if (_terminalIsClosed(id, transition) &&
        hintedChannelFor(id, transition) == null) {
      return Diagnostic(
        location: id,
        field: 'person',
        rule: 'states.actor',
        reason:
            'Nobody can run "${transition.action}" on "$id": only the root owner "${effectiveOwnerOf(id)}" may approve it at a terminal, but its ${transition.actor.label} is "${_fixedPersonFor(id, transition.actor)}".',
        repair: 'Give the step an external approval channel or another role.',
      );
    }
    return null;
  }

  /// The [steps] on [id] that somebody can run, or only the first when there
  /// are none. If nobody can run the first, those from the current status win,
  /// and one that waits for a check or gate comes after the others.
  List<TransitionSpec> runnable(String id, List<TransitionSpec> steps) {
    final usable = [
      for (final t in steps)
        if (refusalForEveryone(id, t) == null) t,
    ];
    if (usable.firstOrNull == steps.firstOrNull) return usable;
    final here = usable.where((t) => t.from.contains(statusOf(id)));
    if (here.isNotEmpty) {
      return [
        for (final last in [false, true])
          ...here.where((t) => waitsOn(this, id, t) == last),
      ];
    }
    return usable.isEmpty || steps.first.from.contains(statusOf(id))
        ? [steps.first]
        : usable;
  }

  /// The step that makes [id] active, if its kind has one.
  TransitionSpec? activationOf(String id) {
    final kind = kindOf(id);
    return runnable(id, [
      for (final t in kind.transitions.values)
        if (t.targetStatuses.contains(kind.activeStatus)) t,
    ]).firstOrNull;
  }

  /// Ancestors from root down to immediate parent (excluding [id]).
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

  bool isInPlanSubtree(String id, String planId) =>
      id == planId || rootPlanById[id] == planId;

  /// Diagnostics attached directly to [id].
  List<Diagnostic> diagnosticsFor(String id) => [
    for (final d in diagnostics)
      if (d.location == id) d,
  ];

  /// Diagnostics affecting [id]: those on [id], any ancestor, or its root plan.
  List<Diagnostic> diagnosticsAffecting(String id) =>
      affecting(id, diagnostics);

  /// Those of [found] on [id], any ancestor, or its root plan.
  List<Diagnostic> affecting(String id, List<Diagnostic> found) {
    final relevant = <String>{
      id,
      ...ancestorsOf(id),
      if (rootPlanById[id] != null) rootPlanById[id]!,
    };
    return [
      for (final d in found)
        if (relevant.contains(d.location)) d,
    ];
  }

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

GraphSnapshot analyzeGraph(
  Iterable<Stored> records,
  DocumentCodec codec, {
  CheckRegistry? registry,
  List<Diagnostic> extraDiagnostics = const [],
}) {
  final effectiveRegistry = resolveRegistryForCodec(codec, registry);
  final workflow = codec.workflow;
  effectiveRegistry.validateWorkflow(workflow);

  final byId = <String, Stored>{};
  final replays = <String, ReplayResult>{};
  final rootPlanById = <String, String>{};
  final childrenByParent = <String, List<String>>{};
  final designBlocksByPlan = <String, Map<String, DesignBlock>>{};
  final kindCounts = <String, int>{
    for (final kind in workflow.kinds.keys) kind: 0,
  };
  final diagnostics = <Diagnostic>[...extraDiagnostics];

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
              'Run "dandori ${workflow.importAction} $rawId --person <person> --reason <reason>" or restore the sealed revision.',
        ),
      );
    }
  }

  final sortedIds = byId.keys.toList()..sort();

  // Pass 2: validate individual record schema, shapes, history, locks,
  // and parse design blocks for kinds with a Design section.
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final replay = inspectRecordIntegrity(
      stored.item,
      codec,
      registry: effectiveRegistry,
    );
    replays[id] = replay;
    diagnostics.addAll(replay.diagnostics);

    final kindName = stored.item.fields['kind'];
    if (kindName is String && workflow.kinds.containsKey(kindName)) {
      kindCounts[kindName] = (kindCounts[kindName] ?? 0) + 1;
      final kindSpec =
          workflow.resolveKindForItem(stored.item.fields) ??
          workflow.kinds[kindName]!;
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

  // Pass 3: parent links, allowed child kinds, root ownership, child grant,
  // and owner-aware history validation for child items.
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final kindName = stored.item.fields['kind'];
    if (kindName is! String || !workflow.kinds.containsKey(kindName)) continue;
    final kindSpec =
        workflow.resolveKindForItem(stored.item.fields) ??
        workflow.kinds[kindName]!;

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

    // Walk up to root item.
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
            repair: 'Fix the parent links so every chain ends at a root item.',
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
      if (rootReplay != null && !rootReplay.hasGrantedChildren) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'parent',
            rule: 'graph.before_acceptance',
            reason:
                'Child "$id" exists under "$foundRoot" before child creation was authorized.',
            repair:
                'Authorize "$foundRoot" before creating children, or remove premature item "$id".',
          ),
        );
      }

      final root = byId[foundRoot]!.item.fields;
      final rootOwner = root['owner'];
      // A root that lacks a required owner already has its own diagnostic.
      final settled =
          rootOwner is String ||
          !(workflow.resolveKindForItem(root)?.hasOwner ?? true);
      if (settled && (replays[id]?.diagnostics.isEmpty ?? false)) {
        final withOwner = inspectRecordIntegrity(
          stored.item,
          codec,
          planOwner: rootOwner is String ? rootOwner : null,
          rootLoaded: true,
          registry: effectiveRegistry,
        );
        replays[id] = withOwner;
        diagnostics.addAll(withOwner.diagnostics);
      }
    }
  }

  for (final children in childrenByParent.values) {
    children.sort();
  }

  // Pass 4: structural dependency link checks and cycle detection.
  final depAdjacency = <String, List<String>>{};
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final kindName = stored.item.fields['kind'];
    if (kindName is! String || !workflow.kinds.containsKey(kindName)) continue;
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
      if (targetKind == null || !targetKind.allowsDependencyTarget) {
        diagnostics.add(
          Diagnostic(
            location: id,
            field: 'depends',
            rule: 'graph.dependency_kind',
            reason:
                'Item "$id" depends on "$dep" of kind "$targetKindName", which cannot be a dependency target.',
            repair: 'Depend only on allowed dependency target kinds in the same root.',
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
                'Item "$id" in "$myRoot" depends on "$dep" in different root "$targetRoot".',
            repair: 'Depend only on items belonging to "$myRoot".',
          ),
        );
        continue;
      }

      validDeps.add(dep);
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
            reason: 'Item "$id" in "$myRoot" references foreign block "$ref".',
            repair: 'Reference only design blocks belonging to "$myRoot".',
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
                'Update "$id" to reference an existing block key in "$refPlanId".',
          ),
        );
      }
    }
  }

  // Check the parents that generate children and sort those children in the
  // recorded order.
  final unreadable = {
    for (final d in unreadableReceipts(diagnostics)) d.location,
  };
  for (final id in sortedIds) {
    // Replay already reported this one.
    if (unreadable.contains(id)) continue;
    final item = byId[id]!.item;
    final kindSpec = _storedKind(workflow, item);
    if (kindSpec == null) continue;
    final ({ChildProduction production, ChildReceipt? receipt})? bound;
    try {
      bound = readChildReceipt(effectiveRegistry, workflow, kindSpec, item);
    } on ChildReceiptFailure catch (failure) {
      unreadable.add(id);
      diagnostics.add(failure.diagnostic);
      continue;
    }
    if (bound == null) continue;
    final ids = bound.receipt?.ids;
    final children = childrenByParent[id];
    final status = item.fields['status'];
    diagnostics.addAll(
      bound.production.receipts.validateParent(
        id: id,
        kind: kindSpec.name,
        status: status is String ? status : null,
        childStatuses: Set.unmodifiable(kindSpec.canHaveChildrenIn),
        children: List.unmodifiable(children ?? const []),
        ids: ids,
      ),
    );
    if (ids == null || children == null) continue;
    final positions = {for (final (i, childId) in ids.indexed) childId: i};
    children.sort((a, b) {
      final ia = positions[a];
      final ib = positions[b];
      if (ia != null && ib != null) return ia.compareTo(ib);
      if (ia != null) return -1;
      if (ib != null) return 1;
      return a.compareTo(b);
    });
  }

  // Canonical tree order: roots sorted by ID, then DFS preorder sorted by full ID
  // (or the recorded order for generated children).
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

  // Construct provisional snapshot so Pass 6 runs the exact registered
  // stateInvariant checks of the workflow transitions that produce each item's
  // current status.
  final provisional = GraphSnapshot(
    codec: codec,
    registry: effectiveRegistry,
    byId: byId,
    replays: replays,
    rootPlanById: rootPlanById,
    childrenByParent: childrenByParent,
    designBlocksByPlan: designBlocksByPlan,
    orderedIds: List<String>.unmodifiable(orderedIds),
    kindCounts: kindCounts,
    diagnostics: const [],
  );

  // Pass 6: run each whole-graph check that a transition of any format version
  // names, once and in the order they are first named. Then run registered
  // state-invariant checks for every transition whose target status matches the
  // item's current status.
  final boundChecks = <RegisteredCheck>{
    for (final kindSpec in workflow.allKindSpecs)
      for (final transition in kindSpec.effectiveTransitions)
        for (final checkName in transition.checks)
          effectiveRegistry.lookup(checkName),
  };
  for (final check in boundChecks) {
    final graphInvariant = check.graphInvariant;
    if (graphInvariant != null) diagnostics.addAll(graphInvariant(provisional));
  }
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final kindName = stored.item.fields['kind'];
    final status = stored.item.fields['status'];
    if (kindName is! String ||
        !workflow.kinds.containsKey(kindName) ||
        status is! String) {
      continue;
    }
    final kindSpec =
        workflow.resolveKindForItem(stored.item.fields) ??
        workflow.kinds[kindName]!;
    final ranChecks = <String>{};
    for (final transition in kindSpec.effectiveTransitions) {
      final matchesTarget = transition.edges.isNotEmpty
          ? transition.edges.any((e) => e.toStatus == status)
          : transition.to == status;
      if (!matchesTarget) continue;
      final candidateChecks = <String>[...transition.checks];
      if (transition.edges.isNotEmpty) {
        final matchingEdges = [
          for (final e in transition.edges)
            if (e.toStatus == status) e,
        ];
        if (matchingEdges.length == 1) {
          for (final gateId in matchingEdges.single.gates) {
            final gate = workflow.gates[gateId];
            if (gate == null) continue;
            for (final checkRef in gate.checks) {
              if (!checkRef.negated &&
                  effectiveRegistry.contains(checkRef.name)) {
                candidateChecks.add(checkRef.name);
              }
            }
          }
        }
      }
      for (final checkName in candidateChecks) {
        if (!ranChecks.add(checkName)) continue;
        final reg = effectiveRegistry.lookup(checkName);
        if (reg.stateInvariant && reg.snapshot != null) {
          Diagnostic? diag;
          try {
            diag = reg.snapshot!(
              SnapshotCheckContext(
                graph: provisional,
                id: id,
                action: transition.action,
              ),
            );
          } on ModuleCheckFailure catch (failure) {
            // Replay or the check of generated children may have reported it.
            if (failure is! ChildReceiptFailure || unreadable.add(id)) {
              diag = failure.diagnostic;
            }
          }
          if (diag != null) {
            diagnostics.add(diag);
          }
        }
      }
    }
  }

  return GraphSnapshot(
    codec: codec,
    registry: effectiveRegistry,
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

/// The kind that a stored [item] resolves to, or null when it is unknown.
KindSpec? _storedKind(Workflow workflow, Item item) =>
    workflow.resolveKindForItem(item.fields) ??
    workflow.kinds[item.fields['kind']];

/// What the evidence of one parent claims, and what is wrong with it.
typedef IndexedParent = ({
  String rootId,
  String evidenceKey,
  String pendingKey,
  String pendingLabel,
  List<({String id, String digest})> entries,
  List<({String id, String digest})> missing,
  List<Diagnostic> errors,
  ({ActorPair actor, String at, Object? eventAt})? origin,
});

typedef ChildIndex = ({
  Map<String, IndexedParent> byRoot,
  Map<String, Set<String>> ownersByChildId,
  Set<String> reservedMissingIds,

  /// One for each parent whose evidence the module could not read, here or
  /// while the graph was built. Such a parent has no entry in [byRoot], but it
  /// may own any ID.
  List<Diagnostic> failures,
});

/// Indexes the children that the parents in [graph] promise, in graph order.
///
/// Call it once for each view. It adds the IDs that another parent holds or
/// also claims to the errors of the receipt.
ChildIndex indexChildClaims(GraphSnapshot graph) {
  final byRoot = <String, IndexedParent>{};
  final ownersByChildId = <String, Set<String>>{};
  final reservedMissingIds = <String>{};
  final failures = unreadableReceipts(graph.diagnostics);
  final unreadable = {for (final f in failures) f.location};

  for (final id in graph.orderedIds) {
    if (unreadable.contains(id)) continue;
    final item = graph.byId[id]!.item;
    final kind = _storedKind(graph.workflow, item);
    if (kind == null) continue;
    final ({ChildProduction production, ChildReceipt? receipt})? bound;
    try {
      bound = readChildReceipt(graph.registry, graph.workflow, kind, item);
    } on ChildReceiptFailure catch (failure) {
      failures.add(failure.diagnostic);
      continue;
    }
    if (bound == null) continue;
    final receipt = bound.receipt;
    if (receipt == null) continue;
    final key = bound.production.evidenceKey;
    final errors = [...receipt.diagnostics];
    final missing = <({String id, String digest})>[];
    for (final entry in receipt.entries) {
      ownersByChildId.putIfAbsent(entry.id, () => {}).add(id);
      // An incomplete list proves its owners, but not what is missing.
      if (receipt.origin == null) continue;
      final existing = graph.byId[entry.id];
      if (existing == null) {
        missing.add(entry);
        reservedMissingIds.add(entry.id);
      } else if (existing.item.fields['parent'] case final parent
          when parent != id) {
        errors.add(
          Diagnostic(
            location: id,
            field: key,
            rule: '$key.wrong_parent',
            reason:
                'Release receipt on "$id" expects child "${entry.id}", but "${entry.id}" already exists under parent "$parent".',
            repair:
                'Resolve the conflicting record "${entry.id}" without overwriting it, then retry.',
          ),
        );
      }
    }
    byRoot[id] = (
      rootId: id,
      evidenceKey: key,
      pendingKey: bound.production.receipts.pendingKey,
      pendingLabel: bound.production.receipts.pendingLabel,
      entries: receipt.entries,
      missing: missing,
      errors: errors,
      origin: receipt.origin,
    );
  }

  for (final MapEntry(key: childId, value: ids) in ownersByChildId.entries) {
    if (ids.length < 2) continue;
    final owners = ids.toList()..sort();
    for (final owner in owners) {
      final IndexedParent(:evidenceKey, :errors) = byRoot[owner]!;
      errors.add(
        Diagnostic(
          location: owner,
          field: evidenceKey,
          rule: '$evidenceKey.duplicate_id',
          reason:
              'Generated child ID "$childId" is claimed by multiple release receipts: ${owners.join(', ')}.',
          repair: 'Resolve the conflicting release receipts before mutating these roots.',
        ),
      );
    }
  }

  return (
    byRoot: byRoot,
    ownersByChildId: ownersByChildId,
    reservedMissingIds: reservedMissingIds,
    failures: failures,
  );
}

/// The parents in [index] that still miss children or whose receipt has errors,
/// in graph order.
List<IndexedParent> pendingParents(ChildIndex index) => [
  for (final parent in index.byRoot.values)
    if (parent.missing.isNotEmpty || parent.errors.isNotEmpty) parent,
];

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
