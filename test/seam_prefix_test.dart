import 'support/seam_internal.dart';

import 'support/planning.dart';

void main() {
  test('every stored legacy position keeps its status, locks and author after an explicit load', () async {
    final sourceBytes =
        '${utf8.decode(bundledWorkflowBytes).trimRight()}\nmodules: [cycles, default]\n';
    final explicit = await loadWorkflow(
      project: source(sourceBytes, 'default.yaml'),
    );
    final baseline = await loadWorkflow();
    final events = history(plan(status: 'done'));
    for (final (i, status) in [
      'draft',
      'review',
      'passed',
      'accepted',
      'done',
    ].indexed) {
      final item = plan(status: status);
      expect(history(item), events.take(i + 1).toList());
      final bytes = baseline.codec.encode(item);
      final stored = explicit.codec.decode(bytes);
      final state = replayRecordHistory(
        stored.item,
        explicit.codec,
        planOwner: owner,
      );
      expect(state.diagnostics, isEmpty);
      expect(state.status, status);
      expect(state.lastAuthor?.agent, author);
      expect(state.latestPassPosition, i < 2 ? null : 3);
      expect(state.activeLocks, item.fields['locks']);
      expect(stored.revision, digest(bytes));
      expect(explicit.codec.encode(stored.item), bytes);
    }
  });
  test('default replay and new writes agree at every position without rewriting locks', () async {
    final s = Project(await loadWorkflow(), [proposal()]);
    Future<void> checkPosition(String status) async {
      final item = s.item(planId);
      final codec = s.runner.codec;
      final bytes = codec.encode(item);
      final replay = replayRecordHistory(
        codec.decode(bytes).item,
        codec,
        planOwner: owner,
      );
      expect(replay.status, status);
      expect(replay.diagnostics, isEmpty);
      expect(replay.activeLocks, item.fields['locks']);
      expect(codec.encode(item), bytes);
      await s.run(['check']);
    }

    await checkPosition('draft');
    await resubmit(s);
    await checkPosition('review');
    await verdict(s, request: true, findings: [finding()]);
    await checkPosition('draft');
    await resubmit(s, {'What': 'Keep each parcel receipt.'});
    await checkPosition('review');
    await verdict(s, decisions: [decision('1.1', 'resolved')]);
    await checkPosition('passed');
    expect(
      history(s.item(planId)).last['locks'],
      s.item(planId).fields['locks'],
    );
  });
}
