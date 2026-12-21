@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';

void main() {
  Fields wireRow(Session s, String id) {
    final item = s.item(id);
    return {
      'id': id,
      'kind': item.fields['kind'],
      'status': item.fields['status'],
      'title': item.title,
      'parent': item.fields['parent'],
      'revision': s.revision(id),
    };
  }

  void bytes(Result result, Fields envelope) {
    expect(utf8.encode(result.out), utf8.encode('${jsonEncode(envelope)}\n'));
    expect(result.err, isEmpty);
  }

  test('exact list protocol for empty, filtered and ordered rows plus header-only plain output', () async {
    final s = Session([work(first, title: 'Scan "+" café'), plan()]);
    for (final (filter, ids) in <(List<String>, List<String>)>[
      (const [], [planId, first]),
      (['--match', 'café'], [first]),
      (['--status', 'active'], []),
    ]) {
      final args = ['list', ...filter];
      bytes(await s.run(args), {
        'ok': true,
        'data': {
          'items': [for (final id in ids) wireRow(s, id)],
        },
        'errors': [],
      });
    }
    expect(
      const LineSplitter().convert(
        (await s.run(['list', '--status', 'active'], json: false)).out,
      ),
      hasLength(1),
    );
  });
  test(
    'invalid list repeats item diagnostics in their original key order',
    () async {
      // An invalid list retains data, unlike ordinary failed Session calls.
      final s = Project(await loadWorkflow(), [
        plan(),
        work(first, depends: [second]),
      ]);
      final errors = rows(
        jsonDecode((await s.run(['check'], code: 1)).out) as Fields,
        'errors',
      );
      expect(errors.single['rule'], 'graph.missing_dependency');
      bytes(await s.run(['list'], code: 1), {
        'ok': false,
        'data': {
          'items': [
            wireRow(s, planId),
            {...wireRow(s, first), 'errors': errors},
          ],
        },
        'errors': errors,
      });
    },
  );
  test('pending IDs remain structured in JSON and follow the table in plain output', () async {
    final scene = await released();
    final ids = children(scene).map(idOf).toList();
    final s = Project(scene.s.runner, [scene.s.item(scene.id)]);
    bytes(await s.run(['list']), {
      'ok': true,
      'data': {
        'items': [wireRow(s, scene.id)],
        'releasePending': [
          {'root': scene.id, 'missing': ids},
        ],
      },
      'errors': [],
    });
    final lines = const LineSplitter().convert(
      (await s.run(['list'], json: false)).out,
    );
    expect(lines, hasLength(3));
    expect(lines.last, stringContainsInOrder([scene.id, ...ids]));
  });
}
