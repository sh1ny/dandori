import 'support/triage.dart';

void main() {
  test('new accept on v1 plan records terminal channel while legacy cli accept still replays', () async {
    // 1. Legacy v1 plan already accepted via channel "cli" still replays.
    final legacySession = Session([plan(status: 'accepted')]);
    final checkResult = await legacySession.run(['check']);
    expect(checkResult.code, 0, reason: checkResult.err);
    expect(history(legacySession.item(planId)).last['channel'], 'cli');

    // 2. New accept on a v1 plan records the honest terminal channel + receipt.
    final s = Session([plan(status: 'passed')])..answer = 'accept $planId';
    final revision = s.revision(planId);
    final res = await s.write('accept', planId, rev: revision);
    expect(res.code, 0, reason: res.err);

    final last = history(s.item(planId)).last;
    expect(last['channel'], 'terminal');
    final approval = last['approval'] as Map<String, Object?>;
    expect(approval['provider'], 'terminal');
    final subject = approval['subject'] as Map<String, Object?>;
    expect(subject['id'], planId);
    expect(subject['revision'], revision);
    expect(subject['pass'], 3);
    expect(subject['lockDigest'], isA<String>());

    // 3. Replaying the newly accepted v1 plan succeeds.
    final postCheck = await s.run(['check']);
    expect(postCheck.code, 0, reason: postCheck.err);
  });

  test('default terminal channel is selected by provider even with a custom channel id', () async {
    final patch = layer(
      '  - {op: remove, path: "transitions[id=plan-v1-accept].approvals[id=terminal]"}\n'
      '  - {op: append, path: "transitions[id=plan-v1-accept].approvals", value: {id: local-tty, provider: terminal}}',
    );
    final runner = await loadWorkflow(patches: [patch]);
    final p = Project(runner, [plan(status: 'passed')])
      ..answer = 'accept $planId';

    final res = await p.write('accept', planId);
    expect(res.code, 0, reason: res.err);

    final item = p.item(planId);
    final last = history(item).last;
    expect(last['channel'], 'local-tty');
    final approval = last['approval'] as Map<String, Object?>;
    expect(approval['provider'], 'terminal');

    final check = await p.run(['check']);
    expect(check.code, 0, reason: check.err);
  });
}
