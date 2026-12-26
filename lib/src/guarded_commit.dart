import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'core/checks.dart';
import 'codec.dart';
import 'core/configuration_types.dart' show ConfiguredWorkflow, WorkflowSource;
import 'discovery.dart';
import 'engine.dart' show DandoriEngine;
import 'graph.dart';
import 'integrity.dart';
import 'store.dart';
import 'types.dart';
import 'core/workflow.dart';
import 'workflow_loader.dart' show ConfiguredWorkflowRunner;

typedef SnapshotFingerprintEntry = ({
  String id,
  String revision,
  List<String> changed,
});

enum GuardedMode { createRoot, standard, importRecord }

/// Read-only [Store] adapter passed to command dispatch so no writable
/// [Snapshot] can reach non-guard code, even in production.
class ReadOnlyStore implements Store {
  const ReadOnlyStore(this._inner);

  final Store _inner;

  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) =>
      _inner.locked((snapshot) {
        final wrapped = snapshot is DiagnosticSnapshot
            ? _ReadOnlyDiagnosticSnapshot(snapshot)
            : _ReadOnlySnapshot(snapshot);
        return use(wrapped);
      });
}

class _ReadOnlySnapshot implements Snapshot {
  const _ReadOnlySnapshot(this._inner);

  final Snapshot _inner;

  @override
  Stored? get(String id) => _inner.get(id);

  @override
  Iterable<Stored> list() => _inner.list();

  @override
  Future<Stored> create(Item item) async =>
      throw StateError('Read-only dispatch store cannot create records.');

  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async =>
      throw StateError('Read-only dispatch store cannot replace records.');
}

class _ReadOnlyDiagnosticSnapshot extends _ReadOnlySnapshot
    implements DiagnosticSnapshot, IndexReadSnapshot {
  const _ReadOnlyDiagnosticSnapshot(DiagnosticSnapshot super.inner);

  DiagnosticSnapshot get _diag => _inner as DiagnosticSnapshot;

  @override
  bool get storeExists => _diag.storeExists;

  @override
  String get storeRoot => _diag.storeRoot;

  @override
  List<Diagnostic> get storeDiagnostics => _diag.storeDiagnostics;

  @override
  List<Diagnostic> checkIndexOwnership() {
    final inner = _inner;
    return inner is IndexReadSnapshot
        ? inner.checkIndexOwnership()
        : const <Diagnostic>[];
  }

  @override
  ({List<Diagnostic> errors, List<Diagnostic> warnings}) inspectIndexFreshness(
    GraphSnapshot graph,
  ) {
    final inner = _inner;
    return inner is IndexReadSnapshot
        ? inner.inspectIndexFreshness(graph)
        : (errors: const <Diagnostic>[], warnings: const <Diagnostic>[]);
  }
}

class GuardedView {
  const GuardedView({
    required this.graph,
    required this.records,
    required this.childIndex,
    required this.blockedRoots,
    required this.isolatedEditedPendingRoots,
    required this.warnings,
  });

  final GraphSnapshot graph;
  final List<Stored> records;
  final ChildIndex childIndex;
  final Map<String, List<Diagnostic>> blockedRoots;
  final Set<String> isolatedEditedPendingRoots;
  final List<Fields> warnings;

  Set<String> get reservedIds => {
    ...graph.byId.keys,
    ...childIndex.reservedMissingIds,
  };

  /// Returns the repair diagnostics blocking mutations of [id] (as a blocked
  /// root, an existing child of a blocked root, or a reserved missing ID owned
  /// by a blocked root), or null when [id] is not affected.
  List<Diagnostic>? blockedDiagnosticsFor(String id) {
    final direct = blockedRoots[id];
    if (direct != null && direct.isNotEmpty) return direct;

    final stored = graph.byId[id];
    if (stored != null) {
      final parent = stored.item.fields['parent'] as String?;
      if (parent != null) {
        final parentBlocked = blockedRoots[parent];
        if (parentBlocked != null && parentBlocked.isNotEmpty) {
          return parentBlocked;
        }
      }
    }

    final owners = childIndex.ownersByChildId[id];
    if (owners != null && owners.isNotEmpty) {
      final diagnostics = <Diagnostic>[];
      for (final owner in owners.toList()..sort()) {
        final ownerBlocked = blockedRoots[owner];
        if (ownerBlocked != null) {
          diagnostics.addAll(ownerBlocked);
        }
      }
      if (diagnostics.isNotEmpty) return diagnostics;
    }

    return null;
  }
}

class GuardedCommitted {
  const GuardedCommitted({
    required this.id,
    required this.revision,
    required this.preview,
    this.stored,
    this.afterGraph,
    this.warnings = const [],
  });

  final String id;
  final String revision;
  final bool preview;
  final Stored? stored;
  final GraphSnapshot? afterGraph;
  final List<Fields> warnings;
}

sealed class GuardedDecision {}

class GuardedDone extends GuardedDecision {
  GuardedDone(this.result);
  final Result result;
}

class GuardedPublish extends GuardedDecision {
  GuardedPublish({
    required this.id,
    required this.candidate,
    required this.onCommitted,
    this.replaceId,
    this.expectedRevision,
    this.generatedChildren = const [],
    this.needAfterGraph = false,
  });

  final String id;
  final Item candidate;
  final String? replaceId;
  final String? expectedRevision;
  final List<Item> generatedChildren;
  final bool needAfterGraph;
  final Result Function(GuardedCommitted committed) onCommitted;
}

class GuardedStageContinuation {
  const GuardedStageContinuation.done(this.done)
    : onPreview = null,
      onFreshGraph = null;

  const GuardedStageContinuation.proceed({
    required this.onPreview,
    required this.onFreshGraph,
  }) : done = null;

  final Result? done;
  final FutureOr<GuardedDecision> Function(GuardedView initialView)? onPreview;
  final FutureOr<GuardedDecision> Function(GuardedView freshView)? onFreshGraph;
}

class GuardedStage extends GuardedDecision {
  GuardedStage({
    required this.location,
    required this.commandLabel,
    required this.run,
  });

  final String location;
  final String commandLabel;
  final Future<GuardedStageContinuation> Function() run;
}

List<SnapshotFingerprintEntry> snapshotFingerprint(Iterable<Stored> records) {
  final entries = [
    for (final r in records)
      (
        id: r.item.fields['id']?.toString() ?? '',
        revision: r.revision,
        changed: List<String>.unmodifiable(r.changed),
      ),
  ];
  entries.sort((a, b) => a.id.compareTo(b.id));
  return List<SnapshotFingerprintEntry>.unmodifiable(entries);
}

bool snapshotsEqual(
  List<SnapshotFingerprintEntry> a,
  List<SnapshotFingerprintEntry> b,
) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].id != b[i].id || a[i].revision != b[i].revision) return false;
    if (a[i].changed.length != b[i].changed.length) return false;
    for (var j = 0; j < a[i].changed.length; j++) {
      if (a[i].changed[j] != b[i].changed[j]) return false;
    }
  }
  return true;
}

Future<Diagnostic?> verifyConfigurationUnchanged({
  required String location,
  required List<({String name, String digest})>? initialSourceDigests,
  required Future<List<WorkflowSource>> Function()? rereadSources,
}) async {
  final reread = rereadSources;
  final expected = initialSourceDigests;
  if (reread == null || expected == null) return null;
  final List<WorkflowSource> current;
  try {
    current = await reread();
  } catch (error) {
    return Diagnostic(
      location: location,
      rule: 'workflow.configuration_changed',
      reason:
          'Workflow configuration could not be re-read before commit: $error',
      repair: 'Inspect the workflow configuration and retry the command.',
    );
  }
  if (current.length != expected.length) {
    return Diagnostic(
      location: location,
      rule: 'workflow.configuration_changed',
      reason: 'Workflow configuration source list changed during command execution.',
      repair: 'Re-run the command against the updated workflow configuration.',
    );
  }
  for (var i = 0; i < expected.length; i++) {
    final actualDigest = sha256.convert(current[i].bytes).toString();
    if (current[i].name != expected[i].name ||
        actualDigest != expected[i].digest) {
      return Diagnostic(
        location: location,
        rule: 'workflow.configuration_changed',
        reason:
            'Workflow configuration "${expected[i].name}" changed before commit.',
        repair:
            'Re-run the command against the updated workflow configuration.',
      );
    }
  }
  return null;
}

({String? revision, List<Diagnostic> diagnostics}) validateCandidateInGraph({
  required DocumentCodec codec,
  required CheckRegistry registry,
  required Item candidate,
  required List<Stored> existingRecords,
  required String? replaceId,
  List<Item> extraCreated = const [],
  Set<String> isolatedEditedPendingRoots = const {},
}) {
  final workflow = codec.workflow;
  final String encoded;
  try {
    encoded = codec.encode(candidate);
  } on SectionDiagnosticException catch (error) {
    return (revision: null, diagnostics: [error.diagnostic]);
  } on FormatException catch (error) {
    return (
      revision: null,
      diagnostics: [
        Diagnostic(
          location: candidate.fields['id']?.toString() ?? '<candidate>',
          field: extractSectionErrorField(
            error.message,
            workflow.resolveKindForItem(candidate.fields),
          ),
          rule: 'record.format',
          reason: error.message,
          repair: 'Fix the record content and retry.',
        ),
      ],
    );
  }
  final revision = codec.sha256Hex(encoded);
  final Stored candidateStored = (
    item: candidate,
    revision: revision,
    changed: const [],
  );

  final extraStored = <Stored>[];
  final extraEncoded = <String>[];
  for (final (i, child) in extraCreated.indexed) {
    final String childEncoded, childRevision;
    try {
      childEncoded = codec.encode(child);
      childRevision = codec.sha256Hex(childEncoded);
    } on SectionDiagnosticException catch (error) {
      return (revision: null, diagnostics: [error.diagnostic]);
    } on FormatException catch (error) {
      return (
        revision: null,
        diagnostics: [
          Diagnostic(
            location: child.fields['id']?.toString() ?? '<generated-child>',
            rule: 'record.format',
            reason: error.message,
            repair: 'Fix the generated child content and retry.',
          ),
        ],
      );
    } catch (error) {
      return (
        revision: null,
        diagnostics: [
          Diagnostic(
            location: candidate.fields['id']?.toString() ?? '<candidate>',
            field: workflow
                .resolveKindForItem(candidate.fields)
                ?.ratedWorkSection
                ?.name,
            rule: 'record.format',
            reason: 'Generated record ${i + 1}: $error',
            repair: 'Fix the generated child content and retry.',
          ),
        ],
      );
    }
    extraEncoded.add(childEncoded);
    extraStored.add((item: child, revision: childRevision, changed: const []));
  }

  final nextRecords = <Stored>[
    for (final r in existingRecords)
      if (replaceId == null || r.item.fields['id'] != replaceId) r,
    candidateStored,
    ...extraStored,
  ];
  final nextGraph = analyzeGraph(nextRecords, codec, registry: registry);
  final diagnostics = [
    for (final d in nextGraph.diagnostics)
      if (!(d.rule == 'seal.unimported_edits' &&
          isolatedEditedPendingRoots.contains(d.location)))
        d,
  ];
  if (diagnostics.isEmpty && extraEncoded.isNotEmpty) {
    final error = _checkRepairable(
      codec: codec,
      registry: registry,
      parent: candidateStored,
      children: extraStored,
      encoded: extraEncoded,
    );
    if (error != null) diagnostics.add(error);
  }
  return (revision: revision, diagnostics: diagnostics);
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
/// for them, for a new transition and for repair alike.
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

Diagnostic? _buildSourceDriftDiagnostic(
  GraphSnapshot graph,
  IndexedParent parent,
) {
  final rootId = parent.rootId, key = parent.evidenceKey;
  final origin = parent.origin!;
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
  final eventAt = origin.eventAt;
  final actorDesc = _describeActor(origin.actor);

  return Diagnostic(
    location: rootId,
    field: key,
    rule: '$key.source_drift',
    reason:
        'Loaded workflow sources differ from recorded sources for "$rootId" '
        '(children generated at $eventAt by $actorDesc): ${changes.join('; ')}. '
        'Recorded sources: [$pinnedList]. Loaded sources: [$loadedList].',
    repair:
        'Restore the workflow files, patches, and compatible Dandori build used to generate the children ($eventAt by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
  );
}

String _describeActor(ActorPair actor) => actor.agent == null
    ? actor.person
    : '${actor.person} (agent: ${actor.agent})';

/// Builds the missing children of [rootId] again from its receipt.
///
/// Every child must match the digest in the receipt, also one that is already
/// present. Otherwise nothing is returned. A present child is not compared with
/// what is stored, because it may have changed since.
({List<Item> missingChildren, List<Diagnostic> errors})
reconstructPendingChildren(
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
  final key = entry.evidenceKey;
  final at = origin.at;
  final actorDesc = _describeActor(origin.actor);

  final production = graph.registry.childProductionFor(
    graph.workflow,
    kindSpec,
    stored.item.fields,
  );
  if (production == null) {
    final drift = _buildSourceDriftDiagnostic(graph, entry);
    return (
      missingChildren: const <Item>[],
      errors: [
        Diagnostic(
          location: rootId,
          field: key,
          rule: '$key.derivation_failed',
          reason:
              'Kind "${kindSpec.name}" on "$rootId" (children generated at $at by $actorDesc) has no generated child specification in the loaded workflow.',
          repair:
              'Restore the workflow files, patches, and compatible Dandori build used to generate the children ($at by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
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
    timestamp: at,
    childIds: (_, _) => childIds,
  );
  if (derived.error != null) {
    final drift = _buildSourceDriftDiagnostic(graph, entry);
    final drafted = derived.drafted;
    final wrongCount = drafted != null && drafted != childIds.length;
    return (
      missingChildren: const <Item>[],
      errors: [
        Diagnostic(
          location: rootId,
          field: key,
          rule: wrongCount ? '$key.count_mismatch' : '$key.derivation_failed',
          reason: wrongCount
              ? 'Receipt on "$rootId" (children generated at $at by $actorDesc) records ${childIds.length} children, but the workflow generated $drafted drafts.'
              : 'Failed to derive generated children for "$rootId" (children generated at $at by $actorDesc): ${derived.error!.reason}',
          repair:
              'Restore the workflow files, patches, and compatible Dandori build used to generate the children ($at by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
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
      final drift = _buildSourceDriftDiagnostic(graph, entry);
      return (
        missingChildren: const <Item>[],
        errors: [
          Diagnostic(
            location: rootId,
            field: key,
            rule: '$key.derivation_failed',
            reason:
                'Failed to encode derived child "$cid" for "$rootId" (children generated at $at by $actorDesc): $error',
            repair:
                'Restore the workflow files, patches, and compatible Dandori build used to generate the children ($at by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
          ),
          if (drift != null) drift,
        ],
      );
    }
    if (actualDigest != expectedDigests[cid]) {
      final drift = _buildSourceDriftDiagnostic(graph, entry);
      return (
        missingChildren: const <Item>[],
        errors: [
          Diagnostic(
            location: rootId,
            field: key,
            rule: '$key.digest_mismatch',
            reason:
                'Reconstructed generated child "$cid" for "$rootId" (children generated at $at by $actorDesc) has digest "$actualDigest", expected "${expectedDigests[cid]}".',
            repair:
                'Restore the workflow files, patches, and compatible Dandori build used to generate the children ($at by $actorDesc) and retry a live command, or restore the original children from a trusted checkout.',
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

/// Repairs [parent] as if the process had stopped right after writing it.
/// Returns an error unless that gives exactly [children], with the text in
/// [encoded] and the digests in the receipt.
Diagnostic? _checkRepairable({
  required DocumentCodec codec,
  required CheckRegistry registry,
  required Stored parent,
  required List<Stored> children,
  required List<String> encoded,
}) {
  final fields = parent.item.fields;
  final id = fields['id'] as String;
  String? key, cause;
  try {
    final kind = codec.workflow.resolveKindForItem(fields)!;
    key = registry
        .childProductionFor(codec.workflow, kind, fields)
        ?.evidenceKey;
    final graph = analyzeGraph([parent], codec, registry: registry);
    final index = indexChildClaims(graph);
    if (index.failures.firstOrNull case final failure?) return failure;
    final repaired = reconstructPendingChildren(graph, id, index: index);
    if (repaired.errors.isNotEmpty) {
      cause = repaired.errors.first.reason;
    } else {
      final digests = {
        for (final e in index.byRoot[id]?.entries ?? const []) e.id: e.digest,
      };
      final again = [for (final c in repaired.missingChildren) codec.encode(c)];
      if (again.length != encoded.length ||
          again.indexed.any((e) => e.$2 != encoded[e.$1]) ||
          children.any((c) => c.revision != digests[c.item.fields['id']])) {
        cause = 'Repair would create other records.';
      }
    }
  } catch (error) {
    cause = '$error';
  }
  if (cause == null) return null;
  return Diagnostic(
    location: id,
    field: key,
    rule: 'record.format',
    reason:
        'Dandori could not repair this change after an interruption: $cause',
    repair: 'Do not change content that the generated records copy in the same transition, and check that the module and the codec return the same output each time.',
  );
}

class GuardedCommitSession {
  GuardedCommitSession._({
    required GuardedCommit guard,
    required Store readStore,
    required Store publicationStore,
  }) : _guard = guard,
       _readStore = readStore,
       _publicationStore = publicationStore;

  final GuardedCommit _guard;
  final Store _readStore;
  final Store _publicationStore;

  Future<Result> execute({
    required GuardedMode mode,
    required bool dryRun,
    required bool json,
    required String location,
    String? importTarget,
    required FutureOr<GuardedDecision> Function(GuardedView view) decide,
  }) => _guard.execute(
    readStore: _readStore,
    publicationStore: _publicationStore,
    mode: mode,
    dryRun: dryRun,
    json: json,
    location: location,
    importTarget: importTarget,
    decide: decide,
  );

  Future<Result> reindex({
    required bool dryRun,
    required bool json,
    required Result Function(Map<String, Object?> data, String plain) onSuccess,
  }) => _guard.executeReindex(
    publicationStore: _publicationStore,
    dryRun: dryRun,
    json: json,
    onSuccess: onSuccess,
  );

  Future<Result> migrateStore({
    required bool dryRun,
    required bool json,
    required Result Function(Map<String, Object?> data, String plain) onSuccess,
  }) => _guard.executeMigrateStore(
    publicationStore: _publicationStore,
    dryRun: dryRun,
    json: json,
    onSuccess: onSuccess,
  );
}

typedef _RepairPlan = ({
  /// Errors that stop the command, as opposed to [blockedRoots].
  List<Diagnostic> errors,
  ChildIndex childIndex,
  Set<String> isolatedEditedPendingRoots,
  List<({String rootId, List<Item> children})> eligible,
  Map<String, List<Diagnostic>> blockedRoots,
});

class GuardedCommit {
  GuardedCommit({
    required this.codec,
    required this.registry,
    required this.initialSourceDigests,
    required this.rereadSources,
    required this.errorResult,
  });

  final DocumentCodec codec;
  final CheckRegistry registry;
  final List<({String name, String digest})>? initialSourceDigests;
  final Future<List<WorkflowSource>> Function()? rereadSources;
  final Result Function({
    required int code,
    required bool json,
    required List<Diagnostic> diagnostics,
    Object? data,
  })
  errorResult;

  Workflow get workflow => codec.workflow;

  GuardedCommitSession bind({
    required Store readStore,
    required Store publicationStore,
  }) => GuardedCommitSession._(
    guard: this,
    readStore: readStore,
    publicationStore: publicationStore,
  );

  GraphSnapshot _analyze(
    Snapshot snapshot, {
    required bool requireStoreExists,
  }) {
    final extra = <Diagnostic>[];
    if (snapshot is DiagnosticSnapshot) {
      if (requireStoreExists && !snapshot.storeExists) {
        extra.add(
          Diagnostic(
            location: snapshot.storeRoot,
            rule: 'store.not_found',
            reason: 'No ".dandori" store exists under "${snapshot.storeRoot}".',
            repair:
                'Check the --root path or run "${workflow.createAction}" with --root to initialize a new store.',
          ),
        );
      }
      extra.addAll(snapshot.storeDiagnostics);
    }
    return analyzeGraph(
      snapshot.list(),
      codec,
      registry: registry,
      extraDiagnostics: extra,
    );
  }

  Set<String> _isolatedEditedPendingRoots(
    GraphSnapshot graph,
    ChildIndex index,
  ) => {
    for (final parent in pendingParents(index))
      if (graph.byId[parent.rootId]?.changed.isNotEmpty ?? false) parent.rootId,
  };

  List<Diagnostic> _checkInitialGraph(
    GraphSnapshot graph,
    GuardedMode mode,
    Set<String> isolatedEditedPendingRoots,
    ChildIndex index,
  ) {
    final errors = [
      for (final d in graph.diagnostics)
        if (mode == GuardedMode.importRecord
            ? d.rule == 'store.not_found'
            : !(d.rule == 'seal.unimported_edits' &&
                  isolatedEditedPendingRoots.contains(d.location)))
          d,
    ];
    // A parent that could not be read may own any ID, so no command may write.
    return [
      ...errors,
      for (final f in index.failures)
        if (!errors.contains(f)) f,
    ];
  }

  /// Why nothing may be written to [snapshot], or [changed] when its [records]
  /// differ from [before]. The store leaves out a record whose receipt could
  /// not be read, so equal records do not rule that failure out.
  List<Diagnostic> _snapshotChanged(
    List<SnapshotFingerprintEntry> before,
    Snapshot snapshot,
    List<Stored> records,
    Diagnostic changed,
  ) {
    final failures = snapshot is DiagnosticSnapshot
        ? unreadableReceipts(snapshot.storeDiagnostics)
        : const <Diagnostic>[];
    if (failures.isNotEmpty) return failures;
    return snapshotsEqual(before, snapshotFingerprint(records))
        ? const []
        : [changed];
  }

  Diagnostic? _prepareWriteInLock(Snapshot writeSnapshot, String location) {
    if (writeSnapshot is WritePreparableSnapshot &&
        writeSnapshot.prepareForWrite(throwOnChanged: false)) {
      return Diagnostic(
        location: location,
        rule: 'store.snapshot_changed',
        reason: 'Store changed before first create completed; commit aborted without retry.',
        repair: 'Re-run the command against the current store.',
      );
    }
    return null;
  }

  List<Diagnostic> _validateRepairItems({
    required List<Stored> existingRecords,
    required List<Item> repairItems,
    required Set<String> isolatedEditedPendingRoots,
    String? allowedImportTargetId,
  }) {
    final added = <Stored>[];
    for (final child in repairItems) {
      final String encoded;
      try {
        encoded = codec.encode(child);
      } on SectionDiagnosticException catch (error) {
        return [error.diagnostic];
      } on FormatException catch (error) {
        return [
          Diagnostic(
            location: child.fields['id']?.toString() ?? '<generated-child>',
            rule: 'record.format',
            reason: error.message,
            repair: 'Restore the unmodified inputs used to generate the children and retry.',
          ),
        ];
      }
      added.add((
        item: child,
        revision: codec.sha256Hex(encoded),
        changed: const [],
      ));
    }
    final projected = analyzeGraph(
      [...existingRecords, ...added],
      codec,
      registry: registry,
    );
    return [
      for (final d in projected.diagnostics)
        if (!(d.rule == 'seal.unimported_edits' &&
            (isolatedEditedPendingRoots.contains(d.location) ||
                (allowedImportTargetId != null &&
                    d.location == allowedImportTargetId))))
          d,
    ];
  }

  /// Checks [graph] and plans the repairs it needs. A plan with errors has no
  /// repairs, and the command must stop.
  _RepairPlan _planRepairs(
    GraphSnapshot graph,
    List<Stored> existingRecords,
    GuardedMode mode, {
    String? importTarget,
  }) {
    final index = indexChildClaims(graph);
    final isolatedEdited = _isolatedEditedPendingRoots(graph, index);
    _RepairPlan stop(List<Diagnostic> errors) => (
      errors: errors,
      childIndex: index,
      isolatedEditedPendingRoots: isolatedEdited,
      eligible: const [],
      blockedRoots: const {},
    );
    final errors = _checkInitialGraph(graph, mode, isolatedEdited, index);
    if (errors.isNotEmpty) return stop(errors);
    String? allowedImportTargetId;
    if (importTarget != null) {
      final resolved = resolveGlobalId(
        graph,
        importTarget,
        extraIds: index.reservedMissingIds,
      );
      if (resolved.isOk && !isolatedEdited.contains(resolved.id)) {
        allowedImportTargetId = resolved.id;
      }
    }
    final blockedRoots = <String, List<Diagnostic>>{};
    final candidates = <({String rootId, List<Item> children})>[];

    for (final parent in pendingParents(index)) {
      final rootId = parent.rootId;
      if (isolatedEdited.contains(rootId)) {
        final changedList = graph.byId[rootId]!.changed.join(', ');
        blockedRoots[rootId] = [
          Diagnostic(
            location: rootId,
            field: 'seal',
            rule: '${parent.evidenceKey}.edited_root',
            reason:
                'Parent "$rootId" has pending children and unimported edits ($changedList) and cannot be repaired or imported until restored.',
            repair:
                'Save edits separately, restore the sealed version of "$rootId", let a live command create the missing children, then reapply and import permitted edits.',
          ),
        ];
        continue;
      }

      final rec = reconstructPendingChildren(graph, rootId, index: index);
      if (rec.errors.isNotEmpty) {
        blockedRoots[rootId] = rec.errors;
        continue;
      }
      if (rec.missingChildren.isNotEmpty) {
        candidates.add((rootId: rootId, children: rec.missingChildren));
      }
    }

    final eligible = <({String rootId, List<Item> children})>[];
    if (candidates.isNotEmpty) {
      final allItems = [for (final c in candidates) ...c.children];
      final combinedDiagnostics = _validateRepairItems(
        existingRecords: existingRecords,
        repairItems: allItems,
        isolatedEditedPendingRoots: isolatedEdited,
        allowedImportTargetId: allowedImportTargetId,
      );
      final failures = unreadableReceipts(combinedDiagnostics);
      if (failures.isNotEmpty) return stop(failures);
      if (combinedDiagnostics.isEmpty) {
        eligible.addAll(candidates);
      } else {
        for (final c in candidates) {
          final perRootDiagnostics = _validateRepairItems(
            existingRecords: existingRecords,
            repairItems: c.children,
            isolatedEditedPendingRoots: isolatedEdited,
            allowedImportTargetId: allowedImportTargetId,
          );
          final failures = unreadableReceipts(perRootDiagnostics);
          if (failures.isNotEmpty) return stop(failures);
          if (perRootDiagnostics.isEmpty) {
            eligible.add(c);
          } else {
            blockedRoots[c.rootId] = perRootDiagnostics;
          }
        }
      }
    }

    return (
      errors: const [],
      childIndex: index,
      isolatedEditedPendingRoots: isolatedEdited,
      eligible: eligible,
      blockedRoots: blockedRoots,
    );
  }

  List<Fields> _warningsFromBlockedRoots(
    Map<String, List<Diagnostic>> blockedRoots,
  ) {
    final result = <Fields>[];
    final sortedRoots = blockedRoots.keys.toList()..sort();
    for (final rootId in sortedRoots) {
      for (final d in blockedRoots[rootId]!) {
        result.add(d.toJson());
      }
    }
    return List<Fields>.unmodifiable(result);
  }

  GuardedView _buildView(
    GraphSnapshot graph,
    List<Stored> records,
    _RepairPlan plan,
  ) => GuardedView(
    graph: graph,
    records: records,
    childIndex: plan.childIndex,
    blockedRoots: plan.blockedRoots,
    isolatedEditedPendingRoots: plan.isolatedEditedPendingRoots,
    warnings: _warningsFromBlockedRoots(plan.blockedRoots),
  );

  List<Diagnostic> _checkIndexOwnership(Snapshot snapshot) =>
      snapshot is IndexReadSnapshot
      ? snapshot.checkIndexOwnership()
      : const <Diagnostic>[];

  List<Diagnostic> _refreshIndexAfterCommit({
    required Snapshot writeSnapshot,
    required GraphSnapshot graph,
    required List<String> committedIds,
  }) {
    if (writeSnapshot is! IndexWriteSnapshot) return const <Diagnostic>[];
    try {
      final refresh = writeSnapshot.refreshIndex(graph);
      return refresh.errors;
    } on StorageException catch (error) {
      final ids = committedIds.join(', ');
      return [
        Diagnostic(
          location: storeIndexRelPath,
          rule: 'store.index_write_failed',
          reason:
              'Committed $ids, but refreshing "$storeIndexRelPath" failed: ${error.message}',
          repair:
              'Run "dandori reindex" to regenerate "$storeIndexRelPath"; do not repeat the transition.',
        ),
      ];
    }
  }

  Future<T> _lockMaintenance<T>(
    Store store,
    Future<T> Function(Snapshot) use, {
    TempFilePolicy tempFiles = TempFilePolicy.refuse,
  }) => store is MaintenanceStore
      ? store.lockedForMaintenance(use, tempFiles: tempFiles)
      : store.locked(use);

  Future<Result> executeReindex({
    required Store publicationStore,
    required bool dryRun,
    required bool json,
    required Result Function(Map<String, Object?> data, String plain) onSuccess,
  }) => (dryRun
      ? _lockMaintenance(
          publicationStore,
          (writeSnapshot) async => _executeReindexInLock(
            writeSnapshot: writeSnapshot,
            dryRun: true,
            json: json,
            onSuccess: onSuccess,
          ),
          tempFiles: TempFilePolicy.ignore,
        )
      : publicationStore.locked(
          (writeSnapshot) async => _executeReindexInLock(
            writeSnapshot: writeSnapshot,
            dryRun: false,
            json: json,
            onSuccess: onSuccess,
          ),
        ));

  Future<Result> _executeReindexInLock({
    required Snapshot writeSnapshot,
    required bool dryRun,
    required bool json,
    required Result Function(Map<String, Object?> data, String plain) onSuccess,
  }) async {
    if (writeSnapshot is! IndexWriteSnapshot) {
      return errorResult(
        code: 1,
        json: json,
        diagnostics: const [
          Diagnostic(
            location: 'reindex',
            rule: 'store.unsupported_maintenance',
            reason: 'This store backend does not support filesystem index maintenance.',
            repair: 'Run "dandori reindex" against a Markdown store checkout.',
          ),
        ],
      );
    }

    final diagSnapshot = writeSnapshot is DiagnosticSnapshot
        ? writeSnapshot as DiagnosticSnapshot
        : null;
    if (diagSnapshot != null && !diagSnapshot.storeExists) {
      return errorResult(
        code: 1,
        json: json,
        diagnostics: [
          Diagnostic(
            location: diagSnapshot.storeRoot,
            rule: 'store.not_found',
            reason:
                'No ".dandori" store exists under "${diagSnapshot.storeRoot}".',
            repair: 'Run "dandori reindex" inside an initialized store.',
          ),
        ],
      );
    }

    final configErr = await verifyConfigurationUnchanged(
      location: 'reindex',
      initialSourceDigests: initialSourceDigests,
      rereadSources: rereadSources,
    );
    if (configErr != null) {
      return errorResult(code: 1, json: json, diagnostics: [configErr]);
    }

    final ownershipErrors = writeSnapshot.checkIndexOwnership();
    if (ownershipErrors.isNotEmpty) {
      return errorResult(code: 1, json: json, diagnostics: ownershipErrors);
    }

    final graph = _analyze(writeSnapshot, requireStoreExists: true);
    if (!graph.isValid) {
      return errorResult(code: 1, json: json, diagnostics: graph.diagnostics);
    }

    final ({String action, List<Diagnostic> errors}) refresh;
    try {
      refresh = writeSnapshot.refreshIndex(graph, dryRun: dryRun);
    } on StorageException catch (error) {
      return errorResult(
        code: 3,
        json: json,
        diagnostics: [
          Diagnostic(
            location: storeIndexRelPath,
            rule: 'store.index_write_failed',
            reason: 'Failed to write "$storeIndexRelPath": ${error.message}',
            repair:
                'Resolve the filesystem error and run "dandori reindex" again.',
          ),
        ],
      );
    }

    if (refresh.errors.isNotEmpty) {
      return errorResult(code: 1, json: json, diagnostics: refresh.errors);
    }

    final payload = <String, Object?>{
      'index': storeIndexRelPath,
      'action': refresh.action,
      if (dryRun) 'preview': true,
    };
    final plain = dryRun
        ? 'Preview: $storeIndexRelPath (${refresh.action})\n'
        : 'Index $storeIndexRelPath: ${refresh.action}\n';
    return onSuccess(payload, plain);
  }

  Future<Result> executeMigrateStore({
    required Store publicationStore,
    required bool dryRun,
    required bool json,
    required Result Function(Map<String, Object?> data, String plain) onSuccess,
  }) => _lockMaintenance(publicationStore, (writeSnapshot) async {
    if (writeSnapshot is! MigrationCapabilitySnapshot) {
      return errorResult(
        code: 1,
        json: json,
        diagnostics: const [
          Diagnostic(
            location: 'migrate-store',
            rule: 'store.unsupported_maintenance',
            reason: 'This store backend does not support filesystem store migration.',
            repair: 'Run "dandori migrate-store" against a Markdown store checkout.',
          ),
        ],
      );
    }

    final diagSnapshot = writeSnapshot is DiagnosticSnapshot
        ? writeSnapshot as DiagnosticSnapshot
        : null;
    if (diagSnapshot != null && !diagSnapshot.storeExists) {
      return errorResult(
        code: 1,
        json: json,
        diagnostics: [
          Diagnostic(
            location: diagSnapshot.storeRoot,
            rule: 'store.not_found',
            reason:
                'No ".dandori" store exists under "${diagSnapshot.storeRoot}".',
            repair: 'Run "dandori migrate-store" inside an initialized store.',
          ),
        ],
      );
    }

    final configErr = await verifyConfigurationUnchanged(
      location: 'migrate-store',
      initialSourceDigests: initialSourceDigests,
      rereadSources: rereadSources,
    );
    if (configErr != null) {
      return errorResult(code: 1, json: json, diagnostics: [configErr]);
    }

    final ownershipErrors = writeSnapshot.checkIndexOwnership();
    if (ownershipErrors.isNotEmpty) {
      return errorResult(code: 1, json: json, diagnostics: ownershipErrors);
    }

    final blockingStoreDiags = writeSnapshot.migrationBlockingDiagnostics;
    if (blockingStoreDiags.isNotEmpty) {
      return errorResult(code: 1, json: json, diagnostics: blockingStoreDiags);
    }

    final graph = analyzeGraph(writeSnapshot.list(), codec, registry: registry);
    if (!graph.isValid) {
      return errorResult(code: 1, json: json, diagnostics: graph.diagnostics);
    }

    final index = indexChildClaims(graph);
    final pending = pendingParents(index);
    if (pending.isNotEmpty || index.failures.isNotEmpty) {
      return errorResult(
        code: 1,
        json: json,
        diagnostics: [
          ...index.failures,
          for (final p in pending)
            Diagnostic(
              location: p.rootId,
              rule: '${p.evidenceKey}.pending',
              reason:
                  'Parent "${p.rootId}" has pending children (${p.missing.map((m) => m.id).join(', ')}) and cannot be migrated before repair.',
              repair: 'Run an ordinary guarded command to create the missing children, then retry "dandori migrate-store".',
            ),
        ],
      );
    }

    final plan = writeSnapshot.planMigration();
    if (plan.diagnostics.isNotEmpty) {
      return errorResult(code: 1, json: json, diagnostics: plan.diagnostics);
    }

    final opPayload = [
      for (final op in plan.operations)
        {
          'kind': op.kind,
          'from': op.from,
          'to': op.to,
          if (op.id != null) 'id': op.id,
        },
    ];
    final recordPayload = [
      for (final r in plan.records) {'id': r.id, 'from': r.from, 'to': r.to},
    ];

    if (dryRun) {
      final indexPreview = writeSnapshot.refreshIndex(graph, dryRun: true);
      if (indexPreview.errors.isNotEmpty) {
        return errorResult(
          code: 1,
          json: json,
          diagnostics: indexPreview.errors,
        );
      }
      final payload = <String, Object?>{
        'operations': opPayload,
        'records': recordPayload,
        'index': {'path': storeIndexRelPath, 'action': indexPreview.action},
        'preview': true,
      };
      final plain = StringBuffer()
        ..writeln(
          'Preview: ${plan.operations.length} operation(s), ${plan.records.length} record(s), index $storeIndexRelPath (${indexPreview.action})',
        );
      for (final op in plan.operations) {
        plain.writeln('  [${op.kind}] ${op.from} -> ${op.to}');
      }
      for (final r in plan.records) {
        plain.writeln('  ${r.id}: ${r.from} -> ${r.to}');
      }
      return onSuccess(payload, plain.toString());
    }

    if (plan.operations.isEmpty) {
      final ({String action, List<Diagnostic> errors}) refresh;
      try {
        refresh = writeSnapshot.refreshIndex(graph);
      } on StorageException catch (error) {
        return errorResult(
          code: 3,
          json: json,
          diagnostics: [
            Diagnostic(
              location: storeIndexRelPath,
              rule: 'store.index_write_failed',
              reason: 'Failed to write "$storeIndexRelPath": ${error.message}',
              repair: 'Resolve the filesystem error and run "dandori reindex".',
            ),
          ],
        );
      }
      if (refresh.errors.isNotEmpty) {
        return errorResult(code: 1, json: json, diagnostics: refresh.errors);
      }
      final payload = <String, Object?>{
        'operations': const <Object?>[],
        'records': const <Object?>[],
        'index': {'path': storeIndexRelPath, 'action': refresh.action},
      };
      return onSuccess(
        payload,
        'Migration: 0 operation(s), 0 record(s), index $storeIndexRelPath (${refresh.action})\n',
      );
    }

    final startInventory = writeSnapshot.captureInventoryDigests();
    // Revalidate configuration immediately before the first mutation.
    final recheckConfig = await verifyConfigurationUnchanged(
      location: 'migrate-store',
      initialSourceDigests: initialSourceDigests,
      rereadSources: rereadSources,
    );
    if (recheckConfig != null) {
      return errorResult(code: 1, json: json, diagnostics: [recheckConfig]);
    }

    final applied = writeSnapshot.applyMigrationPlan(plan, startInventory);
    if (!applied.ok) {
      return errorResult(
        code: applied.errorCode,
        json: json,
        diagnostics: [applied.error!],
        data: (applied.failedOp != null || applied.lastConfirmed != null)
            ? {
                'failedOp': applied.failedOp,
                'lastConfirmed': applied.lastConfirmed,
              }
            : null,
      );
    }

    final verified = writeSnapshot.reopenAndVerifyMigration(
      startInventory,
      plan,
      registry,
    );
    if (verified.errors.isNotEmpty) {
      return errorResult(
        code: verified.errorCode,
        json: json,
        diagnostics: verified.errors,
      );
    }

    final payload = <String, Object?>{
      'operations': opPayload,
      'records': recordPayload,
      'index': {'path': storeIndexRelPath, 'action': verified.indexAction},
    };
    final plain = StringBuffer()
      ..writeln(
        'Migrated ${plan.records.length} record(s) in ${plan.operations.length} operation(s), index $storeIndexRelPath (${verified.indexAction})',
      );
    for (final r in plan.records) {
      plain.writeln('  ${r.id}: ${r.from} -> ${r.to}');
    }
    return onSuccess(payload, plain.toString());
  });

  Future<
    ({
      GraphSnapshot graph,
      List<Stored> records,
      List<String> repairedIds,
      List<Diagnostic> configErrors,
      Diagnostic? writeError,
    })
  >
  _recoverEligibleInLock(
    Snapshot writeSnapshot,
    GraphSnapshot graph,
    List<Stored> records,
    _RepairPlan plan, {
    required String location,
    required bool requireStoreExists,
  }) async {
    if (plan.eligible.isEmpty) {
      return (
        graph: graph,
        records: records,
        repairedIds: const <String>[],
        configErrors: const <Diagnostic>[],
        writeError: null,
      );
    }
    final ownershipErrors = _checkIndexOwnership(writeSnapshot);
    if (ownershipErrors.isNotEmpty) {
      return (
        graph: graph,
        records: records,
        repairedIds: const <String>[],
        configErrors: ownershipErrors,
        writeError: null,
      );
    }
    final configErr = await verifyConfigurationUnchanged(
      location: location,
      initialSourceDigests: initialSourceDigests,
      rereadSources: rereadSources,
    );
    if (configErr != null) {
      return (
        graph: graph,
        records: records,
        repairedIds: const <String>[],
        configErrors: [configErr],
        writeError: null,
      );
    }
    final repairItems = [
      for (final group in plan.eligible)
        for (final child in group.children)
          (rootId: group.rootId, child: child),
    ];
    if (writeSnapshot is PreflightSnapshot) {
      final preflightErrors = writeSnapshot.preflightCreateBatch([
        for (final entry in repairItems) entry.child,
      ]);
      if (preflightErrors.isNotEmpty) {
        return (
          graph: graph,
          records: records,
          repairedIds: const <String>[],
          configErrors: preflightErrors,
          writeError: null,
        );
      }
    }
    final repairedIds = <String>[];
    for (final entry in repairItems) {
      final child = entry.child;
      final childId = child.fields['id']?.toString() ?? entry.rootId;
      try {
        await writeSnapshot.create(child);
        repairedIds.add(childId);
      } on StorageException catch (error) {
        return (
          graph: graph,
          records: records,
          repairedIds: repairedIds,
          configErrors: const <Diagnostic>[],
          writeError: Diagnostic(
            location: childId,
            rule: 'store.write_uncertain',
            reason:
                'Repair write for "$childId" failed or acknowledgement was lost: ${error.message}',
            repair: 'Re-read the store to inspect persisted state before acting again.',
          ),
        );
      }
    }
    final freshRecords = writeSnapshot.list().toList();
    final freshGraph = _analyze(
      writeSnapshot,
      requireStoreExists: requireStoreExists,
    );
    return (
      graph: freshGraph,
      records: freshRecords,
      repairedIds: repairedIds,
      configErrors: const <Diagnostic>[],
      writeError: null,
    );
  }

  Future<Result> _publishInLock({
    required Snapshot writeSnapshot,
    required GuardedPublish publish,
    required List<Stored> existingRecords,
    required Set<String> isolatedEditedPendingRoots,
    required List<Fields> viewWarnings,
    required bool dryRun,
    required bool json,
    required bool checkConfig,
    List<String> priorRepairedIds = const <String>[],
    GraphSnapshot? repairedGraph,
  }) async {
    final ownershipErrors = _checkIndexOwnership(writeSnapshot);
    if (ownershipErrors.isNotEmpty) {
      return errorResult(code: 1, json: json, diagnostics: ownershipErrors);
    }
    final validation = validateCandidateInGraph(
      codec: codec,
      registry: registry,
      candidate: publish.candidate,
      existingRecords: existingRecords,
      replaceId: publish.replaceId,
      extraCreated: publish.generatedChildren,
      isolatedEditedPendingRoots: isolatedEditedPendingRoots,
    );
    if (validation.diagnostics.isNotEmpty) {
      if (repairedGraph != null) {
        final indexErrs = _refreshIndexAfterCommit(
          writeSnapshot: writeSnapshot,
          graph: repairedGraph,
          committedIds: priorRepairedIds,
        );
        if (indexErrs.isNotEmpty) {
          return errorResult(
            code: 3,
            json: json,
            diagnostics: [...validation.diagnostics, ...indexErrs],
          );
        }
      }
      return errorResult(
        code: 1,
        json: json,
        diagnostics: validation.diagnostics,
      );
    }
    if (dryRun) {
      return publish.onCommitted(
        GuardedCommitted(
          id: publish.id,
          revision: validation.revision!,
          preview: true,
          warnings: viewWarnings,
        ),
      );
    }
    final prepErr = _prepareWriteInLock(writeSnapshot, publish.id);
    if (checkConfig) {
      final configErr = await verifyConfigurationUnchanged(
        location: publish.id,
        initialSourceDigests: initialSourceDigests,
        rereadSources: rereadSources,
      );
      if (configErr != null) {
        return errorResult(code: 1, json: json, diagnostics: [configErr]);
      }
    }
    if (prepErr != null) {
      return errorResult(code: 1, json: json, diagnostics: [prepErr]);
    }
    final postPrepOwnership = _checkIndexOwnership(writeSnapshot);
    if (postPrepOwnership.isNotEmpty) {
      return errorResult(code: 1, json: json, diagnostics: postPrepOwnership);
    }
    if (writeSnapshot is PreflightSnapshot) {
      final preflightErrors = <Diagnostic>[
        if (publish.replaceId != null)
          ...writeSnapshot.preflightReplace(publish.replaceId!),
        ...writeSnapshot.preflightCreateBatch([
          if (publish.replaceId == null) publish.candidate,
          ...publish.generatedChildren,
        ]),
      ];
      if (preflightErrors.isNotEmpty) {
        if (repairedGraph != null) {
          final indexErrs = _refreshIndexAfterCommit(
            writeSnapshot: writeSnapshot,
            graph: repairedGraph,
            committedIds: priorRepairedIds,
          );
          if (indexErrs.isNotEmpty) {
            return errorResult(
              code: 3,
              json: json,
              diagnostics: [...preflightErrors, ...indexErrs],
            );
          }
        }
        return errorResult(code: 1, json: json, diagnostics: preflightErrors);
      }
    }
    final committedIds = <String>[...priorRepairedIds];
    final Stored stored;
    try {
      stored = publish.replaceId == null
          ? await writeSnapshot.create(publish.candidate)
          : await writeSnapshot.replace(
              publish.replaceId!,
              publish.expectedRevision!,
              publish.candidate,
            );
      committedIds.add(publish.id);
    } on StorageException catch (error) {
      return errorResult(
        code: 3,
        json: json,
        diagnostics: [
          Diagnostic(
            location: publish.id,
            rule: 'store.write_uncertain',
            reason:
                'Publication write for "${publish.id}" failed or acknowledgement was lost: ${error.message}',
            repair: 'Re-read the store to inspect persisted state before acting again.',
          ),
        ],
      );
    }
    for (final child in publish.generatedChildren) {
      final childId = child.fields['id']?.toString() ?? publish.id;
      try {
        await writeSnapshot.create(child);
        committedIds.add(childId);
      } on StorageException catch (error) {
        return errorResult(
          code: 3,
          json: json,
          diagnostics: [
            Diagnostic(
              location: childId,
              rule: 'store.write_uncertain',
              reason:
                  'Child write for "$childId" failed or acknowledgement was lost: ${error.message}',
              repair: 'Re-read the store to inspect persisted state before acting again.',
            ),
          ],
        );
      }
    }
    final needsIndex = writeSnapshot is IndexWriteSnapshot;
    final afterGraph = (publish.needAfterGraph || needsIndex)
        ? _analyze(writeSnapshot, requireStoreExists: true)
        : null;
    if (needsIndex && afterGraph != null) {
      final indexErrs = _refreshIndexAfterCommit(
        writeSnapshot: writeSnapshot,
        graph: afterGraph,
        committedIds: committedIds,
      );
      if (indexErrs.isNotEmpty) {
        return errorResult(code: 3, json: json, diagnostics: indexErrs);
      }
    }
    return publish.onCommitted(
      GuardedCommitted(
        id: publish.id,
        revision: stored.revision,
        preview: false,
        stored: stored,
        afterGraph: publish.needAfterGraph ? afterGraph : null,
        warnings: [
          ...viewWarnings,
          // The write has already committed, so these no longer refuse it.
          if (afterGraph != null)
            for (final f in unreadableReceipts(afterGraph.diagnostics))
              f.toJson(),
        ],
      ),
    );
  }

  Future<Result> _completeStage({
    required Store publicationStore,
    required GuardedMode mode,
    required bool dryRun,
    required bool json,
    required GuardedStage stage,
    required GuardedView initialView,
    required List<SnapshotFingerprintEntry> beforeFingerprint,
  }) async {
    final requireStoreExists = mode != GuardedMode.createRoot;
    final continuation = await stage.run();
    if (continuation.done != null) {
      return continuation.done!;
    }

    if (dryRun) {
      final previewDecision = await continuation.onPreview!(initialView);
      switch (previewDecision) {
        case GuardedDone(:final result):
          return result;
        case GuardedPublish():
          final validation = validateCandidateInGraph(
            codec: codec,
            registry: registry,
            candidate: previewDecision.candidate,
            existingRecords: initialView.records,
            replaceId: previewDecision.replaceId,
            extraCreated: previewDecision.generatedChildren,
            isolatedEditedPendingRoots: initialView.isolatedEditedPendingRoots,
          );
          if (validation.diagnostics.isNotEmpty) {
            return errorResult(
              code: 1,
              json: json,
              diagnostics: validation.diagnostics,
            );
          }
          return previewDecision.onCommitted(
            GuardedCommitted(
              id: previewDecision.id,
              revision: validation.revision!,
              preview: true,
              warnings: initialView.warnings,
            ),
          );
        case GuardedStage():
          throw StateError('Nested staged execution is not allowed.');
      }
    }

    return await publicationStore.locked((writeSnapshot) async {
      final prepErr = _prepareWriteInLock(writeSnapshot, stage.location);
      final configErr = await verifyConfigurationUnchanged(
        location: stage.location,
        initialSourceDigests: initialSourceDigests,
        rereadSources: rereadSources,
      );
      if (configErr != null) {
        return errorResult(code: 1, json: json, diagnostics: [configErr]);
      }
      if (prepErr != null) {
        return errorResult(code: 1, json: json, diagnostics: [prepErr]);
      }
      final freshRecords = writeSnapshot.list().toList();
      final changed = _snapshotChanged(
        beforeFingerprint,
        writeSnapshot,
        freshRecords,
        Diagnostic(
          location: stage.location,
          rule: 'store.snapshot_changed',
          reason:
              'Store snapshot changed while "${stage.commandLabel}" was running; commit aborted without retry.',
          repair: 'Re-run "${stage.commandLabel}".',
        ),
      );
      if (changed.isNotEmpty) {
        return errorResult(code: 1, json: json, diagnostics: changed);
      }
      final freshGraph = _analyze(
        writeSnapshot,
        requireStoreExists: requireStoreExists,
      );
      final freshPlan = _planRepairs(freshGraph, freshRecords, mode);
      if (freshPlan.errors.isNotEmpty) {
        return errorResult(code: 1, json: json, diagnostics: freshPlan.errors);
      }
      final freshView = _buildView(freshGraph, freshRecords, freshPlan);
      final finalDecision = await continuation.onFreshGraph!(freshView);
      switch (finalDecision) {
        case GuardedDone(:final result):
          return result;
        case GuardedPublish():
          return await _publishInLock(
            writeSnapshot: writeSnapshot,
            publish: finalDecision,
            existingRecords: freshRecords,
            isolatedEditedPendingRoots: freshView.isolatedEditedPendingRoots,
            viewWarnings: freshView.warnings,
            dryRun: false,
            json: json,
            checkConfig: false,
          );
        case GuardedStage():
          throw StateError('Nested staged execution is not allowed.');
      }
    });
  }

  Future<Result> execute({
    required Store readStore,
    required Store publicationStore,
    required GuardedMode mode,
    required bool dryRun,
    required bool json,
    required String location,
    String? importTarget,
    required FutureOr<GuardedDecision> Function(GuardedView view) decide,
  }) async {
    final requireStoreExists = mode != GuardedMode.createRoot;
    final singleStore = identical(readStore, publicationStore);

    var repairAttempted = false;
    while (true) {
      final step = await readStore.locked((snapshot) async {
        final ownershipErrors = _checkIndexOwnership(snapshot);
        if (ownershipErrors.isNotEmpty) {
          return (
            needsRepair: false,
            result: errorResult(
              code: 1,
              json: json,
              diagnostics: ownershipErrors,
            ),
            stage: null as GuardedStage?,
            publish: null as GuardedPublish?,
            initialView: null as GuardedView?,
            fingerprint: null as List<SnapshotFingerprintEntry>?,
          );
        }
        var graph = _analyze(snapshot, requireStoreExists: requireStoreExists);
        var records = snapshot.list().toList();
        var plan = _planRepairs(
          graph,
          records,
          mode,
          importTarget: importTarget,
        );
        if (plan.errors.isNotEmpty) {
          return (
            needsRepair: false,
            result: errorResult(code: 1, json: json, diagnostics: plan.errors),
            stage: null as GuardedStage?,
            publish: null as GuardedPublish?,
            initialView: null as GuardedView?,
            fingerprint: null as List<SnapshotFingerprintEntry>?,
          );
        }

        var repairedIds = const <String>[];
        if (!dryRun && !repairAttempted && plan.eligible.isNotEmpty) {
          if (!singleStore) {
            return (
              needsRepair: true,
              result: null as Result?,
              stage: null as GuardedStage?,
              publish: null as GuardedPublish?,
              initialView: null as GuardedView?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          }
          final recovered = await _recoverEligibleInLock(
            snapshot,
            graph,
            records,
            plan,
            location: location,
            requireStoreExists: requireStoreExists,
          );
          if (recovered.configErrors.isNotEmpty) {
            return (
              needsRepair: false,
              result: errorResult(
                code: 1,
                json: json,
                diagnostics: recovered.configErrors,
              ),
              stage: null as GuardedStage?,
              publish: null as GuardedPublish?,
              initialView: null as GuardedView?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          }
          if (recovered.writeError != null) {
            final diags = <Diagnostic>[recovered.writeError!];
            if (recovered.repairedIds.isNotEmpty &&
                snapshot is IndexWriteSnapshot) {
              diags.addAll(
                snapshot.rereadAndRefreshIndex(
                  registry,
                  committedIds: recovered.repairedIds,
                ),
              );
            }
            return (
              needsRepair: false,
              result: errorResult(code: 3, json: json, diagnostics: diags),
              stage: null as GuardedStage?,
              publish: null as GuardedPublish?,
              initialView: null as GuardedView?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          }
          repairedIds = recovered.repairedIds;
          graph = recovered.graph;
          records = recovered.records;
          plan = _planRepairs(graph, records, mode, importTarget: importTarget);
          if (plan.errors.isNotEmpty) {
            if (repairedIds.isNotEmpty) {
              final indexErrs = _refreshIndexAfterCommit(
                writeSnapshot: snapshot,
                graph: graph,
                committedIds: repairedIds,
              );
              if (indexErrs.isNotEmpty) {
                return (
                  needsRepair: false,
                  result: errorResult(
                    code: 3,
                    json: json,
                    diagnostics: [...plan.errors, ...indexErrs],
                  ),
                  stage: null as GuardedStage?,
                  publish: null as GuardedPublish?,
                  initialView: null as GuardedView?,
                  fingerprint: null as List<SnapshotFingerprintEntry>?,
                );
              }
            }
            return (
              needsRepair: false,
              result: errorResult(
                code: 1,
                json: json,
                diagnostics: plan.errors,
              ),
              stage: null as GuardedStage?,
              publish: null as GuardedPublish?,
              initialView: null as GuardedView?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          }
        }

        final view = _buildView(graph, records, plan);
        final decision = await decide(view);
        switch (decision) {
          case GuardedDone(:final result):
            if (repairedIds.isNotEmpty) {
              final indexErrs = _refreshIndexAfterCommit(
                writeSnapshot: snapshot,
                graph: graph,
                committedIds: repairedIds,
              );
              if (indexErrs.isNotEmpty) {
                Result mergedResult;
                if (result.code == 0) {
                  mergedResult = errorResult(
                    code: 3,
                    json: json,
                    diagnostics: indexErrs,
                  );
                } else if (json) {
                  try {
                    final decoded = jsonDecode(result.out);
                    if (decoded is Map<String, Object?>) {
                      final existing = decoded['errors'];
                      final mergedErrors = <Object?>[
                        if (existing is List) ...existing,
                        for (final d in indexErrs) d.toJson(),
                      ];
                      decoded['ok'] = false;
                      decoded['errors'] = mergedErrors;
                      mergedResult = (
                        code: 3,
                        out: '${jsonEncode(decoded)}\n',
                        err: result.err,
                      );
                    } else {
                      mergedResult = errorResult(
                        code: 3,
                        json: json,
                        diagnostics: indexErrs,
                      );
                    }
                  } on FormatException {
                    mergedResult = errorResult(
                      code: 3,
                      json: json,
                      diagnostics: indexErrs,
                    );
                  }
                } else {
                  mergedResult = (
                    code: 3,
                    out: result.out,
                    err:
                        '${result.err}${indexErrs.map((d) => d.toPlainLine()).join('\n')}\n',
                  );
                }
                return (
                  needsRepair: false,
                  result: mergedResult,
                  stage: null as GuardedStage?,
                  publish: null as GuardedPublish?,
                  initialView: null as GuardedView?,
                  fingerprint: null as List<SnapshotFingerprintEntry>?,
                );
              }
            }
            return (
              needsRepair: false,
              result: result,
              stage: null as GuardedStage?,
              publish: null as GuardedPublish?,
              initialView: null as GuardedView?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          case GuardedStage():
            if (repairedIds.isNotEmpty) {
              final indexErrs = _refreshIndexAfterCommit(
                writeSnapshot: snapshot,
                graph: graph,
                committedIds: repairedIds,
              );
              if (indexErrs.isNotEmpty) {
                return (
                  needsRepair: false,
                  result: errorResult(
                    code: 3,
                    json: json,
                    diagnostics: indexErrs,
                  ),
                  stage: null as GuardedStage?,
                  publish: null as GuardedPublish?,
                  initialView: null as GuardedView?,
                  fingerprint: null as List<SnapshotFingerprintEntry>?,
                );
              }
            }
            return (
              needsRepair: false,
              result: null as Result?,
              stage: decision,
              publish: null as GuardedPublish?,
              initialView: view,
              fingerprint: snapshotFingerprint(records),
            );
          case GuardedPublish():
            if (singleStore) {
              final published = await _publishInLock(
                writeSnapshot: snapshot,
                publish: decision,
                existingRecords: records,
                isolatedEditedPendingRoots: view.isolatedEditedPendingRoots,
                viewWarnings: view.warnings,
                dryRun: dryRun,
                json: json,
                checkConfig: true,
                priorRepairedIds: repairedIds,
                repairedGraph: repairedIds.isEmpty ? null : graph,
              );
              return (
                needsRepair: false,
                result: published,
                stage: null as GuardedStage?,
                publish: null as GuardedPublish?,
                initialView: null as GuardedView?,
                fingerprint: null as List<SnapshotFingerprintEntry>?,
              );
            }
            final validation = validateCandidateInGraph(
              codec: codec,
              registry: registry,
              candidate: decision.candidate,
              existingRecords: records,
              replaceId: decision.replaceId,
              extraCreated: decision.generatedChildren,
              isolatedEditedPendingRoots: view.isolatedEditedPendingRoots,
            );
            if (validation.diagnostics.isNotEmpty) {
              return (
                needsRepair: false,
                result: errorResult(
                  code: 1,
                  json: json,
                  diagnostics: validation.diagnostics,
                ),
                stage: null as GuardedStage?,
                publish: null as GuardedPublish?,
                initialView: null as GuardedView?,
                fingerprint: null as List<SnapshotFingerprintEntry>?,
              );
            }
            if (dryRun) {
              return (
                needsRepair: false,
                result: decision.onCommitted(
                  GuardedCommitted(
                    id: decision.id,
                    revision: validation.revision!,
                    preview: true,
                    warnings: view.warnings,
                  ),
                ),
                stage: null as GuardedStage?,
                publish: null as GuardedPublish?,
                initialView: null as GuardedView?,
                fingerprint: null as List<SnapshotFingerprintEntry>?,
              );
            }
            return (
              needsRepair: false,
              result: null as Result?,
              stage: null as GuardedStage?,
              publish: decision,
              initialView: view,
              fingerprint: snapshotFingerprint(records),
            );
        }
      });

      if (step.needsRepair) {
        repairAttempted = true;
        final repairErr = await publicationStore.locked((writeSnapshot) async {
          final graph = _analyze(
            writeSnapshot,
            requireStoreExists: requireStoreExists,
          );
          final records = writeSnapshot.list().toList();
          final plan = _planRepairs(
            graph,
            records,
            mode,
            importTarget: importTarget,
          );
          if (plan.errors.isNotEmpty) {
            return errorResult(code: 1, json: json, diagnostics: plan.errors);
          }
          final recovered = await _recoverEligibleInLock(
            writeSnapshot,
            graph,
            records,
            plan,
            location: location,
            requireStoreExists: requireStoreExists,
          );
          if (recovered.configErrors.isNotEmpty) {
            return errorResult(
              code: 1,
              json: json,
              diagnostics: recovered.configErrors,
            );
          }
          if (recovered.writeError != null) {
            final diags = <Diagnostic>[recovered.writeError!];
            if (recovered.repairedIds.isNotEmpty &&
                writeSnapshot is IndexWriteSnapshot) {
              diags.addAll(
                writeSnapshot.rereadAndRefreshIndex(
                  registry,
                  committedIds: recovered.repairedIds,
                ),
              );
            }
            return errorResult(code: 3, json: json, diagnostics: diags);
          }
          if (recovered.repairedIds.isNotEmpty) {
            final indexErrs = _refreshIndexAfterCommit(
              writeSnapshot: writeSnapshot,
              graph: recovered.graph,
              committedIds: recovered.repairedIds,
            );
            // The next pass reads again and could miss this failure.
            final failures = unreadableReceipts(recovered.graph.diagnostics);
            if (failures.isNotEmpty || indexErrs.isNotEmpty) {
              return errorResult(
                code: indexErrs.isEmpty ? 1 : 3,
                json: json,
                diagnostics: [...failures, ...indexErrs],
              );
            }
          }
          return null;
        });
        if (repairErr != null) {
          return repairErr;
        }
        continue;
      }

      if (step.result != null) {
        return step.result!;
      }

      if (step.stage != null) {
        return await _completeStage(
          publicationStore: publicationStore,
          mode: mode,
          dryRun: dryRun,
          json: json,
          stage: step.stage!,
          initialView: step.initialView!,
          beforeFingerprint: step.fingerprint!,
        );
      }

      final publish = step.publish!;
      final beforeFp = step.fingerprint!;
      final initialView = step.initialView!;
      return await publicationStore.locked((writeSnapshot) async {
        final prepErr = _prepareWriteInLock(writeSnapshot, publish.id);
        final configErr = await verifyConfigurationUnchanged(
          location: publish.id,
          initialSourceDigests: initialSourceDigests,
          rereadSources: rereadSources,
        );
        if (configErr != null) {
          return errorResult(code: 1, json: json, diagnostics: [configErr]);
        }
        if (prepErr != null) {
          return errorResult(code: 1, json: json, diagnostics: [prepErr]);
        }
        final freshRecords = writeSnapshot.list().toList();
        final changed = _snapshotChanged(
          beforeFp,
          writeSnapshot,
          freshRecords,
          Diagnostic(
            location: publish.id,
            rule: 'store.snapshot_changed',
            reason: 'Store snapshot changed before commit; commit aborted without retry.',
            repair: 'Re-run the command.',
          ),
        );
        if (changed.isNotEmpty) {
          return errorResult(code: 1, json: json, diagnostics: changed);
        }
        return await _publishInLock(
          writeSnapshot: writeSnapshot,
          publish: publish,
          existingRecords: freshRecords,
          isolatedEditedPendingRoots: initialView.isolatedEditedPendingRoots,
          viewWarnings: initialView.warnings,
          dryRun: false,
          json: json,
          checkConfig: false,
        );
      });
    }
  }
}

class _GuardedConfiguredWorkflow implements ConfiguredWorkflow {
  _GuardedConfiguredWorkflow({
    required this.base,
    required this.publicationStore,
    required this.nextId,
  }) : _engine = DandoriEngine(
         codec: base.codec,
         registry: base.registry,
         comparison: base.comparison,
         initialSourceDigests: base.initialSourceDigests,
         rereadSources: base.rereadSources,
         warnings: base.warnings,
         publicationStore: publicationStore,
         nextId: nextId,
       );

  final ConfiguredWorkflowRunner base;
  final Store publicationStore;
  final String Function(String prefix)? nextId;
  final DandoriEngine _engine;

  @override
  DocumentCodec get codec => base.codec;

  @override
  Future<Result> run(
    List<String> arguments, {
    required Store store,
    required DateTime Function() now,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
  }) => _engine.run(
    arguments,
    store: store,
    now: now,
    terminal: terminal,
    readText: readText,
  );
}

/// Bind the guard's publication store at construction. The returned runner's
/// run(store: ...) receives the read-only view of that same project.
ConfiguredWorkflow guardedCommands(
  ConfiguredWorkflow configured, {
  required Store publicationStore,
  // Supplies full candidate IDs, before checking occupied and reserved IDs.
  String Function(String prefix)? nextId,
}) {
  if (configured is ConfiguredWorkflowRunner) {
    return _GuardedConfiguredWorkflow(
      base: configured,
      publicationStore: publicationStore,
      nextId: nextId,
    );
  }
  if (configured is _GuardedConfiguredWorkflow) {
    return _GuardedConfiguredWorkflow(
      base: configured.base,
      publicationStore: publicationStore,
      nextId: nextId,
    );
  }
  throw ArgumentError.value(
    configured,
    'configured',
    'Expected a ConfiguredWorkflow created by loadWorkflow.',
  );
}
