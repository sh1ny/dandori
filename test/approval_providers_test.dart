@Tags(['pending'])
library;

import 'support/editorial.dart';
import 'support/triage.dart';

final approvals = layer(
  '  - {op: append, path: providers, value: {id: editorial}}\n  - {op: append, path: "transitions[id=plan-v2-accept].approvals", value: {id: orca-item, provider: editorial.answer}}\n  - {op: append, path: "transitions[id=plan-v2-accept].approvals", value: {id: github-review, provider: editorial.review}}',
);
List<String> selection(String channel) => [
  '--approval-channel',
  channel,
  '--approval-ref',
  'item/554',
];

class Decisions extends EditorialHost {
  Fields result = {};
  bool changed = false;
  Decisions() {
    response = (request) => request['method'] == 'describe'
        ? {
            ...description(),
            'approvals': [
              {'name': 'answer'},
              {'name': 'review'},
            ],
          }
        : result;
  }
  Future<Project> open(String channel) async {
    final runner = await loadWorkflow(
      patches: [approvals],
      plugins: grants,
      host: this,
      rereadSources: () async => [
        if (changed) source('modified', approvals.name) else approvals,
      ],
    );
    final s = Project(runner, [reviewPlan()]);
    locked = () => s.store.held;
    await verdict(s, findings: [finding(severity: 'moderate')]);
    final request = data(
      await s.run(['approval-request', planId, '--approval-channel', channel]),
    );
    expect(rows(request, 'advice').single['id'], '1.1');
    result = {
      'subject': request['subject'],
      'channel': channel,
      'reference': 'item/554',
      'approved': true,
      'owner': owner,
      'decisionId': 'decision-9',
    };
    s.interactive = false;
    return s;
  }
}

void main() {
  for (final channel in ['orca-item', 'github-review']) {
    test(
      '$channel uses one affirmative lookup outside lock and replays without another',
      () async {
        final host = Decisions();
        final s = await host.open(channel);
        final args = selection(channel);
        await s.write('accept', planId, args: args, preview: true);
        expect(host.calls.map((r) => r['method']), ['describe']);
        final output = await s.write('accept', planId, args: args);
        expect(s.prompts, isEmpty);
        final request = host.calls.last;
        expect(request['method'], 'approve');
        expect(request['name'], channel == 'orca-item' ? 'answer' : 'review');
        expect(request['subject'], host.result['subject']);
        expect(request['channel'], channel);
        expect(request['reference'], 'item/554');
        expect(request, isNot(contains('history')));
        final event = history(s.item(planId)).last;
        expect(event['channel'], channel);
        expect(event['assurance'], 'attested');
        final receipt = event['approval'] as Fields;
        expect(receipt['decisionId'], 'decision-9');
        expect(receipt['subject'], request['subject']);
        expect(receipt['provider'], 'editorial.${request['name']}');
        expect(data(output)['approval'], receipt);
        await s.run(['check']);
        await s.invalidHistory(
          planId,
          (events) =>
              ((events.last['approval'] as Fields)['subject']
                      as Fields)['pass'] =
                  999,
        );
        expect(host.calls, hasLength(2));
        expect(host.events.where((e) => e == 'exit'), hasLength(2));
      },
    );
  }
  test(
    'grant and exact answer required; no prompt fallback even at a terminal',
    () async {
      final host = Decisions();
      await expectLater(
        loadWorkflow(patches: [approvals], host: host),
        throwsFormatException,
      );
      expect(host.launches, isEmpty);
      final s = await host.open('orca-item');
      s.interactive = true;
      s.answer = 'accept $planId';
      final good = host.result;
      for (final bad in <Fields>[
        {'owner': 'someone'},
        {'channel': 'github-review'},
        {'reference': 'wrong'},
        {'approved': false},
        {'decisionId': ' '},
        {'extra': true},
        for (final key in [
          'pass',
          'owner',
          'id',
          'transition',
          'workflow',
          'revision',
          'lockDigest',
        ])
          {
            'subject': {...good['subject'] as Fields, key: 'wrong'},
          },
      ]) {
        host.result = {...good, ...bad};
        await s.write('accept', planId, args: selection('orca-item'), code: 1);
      }
      host.result = good;
      host.fault = 'duplicate';
      await s.write('accept', planId, args: selection('orca-item'), code: 1);
      expect(s.prompts, isEmpty);
      expect(s.item(planId).fields['status'], 'passed');
    },
  );
  for (final change in ['configuration', 'store']) {
    test(
      'changed $change while looking up decision aborts without retry',
      () async {
        final host = Decisions();
        final s = await host.open('github-review');
        host.onCall = (request) {
          if (change == 'configuration') {
            host.changed = true;
          } else {
            final row = s.store.rows.single;
            s.store.rows[0] = (
              item: row.item,
              revision: 'moved',
              changed: row.changed,
            );
          }
        };
        await s.write(
          'accept',
          planId,
          args: selection('github-review'),
          code: 1,
        );
        expect(host.calls.map((r) => r['method']), ['describe', 'approve']);
        expect(s.item(planId).fields['status'], 'passed');
      },
    );
  }
}
