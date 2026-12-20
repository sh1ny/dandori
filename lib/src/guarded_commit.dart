import 'dart:async';

import 'package:crypto/crypto.dart';

import 'checks.dart';
import 'codec.dart';
import 'configuration.dart' show ConfiguredWorkflow, WorkflowSource;
import 'engine.dart' show DandoriEngine;
import 'graph.dart';
import 'integrity.dart';
import 'release.dart';
import 'store.dart';
import 'types.dart';
import 'workflow.dart';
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
    implements DiagnosticSnapshot {
  const _ReadOnlyDiagnosticSnapshot(DiagnosticSnapshot super.inner);

  DiagnosticSnapshot get _diag => _inner as DiagnosticSnapshot;

  @override
  bool get storeExists => _diag.storeExists;

  @override
  String get storeRoot => _diag.storeRoot;

  @override
  List<Diagnostic> get storeDiagnostics => _diag.storeDiagnostics;
}

class GuardedView {
  const GuardedView({required this.graph, required this.records});

  final GraphSnapshot graph;
  final List<Stored> records;
}

class GuardedCommitted {
  const GuardedCommitted({
    required this.id,
    required this.revision,
    required this.preview,
    this.stored,
    this.afterGraph,
  });

  final String id;
  final String revision;
  final bool preview;
  final Stored? stored;
  final GraphSnapshot? afterGraph;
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
}) {
  final workflow = codec.workflow;
  final String encoded;
  try {
    encoded = codec.encode(candidate);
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
  for (final child in extraCreated) {
    final String childEncoded;
    try {
      childEncoded = codec.encode(child);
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
    }
    extraStored.add((
      item: child,
      revision: codec.sha256Hex(childEncoded),
      changed: const [],
    ));
  }

  final nextRecords = <Stored>[
    for (final r in existingRecords)
      if (replaceId == null || r.item.fields['id'] != replaceId) r,
    candidateStored,
    ...extraStored,
  ];
  final nextGraph = analyzeGraph(nextRecords, codec, registry: registry);
  return (revision: revision, diagnostics: nextGraph.diagnostics);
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
    required FutureOr<GuardedDecision> Function(GuardedView view) decide,
  }) => _guard.execute(
    readStore: _readStore,
    publicationStore: _publicationStore,
    mode: mode,
    dryRun: dryRun,
    json: json,
    location: location,
    decide: decide,
  );
}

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

  List<Diagnostic> _checkInitialGraph(GraphSnapshot graph, GuardedMode mode) {
    if (mode == GuardedMode.importRecord) {
      return [
        for (final d in graph.diagnostics)
          if (d.rule == 'store.not_found') d,
      ];
    }
    return graph.isValid ? const <Diagnostic>[] : graph.diagnostics;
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

  Future<({GraphSnapshot graph, List<Diagnostic> errors})> _recoverInLock(
    Snapshot writeSnapshot,
    GraphSnapshot graph, {
    required String location,
    required bool requireStoreExists,
  }) async {
    final index = indexReleaseReceipts(graph);
    final pendingRoots = [
      for (final id in graph.orderedIds)
        if (index.byRoot[id] != null &&
            (index.byRoot[id]!.missing.isNotEmpty ||
                index.byRoot[id]!.errors.isNotEmpty))
          id,
    ];
    if (pendingRoots.isEmpty) {
      return (graph: graph, errors: const <Diagnostic>[]);
    }
    final configErr = await verifyConfigurationUnchanged(
      location: location,
      initialSourceDigests: initialSourceDigests,
      rereadSources: rereadSources,
    );
    if (configErr != null) {
      return (graph: graph, errors: [configErr]);
    }
    final toCreate = <Item>[];
    for (final rootId in pendingRoots) {
      final rec = reconstructPendingRelease(graph, rootId, index: index);
      if (rec.errors.isNotEmpty) {
        return (graph: graph, errors: rec.errors);
      }
      toCreate.addAll(rec.missingChildren);
    }
    for (final child in toCreate) {
      await writeSnapshot.create(child);
    }
    return (
      graph: _analyze(writeSnapshot, requireStoreExists: requireStoreExists),
      errors: const <Diagnostic>[],
    );
  }

  Future<Result> _publishInLock({
    required Snapshot writeSnapshot,
    required GuardedPublish publish,
    required List<Stored> existingRecords,
    required bool dryRun,
    required bool json,
    required bool checkConfig,
  }) async {
    final validation = validateCandidateInGraph(
      codec: codec,
      registry: registry,
      candidate: publish.candidate,
      existingRecords: existingRecords,
      replaceId: publish.replaceId,
      extraCreated: publish.generatedChildren,
    );
    if (validation.diagnostics.isNotEmpty) {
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
    final stored = publish.replaceId == null
        ? await writeSnapshot.create(publish.candidate)
        : await writeSnapshot.replace(
            publish.replaceId!,
            publish.expectedRevision!,
            publish.candidate,
          );
    for (final child in publish.generatedChildren) {
      await writeSnapshot.create(child);
    }
    final afterGraph = publish.needAfterGraph
        ? _analyze(writeSnapshot, requireStoreExists: true)
        : null;
    return publish.onCommitted(
      GuardedCommitted(
        id: publish.id,
        revision: stored.revision,
        preview: false,
        stored: stored,
        afterGraph: afterGraph,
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
      if (!snapshotsEqual(
        beforeFingerprint,
        snapshotFingerprint(freshRecords),
      )) {
        return errorResult(
          code: 1,
          json: json,
          diagnostics: [
            Diagnostic(
              location: stage.location,
              rule: 'store.snapshot_changed',
              reason:
                  'Store snapshot changed while "${stage.commandLabel}" was running; commit aborted without retry.',
              repair: 'Re-run "${stage.commandLabel}".',
            ),
          ],
        );
      }
      final freshGraph = _analyze(
        writeSnapshot,
        requireStoreExists: requireStoreExists,
      );
      final freshInitialErrors = _checkInitialGraph(freshGraph, mode);
      if (freshInitialErrors.isNotEmpty) {
        return errorResult(
          code: 1,
          json: json,
          diagnostics: freshInitialErrors,
        );
      }
      final freshView = GuardedView(graph: freshGraph, records: freshRecords);
      final finalDecision = await continuation.onFreshGraph!(freshView);
      switch (finalDecision) {
        case GuardedDone(:final result):
          return result;
        case GuardedPublish():
          return await _publishInLock(
            writeSnapshot: writeSnapshot,
            publish: finalDecision,
            existingRecords: freshRecords,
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
    required FutureOr<GuardedDecision> Function(GuardedView view) decide,
  }) async {
    final requireStoreExists = mode != GuardedMode.createRoot;
    final singleStore = identical(readStore, publicationStore);

    var repairAttempted = false;
    while (true) {
      final step = await readStore.locked((snapshot) async {
        var graph = _analyze(snapshot, requireStoreExists: requireStoreExists);
        final initialErrors = _checkInitialGraph(graph, mode);
        if (initialErrors.isNotEmpty) {
          return (
            needsRepair: false,
            result: errorResult(
              code: 1,
              json: json,
              diagnostics: initialErrors,
            ),
            stage: null as GuardedStage?,
            publish: null as GuardedPublish?,
            initialView: null as GuardedView?,
            fingerprint: null as List<SnapshotFingerprintEntry>?,
          );
        }

        if (!dryRun &&
            !repairAttempted &&
            inspectPendingReleases(graph).isNotEmpty) {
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
          final recovered = await _recoverInLock(
            snapshot,
            graph,
            location: location,
            requireStoreExists: requireStoreExists,
          );
          if (recovered.errors.isNotEmpty) {
            return (
              needsRepair: false,
              result: errorResult(
                code: 1,
                json: json,
                diagnostics: recovered.errors,
              ),
              stage: null as GuardedStage?,
              publish: null as GuardedPublish?,
              initialView: null as GuardedView?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          }
          graph = recovered.graph;
        }

        final records = snapshot.list().toList();
        final view = GuardedView(graph: graph, records: records);
        final decision = await decide(view);
        switch (decision) {
          case GuardedDone(:final result):
            return (
              needsRepair: false,
              result: result,
              stage: null as GuardedStage?,
              publish: null as GuardedPublish?,
              initialView: null as GuardedView?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          case GuardedStage():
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
                dryRun: dryRun,
                json: json,
                checkConfig: true,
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
          final initialErrors = _checkInitialGraph(graph, mode);
          if (initialErrors.isNotEmpty) {
            return errorResult(code: 1, json: json, diagnostics: initialErrors);
          }
          final recovered = await _recoverInLock(
            writeSnapshot,
            graph,
            location: location,
            requireStoreExists: requireStoreExists,
          );
          if (recovered.errors.isNotEmpty) {
            return errorResult(
              code: 1,
              json: json,
              diagnostics: recovered.errors,
            );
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
        if (!snapshotsEqual(beforeFp, snapshotFingerprint(freshRecords))) {
          return errorResult(
            code: 1,
            json: json,
            diagnostics: [
              Diagnostic(
                location: publish.id,
                rule: 'store.snapshot_changed',
                reason: 'Store snapshot changed before commit; commit aborted without retry.',
                repair: 'Re-run the command.',
              ),
            ],
          );
        }
        return await _publishInLock(
          writeSnapshot: writeSnapshot,
          publish: publish,
          existingRecords: freshRecords,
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
