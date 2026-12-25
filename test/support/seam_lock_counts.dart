import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;
import 'package:dandori/src/core/checks.dart';
import 'package:dandori/src/core/workflow.dart' show TransitionSpec;
import 'package:dandori/src/graph.dart';
import 'package:dandori/src/modules/default/shipped_modules.dart';
import 'package:dandori/src/test_lock.dart';

import 'planning.dart';
import 'seam_internal.dart';

export 'package:dandori/src/core/checks.dart'
    show RegisteredCheck, InternalWorkflowModule;
export 'package:dandori/src/graph.dart' show analyzeGraph, GraphSnapshot;
export 'package:dandori/src/core/workflow.dart' show TransitionSpec;

// A missing optional constructor parameter should fail only dispatch tests,
// not prevent unrelated live and offline behavior from running on the base.
RegisteredCheck observe({
  List<Diagnostic> Function(GraphSnapshot)? whole,
  bool Function(GraphSnapshot, String, TransitionSpec)? priority,
  SnapshotCheckFn? snapshot,
  bool invariant = false,
}) => Function.apply(RegisteredCheck.new, [], {
  if (whole != null) #graphInvariant: whole,
  if (priority != null) #waitingPriority: priority,
  #snapshot: snapshot,
  #stateInvariant: invariant,
}) as RegisteredCheck;

class _Ownership extends TestLockReplayState {
  int lookups = 0;
  @override
  ({String? task, bool? introduced}) effectiveAssociationFor(Fields entry) {
    lookups++;
    return super.effectiveAssociationFor(entry);
  }
}

// The base engine can run this probe too. Its direct calls bypass these
// getters, so the count fails rather than suppressing the other observations.
class _Manifest extends RegisteredCheck {
  _Manifest(RegisteredCheck original, Counts calls)
    : graphInvariant = ((GraphSnapshot g) {
        calls.whole.add(g);
        final result =
            (original as dynamic).graphInvariant(g) as List<Diagnostic>;
        for (final id in g.byId.keys) {
          final state = testLockStateOf(g, id);
          if (state is _Ownership) calls.lookups[id] = state.lookups;
        }
        return result;
      }),
      waitingPriority = ((GraphSnapshot g, String id, TransitionSpec t) {
        calls.priorities.add(g);
        return (original as dynamic).waitingPriority(g, id, t) as bool;
      }),
      super(
        nonNegatable: true,
        prepareAsync: original.prepareAsync,
        snapshot: (ctx) {
          calls.targets.add(ctx.graph);
          return original.snapshot!(ctx);
        },
        replay: (ctx) {
          calls.folds++;
          ctx.state.putIfAbsent(testLockStateKey, _Ownership.new);
          return original.replay!(ctx);
        },
      );
  final List<Diagnostic> Function(GraphSnapshot) graphInvariant;
  final bool Function(GraphSnapshot, String, TransitionSpec) waitingPriority;
}

class Counts {
  final whole = <GraphSnapshot>[],
      priorities = <GraphSnapshot>[],
      targets = <GraphSnapshot>[],
      activations = <GraphSnapshot>[];
  final lookups = <String, int>{};
  int folds = 0;
  void bind(Scene c) {
    final m = shippedDefaultModule;
    final lock = m.internalChecks['testLockManifest']!;
    final start = m.internalChecks['ancestorTestLocked']!;
    final manifest = _Manifest(lock, this);
    final copy = InternalWorkflowModule(
      id: m.id,
      workflowFields: m.workflowFields,
      fragments: m.fragments,
      sectionValidators: m.sectionValidators,
      internalDescriptions: m.internalDescriptions,
      internalPrimeRules: m.internalPrimeRules,
      internalWorkflowValidators: m.internalWorkflowValidators,
      internalFormatPolicy: m.internalFormatPolicy,
      internalLockedRecordChecks: m.internalLockedRecordChecks,
      internalReadSteps: m.internalReadSteps,
      internalChecks: {
        ...m.internalChecks,
        'testLockManifest': manifest,
        'ancestorTestLocked': RegisteredCheck(
          stateInvariant: true,
          nonNegatable: true,
          snapshot: (ctx) {
            if (ctx.action == 'start') activations.add(ctx.graph);
            return start.snapshot!(ctx);
          },
        ),
      },
    );
    final registry = buildRegistryForModules([shippedCyclesModule, copy]);
    c.s.runner = ConfiguredWorkflowRunner(
      codec: CoreMarkdownCodec(
        workflow: c.s.runner.codec.workflow,
        sectionValidators: registry.sectionValidators,
        boundRegistry: registry,
      ),
      registry: registry,
      comparison: c.git,
    );
  }
}
