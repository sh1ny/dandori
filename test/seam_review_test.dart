import 'support/seam_internal.dart';

import 'support/planning.dart';

WorkflowSource _selected(String ids) => source(
  '${utf8.decode(bundledWorkflowBytes).trimRight()}\nmodules: [$ids]\n',
  'default.yaml',
);

void main() {
  test('cycles alone support a custom step but install no packet or questions', () async {
    final custom =
        chapter.replaceFirst(
          'status: checking}',
          'status: checking, cycle: copy}',
        ) +
        'modules: [cycles]\nreviewCycles:\n  copy: {rounds: 7, legacyRounds: 2}\n';
    final b = Book(await compileBook(yaml: custom));
    await b.run(createChapter());
    await b.move('submit', agent: author);
    expect(b.item.fields['status'], 'checking');
    await b.run(['check']);
    await expectLater(
      compileBook(
        yaml: custom.replaceFirst('shape: prose', 'shape: openQuestions'),
      ),
      throwsFormatException,
    );
    await expectLater(
      loadWorkflow(project: _selected('default')),
      throwsFormatException,
    );
  });
  test(
    'explicit registrations preserve every submission, decision and lock',
    () async {
      final original = Project(await loadWorkflow(), [proposal()]);
      final selected = Project(
        await loadWorkflow(project: _selected('cycles, default')),
        [proposal()],
      );
      final prefixes = <String>[];
      for (final s in [original, selected]) {
        var position = 0;
        Future<void> compare() async {
          final item = s.item(planId);
          final bytes = s.runner.codec.encode(item);
          if (identical(s, original)) {
            prefixes.add(bytes);
          } else {
            expect(bytes, prefixes[position]);
          }
          position++;
          final decoded = s.runner.codec.decode(bytes);
          final replay = replayRecordHistory(
            decoded.item,
            s.runner.codec,
            planOwner: owner,
          );
          expect(replay.diagnostics, isEmpty);
          expect(replay.status, item.fields['status']);
          expect(replay.activeLocks, item.fields['locks']);
          expect(history(decoded.item), history(item));
          await s.run(['check']);
        }

        await compare();
        await resubmit(s);
        expect(history(s.item(planId)).last['cyclePolicy'], {'roundLimit': 3});
        await compare();
        refused(
          await verdict(s, agent: author, code: 1),
          'evidence.self_review',
        );
        await verdict(s, request: true, findings: [finding()]);
        await compare();
        await resubmit(s, {'What': 'Keep each parcel receipt.'});
        await compare();
        await verdict(s, code: 1);
        await verdict(s, decisions: [decision('1.1', 'resolved')]);
        await compare();
        expect(s.item(planId).fields['status'], 'passed');
        expect(
          history(s.item(planId)).where((e) => e.containsKey('cyclePolicy')),
          hasLength(1),
        );
        await s.invalidHistory(planId, (events) {
          events[1]['cyclePolicy'] = {'roundLimit': 1};
        });
      }
    },
  );
  test(
    'blocking questions independently prevent pass and locked replay',
    () async {
      final runner = await loadWorkflow();
      const question = '- [blocking] Where is the receipt?';
      final s = Project(runner, [reviewPlan(questions: question)]);
      refused(await verdict(s, code: 1), 'review.verdict_mismatch');
      final legacy = Project(runner, [
        plan(status: 'review', questions: question),
      ]);
      refused(
        await legacy.write(
          'pass',
          planId,
          agent: reviewer,
          args: ['--review', 'independent/42'],
          code: 1,
        ),
        'states.blocking_questions',
      );
      final bad = plan(status: 'passed', questions: question);
      final replay = replayRecordHistory(bad, runner.codec, planOwner: owner);
      expect(
        replay.diagnostics.map((e) => e.rule),
        contains('digests.blocking_questions'),
      );
      final good = Project(runner, [
        reviewPlan(questions: '- [nonblocking] Where is the receipt?'),
      ]);
      await verdict(good);
      await good.run(['check']);
    },
  );
}
