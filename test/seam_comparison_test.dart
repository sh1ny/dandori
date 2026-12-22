import 'package:test/test.dart';

import '../tool/compare_workflow_replay.dart'
    show compareReplayPrefixes, runReplayComparison;

void main() {
  const id = 'p-00000000000000000000000000000001';
  const mapping = {
    'review': 'default.review',
    'reviewCycle': 'cycles.reviewCycle',
    'proposalPolicy': 'default.proposalPolicy',
  };
  const history = [
    {'action': 'create', 'to': 'draft'},
    {'action': 'submit', 'to': 'review'},
    {'action': 'pass', 'to': 'passed'},
  ];
  List<Map<String, Object?>> rows({
    bool candidate = false,
    String? unknown,
    int round = 1,
  }) => [
    for (final (index, event) in history.indexed)
      {
        'id': id,
        'position': index + 1,
        'status': event['to'],
        'state': {
          if (index == 1) ...{
            (candidate ? 'default.review' : 'review'): {
              'open': ['F1'],
            },
            (candidate ? 'cycles.reviewCycle' : 'reviewCycle'): {
              'round': round,
            },
            (candidate ? 'default.proposalPolicy' : 'proposalPolicy'): {
              'minimum': 2,
            },
            if (unknown != null) unknown: {'pin': 4},
          },
        },
      },
  ];
  test('status alone identifies the divergent record and event', () {
    final candidate = rows(candidate: true);
    candidate[1]['status'] = 'draft';
    expect(
      compareReplayPrefixes(rows(), candidate, mapping),
      contains(
        allOf(
          containsPair('id', id),
          containsPair('position', 2),
          containsPair('field', 'status'),
        ),
      ),
    );
  });
  test('mapped, reordered rows compare by record and event, including an intermediate state', () {
    final baseline = rows();
    expect(
      compareReplayPrefixes(
        baseline,
        rows(candidate: true).reversed.toList(),
        mapping,
      ),
      isEmpty,
    );
    final differences = compareReplayPrefixes(
      baseline,
      rows(candidate: true, round: 2),
      mapping,
    );
    expect(
      differences,
      contains(
        allOf(
          containsPair('id', id),
          containsPair('position', 2),
          containsPair('field', contains('round')),
        ),
      ),
    );
    final missing = compareReplayPrefixes(
      baseline,
      rows(candidate: true)..removeAt(1),
      mapping,
    );
    expect(
      missing,
      contains(allOf(containsPair('id', id), containsPair('position', 2))),
    );
  });
  test(
    'the comparison command reports a failing exit status for a changed prefix',
    () async {
      expect(
        await runReplayComparison(rows(), rows(candidate: true), mapping),
        0,
      );
      expect(
        await runReplayComparison(
          rows(),
          rows(candidate: true, round: 2),
          mapping,
        ),
        allOf(isA<int>(), isNot(0)),
      );
    },
  );
  test('an extra candidate prefix is not lost in a baseline-only walk', () {
    final extra = rows(candidate: true)
      ..add({
        'id': id,
        'position': 4,
        'status': 'done',
        'state': <String, Object?>{},
      });
    expect(
      compareReplayPrefixes(rows(), extra, mapping),
      contains(allOf(containsPair('id', id), containsPair('position', 4))),
    );
  });
  for (final candidate in [false, true]) {
    final side = candidate ? 'candidate' : 'baseline';
    test('duplicate $side positions are invalid even for identical rows', () {
      final left = rows();
      final right = rows(candidate: true);
      final repeated = candidate ? right : left;
      repeated.add({...repeated[1]});
      expect(
        () => compareReplayPrefixes(left, right, mapping),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'duplicate prefix',
            allOf(contains(id), contains('2')),
          ),
        ),
      );
    });
    test('omitted $side mapped state is not equal to present state', () {
      final left = rows();
      final right = rows(candidate: true);
      final incomplete = candidate ? right : left;
      (incomplete[1]['state'] as Map).remove(
        candidate ? 'default.review' : 'review',
      );
      expect(
        compareReplayPrefixes(left, right, mapping),
        contains(
          allOf(
            containsPair('id', id),
            containsPair('position', 2),
            containsPair('field', contains('review')),
          ),
        ),
      );
    });
  }
  test('unmapped state refuses comparison even when both sides agree', () {
    expect(
      () => compareReplayPrefixes(
        rows(unknown: 'extra'),
        rows(candidate: true, unknown: 'extra'),
        mapping,
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unmapped key and prefix',
          allOf(contains('extra'), contains(id), contains('2')),
        ),
      ),
    );
  });
}
