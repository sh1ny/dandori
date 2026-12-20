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

class GuardedView {
  const GuardedView({
    required this.graph,
    required this.records,
    required this.fingerprint,
  });

  final GraphSnapshot graph;
  final List<Stored> records;
  final List<SnapshotFingerprintEntry> fingerprint;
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

class GuardedHandoff<T> extends GuardedDecision {
  GuardedHandoff(this.payload);
  final T payload;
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
  return entries;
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

  Future<({GraphSnapshot graph, Diagnostic? error})> _recoverInLock(
    Snapshot writeSnapshot,
    GraphSnapshot graph, {
    required String location,
    required bool requireStoreExists,
  }) async {
    final pending = inspectPendingReleases(graph);
    if (pending.isEmpty) return (graph: graph, error: null);
    final configErr = await verifyConfigurationUnchanged(
      location: location,
      initialSourceDigests: initialSourceDigests,
      rereadSources: rereadSources,
    );
    if (configErr != null) return (graph: graph, error: configErr);
    for (final p in pending) {
      final rec = reconstructMissingChildren(graph, p.rootId);
      if (rec.error != null) return (graph: graph, error: rec.error);
      for (final child in rec.missingChildren) {
        await writeSnapshot.create(child);
      }
    }
    return (
      graph: _analyze(writeSnapshot, requireStoreExists: requireStoreExists),
      error: null,
    );
  }

  Future<({Result? result, T? handoff})> execute<T>({
    required Store readStore,
    required Store publicationStore,
    required GuardedMode mode,
    required bool dryRun,
    required bool json,
    required String location,
    required FutureOr<GuardedDecision> Function(GuardedView view) decide,
  }) async {
    final requireStoreExists = mode != GuardedMode.createRoot;

    if (identical(readStore, publicationStore)) {
      return await publicationStore.locked((snapshot) async {
        var graph = _analyze(snapshot, requireStoreExists: requireStoreExists);
        final initialErrors = _checkInitialGraph(graph, mode);
        if (initialErrors.isNotEmpty) {
          return (
            result: errorResult(
              code: 1,
              json: json,
              diagnostics: initialErrors,
            ),
            handoff: null,
          );
        }
        if (!dryRun) {
          final recovered = await _recoverInLock(
            snapshot,
            graph,
            location: location,
            requireStoreExists: requireStoreExists,
          );
          if (recovered.error != null) {
            return (
              result: errorResult(
                code: 1,
                json: json,
                diagnostics: [recovered.error!],
              ),
              handoff: null,
            );
          }
          graph = recovered.graph;
        }
        final records = snapshot.list().toList();
        final view = GuardedView(
          graph: graph,
          records: records,
          fingerprint: snapshotFingerprint(records),
        );
        final decision = await decide(view);
        switch (decision) {
          case GuardedDone(:final result):
            return (result: result, handoff: null);
          case GuardedHandoff<T>(:final payload):
            return (result: null, handoff: payload);
          case GuardedHandoff():
            throw StateError('Unexpected handoff payload type');
          case GuardedPublish():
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
                result: errorResult(
                  code: 1,
                  json: json,
                  diagnostics: validation.diagnostics,
                ),
                handoff: null,
              );
            }
            if (dryRun) {
              return (
                result: decision.onCommitted(
                  GuardedCommitted(
                    id: decision.id,
                    revision: validation.revision!,
                    preview: true,
                  ),
                ),
                handoff: null,
              );
            }
            final configErr = await verifyConfigurationUnchanged(
              location: decision.id,
              initialSourceDigests: initialSourceDigests,
              rereadSources: rereadSources,
            );
            if (configErr != null) {
              return (
                result: errorResult(
                  code: 1,
                  json: json,
                  diagnostics: [configErr],
                ),
                handoff: null,
              );
            }
            final stored = decision.replaceId == null
                ? await snapshot.create(decision.candidate)
                : await snapshot.replace(
                    decision.replaceId!,
                    decision.expectedRevision!,
                    decision.candidate,
                  );
            for (final child in decision.generatedChildren) {
              await snapshot.create(child);
            }
            final afterGraph = decision.needAfterGraph
                ? _analyze(snapshot, requireStoreExists: true)
                : null;
            return (
              result: decision.onCommitted(
                GuardedCommitted(
                  id: decision.id,
                  revision: stored.revision,
                  preview: false,
                  stored: stored,
                  afterGraph: afterGraph,
                ),
              ),
              handoff: null,
            );
        }
      });
    }

    var repairAttempted = false;
    while (true) {
      final step = await readStore.locked((readSnapshot) async {
        final graph = _analyze(
          readSnapshot,
          requireStoreExists: requireStoreExists,
        );
        final initialErrors = _checkInitialGraph(graph, mode);
        if (initialErrors.isNotEmpty) {
          return (
            needsRepair: false,
            result: errorResult(
              code: 1,
              json: json,
              diagnostics: initialErrors,
            ),
            handoff: null as T?,
            publish: null as GuardedPublish?,
            fingerprint: null as List<SnapshotFingerprintEntry>?,
          );
        }
        if (!dryRun &&
            !repairAttempted &&
            inspectPendingReleases(graph).isNotEmpty) {
          return (
            needsRepair: true,
            result: null as Result?,
            handoff: null as T?,
            publish: null as GuardedPublish?,
            fingerprint: null as List<SnapshotFingerprintEntry>?,
          );
        }
        final records = readSnapshot.list().toList();
        final fp = snapshotFingerprint(records);
        final view = GuardedView(
          graph: graph,
          records: records,
          fingerprint: fp,
        );
        final decision = await decide(view);
        switch (decision) {
          case GuardedDone(:final result):
            return (
              needsRepair: false,
              result: result,
              handoff: null as T?,
              publish: null as GuardedPublish?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          case GuardedHandoff<T>(:final payload):
            return (
              needsRepair: false,
              result: null as Result?,
              handoff: payload,
              publish: null as GuardedPublish?,
              fingerprint: null as List<SnapshotFingerprintEntry>?,
            );
          case GuardedHandoff():
            throw StateError('Unexpected handoff payload type');
          case GuardedPublish():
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
                handoff: null as T?,
                publish: null as GuardedPublish?,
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
                handoff: null as T?,
                publish: null as GuardedPublish?,
                fingerprint: null as List<SnapshotFingerprintEntry>?,
              );
            }
            return (
              needsRepair: false,
              result: null as Result?,
              handoff: null as T?,
              publish: decision,
              fingerprint: fp,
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
          if (recovered.error != null) {
            return errorResult(
              code: 1,
              json: json,
              diagnostics: [recovered.error!],
            );
          }
          return null;
        });
        if (repairErr != null) {
          return (result: repairErr, handoff: null);
        }
        continue;
      }

      if (step.result != null || step.handoff != null) {
        return (result: step.result, handoff: step.handoff);
      }

      final publish = step.publish!;
      final beforeFp = step.fingerprint!;
      return await publicationStore.locked((writeSnapshot) async {
        final configErr = await verifyConfigurationUnchanged(
          location: publish.id,
          initialSourceDigests: initialSourceDigests,
          rereadSources: rereadSources,
        );
        if (configErr != null) {
          return (
            result: errorResult(code: 1, json: json, diagnostics: [configErr]),
            handoff: null,
          );
        }
        final freshRecords = writeSnapshot.list().toList();
        if (!snapshotsEqual(beforeFp, snapshotFingerprint(freshRecords))) {
          return (
            result: errorResult(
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
            ),
            handoff: null,
          );
        }
        final validation = validateCandidateInGraph(
          codec: codec,
          registry: registry,
          candidate: publish.candidate,
          existingRecords: freshRecords,
          replaceId: publish.replaceId,
          extraCreated: publish.generatedChildren,
        );
        if (validation.diagnostics.isNotEmpty) {
          return (
            result: errorResult(
              code: 1,
              json: json,
              diagnostics: validation.diagnostics,
            ),
            handoff: null,
          );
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
        return (
          result: publish.onCommitted(
            GuardedCommitted(
              id: publish.id,
              revision: stored.revision,
              preview: false,
              stored: stored,
              afterGraph: afterGraph,
            ),
          ),
          handoff: null,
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
