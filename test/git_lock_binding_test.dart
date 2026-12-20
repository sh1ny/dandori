import 'support/planning.dart';

const sibling = 'test/parcel_extra_test.dart';
List<Fields> entries(Scene c) => rows(
  c.events.lastWhere((e) => e['action'] == 'lock-tests')['report'] as Fields,
  'files',
);

void main() {
  for (final change in [false, true]) {
    test(
      'bind distinct children and distinguish an old suite from its new neighbour, change=$change',
      () async {
        final c = change
            ? await released(
                input: brief(bullets: ['simple | Read.', 'simple | Print.']),
              )
            : await story();
        final ids = change
            ? children(c).map(idOf).toList()
            : [await c.s.task(c.id), await c.s.task(c.id)];
        c.git.add(base, {file: original, spec: 'old passing cases'}, []);
        checkout(c, other, {spec: assertion, sibling: correction});
        final result = await lockFiles(
          c,
          input: manifest(
            other,
            files: [
              {'path': spec, 'task': ids.first},
              {'path': sibling, 'task': ids.last},
            ],
          ),
        );
        expect(data(result)['alwaysRun'], [spec]);
        final byPath = {for (final f in entries(c)) f['path']: f};
        expect(byPath[spec]!['introduced'], false);
        expect(byPath[spec]!['task'], ids.first);
        expect(byPath[sibling]!['introduced'], true);
        expect(byPath[sibling]!['task'], ids.last);
        await reopen(c);
        for (final field in ['task', 'introduced']) {
          await c.s.invalidHistory(c.id, (events) {
            final files = rows(events.last['report'] as Fields, 'files');
            files.singleWhere((f) => f['path'] == sibling)[field] =
                field == 'task' ? ids.first : false;
          });
        }
      },
    );
  }
  test(
    'sole child binding survives another child and an approved replacement',
    () async {
      final c = await story();
      final id = await c.s.task(c.id);
      checkout(c, other, {spec: assertion});
      await lockFiles(c);
      expect(entries(c).single['task'], id);
      await c.s.task(c.id);
      checkout(c, fix, {spec: correction});
      c.s.answer = 'approve-test ${c.id}';
      await approve(c, assertion, fix);
      await reopen(c);
      expect(entries(c).single['task'], id);
      expect(entries(c).single['introduced'], true);
    },
  );
  test('no caller can assert introduction or bind a neighbour, prefix, null or missing child', () async {
    final c = await story();
    final id = await c.s.task(c.id);
    final otherStory = await c.s.create(work(storyId), parent: epicId);
    final foreign = await c.s.task(otherStory);
    checkout(c, other, {spec: assertion});
    for (final bad in <Fields>[
      for (final target in [
        null,
        id.substring(0, 8),
        c.id,
        foreign,
        't-${'f' * 32}',
      ])
        {'task': target},
      {'task': id, 'introduced': true},
    ]) {
      await lockFiles(
        c,
        input: manifest(
          other,
          files: [
            {'path': spec, ...bad},
          ],
        ),
        code: 1,
      );
    }
    expect(c.events.map((e) => e['action']), isNot(contains('lock-tests')));
  });
  test(
    'all parents matter, including a case alias and a missing second parent',
    () async {
      for (final prior in [spec, 'test/Parcel_test.dart', null]) {
        final c = await story();
        await c.s.task(c.id);
        if (prior != null) c.git.add(head, {prior: assertion}, [base]);
        c.git.add(merge, {spec: assertion}, [base, head]);
        c.git.current = merge;
        await lockFiles(c, code: prior == null ? 1 : 0);
        if (prior != null) expect(entries(c).single['introduced'], false);
      }
    },
  );
  test(
    'a proven root introduces its paths, but a later lock does not',
    () async {
      for (final root in [true, false]) {
        final c = await story();
        await c.s.task(c.id);
        c.git.add(base, {spec: assertion}, []);
        checkout(c, other, {spec: assertion});
        c.git.current = root ? base : other;
        await lockFiles(c);
        expect(entries(c).single['introduced'], root);
      }
    },
  );
}
