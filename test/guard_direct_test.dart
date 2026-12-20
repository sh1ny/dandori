import 'support/guard.dart';

void main() {
  test('the read view rejects both writes even with exclusion', () async {
    final db = Memory([plan()]);
    final view = ReadView(db);
    await view.locked((s) async {
      await expectLater(s.create(work(first)), throwsStateError);
      await expectLater(
        s.replace(planId, s.get(planId)!.revision, plan(status: 'done')),
        throwsStateError,
      );
    });
    expect(view.denied, 2);
    expect(db.writes, 0);
    expect(db.rows.single.item.fields['status'], 'accepted');
  });
  for (final split in [false, true]) {
    test(
      'immediate routes refuse drift and publish once, split=$split',
      () async {
        expect(
          await immediate(split),
          containsAll([
            'plan:import',
            'plan:replace',
            'change:pass',
            'task:start',
            'epic:finish',
            'story:drop',
          ]),
        );
      },
    );
  }
  test(
    'ordered sources are checked inside the same lock, never on a preview',
    () async {
      final layers = [
        formats(['plan']),
        v3,
      ];
      for (final fault in [
        'rename',
        'remove',
        'reorder',
        'content',
        'read',
        'none',
      ]) {
        final s = Session([plan(status: 'draft')]);
        var reads = 0;
        final runner = await loadWorkflow(
          patches: layers,
          rereadSources: () async {
            expect(s.store.held, isTrue);
            reads++;
            return switch (fault) {
              'rename' => [(name: 'new', bytes: layers.first.bytes), v3],
              'remove' => [v3],
              'reorder' => layers.reversed.toList(),
              'content' => [source('different', layers.first.name), v3],
              'read' => throw StateError('unreadable'),
              _ => layers,
            };
          },
        );
        final args = edit(s.store.rows.single);
        final preview = await command(runner, s.store, s, [
          ...args,
          '--dry-run',
        ], text: 'Updated');
        expect(data(preview)['preview'], true);
        expect(s.store.writes, 0);
        expect(reads, 0);
        final result = await command(runner, s.store, s, args, text: 'Updated');
        expect(reads, 1);
        if (fault == 'none') {
          expect(result.code, 0);
          expect(s.store.writes, 1);
        } else {
          refused(result, 'workflow.configuration_changed');
          expect(s.store.writes, 0);
        }
      }
    },
  );
  test(
    'stale replacement and unrelated unimported edits cannot write',
    () async {
      final s = Session([plan(status: 'draft')]);
      await s.write(
        'replace',
        planId,
        rev: '0' * 64,
        args: ['--section', 'Notes'],
        text: 'late',
        code: 1,
      );
      s.store.rows[0] = saved(s.item(planId), ['Why']);
      s.store.rows.add(saved(plan(id: otherPlan, status: 'draft'), ['Notes']));
      await s.write('import', planId, reason: 'One edit', code: 1);
      expect(s.store.writes, 0);
    },
  );
}
