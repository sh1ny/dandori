@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/store.dart' show DiagnosticSnapshot;

import 'support/seam_receipts.dart';

// Compact projections captured at d44360f. Preserve key order and missing
// versus empty. In particular, a failed strict scan still has a pending row.
const keys = {
  'show': 'id revision tier risk triage text context next command',
  'list': 'items',
  'check': 'counts',
  'next': 'item reason parents',
  'prime': 'store person personSource rules restrictedActions createGuidance agent personOnly waiting',
};

void main() {
  test('red: pending rows use only the selected output key', () async {
    final b = await probeKeys();
    for (final verb in ['show', 'list', 'check']) {
      final out = data(await b.run([verb, if (verb == 'show') b.id]));
      expect(out, isNot(contains('releasePending')), reason: verb);
      expect(
        out['pressPending'],
        verb == 'show'
            ? [proofA]
            : [
                {
                  'root': b.id,
                  'missing': [proofA],
                },
              ],
        reason: verb,
      );
    }
  });
  for (final e in shapes.entries) {
    test('compat: d44360f producing format, ${e.key}', () async {
      final b = await edition(true, e.value);
      final before = b.s.snapshot();
      final writes = b.s.store.writes;
      final invalid = e.key == 'ticket' || e.key == 'nonlist';
      final missing = switch (e.key) {
        'tail' => <String>[],
        'missing' => [proofA],
        'duplicate' => [proofA, proofB],
        _ => null,
      };
      for (final args in [
        ['show', b.id],
        ['list'],
        ['check'],
        ['next'],
        ['prime', '--person', owner],
        manual(b),
      ]) {
        final verb = args.first;
        final refusal = invalid || verb == 'create';
        final result = await b.run(
          args,
          code: refusal ? 1 : 0,
          text: proofText,
        );
        if (refusal) {
          final d = rows(jsonDecode(result.out) as Fields, 'errors').single;
          final (rule, field) = switch (e.key) {
            'empty' => ('graph.generated_children_only', 'parent'),
            'missing' => ('release.count_mismatch', 'release'),
            'duplicate' => ('release.duplicate_id', 'release'),
            'tail' => ('release.invalid_receipt', 'release'),
            _ => ('release.missing_receipt', 'history'),
          };
          expect(
            [d['rule'], d['location'], d['field']],
            [rule, b.id, field],
            reason: verb,
          );
          continue;
        }
        final payload = data(result);
        final pending = missing != null && verb != 'next' && verb != 'prime';
        expect(payload.keys, [
          ...keys[verb]!.split(' '),
          if (pending) 'releasePending',
        ]);
        if (pending) {
          expect(
            jsonEncode(payload['releasePending']),
            jsonEncode(
              verb == 'show'
                  ? missing
                  : [
                      {'root': b.id, 'missing': missing},
                    ],
            ),
          );
        }
        if (verb == 'next') expect(payload['item'], isNull);
        if (verb == 'prime') {
          final rows = [
            for (final group in ['agent', 'personOnly', 'waiting'])
              ...payload[group] as List,
          ];
          expect(rows.single['id'], b.id);
          expect(rows.single['next']['mode'], isNot('breakdown'));
        }
      }
      expect(
        completion(b),
        missing == null
            ? 'graph.no_done_child'
            : 'graph.missing_released_child',
      );
      expect(b.s.snapshot(), before);
      expect(b.s.store.writes, writes);
    });
  }
  test('compat: filtering items does not filter pending roots', () async {
    final b = await edition(true, shapes['missing']);
    final out = data(await b.run(['list', '--kind', 'proof']));
    expect(out['items'], isEmpty);
    expect(out['releasePending'], [
      {
        'root': b.id,
        'missing': [proofA],
      },
    ]);
    for (final verb in ['list', 'check', 'show']) {
      final result = await command(b.runner, b.s.store, b.s, [
        verb,
        if (verb == 'show') b.id,
      ], json: false);
      expect(result.code, 0);
      expect(
        result.out.split('\n').lastWhere((s) => s.isNotEmpty),
        contains(proofA),
      );
    }
  });
  test(
    'red: all three plain outputs use the label supplied by the producer',
    () async {
      final b = withReceipts(
        await edition(true, shapes['missing']),
        label: 'Press712',
      );
      for (final verb in ['show', 'list', 'check']) {
        final r = await command(b.runner, b.s.store, b.s, [
          verb,
          if (verb == 'show') b.id,
        ], json: false);
        expect(r.code, 0, reason: r.out);
        final line = r.out.split('\n').lastWhere((s) => s.isNotEmpty);
        expect(line, contains(verb == 'check' ? 'press712' : 'Press712'));
        expect(line, contains(proofA));
      }
    },
  );
  test(
    'compat: completion error on entering ready stays local in prime',
    () async {
      final b = await edition(true, shapes['missing']);
      final yaml = chapterWorkflow(true).replaceFirst(
        '    command: issue',
        '    command: issue\n    guards: [{id: children, name: parentChildrenComplete}]',
      );
      final reopened = Book(await compileBook(yaml: yaml), session: b.s);
      final row = rows(
        data(await reopened.run(['prime', '--person', owner])),
        'waiting',
      ).single;
      expect(row['id'], b.id);
      expect((row['next'] as Fields)['diagnosticCodes'], [
        'graph.missing_released_child',
      ]);
    },
  );
  test(
    'red: an independent snapshot fault with the same code stops prime',
    () async {
      final b = await edition(false);
      final store = FaultyStore(b.item);
      final out = await command(b.runner, store, b.s, [
        'prime',
        '--person',
        owner,
      ]);
      expect(out.code, 1);
      expect(jsonDecode(out.out)['data'], isNull);
    },
  );
  for (final target in [ModuleTarget.next, ModuleTarget.show]) {
    test(
      'red: ${target.name} slot available without production even with bounds',
      () async {
        final r = await slots(target, '        minWork: 1\n');
        final b = await manuscript(runner: r);
        if (target == ModuleTarget.show) {
          expect(data(await b.run(['show', b.id]))['releasePending'], 7);
        } else {
          final descriptions = (r as ConfiguredWorkflowRunner).registry
              .descriptionsFor(target);
          expect(
            descriptions.any((d) => d.topLevel.contains('releasePending')),
            isTrue,
          );
        }
      },
    );
  }
  test('red: next slot remains available on an active workflow', () async {
    final r = await slots(ModuleTarget.next, pair) as ConfiguredWorkflowRunner;
    expect(
      r.registry
          .descriptionsFor(ModuleTarget.next)
          .any((d) => d.topLevel.contains('releasePending')),
      isTrue,
    );
  });
  test('compat: show slot collides before the first publication', () async {
    await expectLater(
      slots(ModuleTarget.show, pair),
      configError('modules.reserved_slot'),
    );
  });
  test('red: a patch activates the show collision, not registration', () async {
    final patch = layer(
      [
        setting(v1Path, 'generatedChildKind', 'proof'),
        setting(v1Path, 'generatedChildFormat', '2'),
      ].join('\n'),
    );
    final control = await compileBook(
      yaml: press(settings: ''),
      patches: [patch],
    ) as ConfiguredWorkflowRunner;
    final w = control.codec.workflow;
    expect(
      control.registry
          .formatPolicyFor(w, w.resolveKind('chapter', 1)!, 1)!
          .production,
      isNotNull,
    );
    final idle = await slots(ModuleTarget.show, '');
    expect(idle.codec.workflow.resolveKind('chapter', 1), isNotNull);
    await expectLater(
      slots(ModuleTarget.show, '', patches: [patch]),
      configError('modules.reserved_slot'),
    );
  });
  test(
    'red: an inactive create format cannot hide an active version override',
    () async {
      final yaml = press(settings: '')
          .replaceFirst('schema: 1', 'schema: 1\nformatVersion: 2')
          .replaceFirst('createFormat: 1', 'createFormat: 2')
          .replaceFirst('  - id: proof\n', '''      - id: chapter-v2
        format: 2
        initial: writing
        sections: [{id: notes, name: Notes, shape: prose}]
  - id: proof
''')
          .replaceFirst('steps:\n', '''steps:
  - {id: writing, formatRef: chapter-v2, status: writing}
  - {id: archived, formatRef: chapter-v2, status: archived, terminal: true}
''')
          .replaceFirst('loops: [', '''  - id: archive
    command: archive
    actor: author
    edges: [{id: archive, from: writing, to: archived}]
loops: [''');
      final r = await slots(
        ModuleTarget.show,
        '',
        yaml: yaml,
      ) as ConfiguredWorkflowRunner;
      final host = dartHost(r.codec.workflow, {
        'generatedChildKind': {v1Path: 'proof'},
        'generatedChildFormat': {v1Path: 2},
      });
      expect(host.kinds['chapter']!.formatId, 'chapter-v2');
      expect(
        r.registry
            .formatPolicyFor(host, host.resolveKind('chapter', 1)!, 1)!
            .production,
        isNotNull,
      );
      expect(
        () => r.registry.validateWorkflow(host),
        configError('modules.reserved_slot'),
      );
    },
  );
}

Future<ConfiguredWorkflow> slots(
  ModuleTarget target,
  String settings, {
  List<WorkflowSource> patches = const [],
  String? yaml,
}) => loadWorkflow(
  project: source(
    '${yaml ?? press(settings: settings)}modules: [default, labels]\n',
  ),
  patches: patches,
  modules: [
    WorkflowModule(
      id: 'labels',
      descriptions: [
        ModuleDescription(
          target: target,
          topLevel: const ['releasePending'],
          describe: (_) => (
            topLevel: {'releasePending': 7},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    ),
  ],
);

// Store diagnostics are inputs; the assertion concerns prime's routing only.
class FaultyStore extends Memory implements DiagnosticSnapshot {
  FaultyStore(Item row) : super([row]);
  @override
  bool get storeExists => true;
  @override
  String get storeRoot => 'memory';
  @override
  List<Diagnostic> get storeDiagnostics => [
    Diagnostic(
      location: chapterId,
      field: 'status',
      rule: 'graph.missing_released_child',
      reason: 'unrelated',
      repair: 'inspect',
    ),
  ];
}
