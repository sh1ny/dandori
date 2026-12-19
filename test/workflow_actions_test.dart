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
    'the same authorized action may edit Notes only before locking',
    () async {
      final yaml =
          chapter
              .replaceFirst(
                '        sections:',
                '        lockedSections: [notes]\n        sections:',
              )
              .replaceFirst('transitions:', '''transitions:
  - id: seal-copy
    command: seal
    actor: author
    lockEffect: computeAndSet
    requiredFields: [locks]
    edges: [{id: freeze, from: writing, to: checking}]''')
              .replaceFirst(
                '    command: publish',
                '''    command: publish
    writesSections: [notes]
    triggers:
      - id: record
        on: transition
        actions:
          - {id: mark, name: local.note, params: {label: stamp}, outputs: {sections: [notes]}}''',
              ) +
          'evidenceFields:\n  - {id: locks, kind: locksMap}\n';
      final log = <String>[];
      final runner = await compileBook(yaml: yaml, handlers: [action(log)]);
      final unlocked = Book(runner);
      await unlocked.run(createChapter());
      await unlocked.move('submit', agent: author);
      await unlocked.move('publish');
      expect(log, ['stamp']);
      expect(unlocked.item.sections['Notes'], 'Sent');

      final locked = Book(runner);
      await locked.run(createChapter());
      await locked.move('seal', agent: author);
      expect(locked.item.fields['status'], 'checking');
      expect(locked.item.fields['locks'], contains('Notes'));
      final before = locked.s.snapshot();
      await locked.move('publish', code: 1);
      expect(locked.s.snapshot(), before);
      expect(locked.item.sections['Notes'], 'None.');
    },
  );

  for (final receipt in <Object>['printed', 17, '   ']) {
    test(
      'declared nonblank evidence is validated before commit: "$receipt"',
      () async {
        final yaml =
            chapter.replaceFirst('    command: submit', '''    command: submit
    requiredFields: [receipt]
    triggers:
      - id: issue
        on: transition
        actions:
          - {id: sign, name: local.issue, outputs: {evidence: [receipt]}}''') +
            'evidenceFields:\n  - {id: receipt, kind: nonblankText}\n';
        var calls = 0;
        final b = Book(
          await compileBook(
            yaml: yaml,
            handlers: [
              (
                name: 'local.issue',
                kind: 'action',
                params: {},
                outputs: {
                  'sections': [],
                  'evidence': ['receipt'],
                },
                invoke: (p, c) {
                  calls++;
                  return {
                    'sections': {},
                    'evidence': {'receipt': receipt},
                  };
                },
              ),
            ],
          ),
        );
        await b.run(createChapter());
        final before = b.s.snapshot();
        final valid = receipt == 'printed';
        await b.move('submit', agent: author, code: valid ? 0 : 1);
        expect(calls, 1);
        if (valid) {
          expect(history(b.item).last['receipt'], receipt);
          await b.run(['check']);
        } else {
          expect(b.s.snapshot(), before);
        }
      },
    );
  }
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
