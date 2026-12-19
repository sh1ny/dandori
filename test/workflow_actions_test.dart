import 'package:dandori/src/store.dart' show StorageException;

import 'support/publishing.dart';

String triggered = chapter
    .replaceFirst(
      '  - {id: writing, formatRef: chapter-v1, status: draft}',
      '''  - id: writing
    formatRef: chapter-v1
    status: draft
    triggers:
      - {id: begin, on: enter, actions: [{id: start, name: local.note, params: {label: begin}}]}
      - {id: go, on: leave, actions: [{id: leaving, name: local.note, params: {label: leave}}]}''',
    )
    .replaceFirst(
      '  - {id: checking, formatRef: chapter-v1, status: checking}',
      '''  - id: checking
    formatRef: chapter-v1
    status: checking
    triggers:
      - {id: land, on: enter, actions: [{id: arrival, name: local.note, params: {label: enter}}]}''',
    )
    .replaceFirst(
      '    command: submit',
      '''    command: submit
    writesSections: [notes]
    triggers:
      - id: record
        on: transition
        actions:
          - {id: mark, name: local.note, params: {label: stamp}, outputs: {sections: [notes]}}
          - {id: verify, name: local.note, params: {label: verify}, outputs: {sections: [notes]}}''',
    );

class BrokenStore extends Memory {
  BrokenStore() : super([]);
  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async =>
      throw const StorageException('disk full');
}

WorkflowHandler action(List<String> log, {String fault = ''}) => (
  name: 'local.note',
  kind: 'action',
  params: {
    'label': {'type': 'string', 'required': true},
  },
  outputs: {
    'sections': ['notes'],
    'evidence': [],
  },
  invoke: (params, context) {
    final label = params['label'] as String;
    log.add(label);
    if (label == 'verify') {
      if (fault != 'shape' && fault != 'undeclared') {
        expect((context['staged'] as Fields)['sections'], {'notes': 'Sent'});
      }
      if (fault == 'throw') throw StateError('denied');
    }
    return {
      'sections': {
        if (label == 'stamp')
          'notes': fault == 'shape' ? '## Story\n\nBad' : 'Sent',
        if (label == 'verify' && fault == 'conflict') 'notes': 'Overwritten',
        if (label == 'stamp' && fault == 'undeclared') 'story': 'Changed',
      },
      'evidence': {
        if (label == 'stamp' && fault == 'protected') 'status': 'published',
      },
    };
  },
);

void main() {
  test(
    'creation, leave, transition and entry stage one write; reads are inert',
    () async {
      final log = <String>[];
      final b = Book(
        await compileBook(yaml: triggered, handlers: [action(log)]),
      );
      await b.run(createChapter());
      expect(log, ['begin']);
      await b.move('submit', agent: author, preview: true);
      expect(b.item.sections['Notes'], 'None.');
      expect(log, ['begin', 'leave', 'stamp', 'verify', 'enter']);
      log.clear();
      await b.move('submit', agent: author);
      expect(b.s.store.writes, 2);
      expect(b.item.sections['Notes'], 'Sent');
      expect(history(b.item), hasLength(2));
      await b.run(['show', b.id]);
      await b.run(['check']);
      expect(log, ['leave', 'stamp', 'verify', 'enter']);
    },
  );

  for (final fault in [
    'throw',
    'conflict',
    'shape',
    'undeclared',
    'protected',
    'storage',
    'gate',
  ]) {
    test('abort all staged outputs on $fault', () async {
      final log = <String>[];
      final yaml = fault == 'gate'
          ? triggered.replaceFirst(
                  'to: checking}',
                  'to: checking, gates: [stop]}',
                ) +
                'gates:\n  - id: stop\n    checks: [{id: reject, name: local.no}]\n'
          : triggered;
      final runner = await compileBook(
        yaml: yaml,
        handlers: [
          action(log, fault: fault),
          (
            name: 'local.no',
            kind: 'check',
            params: {},
            outputs: {},
            invoke: (p, c) => {'value': false, 'reason': 'Denied'},
          ),
        ],
      );
      final store = fault == 'storage' ? BrokenStore() : Memory([]);
      final b = Book(runner, store: store);
      await b.run(createChapter());
      final row = store.rows.single;
      final before = document(row.item);
      final result = await b.run([
        'submit',
        idOf(row.item),
        '--person',
        owner,
        '--agent',
        author,
        '--revision',
        row.revision,
      ], code: fault == 'storage' ? 3 : 1);
      expect(document(store.rows.single.item), before);
      expect(store.writes, 1);
      if (fault == 'gate') {
        expect(log, ['begin']);
        expect(result.out, contains('Denied'));
      }
    });
  }

  for (final (label, from, to) in [
    ('unknown', 'local.note', 'local.missing'),
    ('missing', 'params: {label: begin}', 'params: {}'),
    ('extra', 'label: begin', 'label: begin, extra: true'),
    ('wrong type', 'label: begin', 'label: 1'),
    ('wrong phase', 'on: enter', 'on: replay'),
    ('illegal target', 'writesSections: [notes]', 'writesSections: [lost]'),
    ('duplicate binding', 'id: verify', 'id: mark'),
  ]) {
    test('validate action $label before execution', () async {
      final log = <String>[];
      await expectLater(
        compileBook(
          yaml: triggered.replaceFirst(from, to),
          handlers: [action(log)],
        ),
        throwsA(invalidDefinition),
      );
      expect(log, isEmpty);
    });
  }
  test('registry cannot shadow a handler', () async {
    await expectLater(
      compileBook(yaml: triggered, handlers: [action([]), action([])]),
      throwsA(isA<FormatException>()),
    );
  });
}
