import 'support/publishing.dart';

const nested = '''schema: 1
type: workflow
id: printing
kinds:
  - id: volume
    root: true
    prefix: v
    children: [leaf]
    createFormat: 1
    formats:
      - id: volume-v1
        format: 1
        initial: collecting
        canHaveChildrenIn: [collecting]
        sections: [{id: outline, name: Outline, shape: prose}]
  - id: leaf
    root: false
    prefix: l
    directory: leaves
    children: []
    createFormat: 1
    formats:
      - id: leaf-v1
        format: 1
        initial: blank
        allowsAssignee: true
        sections: [{id: copy, name: Copy, shape: prose}]
steps:
  - {id: collecting, formatRef: volume-v1, status: collecting}
  - {id: bound, formatRef: volume-v1, status: bound, terminal: true, role: done}
  - {id: blank, formatRef: leaf-v1, status: blank}
  - {id: inking, formatRef: leaf-v1, status: inking, role: active}
  - {id: dry, formatRef: leaf-v1, status: dry, terminal: true, role: done}
gates:
  - id: full
    checks: [{id: leaves-dry, name: parentChildrenComplete}]
transitions:
  - id: bind
    command: bind
    actor: owner
    edges: [{id: cover, from: collecting, to: bound, gates: [full]}]
  - id: ink
    command: ink
    actor: assignee
    edges: [{id: draw, from: blank, to: inking}]
  - id: blot
    command: blot
    actor: assignee
    edges: [{id: wait, from: inking, to: dry}]
''';

void main() {
  test(
    'chapter metadata round-trips and is sealed, visible and immutable',
    () async {
      final book = Book(await compileBook());
      await book.run(createChapter());
      expect(book.id, matches(r'^c-[a-f0-9]{32}$'));
      final codec = book.runner.codec;
      final encoded = codec.encode(book.item);
      final decoded = codec.decode(encoded).item;
      expect(decoded.fields, book.item.fields);
      expect(decoded.sections, book.item.sections);
      expect(decoded.title, book.item.title);
      expect(
        () => codec.decode(encoded.replaceFirst('teens', 'adults')),
        throwsFormatException,
      );
      final view = await book.run(['show', book.id]);
      for (final value in ['teens', '17', 'false', 'Leave town.']) {
        expect(view.out, contains(value));
      }
      expect(book.item.fields['proof'], isFalse);
      expect(book.item.fields['pages'], 17);
      await book.run(['review', book.id], code: 2);
      await book.run(
        [
          'replace',
          book.id,
          '--person',
          owner,
          '--revision',
          book.s.revision(book.id),
          '--section',
          'audience',
          '--text-file',
          '-',
        ],
        text: 'adults',
        code: 1,
      );
      await book.move('submit', agent: author);
      await book.move('publish', agent: author, code: 1);
      await book.move('publish');
      expect(book.item.fields['status'], 'published');
      expect(book.item.fields['audience'], 'teens');
      await Book(await compileBook(), session: book.s).run(['check']);
    },
  );

  test(
    'reject missing, duplicated, unknown, reserved and mistyped fields',
    () async {
      final book = Book(await compileBook());
      for (final fields in [
        metadata.skip(1).toList(),
        [...metadata, 'pages=3'],
        [...metadata, 'foo=1'],
        [...metadata, 'status="published"'],
        ['audience=42', ...metadata.skip(1)],
        [metadata.first, 'pages="17"', metadata.last],
        [...metadata.take(2), 'proof=0'],
      ]) {
        final result = await book.runner.run(
          [...createChapter(fields), '--json'],
          store: book.s.store,
          now: () => book.s.now,
          terminal: book.s,
          readText: (_) async => utf8.encode(chapterBody),
        );
        expect(result.code, anyOf(1, 2), reason: fields.toString());
        expect(jsonDecode(result.out)['errors'], isNotEmpty);
      }
      expect(book.s.store.writes, 0);
    },
  );

  test(
    'next surfaces a readiness error rather than skipping a candidate',
    () async {
      final yaml = nested
          .replaceFirst('gates:', '''gates:
  - id: available
    checks: [{id: supply, name: local.stock}]''')
          .replaceFirst('to: inking}', 'to: inking, gates: [available]}');
      var fail = false;
      var calls = 0;
      final b = Book(
        await compileBook(
          yaml: yaml,
          handlers: [
            (
              name: 'local.stock',
              kind: 'check',
              params: {},
              outputs: {},
              invoke: (p, c) {
                calls++;
                if (fail) throw StateError('Inventory unavailable');
                return {'value': true};
              },
            ),
          ],
        ),
      );
      await b.run([
        'create',
        '--kind',
        'volume',
        '--person',
        owner,
        '--summary',
        'Volume',
        '--text-file',
        '-',
      ], text: '# Book\n\n## Outline\n\nInk.\n');
      final child = data(
        await b.run([
          'create',
          '--kind',
          'leaf',
          '--parent',
          b.id,
          '--person',
          owner,
          '--summary',
          'Leaf',
          '--text-file',
          '-',
        ], text: '# Page\n\n## Copy\n\nInk.\n'),
      )['id'];
      expect(data(await b.run(['next']))['id'], child);
      fail = true;
      final previous = calls;
      final failure = await b.run(['next'], code: 1);
      expect(calls, greaterThan(previous));
      expect(jsonDecode(failure.out)['errors'], isNotEmpty);
      expect(b.s.store.writes, 2);
    },
  );
  test('renamed activation, completion and actors drive the handoff', () async {
    final b = Book(await compileBook(yaml: nested));
    Future<String> create(
      String kind,
      String heading,
      List<String> options,
    ) async =>
        data(
              await b.run([
                'create',
                '--kind',
                kind,
                '--person',
                owner,
                '--summary',
                'Volume',
                '--text-file',
                '-',
                ...options,
              ], text: '# Book\n\n## $heading\n\nInk.\n'),
            )['id']
            as String;
    final root = await create('volume', 'Outline', []);
    final child = await create('leaf', 'Copy', [
      '--parent',
      root,
      '--assignee',
      'sam',
    ]);
    final next = data(await b.run(['next', '--plan', root]));
    expect(next['id'], child);
    expect(next['next'].toString(), contains('ink $child'));
    await b.move('bind', code: 1);
    Future<Result> act(String verb, String person, int code) => b.run([
      verb,
      child,
      '--revision',
      b.s.revision(child),
      '--person',
      person,
    ], code: code);
    await act('ink', owner, 1);
    await act('ink', 'sam', 0);
    final hint = data(await act('blot', 'sam', 0))['parent'] as Fields;
    expect(hint['command'], contains('bind $root'));
    expect(hint['role'], 'owner');
    await b.move('bind');
    expect(b.item.fields['status'], 'bound');
  });
}
