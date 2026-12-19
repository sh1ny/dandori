import 'support/publishing.dart';

void main() {
  test('ordered scalar sets have observable last-writer semantics', () async {
    final input = source(chapter);
    final result = await loadWorkflow(
      project: input,
      patches: [
        layer(
          '  - {op: set, path: "transitions[id=submit-chapter].command", value: send}',
        ),
        layer(
          '  - {op: set, path: "transitions[id=submit-chapter].command", value: post}',
          'mine.yaml',
        ),
      ],
    );
    final b = Book(result);
    await b.run(createChapter());
    await b.move('send', code: 2);
    await b.move('submit', code: 2);
    await b.move('post', agent: author);
    expect(b.item.fields['status'], 'checking');
    expect(history(b.item).last['action'], 'post');
    expect(utf8.decode(input.bytes), chapter);
  });

  test(
    'append to omitted list, remove and reappend an edge with a new gate list',
    () async {
      final b = Book(
        await compileBook(
          patches: [
            layer('''  - op: append
    path: gates
    value: {id: guard, checks: [{id: denied, name: local.deny}]}
  - {op: remove, path: "transitions[id=submit-chapter].edges[id=send]"}
  - op: append
    path: "transitions[id=submit-chapter].edges"
    value: {id: send, from: writing, to: checking, gates: [guard]}'''),
          ],
          handlers: [
            (
              name: 'local.deny',
              kind: 'check',
              params: {},
              outputs: {},
              invoke: (p, c) => {'value': false, 'reason': 'Objection'},
            ),
          ],
        ),
      );
      await b.run(createChapter());
      final result = await b.move('submit', agent: author, code: 1);
      expect(result.out, contains('Objection'));
    },
  );

  test(
    'temporary dangling references are resolved on the final version',
    () async {
      final b = Book(
        await compileBook(
          patches: [
            layer('  - {op: remove, path: "loops[id=revisions]"}'),
            layer(
              '  - {op: append, path: loops, value: {id: revisions, limit: 1}}',
              'fix.yaml',
            ),
          ],
        ),
      );
      await b.run(createChapter());
      await b.move('submit', agent: author);
      await b.move('return', agent: reviewer);
      await b.move('submit', agent: author);
      await b.move('return', agent: reviewer, code: 1);
    },
  );

  for (final operation in [
    'remove, path: "steps[id=gone]"',
    'remove, path: "steps[id=checking]"',
    'remove, path: "steps[0]"',
    'remove, path: "steps[id=*]"',
    'remove, path: "steps"',
    'set, path: "steps[id=writing].id", value: rename',
    'set, path: schema, value: 1',
    'set, path: "loops[id=revisions].limit", value: "2"',
    'set, path: "transitions[id=submit-chapter].edges[id=send].loop", value: revisions',
    'append, path: "loops[id=revisions].limit", value: 4',
    'append, path: loops, value: {id: revisions, limit: 42}',
  ]) {
    test('reject and locate $operation atomically', () async {
      final base = source(chapter);
      final patch = layer(
        '  - {op: set, path: "loops[id=revisions].limit", value: 1}\n  - {op: $operation}',
      );
      await expectLater(
        loadWorkflow(project: base, patches: [patch]),
        throwsA(
          isA<FormatException>()
              .having((e) => e.toString(), 'layer', contains('team.yaml'))
              .having(
                (e) => e.toString(),
                'operation',
                matches(RegExp(r'operation|\[1\]|:5|line 5')),
              ),
        ),
      );
      expect(utf8.decode(base.bytes), chapter);
    });
  }
}
