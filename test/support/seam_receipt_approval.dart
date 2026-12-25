import 'package:dandori/src/code_review.dart'
    show prepareCodeReviewAcceptanceAsync, replayCodeReviewAcceptance;
import 'package:dandori/src/core/checks.dart'
    show
        TransitionAsyncPrepareContext,
        ReplayCheckContext,
        buildRegistryForModules;
import 'package:dandori/src/graph.dart';

import 'seam_receipts.dart';

void approvalCases() {
  Future<Scene> raised() async {
    final c = await ready(
      test: 'check();\n' * 120,
      extra: {'lib/scan.dart': 'call();\n' * 100},
      code: original,
    );
    await c.submit();
    expect(c.status, 'awaiting-code-acceptance');
    return c;
  }

  test('compat: real late acceptance records the promised children', () async {
    final c = await raised();
    c.s.answer = 'accept ${c.id}';
    final accepted = data(await c.s.write('accept', c.id));
    expect(
      (accepted['codeAcceptance'] as Fields)['generatedChildren'],
      children(c).map(idOf),
    );
    await reopen(c);
  });
  for (final mode in ['absent', 'empty', 'ordered', 'ordinary']) {
    test(
      '${mode == 'ordinary' ? 'red' : 'compat'}: live and offline approval of $mode IDs',
      () async {
        final c = await raised();
        final runner = c.s.runner as ConfiguredWorkflowRunner;
        final g = analyzeGraph(
          c.s.store.rows,
          runner.codec,
          registry: runner.registry,
        );
        expect(g.diagnostics, isEmpty);
        final events = [
          for (final event in c.events) {...event},
        ];
        final release = events.singleWhere((e) => e.containsKey('release'));
        final ids = mode == 'empty' ? <String>[] : [second, first, second];
        if (mode == 'absent') {
          release.remove('release');
        } else {
          release['release'] = receipt(ids.map(entry).toList());
        }
        // Project over the same successfully replayed submission. Neither the
        // actual child nor a re-derived list has the requested order or shape.
        final item = change(c.s.item(c.id), fields: {'history': events});
        final view = GraphSnapshot(
          codec: g.codec,
          registry: mode == 'ordinary'
              ? buildRegistryForModules([])
              : g.registry,
          byId: {...g.byId, c.id: saved(item)},
          replays: g.replays,
          rootPlanById: g.rootPlanById,
          childrenByParent: g.childrenByParent,
          designBlocksByPlan: g.designBlocksByPlan,
          orderedIds: g.orderedIds,
          kindCounts: g.kindCounts,
          diagnostics: g.diagnostics,
        );
        final kind = view.kindOf(c.id);
        final transition = kind.transitionFor('accept', c.status)!;
        const actor = ActorPair(owner, null);
        final result = await prepareCodeReviewAcceptanceAsync(
          TransitionAsyncPrepareContext(
            graph: view,
            id: c.id,
            transition: transition,
            actor: actor,
            cliOptions: {},
            rawInput: null,
            comparison: c.git,
          ),
        );
        expect(result.diagnostics, isEmpty);
        final report = result.eventFields['acceptance'] as Fields;
        final replay = g.replays[c.id]!;
        final absent = mode == 'ordinary' || mode == 'absent';
        for (final payload in [
          report,
          result.approvalSubject!,
          result.extraResultData['codeAcceptance'] as Fields,
        ]) {
          if (absent) {
            expect(payload, isNot(contains('generatedChildren')));
          } else {
            expect(payload['generatedChildren'], ids);
          }
        }
        final printed = RegExp(r't-[a-f0-9]{32}')
            .allMatches(result.promptSection!)
            .map((m) => m[0]);
        expect(printed, absent ? <String>[] : ids);
        final calls = c.git.calls;
        replayWith(Fields value) => replayCodeReviewAcceptance(
          ReplayCheckContext(
            id: c.id,
            position: events.length + 1,
            fieldLabel: 'history',
            action: 'accept',
            actor: actor,
            event: {'acceptance': value},
            lastAuthor: replay.lastAuthor,
            latestPassPosition: replay.latestPassPosition,
            latestPassLocks: replay.latestPassLocks,
            workflow: view.workflow,
            item: item,
            codec: view.codec,
            kindSpec: kind,
            transition: transition,
            statusEntryPosition: replay.currentStatusPosition,
            state: {...replay.state},
            registry: view.registry,
          ),
        );
        if (!absent) {
          final wrong = {...report};
          if (ids.isEmpty) {
            wrong.remove('generatedChildren');
          } else {
            wrong['generatedChildren'] = [second, second, first];
          }
          for (final invalid in [
            wrong,
            {
              ...report,
              'generatedChildren': [...ids, third],
            },
          ]) {
            final error = replayWith(invalid)!;
            expect(
              [error.rule, error.field],
              [
                'code_review.acceptance_mismatch',
                'history.report.generatedChildren',
              ],
            );
          }
        }
        expect(
          replayWith({
            ...report,
            if (absent) 'generatedChildren': [third],
          }),
          isNull,
        );
        expect(c.git.calls, calls);
      },
    );
  }
}
