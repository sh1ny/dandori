/// Shipped `cycles` and `default` workflow module registrations.
library;

import '../../code_review.dart';
import '../../core/checks.dart';
import '../../core/modules.dart';
import '../../graph.dart';
import '../../integrity.dart';
import '../../release.dart';
import '../../test_lock.dart';
import '../../triage.dart';
import '../../types.dart';
import 'cycles.dart';
import 'open_questions.dart';
import 'plan_review_packet.dart';
import 'plan_review_verdict.dart';
import 'review_config.dart';

const List<String> v1DefaultModuleIds = ['cycles', 'default'];

final InternalWorkflowModule shippedCyclesModule = InternalWorkflowModule(
  id: 'cycles',
  fragments: shippedCycleFragments,
  internalChecks: {
    'reviewCycleSubmit': RegisteredCheck(
      nonNegatable: true,
      validateTransitionBinding: validateCycleOnTargetStep,
      requiresOptionalStructuredField: true,
      replay: replayReviewCycleSubmit,
      prepare: prepareReviewCycleSubmit,
    ),
    'reviewCycleVerdict': RegisteredCheck(
      nonNegatable: true,
      validateTransitionBinding: validateCycleOnSourceStep,
      replay: replayReviewCycleVerdict,
    ),
  },
);

ModuleDescriptionOutput _describeDefaultItemTriage(
  GraphSnapshot graph,
  Item item,
  String id,
  ModuleTarget target,
) {
  final triage = evaluateItemTriage(item, graph.codec);
  if (triage == null) {
    return (
      topLevel: const <String, Object?>{},
      namespaced: const <String, Object?>{},
    );
  }
  final policyState = proposalPolicyStateOf(graph, id);
  final effectiveRisk =
      (policyState != null && policyState.maxRank > triage.effectiveLevel.rank)
      ? policyState.maxLevel!
      : triage.effectiveLevel.id;
  return (
    topLevel: <String, Object?>{
      'tier': triage.tier,
      'risk': effectiveRisk,
      'triage': [
        for (final row in triage.entries)
          <String, Object?>{
            'trigger': row.triggerId,
            'answer': row.answer,
            'location': row.location,
            'reason': row.reason,
            'minimum': row.minimumLevel,
          },
      ],
    },
    namespaced: const <String, Object?>{},
  );
}

final List<RegisteredDescription> _shippedDefaultDescriptions = [
  for (final target in const [ModuleTarget.show, ModuleTarget.next])
    RegisteredDescription(
      moduleId: 'default',
      target: target,
      topLevel: const ['tier', 'risk', 'triage'],
      after: 'skill',
      plainLabels: const {'tier': 'Tier', 'risk': 'Risk'},
      describe: _describeDefaultItemTriage,
    ),
];

final InternalWorkflowModule shippedDefaultModule = InternalWorkflowModule(
  id: 'default',
  workflowFields: const {'reviewers': parseReviewersWorkflowField},
  fragments: shippedDefaultFragments,
  sectionValidators: const {openQuestionsShapeId: validateOpenQuestionsSection},
  internalLockedRecordChecks: const [checkLockedOpenQuestions],
  internalWorkflowValidators: const [
    validateReviewersAndPolicy,
    validateVerdictRoleUniqueness,
  ],
  internalDescriptions: _shippedDefaultDescriptions,
  internalChecks: {
    'distinctReviewer': RegisteredCheck(
      nonNegatable: true,
      replay: (ctx) {
        if (ctx.lastAuthor != null && ctx.actor == ctx.lastAuthor) {
          return Diagnostic(
            location: ctx.id,
            field: ctx.fieldLabel,
            rule: 'evidence.self_review',
            reason:
                'Reviewer (${ctx.actor.person}, ${ctx.actor.agent}) matches latest author at event ${ctx.position}.',
            repair:
                'Have a distinct person or agent review and pass the proposal.',
          );
        }
        return null;
      },
      snapshot: (ctx) {
        final replay = ctx.graph.replays[ctx.id];
        if (ctx.actor != null &&
            replay?.lastAuthor != null &&
            ctx.actor == replay!.lastAuthor) {
          return Diagnostic(
            location: ctx.id,
            field: 'person',
            rule: 'evidence.self_review',
            reason:
                'Self-review refused: actor (${ctx.actor!.person}, ${ctx.actor!.agent}) authored or submitted the latest revision.',
            repair:
                'Have another person or agent review and pass the proposal.',
          );
        }
        return null;
      },
    ),
    'noBlockingQuestions': RegisteredCheck(
      stateInvariant: true,
      snapshot: (ctx) {
        final kindSpec = ctx.graph.kindOf(ctx.id);
        final qSpec = firstOpenQuestionsSection(kindSpec);
        if (qSpec == null) return null;
        final body = ctx.graph.byId[ctx.id]!.item.sections[qSpec.name];
        if (body == null) return null;
        if (parseOpenQuestions(body)) {
          return Diagnostic(
            location: ctx.id,
            field: qSpec.name,
            rule: 'states.blocking_questions',
            reason:
                'Cannot run "${ctx.action}" on "${ctx.id}" while blocking open questions remain.',
            repair: 'Resolve and remove all [blocking] questions before continuing.',
          );
        }
        return null;
      },
    ),
    'reviewVerdict': RegisteredCheck(
      nonNegatable: true,
      validateTransitionBinding: validateCycleOnSourceStep,
      replay: replayReviewVerdict,
      prepare: prepareReviewVerdict,
    ),
    'reviewAdvice': RegisteredCheck(
      nonNegatable: true,
      augmentPrompt: augmentAcceptWithReviewAdvice,
    ),
    'proposalPolicy': RegisteredCheck(
      nonNegatable: true,
      replay: replayProposalPolicy,
      prepare: prepareProposalPolicy,
    ),
    'belowAcceptanceMinimum': RegisteredCheck(
      snapshot: checkBelowAcceptanceMinimum,
    ),
    'proposalAcceptancePolicy': RegisteredCheck(
      nonNegatable: true,
      replay: replayProposalAcceptancePolicy,
      augmentPrompt: augmentAcceptWithProposalPolicy,
    ),
    'needsCodeAcceptance': RegisteredCheck(snapshot: checkNeedsCodeAcceptance),
    'codeReviewAcceptance': RegisteredCheck(
      nonNegatable: true,
      replay: replayCodeReviewAcceptance,
      prepareApprovalAsync: prepareCodeReviewAcceptanceAsync,
    ),
    'codeReviewSubmit': RegisteredCheck(
      nonNegatable: true,
      replay: replayCodeReviewSubmit,
      prepareAsync: prepareCodeReviewSubmitAsync,
    ),
    'codeReviewVerdict': RegisteredCheck(
      nonNegatable: true,
      validateTransitionBinding: validateCycleOnSourceStep,
      replay: replayCodeReviewVerdict,
      prepareAsync: prepareCodeReviewVerdictAsync,
    ),
    'codeReviewReassign': RegisteredCheck(
      nonNegatable: true,
      replay: replayCodeReviewReassign,
      prepare: prepareCodeReviewReassign,
    ),
    'codeReviewAuthorize': RegisteredCheck(
      nonNegatable: true,
      replay: replayCodeReviewAuthorize,
    ),
    'codeReviewRevise': RegisteredCheck(
      nonNegatable: true,
      replay: replayCodeReviewRevise,
    ),
    'codeReviewFinish': RegisteredCheck(
      nonNegatable: true,
      replay: replayCodeReviewFinish,
      prepareAsync: prepareCodeReviewFinishAsync,
    ),
    'codeReviewRelease': RegisteredCheck(snapshot: checkCodeReviewReleaseGate),
    'testLockManifest': RegisteredCheck(
      nonNegatable: true,
      snapshot: checkTestLockManifestSnapshot,
      replay: replayTestLockManifest,
      prepareAsync: prepareTestLockManifestAsync,
    ),
    'testLockGrant': RegisteredCheck(
      nonNegatable: true,
      snapshot: checkTestLockGrantSnapshot,
      replay: replayTestLockGrant,
      prepareApprovalAsync: prepareTestLockGrantAsync,
    ),
    'testLockUpgrade': RegisteredCheck(
      nonNegatable: true,
      snapshot: checkTestLockUpgradeSnapshot,
      replay: replayTestLockUpgrade,
      prepareAsync: prepareTestLockUpgradeAsync,
    ),
    'ancestorTestLocked': RegisteredCheck(
      nonNegatable: true,
      stateInvariant: true,
      snapshot: checkAncestorTestLocked,
    ),
    'testLocked': RegisteredCheck(
      nonNegatable: true,
      stateInvariant: true,
      snapshot: checkTestLocked,
    ),
  },
  internalReadSteps: {
    'reviewPacket': RegisteredReadStep(
      run: runReviewPacketReadStep,
      description: 'Generate the review packet for a submitted item.',
      reviewerOption: 'reviewer',
    ),
    'codeReviewPacket': RegisteredReadStep(
      run: runCodeReviewPacketReadStep,
      description: 'Generate the code review packet for a submitted item.',
      reviewerOption: 'reviewer',
    ),
  },
);

final List<WorkflowModule> shippedModuleCatalog =
    List<WorkflowModule>.unmodifiable([
      shippedCyclesModule,
      shippedDefaultModule,
    ]);
