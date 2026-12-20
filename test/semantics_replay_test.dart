import 'dart:io';

import 'package:dandori/src/code_review.dart';
import 'package:dandori/src/integrity.dart';

import 'support/planning.dart';

Fields snapshot(ReplayResult replay) {
  expect(replay.diagnostics.map((d) => d.toPlainLine()), isEmpty);
  final st = replay.state[codeReviewStateKey] as CodeReviewReplayState;
  return {
    'status': replay.status,
    'completed': st.completedRounds,
    'batch': st.batchRound,
    'candidate': st.lastReviewedCandidate,
    'pass': st.latestPassPosition,
    'passCandidate': st.latestPassCandidate,
    'digest': st.latestPassTreeDigest,
    'open': st.openBlockersByRole,
  };
}

ReplayResult corrupt(Scene c, void Function(Fields) mutate) {
  final events = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
  mutate(events.last['report'] as Fields);
  final item = change(c.s.item(c.id), fields: {'history': events});
  return replayRecordHistory(item, c.s.runner.codec, planOwner: owner);
}

void main() {
  test(
    'ad90e01: all sealed verdicts match offline at each prefix and finish',
    () async {
      final directory = Directory('test/fixtures/review_ad90e01').absolute.uri;
      Future<String> read(String name) =>
          File.fromUri(directory.resolve(name)).readAsString();
      final expected = jsonDecode(await read('expected.json')) as Fields;
      expect(expected, hasLength(9));
      var count = 0;
      for (final entry in expected.entries) {
        final item = decodeMarkdown(await read(entry.key)).item;
        expect('${idOf(item)}.md', entry.key);
        final events = history(item);
        final prefixes = entry.value as Fields;
        final positions = <String>[];
        for (final (i, event) in events.indexed) {
          if (!{'pass-code', 'request-code'}.contains(event['action']))
            continue;
          // Observe the replay interface, not a rewritten or resealed document.
          final prefix = change(
            item,
            fields: {
              'history': events.take(i + 1).toList(),
              'status': event['to'],
            },
          );
          final state = snapshot(
            replayRecordHistory(
              prefix,
              const MarkdownCodec(),
              planOwner: 'sh1ny',
            ),
          );
          positions.add('${i + 1}');
          expect(
            state,
            prefixes[positions.last],
            reason: '${entry.key} event ${i + 1}',
          );
          count++;
        }
        expect(positions, prefixes.keys);
        final finalState = snapshot(
          replayRecordHistory(item, const MarkdownCodec(), planOwner: 'sh1ny'),
        );
        expect(finalState, {
          ...prefixes[positions.last] as Fields,
          'status': 'done',
        });
      }
      expect(count, 11);
    },
  );

  for (final quick in [false, true]) {
    test('open decision cannot become a pass, change=$quick', () async {
      final c = quick ? await ready() : await Scene.open();
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      await c.submit();
      final before = await c.packet('correctness');
      expect(rows(before, 'findings').single['id'], '1.correctness.1');
      refused(
        await c.verdict(
          decisions: [decision('1.correctness.1', 'open')],
          code: 1,
        ),
        'code_review.open_blockers',
      );
      await c.verdict(decisions: [decision('1.correctness.1', 'advice')]);
      final codec = c.s.runner.codec;
      final restored = codec.decode(codec.encode(c.s.item(c.id))).item;
      final calls = c.git.calls;
      final replayed = snapshot(
        replayRecordHistory(restored, codec, planOwner: owner),
      );
      expect(replayed['completed'], 2);
      expect(replayed['pass'], c.events.length);
      expect(restored.sections['Notes'], c.s.item(c.id).sections['Notes']);
      expect(
        '- [1.correctness.1]'.allMatches(restored.sections['Notes']!),
        hasLength(1),
      );
      for (final (decisions, rule) in [
        ([decision('1.correctness.1', 'open')], 'open_blockers'),
        (<Fields>[], 'missing_decisions'),
        (
          [
            decision('1.correctness.1', 'resolved'),
            decision('1.correctness.1', 'advice'),
          ],
          'duplicate_decision',
        ),
        ([decision('1.security.1', 'resolved')], 'unknown_decision'),
        ([decision('1.correctness.1', 'unknown')], 'invalid_decision'),
      ]) {
        final r = corrupt(
          c,
          (report) => rows(report, 'reports').first['decisions'] = decisions,
        );
        expect(r.diagnostics.map((d) => d.rule), [
          'code_review.$rule',
        ], reason: jsonEncode(decisions));
        expect(
          r.diagnostics.single.field,
          startsWith('history[${c.events.length}].report'),
        );
        final prior = r.state[codeReviewStateKey] as CodeReviewReplayState;
        expect(prior.completedRounds, 1);
        expect(prior.latestPassPosition, isNull);
        expect(
          prior.openBlockersByRole['correctness']!.single['id'],
          '1.correctness.1',
        );
      }
      if (quick)
        expect(corrupt(c, (r) => r.remove('testLock')).diagnostics, isNotEmpty);
      expect(c.git.calls, calls);
    });
  }

  test(
    'malformed stored roles and incomplete evidence never advance the round',
    () async {
      final c = await Scene.open();
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      Fields role(Fields r) => rows(r, 'reports').single;
      Fields f(Fields r) => rows(role(r), 'findings').single;
      final mutations = <String, void Function(Fields)>{
        'missing scope': (r) => f(r).remove('inChangedScope'),
        'null scope': (r) => f(r)['inChangedScope'] = null,
        'string scope': (r) => f(r)['inChangedScope'] = 'true',
        'invented ID': (r) => f(r)['id'] = '1.correctness.9',
        'missing actor': (r) => role(r).remove('person'),
        'excluded actor': (r) => role(r)['agent'] = 'maker',
        'missing participant': (r) => role(r)['agent'] = 'other',
        'unknown reviewer': (r) => role(r)['reviewer'] = 'other',
        'skill drift': (r) => role(r)['skill'] = {},
        'reason drift': (r) => role(r)['reason'] = 'changed',
        'nested role': (r) => r['reports'] = [null],
        'nested decision': (r) => role(r)['decisions'] = [null],
        'nested finding': (r) => role(r)['findings'] = [null],
        'citation': (r) => (f(r)['at'] as Fields)['line'] = 0,
        'metadata': (r) =>
            (f(r)['at'] as Fields)['unit'] = {'path': file, 'kind': 'metadata'},
        'effect': (r) => f(r)['effect'] = ' ',
        'revision': (r) => r['revision'] = ' ',
        'identity': (r) => r['id'] = otherPlan,
        'submit': (r) => r['submit'] = 1,
        'round': (r) => r['round'] = 2,
        'candidate': (r) => r['candidate'] = fix,
      };
      for (final m in mutations.entries) {
        final r = corrupt(c, m.value);
        expect(r.diagnostics, hasLength(1), reason: m.key);
        expect(
          r.diagnostics.single.field,
          startsWith('history[${c.events.length}].report'),
          reason: m.key,
        );
        final st = r.state[codeReviewStateKey] as CodeReviewReplayState;
        expect(st.completedRounds, 0);
        expect(st.lastReviewedCandidate, isNull);
        expect(st.openBlockersByRole, isEmpty);
      }
    },
  );

  test('a valid out-of-round major cannot justify a request', () async {
    final c = await Scene.open();
    await c.submit();
    await c.verdict();
    await c.withdraw(passed: true);
    await c.submit();
    await c.verdict(request: true, findings: [issue(severity: 'critical')]);
    final r = corrupt(
      c,
      (report) =>
          rows(rows(report, 'reports').single, 'findings').single['severity'] =
              'major',
    );
    expect(r.diagnostics.map((d) => d.rule), ['code_review.no_blockers']);
  });

  test(
    'multi-role reload preserves only retained blockers, not closed IDs',
    () async {
      final c = await Scene.open(hit: 'state');
      await c.submit();
      final input = c.envelope(roles: high, findings: [issue(), issue()]);
      rows(
        input,
        'reports',
      ).singleWhere((r) => r['reviewer'] == 'security')['findings'] = [
        issue(),
      ];
      await c.verdict(request: true, input: input);
      await c.submit();
      final second = c.envelope(
        roles: high,
        decisions: [
          decision('1.correctness.2', 'resolved'),
          decision('1.correctness.1', 'open'),
        ],
      );
      rows(
        second,
        'reports',
      ).singleWhere((r) => r['reviewer'] == 'security')['decisions'] = [
        decision('1.security.1', 'advice'),
      ];
      await c.verdict(request: true, input: second);
      await c.restart();
      await c.submit();
      expect(
        rows(await c.packet('correctness'), 'findings').map((f) => f['id']),
        ['1.correctness.1'],
      );
      expect(await c.packet('security'), isNot(contains('findings')));
      final last = c.envelope(
        roles: high,
        decisions: [decision('1.correctness.1', 'resolved')],
      );
      await c.verdict(input: last);
      final bad = corrupt(
        c,
        (report) => rows(report, 'reports').first['decisions'] = [
          decision('1.correctness.1', 'resolved'),
          decision('1.correctness.2', 'resolved'),
        ],
      );
      expect(bad.diagnostics.map((d) => d.rule), [
        'code_review.unknown_decision',
      ]);
    },
  );
}
