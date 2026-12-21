@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/discovery.dart' show renderListPlain;

import 'support/planning.dart';

void main() {
  test('header and rows align after filtering without truncating titles', () async {
    final s = Session([
      plan(),
      work(storyId),
      work(first, parent: storyId, title: 'Long ${'x' * 120}'),
    ]);
    final lines = const LineSplitter().convert(
      (await s.run(['list'], json: false)).out,
    );
    expect(lines, hasLength(4));
    final headers = lines.first.toLowerCase().split(RegExp(' +'));
    expect(headers, ['id', 'kind', 'status', 'title']);
    for (final (i, id) in [planId, storyId, first].indexed) {
      final item = s.item(id);
      expect(
        lines[i + 1],
        '$id  ${(item.fields['kind'] as String).padRight(5)}  ${(item.fields['status'] as String).padRight(8)}  ${item.title}',
      );
    }
    final tasks = await s.run(['list', '--kind', 'task'], json: false);
    expect(
      tasks.out.split('\n')[1],
      '$first  task  open    ${s.item(first).title}',
    );
    final empty = await s.run(['list', '--match', 'unmatched'], json: false);
    expect(
      const LineSplitter()
          .convert(empty.out)
          .single
          .toLowerCase()
          .split(RegExp(' +')),
      headers,
    );
  });
  test('terminal controls never inject rows or ANSI sequences', () {
    final text = renderListPlain([
      {
        'id': first,
        'kind': 'task',
        'status': 'open',
        'title': 'Left\r\n\x1b[2J\tRight',
      },
    ]);
    expect(const LineSplitter().convert(text), hasLength(2));
    expect(text, isNot(matches(RegExp(r'[\r\x1b\t]'))));
    expect(text, stringContainsInOrder([first, 'Left', 'Right']));
  });
  test('invalid rows retain diagnostics on both streams', () async {
    final s = Session([
      plan(),
      work(first, depends: [second]),
    ]);
    final result = await s.run(['list'], json: false, code: 1);
    expect(result.err, contains('graph.missing_dependency'));
    expect(
      result.out.split('\n')[2],
      stringContainsInOrder([first, 'graph.missing_dependency']),
    );
  });
}
