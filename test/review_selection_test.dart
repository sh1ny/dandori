import 'support/code_review.dart';

void main() {
  test(
    'a submitter may add a missed risk, not erase it on resubmission',
    () async {
      final c = await Scene.open();
      await c.submit(
        extra: {
          'hits': [
            {
              'id': 'harm',
              'location': 'src/parcel.dart:2',
              'reason': 'Cannot recover a deleted receipt.',
            },
          ],
          'supplement': supplement,
        },
      );
      expect((await c.packet())['rank'], 3);
      expect(jsonEncode(await c.packet('security')), contains('Two callers.'));
      await c.withdraw();
      await c.submit(extra: {'rank': 1}, code: 1);
      await c.submit();
      expect((await c.packet())['rank'], 3);
      expect(
        jsonEncode(c.events),
        contains('Cannot recover a deleted receipt.'),
      );
    },
  );
  test('HEAD moving during comparison invalidates the observation', () async {
    final c = await Scene.open();
    c.git.add(other, {file: changed}, [candidate]);
    c.git.duringRead = () {
      if (c.git.calls >= 2) c.git.current = other;
    };
    await c.submit(code: 1);
    expect(c.status, 'open');
    expect(c.events.map((e) => e['action']), ['create']);
  });
  for (final (lines, rank, roles) in [
    (99, 1, core),
    (100, 2, medium),
    (399, 2, medium),
    (400, 3, high),
  ]) {
    test('$lines added lines select rank $rank', () async {
      final c = await Scene.open();
      c.git.add(candidate, {file: original, 'more': 'line\n' * lines}, [base]);
      await c.submit();
      final p = await c.packet();
      expect(p['rank'], rank);
      expect(rows(p, 'reviewers').map((r) => r['id']), roles);
      expect(jsonEncode(c.events.last), contains('$lines'));
    });
  }
  for (final signal in [
    'delete',
    'plugin',
    'binding',
    'binary',
    'link',
    'submodule',
  ]) {
    test(
      '$signal raises light scope and requires the missing design',
      () async {
        final c = await Scene.open();
        final g = c.git;
        if (signal == 'delete')
          g.add(base, {file: original, 'src/auth/check.dart': 'check'}, []);
        if (signal == 'plugin' || signal == 'binding')
          g.add(
            candidate,
            {
              file: signal == 'plugin'
                  ? 'callPlugin(arg);'
                  : 'name: press.print',
            },
            [base],
          );
        if (signal == 'binary')
          g.blobs[g.trees[candidate]![file]!.object] = [0, 255];
        if (signal == 'link' || signal == 'submodule')
          g.trees[candidate]![file] = (
            mode: signal == 'link' ? '120000' : '160000',
            object: g.trees[candidate]![file]!.object,
          );
        final needsDetail = ['delete', 'plugin', 'binding'].contains(signal);
        if (needsDetail) await c.submit(code: 1);
        await c.submit(extra: needsDetail ? {'supplement': supplement} : {});
        final p = await c.packet();
        expect(p['rank'], 3);
        expect(rows(p, 'reviewers').map((e) => e['id']), high);
        expect(
          jsonEncode(c.events.last),
          contains(signal == 'delete' ? 'src/auth/check.dart' : file),
        );
      },
    );
  }
  test(
    'withdrawal retains the coverage, base and roster; scope freezes',
    () async {
      final c = await Scene.open();
      c.git.add(candidate, {file: changed, 'extra': 'x\n' * 400}, [base]);
      await c.submit();
      await c.s.task(c.id, code: 1);
      await c.s.write(
        'replace',
        c.id,
        agent: author,
        args: ['--section', 'Scenario'],
        text: 'Other',
        code: 1,
      );
      await c.withdraw();
      await c.restart();
      c.git.add(fix, {file: changed}, [candidate]);
      c.git.current = fix;
      await c.submit(from: candidate, code: 1);
      await c.submit(agent: 'substitute', code: 1);
      await c.submit();
      final p = await c.packet();
      expect(p['rank'], 3);
      expect(p['round'], 1);
      expect(rows(p, 'reviewers').map((r) => r['id']), high);
    },
  );
  test('maximum completed task wins, dropped and live are distinct', () async {
    final c = await Scene.open(empty: true);
    await c.submit(code: 1);
    final t = await c.s.task(c.id, hit: 'harm');
    await c.submit(code: 1);
    await c.s.write('drop', t, reason: 'omit');
    await c.submit(code: 1);
    await c.complete();
    await c.complete(hit: 'components');
    await c.submit();
    expect((await c.packet())['rank'], 2);
  });
  test(
    'non-ancestor, stale checkout, preview and external movement cannot submit',
    () async {
      final c = await Scene.open();
      c.git.add(other, {file: changed}, []);
      await c.submit(from: other, code: 1);
      await c.submit(sha: other, code: 1);
      await c.submit(preview: true);
      expect(c.status, 'open');
      c.git.duringRead = () {
        c.git.duringRead = null;
        final r = c.s.store.rows.first;
        c.s.store.rows[0] = (
          item: r.item,
          revision: 'moved',
          changed: r.changed,
        );
      };
      await c.submit(code: 1);
      expect(c.status, 'open');
    },
  );
}
