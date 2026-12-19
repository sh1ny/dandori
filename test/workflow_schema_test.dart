import 'support/publishing.dart';

void main() {
  test('named bytes are compiled independently of caller mutations', () async {
    final input = source(chapter);
    final compiled = await loadWorkflow(project: input);
    input.bytes.fillRange(0, input.bytes.length, 0);
    expect(compiled.codec.workflow.rootKind.name, 'chapter');
    expect(compiled.codec.workflow.creationFormatFor('chapter'), 1);
    expect(() => compiled.codec.workflow.kinds.clear(), throwsUnsupportedError);
  });
  for (final (label, original, replacement) in [
    ('schema version', 'schema: 1', 'schema: 2'),
    ('unknown key', 'prefix: c', 'prefix: c\n    mystery: true'),
    ('type', 'required: true', 'required: "true"'),
    ('duplicate section', 'id: notes', 'id: story'),
    ('duplicate edge key', 'id: send', 'id: send, id: send'),
    (
      'duplicate edge ID across different sources',
      'to: checking}',
      'to: checking}\n      - {id: send, from: checking, to: printed}',
    ),
    ('missing root', 'root: true', 'root: false'),
    ('bad prefix', 'prefix: c', 'prefix: cc'),
    ('unsafe path', 'prefix: c', 'prefix: c\n    directory: ../outside'),
    ('missing format', 'createFormat: 1', 'createFormat: 9'),
    ('wrong kind', 'children: []', 'children: [lost]'),
    ('reserved field', 'id: pages', 'id: status'),
    ('invalid section', 'shape: prose', 'shape: magic'),
    ('bad initial', 'initial: writing', 'initial: lost'),
    ('unknown step', 'to: checking', 'to: lost'),
    ('duplicate status', 'status: checking', 'status: draft'),
    ('reserved command', 'command: submit', 'command: check'),
    ('unreachable', 'to: checking', 'to: printed'),
    ('terminal outgoing', 'status: draft', 'status: draft, terminal: true'),
    (
      'ambiguous destination',
      'to: checking}',
      'to: checking}\n      - {id: also, from: writing, to: checking}',
    ),
    (
      'early fallback',
      'to: checking}',
      'to: checking}\n      - {id: next, from: writing, to: printed}',
    ),
  ]) {
    test('load rejects $label with the source and location', () async {
      final bad = chapter.replaceFirst(original, replacement);
      expect(bad, isNot(chapter));
      await expectLater(
        compileBook(yaml: bad),
        throwsA(
          isA<FormatException>()
              .having((e) => e.toString(), 'source', contains('fiction.yaml'))
              .having(
                (e) => e.toString(),
                'line or selector',
                matches(RegExp(r':\d+|line \d+|\[id=')),
              ),
        ),
      );
    });
  }
}
