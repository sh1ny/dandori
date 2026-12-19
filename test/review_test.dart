import 'dart:convert';

import 'support/session.dart';

void main() {
  const review = ['--review', 'record/42'];
  test(
    'request requires a reason and returns a proposal for changes',
    () async {
      final s = Session([plan(status: 'review')]);
      await s.write('request', planId, agent: reviewer, code: 2);
      await s.write(
        'request',
        planId,
        agent: reviewer,
        reason: 'Missing edge case',
      );
      expect(s.item(planId).fields['status'], 'draft');
      expect(history(s.item(planId)).last['reason'], 'Missing edge case');
    },
  );

  test('one agent can submit and the person can review, then revise invalidates the pass', () async {
    final s = Session([
      plan(status: 'review', questions: '- [nonblocking] Later?'),
    ]);
    await s.write('pass', planId, agent: author, args: review, code: 1);
    await s.write('pass', planId, args: review);
    final item = s.item(planId);
    expect(item.fields['status'], 'passed');
    expect(item.fields['locks'], locks(item));
    expect(history(item).last['locks'], locks(item));
    expect(history(item).last['review'], 'record/42');
    await s.write('revise', planId, agent: author);
    expect(s.item(planId).fields.containsKey('locks'), isFalse);
    expect(history(s.item(planId))[2]['locks'], locks(item));
    await s.write('accept', planId, code: 1);
    expect(s.prompts, isEmpty);
  });

  test('blocking questions prevent a pass', () async {
    final s = Session([
      plan(status: 'review', questions: '- [blocking] Which one?'),
    ]);
    await s.write('pass', planId, agent: reviewer, args: review, code: 1);
  });

  for (final json in [true, false]) {
    test(
      'attest the correct plan with ${json ? 'a prefix' : 'its full ID'}',
      () async {
        final s = Session([plan(status: 'passed')])
          ..answer = json ? 'accept 12345678' : 'accept $planId';
        final revision = s.revision(planId);
        final result = await s.write(
          'accept',
          'p-12345678',
          rev: revision,
          json: json,
        );
        for (final value in [
          'Parcel tracking',
          planId,
          revision,
          'review/42',
        ]) {
          expect(s.prompts.single, contains(value));
        }
        expect(
          result.out,
          contains('Local acceptance is attested, not verified'),
        );
        final item = s.item(planId);
        expect(item.fields['status'], 'accepted');
        final itemLocks = locks(item);
        final sortedLocks = <String, String>{
          for (final k in itemLocks.keys.toList()..sort())
            k: itemLocks[k] as String,
        };
        expect(history(item).last, {
          ...event('accept', 'accepted'),
          'channel': 'terminal',
          'pass': 3,
          'assurance': 'attested',
          'at': '2028-02-29T23:59:59Z',
          'approval': {
            'provider': 'terminal',
            'subject': {
              'workflow': 'dandori-default',
              'transition': 'plan-v1-accept',
              'id': planId,
              'owner': owner,
              'revision': revision,
              'pass': 3,
              'lockDigest': digest(jsonEncode(sortedLocks)),
            },
          },
        });
        expect(item.fields['locks'], history(item)[2]['locks']);
        await s.write(
          'replace',
          planId,
          text: 'Changed',
          args: ['--section', 'Design#api'],
          code: 1,
        );
        await s.write(
          'replace',
          planId,
          text: 'Observed',
          args: ['--section', 'Notes'],
        );
        expect(history(s.item(planId)).last['to'], 'accepted');
        expect(s.item(planId).fields['locks'], locks(item));
        await s.write('accept', planId, code: 1);
      },
    );
  }

  test('reject an agent, another person, a pipe or a stale revision before prompting', () async {
    final s = Session([plan(status: 'passed')])..answer = 'accept $planId';
    await s.write('accept', planId, agent: author, code: 1);
    await s.write('accept', planId, person: 'mallory', code: 1);
    await s.write('accept', planId, rev: '0' * 64, code: 1);
    s.interactive = false;
    await s.write('accept', planId, code: 1);
    expect(s.prompts, isEmpty);
  });

  for (final answer in [
    null,
    'yes',
    'accept $otherPlan',
    'accept 1234567',
    'accept 12345678',
  ]) {
    test('reject confirmation $answer', () async {
      final s = Session([plan(status: 'passed'), plan(id: otherPlan)])
        ..answer = answer;
      await s.write('accept', planId, code: 1);
      expect(s.prompts, hasLength(1));
    });
  }

  for (final fault in ['collision', 'revised', 'new review']) {
    test('recheck after reacquiring the lock: $fault', () async {
      final s = Session([plan(status: 'passed')])..answer = 'accept 12345678';
      s.duringPrompt = () {
        switch (fault) {
          case 'collision':
            s.store.rows.add(saved(plan(id: otherPlan)));
          case 'revised':
            s.store.rows[0] = saved(plan(status: 'draft'));
          case 'new review':
            final newer = plan(status: 'passed');
            history(newer).last['review'] = 'another';
            s.store.rows[0] = saved(newer);
        }
      };
      await s.write('accept', planId, code: 1);
      expect(s.prompts, hasLength(1));
      expect(s.item(planId).fields['status'], isNot('accepted'));
    });
  }
}
