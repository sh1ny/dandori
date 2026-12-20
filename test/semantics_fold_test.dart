import 'package:dandori/src/code_review.dart';
import 'package:dandori/src/integrity.dart';
import 'package:dandori/src/workflow.dart' show VerdictRole;

import 'support/planning.dart';

const lead = ActorPair(owner, reviewer);
const firstId = '1.correctness.1';
const secondId = '1.correctness.2';
const foreignId = '1.security.1';

Fields normalized(String id, {bool scope = true, String severity = 'major'}) =>
    {...issue(severity: severity), 'id': id, 'inChangedScope': scope};

Future<(String, CodeReviewReplayState)> priorRound() async {
  final c = await Scene.open(hit: 'state');
  await c.submit();
  final input = c.envelope(roles: high, findings: [issue(), issue()]);
  rows(
    input,
    'reports',
  ).singleWhere((r) => r['reviewer'] == 'security')['findings'] = [
    issue(),
  ];
  await c.verdict(input: input, request: true);
  await c.submit();
  final result = replayRecordHistory(
    c.s.item(c.id),
    c.s.runner.codec,
    planOwner: owner,
  );
  expect(result.diagnostics, isEmpty);
  return (c.id, result.state[codeReviewStateKey] as CodeReviewReplayState);
}

List<Fields> reports(CodeReviewReplayState st, {String result = 'resolved'}) =>
    [
      for (final role in st.pinnedReviewers.reversed)
        {
          'reviewer': role['id'],
          'reason': role['reason'],
          'skill': role['skill'],
          'person': owner,
          'agent': reviewer,
          'findings': <Fields>[],
          'decisions': <Fields>[
            for (final old in st.openBlockersByRole[role['id']]!.reversed)
              decision(old['id'] as String, result),
          ],
        },
    ];

void main() {
  late CodeReviewReplayState st;
  late String id;
  late List<Fields> input;
  late String before;
  setUp(() async {
    (id, st) = await priorRound();
    before = jsonEncode(st.openBlockersByRole);
    input = reports(st);
  });
  tearDown(() {
    expect(jsonEncode(st.openBlockersByRole), before);
    expect(st.completedRounds, 1);
    expect(st.latestPassPosition, isNull);
    expect(st.batchRound, 2);
  });
  apply({bool pass = true, bool release = false, ActorPair actor = lead}) =>
      applyCodeReviewVerdict(
        prior: st,
        reports: input,
        lead: actor,
        verdict: pass ? VerdictRole.pass : VerdictRole.request,
        position: st.latestSubmitPosition! + 1,
        entersRelease: release,
        id: id,
        field: 'report',
      );

  test(
    'retain prior order across reversed decisions and append only blockers',
    () {
      input = reports(st, result: 'open');
      input.last['findings'] = [
        normalized('2.correctness.1', scope: false),
        normalized('2.correctness.2', scope: false, severity: 'critical'),
        normalized('2.correctness.3'),
        {
          ...normalized('2.correctness.4', severity: 'critical'),
          'class': 'other',
        },
      ];
      expect(apply().error?.rule, 'code_review.open_blockers');
      final update = apply(pass: false);
      expect(update.error, isNull);
      final next = update.next!;
      expect(next.openBlockersByRole['correctness']!.map((f) => f['id']), [
        firstId,
        secondId,
        '2.correctness.2',
        '2.correctness.3',
      ]);
      expect(next.openBlockersByRole['security']!.single['id'], foreignId);
      expect(next.batchRound, 3);
      expect(next.completedRounds, 2);
      expect(next.lastReviewedCandidate, candidate);
      expect(next.latestPassPosition, isNull);
      expect(update.advice, [
        contains('2.correctness.1'),
        contains('2.correctness.4'),
      ]);
      expect(apply(pass: false, release: true).next!.batchRound, 2);
    },
  );

  test(
    'advice follows input, stored roles follow roster, pass binds its event',
    () {
      final security = input.singleWhere((r) => r['reviewer'] == 'security');
      security['decisions'] = [
        {...decision(foreignId, 'advice'), 'reason': 'note\n## forged\u001b'},
      ];
      input.last['findings'] = [normalized('2.correctness.1', scope: false)];
      expect(apply(pass: false).error?.rule, 'code_review.no_blockers');
      final update = apply();
      expect(update.reports.map((r) => r['reviewer']), high);
      expect(update.advice, [contains(foreignId), contains('2.correctness.1')]);
      expect(update.advice.first, isNot(contains('\n')));
      expect(update.advice.first, isNot(contains('\u001b')));
      final next = update.next!;
      expect(next.openBlockersByRole.values.expand((x) => x), isEmpty);
      expect(next.latestPassPosition, st.latestSubmitPosition! + 1);
      expect(next.latestPassCandidate, candidate);
      expect(
        next.latestPassTreeDigest,
        st.latestSubmission!['candidateTreeDigest'],
      );
      expect(next.pinnedBase, base);
    },
  );

  test('a foreign role cannot close another blocker or hide its own', () {
    input.singleWhere((r) => r['reviewer'] == 'security')['decisions'] = [
      decision(foreignId, 'open'),
    ];
    expect(apply().error?.rule, 'code_review.open_blockers');
    for (final (decisions, rule) in [
      ([decision(firstId, 'resolved')], 'missing_decisions'),
      (
        [decision(firstId, 'open'), decision(firstId, 'resolved')],
        'duplicate_decision',
      ),
      for (final id in [foreignId, '2.correctness.1', '1.correctness.3'])
        ([decision(id, 'resolved')], 'unknown_decision'),
      (
        [
          {...decision(firstId, 'advice'), 'reason': ' '},
        ],
        'invalid_decision',
      ),
    ]) {
      input.last['decisions'] = decisions;
      final update = apply();
      expect(update.error?.rule, 'code_review.$rule');
      expect(update.next, isNull);
      expect(update.advice, isEmpty);
    }
  });

  test('require roster coverage and independent participating lead', () {
    expect(
      apply(actor: const ActorPair(owner, 'absent')).error?.rule,
      'code_review.lead_not_participant',
    );
    input.last['agent'] = 'maker';
    expect(apply().error?.rule, 'code_review.excluded_actor');
    input.removeLast();
    expect(apply().error?.rule, 'code_review.missing_reviewers');
    input.add(input.first);
    expect(apply().error?.rule, 'code_review.duplicate_reviewer');
  });
}
