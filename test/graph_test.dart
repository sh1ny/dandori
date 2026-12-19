import 'dart:convert';

import 'support/session.dart';

void main() {
  test('mixed depths and valid dependencies share one accepted plan', () async {
    final s = Session([
      work(third, parent: epicId),
      work(second, parent: storyId, depends: [first]),
      work(first),
      work(storyId, parent: epicId),
      work(epicId, refs: ['$planId#api']),
      plan(),
    ]);
    final counts = data(await s.run(['check']));
    expect(counts['counts'], {
      'plan': 1,
      'change': 0,
      'epic': 1,
      'story': 1,
      'task': 3,
    });
    expect(s.store.writes, 0);
  });

  final cases = <String, List<Item>>{
    'missing parent': [plan(), work(first, parent: storyId)],
    'wrong parent kind': [plan(), work(first), work(second, parent: first)],
    'duplicate ID': [plan(), work(first), work(first)],
    'before acceptance': [plan(status: 'passed'), work(first)],
    'missing dependency': [
      plan(),
      work(first, depends: [second]),
    ],
    'duplicate dependency': [
      plan(),
      work(first),
      work(second, depends: [first, first]),
    ],
    'self dependency': [
      plan(),
      work(first, depends: [first]),
    ],
    'cycle': [
      plan(),
      work(first, depends: [second]),
      work(second, depends: [third]),
      work(third, depends: [first]),
    ],
    'foreign dependency': [
      plan(),
      plan(id: otherPlan),
      work(first, parent: otherPlan),
      work(second, depends: [first]),
    ],
    'wrong dependency kind': [
      plan(),
      work(storyId),
      work(first, depends: [storyId]),
    ],
    'foreign block': [
      plan(),
      plan(id: otherPlan),
      work(first, refs: ['$otherPlan#api']),
    ],
    'missing block': [
      plan(),
      work(first, refs: ['$planId#absent']),
    ],
    'duplicate block': [
      plan(),
      work(first, refs: ['$planId#api', '$planId#api']),
    ],
    'active too early': [
      plan(),
      work(first),
      work(second, status: 'active', depends: [first]),
    ],
    'empty finished story': [plan(), work(storyId, status: 'done')],
    'live child': [
      plan(),
      work(storyId, status: 'done'),
      work(first, parent: storyId),
    ],
    'all dropped': [plan(status: 'done'), work(first, status: 'dropped')],
  };
  for (final entry in cases.entries) {
    test('check locates ${entry.key} without writing', () async {
      final s = Session(entry.value);
      final result = await s.run(['check'], code: 1);
      final errors = (jsonDecode(result.out)['errors'] as List).cast<Fields>();
      expect(errors.first['rule'], isNotEmpty);
      expect(errors.first['reason'], isNotEmpty);
      expect(errors.first['repair'], isNotEmpty);
      expect(
        entry.value.any((item) => result.out.contains(idOf(item))),
        isTrue,
      );
      expect(s.store.writes, 0);
    });
  }
}
