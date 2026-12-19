library;

import 'support/planning.dart';

void main() {
  test('crash after first child: dry-run completion blocks on missing child and live transition recovers it', () async {
    final c = await released(
      input: brief(bullets: ['simple | First.', 'simple | Second.']),
    );
    final tasks = children(c);
    expect(tasks, hasLength(2));
    final firstId = idOf(tasks[0]);
    final secondId = idOf(tasks[1]);

    checkout(c, candidate, {spec: assertion});
    await lockFiles(c);
    await c.s.write('start', firstId);
    await c.s.write('finish', firstId, reason: 'Done first.');

    // Simulate a crash where only the root and first (now done) task were
    // persisted, and the second released task was never written.
    final partialStore = Memory([c.s.item(c.id), c.s.item(firstId)]);
    final payload = utf8.encode(
      jsonEncode({'base': base, 'candidate': candidate}),
    );

    // Dry-run submit-code must refuse with graph.missing_released_child and
    // must not mutate storage.
    final dryRun = await c.s.runner.run(
      [
        'submit-code',
        c.id,
        '--person',
        owner,
        '--revision',
        c.s.revision(c.id),
        '--text-file',
        '-',
        '--dry-run',
        '--json',
      ],
      store: partialStore,
      now: () => c.s.now,
      terminal: c.s,
      readText: (_) async => payload,
    );
    expect(dryRun.code, 1);
    expect(
      jsonDecode(dryRun.out) as Map<String, Object?>,
      containsPair(
        'errors',
        contains(containsPair('rule', 'graph.missing_released_child')),
      ),
    );
    expect(partialStore.rows.map((r) => idOf(r.item)), [c.id, firstId]);

    // Live submit-code recovers the missing second task at the start of the
    // write, then refuses because the recovered task is still open.
    final liveSubmit = await c.s.runner.run(
      [
        'submit-code',
        c.id,
        '--person',
        owner,
        '--revision',
        c.s.revision(c.id),
        '--text-file',
        '-',
        '--json',
      ],
      store: partialStore,
      now: () => c.s.now,
      terminal: c.s,
      readText: (_) async => payload,
    );
    expect(liveSubmit.code, 1);
    expect(
      jsonDecode(liveSubmit.out) as Map<String, Object?>,
      containsPair(
        'errors',
        contains(containsPair('rule', 'graph.live_child')),
      ),
    );
    expect(partialStore.rows.map((r) => idOf(r.item)).toSet(), {
      c.id,
      firstId,
      secondId,
    });
  });

  test('loader refuses generated child section without generation source or defaultText', () async {
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: append, path: "kinds[id=task].formats[id=task-v3].sections", value: {id: extra, name: Extra, shape: prose}}',
          ),
        ],
      ),
      throwsA(
        allOf(
          invalidDefinition,
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('has no generation source or defaultText'),
          ),
        ),
      ),
    );
  });
}
