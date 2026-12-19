@Tags(['pending'])
library;

import 'support/triage.dart';

void main() {
  test('terminal receipts bind the passed revision and preserve legacy CLI accepts', () async {
    final s = Project(await loadWorkflow(), [reviewPlan()]);
    await verdict(s, findings: [finding(severity: 'suggestion')]);
    final revision = s.revision(planId);
    final request = data(
      await s.run([
        'approval-request',
        planId,
        '--approval-channel',
        'terminal',
      ]),
    );
    expect(rows(request, 'advice').single['id'], '1.1');
    final subject = request['subject'] as Fields;
    expect(subject['revision'], revision);
    expect(subject['pass'], 3);
    expect(subject['id'], planId);
    expect(subject['owner'], owner);
    expect(subject['lockDigest'], matches(RegExp(r'^[a-f0-9]{64}$')));
    s.answer = 'accept $planId';
    await s.write('accept', planId, preview: true);
    expect(s.prompts, isEmpty);
    for (final args in [
      ['--approval-channel', 'orca-item', '--approval-ref', '42'],
      ['--approval-channel', 'terminal', '--approval-ref', '42'],
    ]) {
      await s.write('accept', planId, args: args, code: 1);
    }
    await s.write('accept', planId, person: 'pat', code: 1);
    await s.write('accept', planId, agent: 'agent', code: 1);
    s.interactive = false;
    await s.write('accept', planId, code: 1);
    expect(s.prompts, isEmpty);
    s.interactive = true;
    final result = await s.write('accept', planId);
    expect(s.prompts, hasLength(1));
    expect(s.prompts.single, contains('1.1'));
    final event = history(s.item(planId)).last;
    expect(event['channel'], 'terminal');
    expect(event['assurance'], 'attested');
    final receipt = event['approval'] as Fields;
    expect(receipt['subject'], subject);
    expect(receipt['provider'], 'terminal');
    expect(receipt, isNot(contains('reference')));
    expect(data(result)['approval'], receipt);
    await s.invalidHistory(
      planId,
      (events) => events.last['channel'] = 'github-review',
    );
    await s.invalidHistory(planId, (events) => events.last.remove('approval'));
    await Session([plan()]).run(['check']);
  });
  test('a different record changing during terminal approval invalidates the consent', () async {
    final s = Session([plan(status: 'passed'), plan(id: otherPlan)])
      ..answer = 'accept $planId';
    s.duringPrompt = () {
      final row = s.store.rows.last;
      s.store.rows[1] = (
        item: row.item,
        revision: 'changed',
        changed: row.changed,
      );
    };
    await s.write('accept', planId, code: 1);
    expect(s.prompts, hasLength(1));
    expect(s.item(planId).fields['status'], 'passed');
  });
  test(
    'terminal binding cannot be duplicated or substituted by an action',
    () async {
      final noop = layer(
        '  - {op: set, path: "transitions[id=plan-v2-accept].approvals[id=terminal].provider", value: terminal}',
      );
      await loadWorkflow(patches: [noop]);
      for (final operation in [
        'remove, path: "transitions[id=plan-v2-accept].approvals[id=terminal]"',
        'append, path: "transitions[id=plan-v2-accept].approvals", value: {id: terminal, provider: terminal}',
        'append, path: "transitions[id=plan-v2-accept].approvals", value: {id: cli, provider: terminal}',
        'set, path: "transitions[id=plan-v2-accept].approvals[id=terminal].provider", value: unknown',
      ]) {
        await expectLater(
          loadWorkflow(patches: [layer('  - {op: $operation}')]),
          throwsA(invalidDefinition),
        );
      }
    },
  );
}
