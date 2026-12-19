@Tags(['pending'])
library;

import 'support/planning.dart';
import 'support/editorial.dart';

void main() {
  test('approval binds a correction, not an arbitrary replacement or a code verdict', () async {
    final c = await story();
    final s = c.s;
    checkout(c, other, {spec: assertion, helper: 'original'});
    await lockFiles(
      c,
      input: manifest(
        other,
        files: [
          {'path': spec},
          {'path': helper},
        ],
      ),
    );
    await c.complete();
    checkout(c, fix, {spec: correction, helper: 'original'});
    s.answer = 'approve-test ${c.id}';
    refused(
      await approve(c, assertion, fix, agent: author, code: 1),
      'states.actor',
    );
    refused(
      await approve(c, assertion, fix, person: 'pat', code: 1),
      'states.actor',
    );
    problem(
      await approve(c, assertion, fix, path: 'test/unlisted', code: 1),
      'test/unlisted',
    );
    problem(await approve(c, assertion, head, code: 1), head);
    invalidField(await approve(c, 'stale', fix, code: 1), 'oldDigest');
    await approve(c, assertion, fix, preview: true);
    expect(s.prompts, isEmpty);
    s.interactive = false;
    refused(
      await approve(c, assertion, fix, code: 1),
      'commands.terminal_required',
    );
    s.interactive = true;
    await approve(c, assertion, fix);
    for (final value in [
      assertion.trim(),
      correction.trim(),
      spec,
      reason,
      digest(assertion),
      digest(correction),
    ]) {
      expect(s.prompts.single, contains(value));
    }
    final event = c.events.last;
    expect(event['channel'], 'terminal');
    expect(event['assurance'], 'attested');
    final subject = (event['approval'] as Fields)['subject'] as Fields;
    for (final value in [
      c.id,
      fix,
      spec,
      reason,
      digest(assertion),
      digest(correction),
    ]) {
      expect(jsonEncode(subject), contains(value));
    }
    invalidField(await approve(c, assertion, fix, code: 1), 'oldDigest');
    await s.invalidHistory(
      c.id,
      (events) =>
          ((events.last['approval'] as Fields)['subject']
                  as Fields)['revision'] =
              'stale',
    );
    for (final files in [
      {spec: assertion, helper: 'original'},
      {spec: correction, helper: 'edited'},
      {spec: '$correction\n', helper: 'original'},
    ]) {
      checkout(c, fixtureCommit(files), files);
      problem(
        await c.submit(code: 1),
        files[helper] == 'edited' ? helper : spec,
      );
    }
    final start = fixtureCommit('correction outside diff');
    c.git.add(start, {
      file: original,
      spec: correction,
      helper: 'original',
    }, []);
    checkout(c, candidate, {
      spec: correction,
      helper: 'original',
    }, parent: start);
    await c.submit(from: start);
    final packet = jsonEncode(await c.packet('correctness'));
    for (final text in [assertion.trim(), correction.trim(), reason]) {
      expect(packet, contains(text));
    }
    refused(await approve(c, correction, other, code: 1), 'states.transition');
    await c.verdict();
    refused(await approve(c, correction, other, code: 1), 'states.transition');
    await c.finish();
    await reopen(c);
  });
  test('a corrected test may retain its assigned marker until pass', () async {
    final c = await story();
    const old = '$marker\n$assertion', replacement = '$marker\n$correction';
    checkout(c, other, {spec: old});
    await lockFiles(c, line: 1);
    checkout(c, fix, {spec: replacement});
    c.s.answer = 'approve-test ${c.id}';
    await approve(c, old, fix);
    await c.complete();
    await c.submit();
    problem(await c.verdict(code: 1), spec);
    await c.withdraw();
    checkout(c, head, {spec: assertion});
    problem(await c.submit(code: 1), spec);
    checkout(c, candidate, {spec: correction});
    await c.submit();
    await c.verdict();
    await c.finish();
    expect(c.status, 'done');
  });
  test('changed snapshot cancels approval; subsequent grants chain from the approved digest', () async {
    final c = await story();
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    checkout(c, fix, {spec: correction});
    final s = c.s..answer = 'approve-test ${c.id}';
    final row = s.store.rows.first;
    s.duringPrompt = () {
      s.store.rows[0] = (
        item: row.item,
        revision: 'moved',
        changed: row.changed,
      );
    };
    refused(
      await approve(c, assertion, fix, code: 1),
      'store.snapshot_changed',
    );
    expect(c.events.last['action'], 'lock-tests');
    s.duringPrompt = null;
    s.store.rows[0] = row;
    await approve(c, assertion, fix);
    checkout(c, head, {spec: 'expect(receipt.id, 42);'});
    invalidField(await approve(c, assertion, head, code: 1), 'oldDigest');
    await approve(c, correction, head);
    await reopen(c);
    await s.invalidHistory(
      c.id,
      (events) => events.removeAt(
        events.indexWhere((e) => e['action'] == 'approve-test'),
      ),
    );
  });
  test('provider must attest the exact replacement and channel', () async {
    final host = EditorialHost();
    var mismatch = true;
    host.response = (q) => q['method'] == 'describe'
        ? {
            ...description(),
            'approvals': [
              {'name': 'answer'},
            ],
          }
        : {
            'subject': {...q['subject'] as Fields, if (mismatch) 'id': first},
            'channel': 'ticket',
            'reference': '42',
            'approved': true,
            'owner': owner,
            'decisionId': 'receipt-1',
          };
    final git = Trees();
    final runner = await loadWorkflow(
      comparison: git,
      host: host,
      plugins: grants,
      patches: [
        layer(
          '  - {op: append, path: providers, value: {id: editorial}}\n  - {op: append, path: "transitions[id=story-v3-approve-test].approvals", value: {id: ticket, provider: editorial.answer}}',
        ),
      ],
    );
    final s = Project(runner, [plan()]);
    final c = Scene(s, git, await s.create(work(storyId), parent: planId));
    host.locked = () => s.store.held;
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    checkout(c, fix, {spec: correction});
    const args = ['--approval-channel', 'ticket', '--approval-ref', '42'];
    refused(
      await approve(c, assertion, fix, args: args, code: 1),
      'approval.rejected',
    );
    mismatch = false;
    await approve(c, assertion, fix, args: args);
    expect(s.prompts, isEmpty);
    expect(c.events.last['channel'], 'ticket');
    expect(jsonEncode(c.events.last), contains('receipt-1'));
    await s.run(['check']);
    expect(host.calls.where((q) => q['method'] == 'approve'), hasLength(2));
  });
}
