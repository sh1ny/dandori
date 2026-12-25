/// Shipped `cycles` and `default` workflow module registrations.
library;

import '../../code_review.dart';
import '../../core/checks.dart';
import '../../core/modules.dart';
import '../../discovery.dart'
    show
        formatActiveReadStepHint,
        selectActiveReadOptions,
        waitingTargetTransitionOf;
import '../../graph.dart';
import '../../integrity.dart';
import '../../test_lock.dart';
import '../../triage.dart';
import '../../types.dart';
import '../../core/workflow.dart';
import 'cycles.dart';
import 'format_policy.dart';
import 'lock_config.dart';
import 'open_questions.dart';
import 'plan_review_packet.dart';
import 'plan_review_verdict.dart';
import 'proposal_policy.dart';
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
  final triage = evaluateItemTriage(
    item,
    graph.codec,
    registry: graph.registry,
  );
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

ModuleDescriptionOutput _describeDefaultWaitingParent(
  GraphSnapshot graph,
  Item item,
  String id,
  ModuleTarget target,
) {
  final kindSpec = graph.kindOf(id);
  final targetTransition = waitingTargetTransitionOf(graph, id);
  final reviewState = codeReviewStateOf(graph, id);
  final readHint = formatActiveReadStepHint(
    id,
    selectActiveReadOptions(graph, id),
  );
  final selectedReviewers =
      (reviewState?.latestSubmission?['reviewers'] as List?)
          ?.whereType<Fields>()
          .map((r) => r['id'] as String)
          .toList();
  final isCompletionStep =
      targetTransition != null &&
      kindSpec.doneStatus != null &&
      targetTransition.targetStatuses.contains(kindSpec.doneStatus);
  final ciInfo = (isCompletionStep && reviewState?.latestPassCandidate != null)
      ? <String, Object?>{
          'candidate': reviewState!.latestPassCandidate,
          'runBeforeNextStory': true,
          'dispatchAtPassHead': true,
          'conclusion': null,
        }
      : null;
  final openBlockerIds = <String>[
    if (reviewState != null)
      for (final list in reviewState.openBlockersByRole.values)
        for (final b in list)
          if (b['id'] is String) b['id'] as String,
  ];
  final roundLimit = reviewState?.pinnedPolicy?['roundLimit'] as int?;

  return (
    topLevel: <String, Object?>{
      if (readHint != null) 'review': readHint,
      if (readHint != null &&
          selectedReviewers != null &&
          selectedReviewers.isNotEmpty)
        'reviewers': selectedReviewers,
      if (ciInfo != null) 'ci': ciInfo,
      if (openBlockerIds.isNotEmpty) 'openBlockers': openBlockerIds,
      if (reviewState != null && reviewState.currentRound > 0)
        'round': reviewState.currentRound,
      if (roundLimit != null) 'roundLimit': roundLimit,
    },
    namespaced: const <String, Object?>{},
  );
}

void _formatDefaultWaitingPlain(
  StringBuffer buffer,
  Map<String, Object?> parent,
  String indent,
) {
  if (parent['review'] is String) {
    buffer.writeln('$indent  Review: ${parent['review']}');
  }
  if (parent['openBlockers'] is List) {
    final blockers = (parent['openBlockers'] as List).join(', ');
    buffer.writeln(
      '$indent  Open blockers: $blockers (round ${parent['round']}/${parent['roundLimit']})',
    );
  }
  if (parent['ci'] is Map<String, Object?>) {
    final ci = parent['ci'] as Map<String, Object?>;
    buffer.writeln('$indent  CI candidate: ${ci['candidate']}');
  }
}

ModuleDescriptionOutput _describeDefaultPrimeReadReviewers(
  GraphSnapshot graph,
  Item item,
  String id,
  ModuleTarget target,
) {
  final activeReads = selectActiveReadOptions(graph, id);
  if (activeReads.isEmpty) {
    return (
      topLevel: const <String, Object?>{},
      namespaced: const <String, Object?>{},
    );
  }
  final primary = activeReads.first;
  if (primary.choiceValues.isEmpty) {
    return (
      topLevel: const <String, Object?>{},
      namespaced: const <String, Object?>{},
    );
  }
  return (
    topLevel: <String, Object?>{'reviewers': primary.choiceValues},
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
  RegisteredDescription(
    moduleId: 'default',
    target: ModuleTarget.waiting,
    topLevel: const [
      'review',
      'reviewers',
      'ci',
      'openBlockers',
      'round',
      'roundLimit',
    ],
    after: 'prerequisite',
    formatPlain: _formatDefaultWaitingPlain,
    describe: _describeDefaultWaitingParent,
  ),
  RegisteredDescription(
    moduleId: 'default',
    target: ModuleTarget.prime,
    topLevel: const ['reviewers'],
    after: 'diagnosticCodes',
    plainLabels: const {},
    describe: _describeDefaultPrimeReadReviewers,
  ),
];

const Set<String> _independentReviewChecks = {
  'distinctReviewer',
  'codeReviewSubmit',
  'codeReviewVerdict',
  'codeReviewAcceptance',
};

bool _workflowUsesIndependentReviewCheck(Workflow workflow) {
  for (final kind in workflow.allKindSpecs) {
    for (final transition in kind.effectiveTransitions) {
      for (final checkName in transition.checks) {
        if (_independentReviewChecks.contains(checkName)) return true;
      }
    }
  }
  return false;
}

final List<RegisteredPrimeRule> _shippedDefaultPrimeRules = [
  (
    moduleId: 'default',
    id: 'seek_independent_review',
    after: 'follow_skill_and_checks',
    text: 'Seek an independent reviewer; never review or pass your own work.',
    applies: _workflowUsesIndependentReviewCheck,
  ),
];

final InternalWorkflowModule shippedDefaultModule = InternalWorkflowModule(
  id: 'default',
  fragments: [
    ...shippedDefaultFragments,
    testLockFragment,
    acceptanceMinimumFragment,
    ...formatPolicyFragments,
  ],
  sectionValidators: const {openQuestionsShapeId: validateOpenQuestionsSection},
  internalLockedRecordChecks: const [checkLockedOpenQuestions],
  internalWorkflowValidators: [
    (workflow, _) => validateStepSettings(workflow),
    validateReviewersAndPolicy,
    (workflow, _) => validateVerdictRoleUniqueness(workflow),
    (workflow, _) => validateTestLockBindings(workflow),
    (workflow, _) => validateAcceptanceMinimums(workflow),
    (workflow, _) => validateRaiseRules(workflow),
    (workflow, _) => validateFormatPolicySettings(workflow),
  ],
  internalFormatPolicy: defaultFormatPolicy,
  internalDescriptions: _shippedDefaultDescriptions,
  internalPrimeRules: _shippedDefaultPrimeRules,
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
      depends: ['cycles'],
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
      depends: ['cycles'],
      nonNegatable: true,
      replay: replayCodeReviewSubmit,
      prepareAsync: prepareCodeReviewSubmitAsync,
    ),
    'codeReviewVerdict': RegisteredCheck(
      depends: ['cycles'],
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
    'codeReviewRelease': RegisteredCheck(
      depends: ['cycles'],
      snapshot: checkCodeReviewReleaseGate,
    ),
    'testLockManifest': RegisteredCheck(
      nonNegatable: true,
      snapshot: checkTestLockManifestSnapshot,
      replay: replayTestLockManifest,
      graphInvariant: validateTestLockGraph,
      waitingPriority: isAwaitingTestLock,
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
      choiceOption: 'reviewer',
      actorRole: 'reviewer',
    ),
    'codeReviewPacket': RegisteredReadStep(
      run: runCodeReviewPacketReadStep,
      description: 'Generate the code review packet for a submitted item.',
      choiceOption: 'reviewer',
      choiceLabel: 'reviewers',
      choicePlaceholder: '<role>',
      actorRole: 'reviewer',
      optionChoices: (graph, id) {
        final submission = codeReviewStateOf(graph, id)?.latestSubmission;
        if (submission == null) return null;
        return (submission['reviewers'] as List?)
                ?.whereType<Fields>()
                .map((r) => r['id'])
                .whereType<String>()
                .toList() ??
            const <String>[];
      },
    ),
  },
);

final List<WorkflowModule> shippedModuleCatalog =
    List<WorkflowModule>.unmodifiable([
      shippedCyclesModule,
      shippedDefaultModule,
    ]);
