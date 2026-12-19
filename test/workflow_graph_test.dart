import 'support/publishing.dart';

final branches =
    chapter.replaceFirst('to: checking}', '''to: checking, gates: [quality]}
      - {id: bypass, from: writing, to: printed}''') +
    '''gates:
  - id: quality
    checks:
      - {id: readable, name: local.readable}
      - {id: clean, name: "!local.dirty"}
''';

void main() {
  test('restoration expands every source before checking for cycles', () async {
    final marked =
        chapter.replaceFirst(
          'transitions:',
          '''  - {id: held, formatRef: chapter-v1, status: held, role: blocked}
transitions:
  - id: pause
    command: pause
    actor: author
    edges:
      - {id: delay, from: writing, to: held}
      - {id: interrupt, from: checking, to: held}
  - id: continue
    command: continue
    actor: author
    edges:
      - {id: resume, from: held, restoreBeforeBlock: true, loop: holds}''',
        ) +
        '  - {id: holds, limit: 2}\n';
    final b = Book(await compileBook(yaml: marked));
    await b.run(createChapter());
    for (final state in ['draft', 'checking']) {
      if (state == 'checking') await b.move('submit', agent: author);
      await b.move('pause', agent: author);
      expect(b.item.fields['status'], 'held');
      await b.move('continue', agent: author);
      expect(b.item.fields['status'], state);
    }
    await b.run(['check']);
    // Remove the declaration too: an unused loop must not mask this cycle.
    final unmarked = marked
        .replaceFirst(', loop: holds', '')
        .replaceFirst('  - {id: holds, limit: 2}\n', '');
    await expectLater(compileBook(yaml: unmarked), throwsA(invalidDefinition));
  });
  for (final (readable, dirty, status) in [
    (true, false, 'checking'),
    (false, true, 'published'),
    (true, true, 'published'),
    (true, null, 'draft'),
  ]) {
    test(
      'ordered conjunction $readable, negated $dirty selects $status',
      () async {
        final calls = <String>[];
        WorkflowHandler flag(String key, bool? value) => (
          name: 'local.$key',
          kind: 'check',
          params: {},
          outputs: {},
          invoke: (p, c) {
            calls.add(key);
            if (value == null) throw StateError('unavailable');
            return {'value': value};
          },
        );
        final b = Book(
          await compileBook(
            yaml: branches,
            handlers: [flag('readable', readable), flag('dirty', dirty)],
          ),
        );
        await b.run(createChapter());
        await b.move('submit', agent: author, code: dirty == null ? 1 : 0);
        expect(b.item.fields['status'], status);
        expect(calls, ['readable', if (readable) 'dirty']);
        await b.run(['check']);
        expect(calls, ['readable', if (readable) 'dirty']);
      },
    );
  }

  for (final (label, yaml) in [
    (
      'unbounded cycle',
      chapter.replaceFirst(', loop: revisions', '').split('loops:').first,
    ),
    ('missing limit', chapter.replaceFirst(', limit: 3', '')),
    ('zero', chapter.replaceFirst('limit: 3', 'limit: 0')),
    ('negative', chapter.replaceFirst('limit: 3', 'limit: -1')),
    ('unused', '$chapter  - {id: unused, limit: 1}\n'),
    (
      'self-edge',
      chapter.replaceFirst('loops:', '''  - id: repeat
    command: repeat
    actor: author
    edges: [{id: same, from: writing, to: writing}]
loops:'''),
    ),
  ]) {
    test('refuse $label', () async {
      await expectLater(compileBook(yaml: yaml), throwsA(invalidDefinition));
    });
  }

  test(
    'two commands share a persistent budget and cannot evade it by fallback',
    () async {
      final yaml = chapter.replaceFirst('loops:', '''  - id: recall
    command: recall
    actor: author
    edges:
      - {id: back, from: checking, to: writing, loop: revisions, gates: [always]}
      - {id: escape, from: checking, to: printed}
gates:
  - id: always
    checks: [{id: yes, name: local.yes}]
loops:''');
      final handlers = <WorkflowHandler>[
        (
          name: 'local.yes',
          kind: 'check',
          params: {},
          outputs: {},
          invoke: (p, c) => {'value': true},
        ),
      ];
      Future<Book> open(Session s, [int limit = 3]) async => Book(
        await compileBook(
          yaml: yaml.replaceFirst('limit: 3', 'limit: $limit'),
          handlers: handlers,
        ),
        session: s,
      );
      var b = await open(Session());
      await b.run(createChapter());
      for (final verb in ['return', 'recall', 'return']) {
        await b.move('submit', agent: author);
        final agent = verb == 'return' ? reviewer : author;
        await b.move(verb, agent: agent, preview: true);
        await b.move(verb, agent: agent);
        b = await open(b.s);
        await b.run(['check']);
      }
      await (await open(b.s, 2)).run(['check'], code: 1);
      await b.move('submit', agent: author);
      final denied = await b.move('recall', agent: author, code: 1);
      final error = (jsonDecode(denied.out)['errors'] as List)
          .cast<Fields>()
          .singleWhere((e) => e['rule'] == 'workflow.loop_limit');
      expect(error['loop'], 'revisions');
      expect(error['count'], 3);
      expect(error['limit'], 3);
      expect(b.item.fields['status'], 'checking');
      await b.move('publish');
      expect(b.item.fields['status'], 'published');
    },
  );

  test(
    'default restoration and review limits count history, not edits',
    () async {
      final task = work(first, status: 'active');
      final draft = plan(status: 'draft', id: otherPlan);
      for (var i = 0; i < 100; i++) {
        history(task).addAll([
          event('block', 'blocked', extra: {'reason': 'Hold'}),
          event('edit', 'blocked', extra: {'section': 'Notes'}),
          event('resume', 'active'),
        ]);
        history(draft).addAll([
          event('submit', 'review', agent: author),
          event('withdraw', 'draft', agent: author),
        ]);
      }
      final s = Session([plan(), task, draft]);
      await s.run(['check']);
      await s.write('block', first, reason: 'One more');
      await s.write('resume', first, code: 1);
      await s.write('submit', otherPlan, agent: author);
      await s.write('withdraw', otherPlan, agent: author, code: 1);
      await s.write('drop', first, reason: 'Stop');
    },
  );
}
