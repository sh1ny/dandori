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
      refused(
        await lockFiles(c, line: 1, agent: 'maker', code: 1),
        'states.actor',
      );
      await lockFiles(c, line: 1, preview: true);
      problem(await s.write('start', id, code: 1), 'lock-tests');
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
      problem(await lockFiles(c, line: 1, code: 1), 'already locked');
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
      for (final (bad, field) in [
        ({...input}..remove('files'), 'files'),
        ({...input, 'files': null}, 'files'),
        ({...input, 'reason': ' '}, 'reason'),
        ({...input}..remove('reason'), 'reason'),
      ]) {
        invalidField(await lockFiles(c, input: bad, code: 1), field);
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
        final result = await lockFiles(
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
        problem(result, p);
      }
      for (final m in ['120000', '160000']) {
        final sha = fixtureCommit(m);
        checkout(c, sha, {spec: assertion});
        c.git.trees[sha]![spec] = (
          mode: m,
          object: c.git.trees[sha]![spec]!.object,
        );
        problem(await lockFiles(c, code: 1), spec);
      }
      checkout(c, fix, {spec: assertion});
      problem(
        await lockFiles(c, input: manifest(candidate), code: 1),
        'does not match HEAD',
      );
      for (final (input, field) in [
        ({...manifest(fix), 'red': ' '}, 'red'),
        ({...manifest(fix), 'digest': digest(assertion)}, 'digest'),
      ]) {
        invalidField(await lockFiles(c, input: input, code: 1), field);
      }
      c.git.current = head;
      problem(await lockFiles(c, code: 1), head);
      c.git.current = fix;
      problem(await lockFiles(c, line: 1, code: 1), spec);
      checkout(c, merge, {spec: '$marker\n$assertion'});
      problem(await lockFiles(c, code: 1), spec);
      problem(await lockFiles(c, line: 2, code: 1), spec);
      checkout(c, fixtureCommit('twice'), {
        spec: '$marker\n$marker\n$assertion',
      });
      problem(await lockFiles(c, line: 1, code: 1), spec);
      expect(c.events, hasLength(1));
      checkout(c, fixtureCommit('valid pair'), {
        spec: '$marker\n$assertion',
        helper: 'helper();',
      });
      await lockFiles(
        c,
        input: manifest(
          c.git.current,
          files: [
            {'path': spec, 'pendingLine': 1},
            {'path': helper},
          ],
        ),
      );
      expect(jsonEncode(c.events.last), contains(digest('helper();')));
      expect(jsonEncode(c.events.last), contains(digest(assertion)));
    },
  );
  test('per-file, aggregate and count limits fail closed', () async {
    final c = await story(patched: true);
    for (final (n, size) in [(1, 2097153), (9, 1900000), (129, 2), (128, 2)]) {
      final value = 'x' * size;
      final files = {for (var i = 0; i < n; i++) 'test/$i': '$i$value'};
      checkout(c, fixtureCommit([n, size]), files);
      final result = await lockFiles(
        c,
        input: manifest(
          c.git.current,
          files: [
            for (final p in files.keys) {'path': p},
          ],
        ),
        code: n == 128 ? 0 : 1,
      );
      if (n != 128)
        problem(
          result,
          n == 129
              ? '128 files'
              : n == 1
              ? 'test/0'
              : '16 MiB',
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
    problem(await lockFiles(c, line: 1, code: 1), spec);
    checkout(c, head, {spec: 'DEFER\n$assertion'});
    git.duringRead = () {
      changedPolicy = true;
    };
    refused(
      await lockFiles(c, line: 1, code: 1),
      'workflow.configuration_changed',
    );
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
      final result = await lockFiles(c, code: 1);
      if (move == 'snapshot') {
        refused(result, 'store.snapshot_changed');
      } else {
        problem(result, 'HEAD moved');
      }
      expect(c.events, hasLength(1));
    });
  }
}
