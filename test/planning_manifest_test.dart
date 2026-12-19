@Tags(['pending'])
library;

import 'support/planning.dart';

void main() {
  test(
    'only an author lock opens activation, not block/resume or dry-run',
    () async {
      final c = await story(patched: true);
      final s = c.s;
      final id = await s.task(c.id);
      checkout(c, other, {spec: '$marker\r\n$assertion'});
      for (final json in [true, false]) {
        final out = await s.run(['next', '--plan', planId], json: json);
        expect(out.out, contains('lock-tests'));
        expect(out.out, contains(c.id));
      }
      await s.write('block', id, reason: 'Waiting for tests');
      await s.write('resume', id);
      await lockFiles(c, line: 1, agent: 'maker', code: 1);
      await lockFiles(c, line: 1, preview: true);
      await s.write('start', id, code: 1);
      await lockFiles(c, line: 1);
      final receipt = jsonEncode(c.events.last);
      for (final value in [
        other,
        red,
        spec,
        digest('$marker\r\n$assertion'),
        digest(assertion),
      ]) {
        expect(receipt, contains(value));
      }
      expect(receipt, isNot(contains('expect(receipt')));
      await lockFiles(c, line: 1, code: 1);
      await s.write('start', id);
      final more = await s.task(c.id, hit: 'state');
      expect(s.item(more).fields['parent'], c.id);
      await reopen(c, patches: [v3]);
      await s.invalidHistory(
        c.id,
        (events) => events.removeWhere((e) => e['action'] == 'lock-tests'),
      );
    },
  );
  test(
    'only an explicit reason can describe a unit without locked files',
    () async {
      final c = await story(patched: true);
      final input = manifest(candidate, files: []);
      for (final bad in <Fields>[
        {...input}..remove('files'),
        {...input, 'files': null},
        {...input, 'reason': ' '},
        {...input, 'red': red}..remove('reason'),
      ]) {
        await lockFiles(c, input: bad, code: 1);
      }
      await lockFiles(c, input: input);
      expect(jsonEncode(c.events.last), contains(input['reason']));
      await c.complete();
    },
  );
  test(
    'validate the full set, not just entries that happened to resolve',
    () async {
      final c = await story(patched: true);
      final paths = [
        '../test/a',
        'test/../a',
        'test/./a',
        'test//a',
        'lib/test/a',
        '/test/a',
        r'test\a',
        'C:/test/a',
        'test/a\nb',
      ];
      checkout(c, other, {
        spec: assertion,
        for (final p in paths) p: assertion,
      });
      for (final p in [...paths, spec, 'test/missing']) {
        await lockFiles(
          c,
          input: manifest(
            other,
            files: [
              {'path': spec},
              {'path': p},
            ],
          ),
          code: 1,
        );
      }
      for (final m in ['120000', '160000']) {
        c.git.trees[other]![spec] = (
          mode: m,
          object: c.git.trees[other]![spec]!.object,
        );
        await lockFiles(c, code: 1);
      }
      checkout(c, other, {spec: assertion});
      for (final input in [
        manifest(candidate),
        manifest(head),
        {...manifest(other), 'red': ' '},
        {...manifest(other), 'digest': digest(assertion)},
      ]) {
        await lockFiles(c, input: input, code: 1);
      }
      await lockFiles(c, line: 1, code: 1);
      checkout(c, other, {spec: '$marker\n$assertion'});
      await lockFiles(c, code: 1);
      await lockFiles(c, line: 2, code: 1);
      checkout(c, other, {spec: '$marker\n$marker\n$assertion'});
      await lockFiles(c, line: 1, code: 1);
      expect(c.events, hasLength(1));
    },
  );
  test('per-file, aggregate and count limits fail closed', () async {
    final c = await story(patched: true);
    for (final (n, size) in [(1, 2097153), (9, 1900000), (129, 2), (128, 2)]) {
      final value = 'x' * size;
      final files = {for (var i = 0; i < n; i++) 'test/$i': '$i$value'};
      checkout(c, other, files);
      await lockFiles(
        c,
        input: manifest(
          other,
          files: [
            for (final p in files.keys) {'path': p},
          ],
        ),
        code: n == 128 ? 0 : 1,
      );
    }
    expect(c.events.last['action'], 'lock-tests');
  });
  test('a policy layer changes the literal, not the file bytes', () async {
    final git = Trees();
    final patch = layer(
      '  - {op: set, path: "kinds[id=story].formats[id=story-v3].testLock.marker", value: "DEFER"}',
    );
    var changedPolicy = false;
    final runner = await loadWorkflow(
      comparison: git,
      patches: [v3, patch],
      rereadSources: () async => [
        v3,
        if (changedPolicy) source('different', patch.name) else patch,
      ],
    );
    final s = Project(runner, [plan()]);
    final c = Scene(s, git, await s.create(work(storyId), parent: planId));
    checkout(c, other, {spec: '$marker\n$assertion'});
    await lockFiles(c, line: 1, code: 1);
    checkout(c, head, {spec: 'DEFER\n$assertion'});
    git.duringRead = () {
      changedPolicy = true;
    };
    await lockFiles(c, line: 1, code: 1);
    expect(c.events, hasLength(1));
    git.duringRead = null;
    changedPolicy = false;
    await lockFiles(c, line: 1);
    expect(jsonEncode(c.events.last), contains(digest(assertion)));
  });
  for (final move in ['snapshot', 'head']) {
    test('$move movement during lock never publishes a receipt', () async {
      final c = await story(patched: true);
      checkout(c, other, {spec: assertion});
      c.git.duringRead = () {
        c.git.duringRead = null;
        if (move == 'head') {
          c.git.current = candidate;
        } else {
          final row = c.s.store.rows.first;
          c.s.store.rows[0] = (
            item: row.item,
            revision: 'moved',
            changed: row.changed,
          );
        }
      };
      await lockFiles(c, code: 1);
      expect(c.events, hasLength(1));
    });
  }
}
