@Timeout(Duration(minutes: 5))
library;

import 'support/guard.dart' show command;
import 'support/seam_release_codec.dart' show located;
import 'support/seam_release_press.dart';

const _ticket = {'ticket': 1};

/// A press workflow whose `issue` command prints a ticket as `release`.
String _press({
  String settings = pair,
  String openIn = '[paused]',
  String optional = '',
}) =>
    press(
          settings: settings,
          actions: '''$optional    triggers:
      - id: publish
        on: transition
        actions: [{id: print, name: local.print, outputs: {evidence: [release]}}]
''',
        )
        .replaceFirst(
          'canHaveChildrenIn: [ready, paused]',
          'canHaveChildrenIn: $openIn',
        )
        .replaceFirst(
          'kinds:\n',
          'evidenceFields:\n  - {id: release, kind: structuredJson}\nkinds:\n',
        );

Future<Book> _issuable(String yaml, {Object? value = _ticket}) => manuscript(
  yaml: yaml,
  handlers: [
    (
      name: 'local.print',
      kind: 'action',
      params: {},
      outputs: {
        'evidence': ['release'],
      },
      invoke: (_, _) => {
        'evidence': {'release': value},
      },
    ),
  ],
);

void main() {
  const optional = '    optionalFields: [release]\n';

  test('a generating format refuses an unlisted value on a move that creates '
      'nothing', () async {
    final b = await _issuable(_press());
    final before = b.item;
    located(
      await b.move('issue', code: 1),
      b.id,
      'evidence.fields',
      'history[2]',
    );
    expect(b.item, before);
  });

  for (final value in [_ticket, null]) {
    test('a move that needs a receipt refuses an unlisted $value', () async {
      final b = await _issuable(
        _press(openIn: '[ready, paused]'),
        value: value,
      );
      final before = b.s.snapshot();
      located(
        await b.move('issue', code: 1),
        b.id,
        'workflow.conflicting_output',
        'release',
      );
      expect(b.s.snapshot(), before);
    });
  }

  for (final settings in [pair, '']) {
    final name = settings.isEmpty ? 'without' : 'with';
    test('a listed value is kept $name generation', () async {
      final b = await _issuable(_press(settings: settings, optional: optional));
      await b.move('issue');
      expect(history(b.item).last['release'], {'ticket': 1});
      await b.run(['check']);
    });
  }

  test('a format without generation ignores an unlisted value', () async {
    final b = await _issuable(_press(settings: ''));
    await b.move('issue');
    expect(history(b.item).last['to'], 'ready');
    expect(history(b.item).last, isNot(contains('release')));
    await b.run(['check']);
  });

  test('a second entry into an open status creates no more records', () async {
    final yaml = press().replaceFirst('loops: [', '''  - id: reopen
    command: reopen
    actor: author
    edges: [{id: reopen, from: ready, to: draft, loop: breaks}]
loops: [''');
    final b = await manuscript(yaml: yaml);
    await b.move('issue');
    final proofs = b.s.store.rows.length;
    expect(proofs, 3);
    await b.move('reopen');
    final asked = <String>[];
    await command(
      b.runner,
      b.s.store,
      b.s,
      ['issue', b.id, '--person', owner, '--revision', b.s.revision(b.id)],
      split: true,
      nextId: (prefix) {
        asked.add(prefix);
        return '$prefix-${'${asked.length}' * 32}';
      },
    );
    expect(asked, isEmpty);
    expect(b.s.store.rows, hasLength(proofs));
  });

  for (final settings in [pair, '']) {
    final generates = settings.isNotEmpty;
    test('prime suggests child creation only where create allows it, '
        'generates=$generates', () async {
      final b = await manuscript(
        yaml: press(settings: settings)
            .replaceFirst('from: ready, to: paused', 'from: draft, to: paused')
            .replaceFirst(
              'status: closed, terminal: true',
              'status: closed, terminal: true, role: done',
            )
            .replaceFirst(
              'status: delivered, terminal: true',
              'status: delivered, terminal: true, role: dropped',
            )
            .replaceFirst(
              '    edges: [{id: close,',
              '    guards: [{id: complete, name: parentChildrenComplete}]\n'
                  '    edges: [{id: close,',
            ),
      );
      await b.move('issue');
      final proofs = [
        for (final r in b.s.store.rows)
          if (idOf(r.item) != b.id) idOf(r.item),
      ];
      expect(proofs, hasLength(generates ? 2 : 0));
      for (final id in proofs) {
        await b.run([
          'deliver', id, '--person', owner, '--revision', b.s.revision(id), //
        ]);
      }
      final prime = await b.run(['prime', '--person', owner]);
      final create = await b.run(
        [
          'create', '--kind', 'proof', '--parent', b.id, '--person', owner, //
          '--summary', 'Proof', '--text-file', '-', '--dry-run',
        ],
        text: '# Proof\n\n## Notes\n\nNorth.\n',
        code: generates ? 1 : 0,
      );
      if (generates) {
        expect(create.out, contains('graph.generated_children_only'));
      }
      expect(prime.out.contains('"breakdown"'), !generates);
    });
  }
}
