@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/cli.dart' show runCli;

import 'support/prime_host.dart';
import 'support/triage.dart';

void main() {
  test('different assignee and unknown identity route safely without forging writes', () async {
    final root = await sandbox();
    final passed = 'p-${'c' * 32}';
    final memory = Memory([
      reviewPlan(),
      plan(id: otherPlan),
      plan(id: passed, status: 'passed'),
      work(first, parent: otherPlan, assignee: 'alice'),
    ]);

    // Unknown identity (ask): reads stay in agent, personOnly stays in
    // personOnly, delegated work waits for identity.
    final outAsk = StringBuffer();
    final errAsk = StringBuffer();
    final askCode = await runCli(
      ['prime', '--root', root.path, '--json'],
      workingDirectory: root,
      openStore: (_) => memory,
      resolveConfigDir: () => root.path,
      outSink: outAsk,
      errSink: errAsk,
      now: () => DateTime.utc(2028, 2, 29),
    );
    expect(askCode, 0, reason: errAsk.toString());
    final askData = (jsonDecode(outAsk.toString()) as Fields)['data'] as Fields;
    expect(askData['personSource'], 'ask');
    expect(
      (askData['agent'] as List).cast<Fields>().map((r) => r['id']),
      contains(planId),
    );
    expect(
      (askData['personOnly'] as List).cast<Fields>().map((r) => r['id']),
      contains(passed),
    );
    final waitingFirst = (askData['waiting'] as List)
        .cast<Fields>()
        .singleWhere((r) => r['id'] == first);
    expect((waitingFirst['next'] as Fields)['command'], 'show');
    expect(
      (waitingFirst['next'] as Fields)['diagnosticCodes'],
      contains('identity.required'),
    );

    // Different assignee: bob cannot start alice's task.
    final bob = data(
      await host(root, [
        'prime',
        '--root',
        root.path,
        '--person',
        'bob',
      ], store: memory),
    );
    final bobWaiting = (bob['waiting'] as List).cast<Fields>().singleWhere(
      (r) => r['id'] == first,
    );
    final bobNext = bobWaiting['next'] as Fields;
    expect(bobNext['command'], 'show');
    expect(bobNext['requiredPerson'], 'alice');
    expect(bobNext['diagnosticCodes'], contains('actor.different_assignee'));

    // Passed plan includes approval-request inspect hint.
    final passedRow = (bob['personOnly'] as List).cast<Fields>().singleWhere(
      (r) => r['id'] == passed,
    );
    final inspect = (passedRow['next'] as Fields)['inspect'] as Fields;
    expect(inspect['command'], 'approval-request');
    expect(inspect['argv'], [passed]);
  });

  test('plain rendering quotes unsafe person values instead of shell interpolation', () async {
    final root = await sandbox();
    final memory = Memory([
      plan(id: otherPlan),
      work(first, parent: otherPlan, assignee: 'a; rm -rf /'),
    ]);
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runCli(
      ['prime', '--root', root.path, '--person', 'a; rm -rf /'],
      workingDirectory: root,
      openStore: (_) => memory,
      outSink: out,
      errSink: err,
      now: () => DateTime.utc(2028, 2, 29),
    );
    expect(code, 0, reason: err.toString());
    final text = out.toString();
    expect(text, isNot(contains('dandori start $first --person a; rm -rf /')));
    expect(text, contains('command="start"'));
    expect(text, contains('args=['));
  });
}
