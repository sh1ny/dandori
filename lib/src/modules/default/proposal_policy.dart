/// Shipped `default` module proposal acceptance policy: the per-format
/// `acceptanceMinimum` setting, the state folded from a record's history, the
/// release gate and the owner's prompt.
library;

import '../../core/checks.dart';
import '../../core/modules.dart';
import '../../core/workflow.dart';
import '../../graph.dart';
import '../../integrity.dart';
import '../../types.dart';
import 'review_config.dart' show defaultModuleId;

const String acceptanceMinimumKey = 'acceptanceMinimum';

/// The level at which a format's proposals need owner acceptance.
final ModuleFragment acceptanceMinimumFragment = ModuleFragment(
  scope: ModuleScope.format,
  key: acceptanceMinimumKey,
  scalar: const ModuleField(type: String, patchable: true),
  // [validateAcceptanceMinimums] checks the value for YAML and Dart alike.
  decode: (node) => node.value,
);

/// Returns the level ID set on exactly the format version [kind] describes, or
/// null when it has none.
String? acceptanceMinimumOf(Workflow workflow, KindSpec kind) {
  final value = workflow.extension(
    defaultModuleId,
    acceptanceMinimumKey,
    path: 'kinds[id=${kind.name}].formats[id=${kind.formatId}]',
  );
  return value is String ? value : null;
}

/// Validates that every supplied `acceptanceMinimum` names a declared level.
///
/// Reads the supplied values, not the kinds, so that a null or a value on any
/// format version a Dart host can resolve is checked too.
Diagnostic? validateAcceptanceMinimums(Workflow workflow) {
  final supplied =
      workflow.scopedExtensions[defaultModuleId]?[acceptanceMinimumKey];
  if (supplied == null) return null;
  for (final MapEntry(key: path, :value) in supplied.entries) {
    final problem = value is! String
        ? 'must be a String, got ${value.runtimeType}'
        : value.trim().isEmpty
        ? 'must not be blank'
        : workflow.levelById(value) == null
        ? 'is "$value", which is not a declared level'
        : null;
    if (problem == null) continue;
    return Diagnostic(
      location: path,
      field: acceptanceMinimumKey,
      rule: 'proposal.invalid_minimum',
      reason: 'Field "$path.$acceptanceMinimumKey" $problem.',
      repair:
          'Set "$acceptanceMinimumKey" to a level ID declared in "levels", or remove it.',
    );
  }
  return null;
}

/// Replay state key for pinned proposal acceptance policy and retained risk
/// floor.
const String proposalPolicyStateKey = 'proposalPolicy';

/// Replay state for pinned proposal acceptance policy and retained risk floor.
class ProposalPolicyReplayState implements PinnedWorkflowSources {
  int maxRank = 0;
  String? maxLevel;
  List<String> levelSources = const [];
  Fields? pinnedPolicy;
  bool ownerAccepted = false;

  @override
  List<({String name, String sha256})> get pinnedWorkflowSources {
    final sources = pinnedPolicy?['sources'];
    return List.unmodifiable([
      if (sources is List)
        for (final source in sources)
          if (source case <String, Object?>{
            'name': final String name,
            'sha256': final String sha256,
          })
            (name: name, sha256: sha256),
    ]);
  }
}

ProposalPolicyReplayState proposalPolicyStateFor(Map<String, Object?> state) =>
    state.putIfAbsent(proposalPolicyStateKey, ProposalPolicyReplayState.new)
        as ProposalPolicyReplayState;

ProposalPolicyReplayState? proposalPolicyStateOf(
  GraphSnapshot graph,
  String id,
) {
  final replay = graph.replays[id];
  if (replay == null) return null;
  final raw = replay.state[proposalPolicyStateKey];
  return raw is ProposalPolicyReplayState ? raw : null;
}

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
