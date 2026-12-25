import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;
import 'package:dandori/src/core/checks.dart';
import 'package:dandori/src/modules/default/shipped_modules.dart';

import 'planning.dart';
import 'seam_internal.dart';
import 'seam_lock_counts.dart' show Counts;
import 'seam_proposal_output.dart';

void countCases() {
  for (final code in [false, true]) {
    for (final prime in [false, true]) {
      test(
        'active choices vs guard evaluations code=$code prime=$prime',
        () async {
          final c = await fixedProposal();
          final s = c.s;
          await s.write('submit', root, agent: author);
          if (code) {
            await releaseWork(c);
            checkout(c, other, {spec: assertion});
            await lockFiles(c);
            await completeGenerated(c);
            checkout(c, candidate, {spec: assertion});
            await c.submit();
          }
          final m = shippedDefaultModule;
          final key = code ? 'codeReviewPacket' : 'reviewPacket';
          final step = m.internalReadSteps[key]!;
          final guard = m.internalChecks['distinctReviewer']!;
          final policy = m.internalChecks['proposalPolicy']!;
          final verdict = m.internalChecks['codeReviewVerdict']!;
          final choices = <Object>[], checks = <Object>[];
          var folds = 0;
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
            internalReadSteps: {
              ...m.internalReadSteps,
              key: RegisteredReadStep(
                run: step.run,
                actorRole: step.actorRole,
                description: step.description,
                choiceLabel: step.choiceLabel,
                choicePlaceholder: step.choicePlaceholder,
                choiceOption: step.choiceOption,
                optionChoices: (g, id) {
                  if (id == root) choices.add(g);
                  return step.optionChoices?.call(g, id);
                },
              ),
            },
            internalChecks: {
              ...m.internalChecks,
              'proposalPolicy': RegisteredCheck(
                nonNegatable: true,
                prepare: (_) => fail('display prepared evidence'),
                replay: (ctx) {
                  folds++;
                  return policy.replay!(ctx);
                },
              ),
              'distinctReviewer': RegisteredCheck(
                nonNegatable: true,
                replay: guard.replay,
                snapshot: (ctx) {
                  if (ctx.id == root) checks.add(ctx.graph);
                  return guard.snapshot!(ctx);
                },
              ),
              'codeReviewVerdict': RegisteredCheck(
                nonNegatable: true,
                depends: verdict.depends,
                validateTransitionBinding: verdict.validateTransitionBinding,
                replay: verdict.replay,
                prepareAsync: verdict.prepareAsync,
                snapshot: (ctx) {
                  if (ctx.id == root) checks.add(ctx.graph);
                  return verdict.snapshot?.call(ctx);
                },
              ),
            },
          );
          final registry = buildRegistryForModules([shippedCyclesModule, copy]);
          s.runner = ConfiguredWorkflowRunner(
            codec: CoreMarkdownCodec(
              workflow: s.runner.codec.workflow,
              sectionValidators: registry.sectionValidators,
              boundRegistry: registry,
            ),
            registry: registry,
            comparison: c.git,
          );
          final before = c.git.calls;
          final result = await s.run(
            prime ? ['prime', '--person', owner] : ['show', root],
          );
          expect(result.out, contains(root));
          expect(c.git.calls, before);
          expect(folds, 1);
          expect(checks, hasLength(1));
          expect(choices, hasLength(prime ? 2 : 1));
          expect(choices, everyElement(same(checks.single)));
        },
      );
    }
  }
  for (final blocked in [false, true]) {
    test('proposal lock waiting priority and source eligibility blocked=$blocked', () async {
      final c = await released();
      if (blocked) await c.s.write('block', c.id, reason: 'Pause');
      final counts = Counts()..bind(c);
      final before = c.git.calls;
      final info = data(await c.s.run(['next']));
      expect(
        rows(info, 'parents').singleWhere((r) => r['id'] == c.id)['command'],
        'dandori lock-tests ${c.id} --person $owner --revision ${c.s.revision(c.id)} --text-file FILE',
      );
      expect(counts.priorities, hasLength(2));
      expect(counts.priorities.first, same(counts.priorities.last));
      expect(counts.targets, hasLength(blocked ? 0 : 1));
      expect(c.git.calls, before);
    });
  }
}
