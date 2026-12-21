import 'package:test/test.dart';

import '../tool/compare_workflow_replay.dart' show compareReplayPrefixes;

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
