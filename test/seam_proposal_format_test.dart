@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/cli.dart' show runCli;
import 'package:dandori/src/modules/default/shipped_modules.dart';

import 'support/editorial.dart' show EditorialHost, grants;
import 'support/native.dart' show File, sandbox;
import 'support/planning.dart';
import 'support/seam_internal.dart';
import 'support/seam_proposal_boundary.dart';

const _path = 'kinds[id=chapter].formats[id=chapter-v1]';
const _other = 'kinds[id=chapter].formats[id=chapter-v2]';
const _change = 'kinds[id=change].formats[id=change-v1]';
const _key = 'acceptanceMinimum';
final _thresholdHigh = layer(_set('high', _change));
String _book({
  String? value = 'low',
  String? modules = 'default',
  String? guard,
}) {
  var text = '${chapter}levels: [{id: low, rank: 1}, {id: high, rank: 2}]\n';
  if (modules != null) text += 'modules: [$modules]\n';
  if (value != null)
    text = text.replaceFirst(
      'initial: writing',
      'initial: writing\n        $_key: $value',
    );
  if (guard != null)
    text = text.replaceFirst(
      'command: submit',
      'command: submit\n    guards: [{id: observe, name: $guard}]',
    );
  return text;
}

String _versions(String old) =>
    _book(value: old)
        .replaceFirst('schema: 1', 'schema: 1\nformatVersion: 2')
        .replaceFirst('createFormat: 1', 'createFormat: 2')
        .replaceFirst('steps:\n', '''      - id: chapter-v2
        format: 2
        initial: composing
        acceptanceMinimum: high
        sections: [{id: story, name: Story, shape: prose}]
steps:
  - {id: composing, formatRef: chapter-v2, status: composing}
  - {id: issued, formatRef: chapter-v2, status: issued, terminal: true}
''')
        .replaceFirst('loops:\n', '''  - id: issue
    command: issue
    actor: author
    edges: [{id: issue, from: composing, to: issued}]
loops:
''');
Object? _value(Workflow w, [String path = _path]) =>
    w.extension('default', _key, path: path);
String _set(String value, [String path = _path]) =>
    '  - {op: set, path: "$path.$_key", value: $value}';
Matcher _bad(List<String> parts, {bool repair = false}) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'diagnostic',
    allOf([
      for (final p in parts) contains(p),
      if (repair) matches(RegExp(r'\S.* Repair: \S')),
    ]),
  ),
);
Workflow _compile(String text, List<WorkflowSource> patches, bool setup) {
  final doc = composeEffectiveWorkflow(
    project: source(text),
    modules: [],
    patches: patches,
  ).document;
  return setup
      ? compileWorkflowNodeForSetup(doc, modules: shippedModuleCatalog).workflow
      : compileWorkflowNode(doc, modules: shippedModuleCatalog).workflow;
}

Workflow _dart(Workflow w, Object? value) => Workflow(
  formatVersion: w.formatVersion,
  summaryMaxScalarLength: w.summaryMaxScalarLength,
  summaryFieldName: w.summaryFieldName,
  fieldOrder: w.fieldOrder,
  cliChannel: w.cliChannel,
  bootstrapChannel: w.bootstrapChannel,
  createAction: w.createAction,
  editAction: w.editAction,
  editSectionField: w.editSectionField,
  importAction: w.importAction,
  lockExtraFields: w.lockExtraFields,
  identityLockFields: w.identityLockFields,
  evidenceFields: w.evidenceFields,
  kinds: w.kinds,
  readCommands: w.readCommands,
  steps: w.steps,
  loops: w.loops,
  gates: w.gates,
  levels: w.levels,
  extensions: w.extensions,
  scopedExtensions: {
    ...w.scopedExtensions,
    'default': {
      ...?w.scopedExtensions['default'],
      _key: {_path: value, _other: 'high'},
    },
  },
);

void main() {
  proposalBoundary(threshold: true);
  test(
    'selected default and host copies expose both versions independently',
    () async {
      final w = (await loadWorkflow(project: source(_versions('low'))))
          .codec
          .workflow;
      for (final copy in [
        w,
        withReadCommands(w, w.readCommands),
        for (final setup in [true, false])
          _compile(_versions('low'), [], setup),
      ]) {
        expect(copy.creationFormatFor('chapter'), 2);
        expect(_value(copy), 'low');
        expect(_value(copy, _other), 'high');
      }
      for (final profile in [
        defaultWorkflow,
        (await loadWorkflow()).codec.workflow,
      ]) {
        expect(_value(profile, _change), 'medium');
        expect(_value(profile, 'kinds[id=plan].formats[id=plan-v1]'), isNull);
      }
    },
  );
  test('omission selects the host profile', () async {
    final book = await loadWorkflow(project: source(_book(modules: null)));
    expect(_value(book.codec.workflow), 'low');
  });
  test('empty selection leaves the format field unowned', () async {
    await loadWorkflow(project: source(_book(value: null, modules: '')));
    await expectLater(
      loadWorkflow(project: source(_book(modules: ''))),
      _bad(['fiction.yaml:', '[modules.unknown_field]', _key]),
    );
  });
  final seen = <String>[];
  final other = WorkflowModule(
    id: 'press',
    fragments: [
      ModuleFragment(
        scope: ModuleScope.format,
        key: _key,
        scalar: const ModuleField(type: int, patchable: true),
        decode: (n) => 'pages:${n.value}',
      ),
    ],
    checks: {
      for (final name in [
        'proposalPolicy',
        'proposalAcceptancePolicy',
        'belowAcceptanceMinimum',
        'needsCodeAcceptance',
      ])
        name: ModuleCheck(
          snapshot: (ctx) {
            seen.add(name);
            return null;
          },
        ),
    },
  );
  for (final order in ['press, default', 'default, press']) {
    test('two owners fail in either order: $order', () async {
      final fragmentOnly = WorkflowModule(
        id: 'press',
        fragments: other.fragments,
      );
      await expectLater(
        loadWorkflow(
          project: source(_book(modules: order, value: null)),
          modules: [fragmentOnly],
        ),
        _bad(['[modules.duplicate_owner]', _key]),
      );
    });
  }
  test(
    'unrelated grammar and checks survive interleaving with default',
    () async {
      final book = Project(
        await loadWorkflow(
          project: source(
            _book(
                  modules: 'press',
                  value: '7',
                  guard: other.checks.keys.join('}, {id: guard, name: '),
                )
                .replaceFirst('id: guard', 'id: one')
                .replaceFirst('id: guard', 'id: two'),
          ),
          modules: [other],
          patches: [layer(_set('9'))],
        ),
      );
      final c = await proposalScene(submit: false);
      final id =
          data(await book.run(createChapter(), text: chapterBody))['id']
              as String;
      expect(_value(book.runner.codec.workflow), isNull);
      expect(
        book.runner.codec.workflow.extension('press', _key, path: _path),
        'pages:9',
      );
      final submitted = data(await c.s.write('submit', c.id, agent: author));
      expect((submitted['acceptancePolicy'] as Fields)[_key], 'medium');
      await book.write('submit', id, agent: author);
      expect(seen, containsAllInOrder(other.checks.keys));
      await book.run(['check']);
      await reopen(c);
    },
  );
  for (final declared in [true, false]) {
    test(
      'callback reads the selected owner only with dependency $declared',
      () async {
        Object? observed;
        final reader = WorkflowModule(
          id: 'reader',
          checks: {
            'observe': ModuleCheck(
              depends: [if (declared) 'default'],
              snapshot: (c) {
                observed = c.graph.workflow.extension(
                  'default',
                  _key,
                  path: _path,
                );
                return null;
              },
            ),
          },
        );
        final s = Project(
          await loadWorkflow(
            project: source(
              _book(modules: 'reader, default', guard: 'observe'),
            ),
            modules: [reader],
          ),
        );
        final id =
            data(await s.run(createChapter(), text: chapterBody))['id']
                as String;
        final out = await s.write(
          'submit',
          id,
          agent: author,
          code: declared ? 0 : 1,
        );
        if (declared) {
          expect(observed, 'low');
        } else {
          final e = rows(jsonDecode(out.out) as Fields, 'errors').single;
          expect(e['rule'], 'modules.check_failed');
          for (final token in ['"reader"', '"default"', '"$_key"', _path]) {
            expect(e['reason'], contains(token));
          }
          expect(e['repair'], contains('"default"'));
        }
      },
    );
  }
  for (final v in [
    'null',
    'true',
    '9',
    '[]',
    '{}',
    '" "',
    '" low "',
    'absent',
  ]) {
    test('unused noncreate threshold $v fails before any provider', () async {
      final text = _versions(v);
      final type = !v.startsWith('"') && v != 'absent';
      final bad = _bad([
        'fiction.yaml:',
        _path,
        _key,
        if (type) ...[
          '[modules.type]',
          '"default"',
        ] else
          '[proposal.invalid_minimum]',
      ], repair: true);
      for (final setup in [true, false]) {
        expect(() => _compile(text, [], setup), bad);
      }
      final host = EditorialHost();
      await expectLater(
        loadWorkflow(
          project: source('${text}providers: [{id: editorial}]\n'),
          host: host,
          plugins: grants,
        ),
        bad,
      );
      expect(host.launches, isEmpty);
      expect(host.calls, isEmpty);
    });
  }
  for (final value in [false, ' ', 'absent']) {
    test(
      'Dart registry validates old version $value without a submit guard',
      () async {
        final r = await loadWorkflow(
          project: source(_versions('low')),
        ) as ConfiguredWorkflowRunner;
        expect(r.codec.workflow.kinds['chapter']!.formatId, 'chapter-v2');
        r.registry.validateWorkflow(_dart(r.codec.workflow, 'low'));
        expect(
          () => r.registry.validateWorkflow(_dart(r.codec.workflow, value)),
          _bad(['[proposal.invalid_minimum]', _path, _key], repair: true),
        );
      },
    );
  }
  final operations = <({String? initial, String op, String? error})>[
    for (final v in [null, 'false', 'null', '8', 'low'])
      (initial: v, op: _set('high'), error: null),
    (initial: 'low', op: '${_set('absent')}\n${_set('high')}', error: null),
    (
      initial: 'low',
      op: '${_set('false')}\n${_set('high')}',
      error: 'modules.type',
    ),
    (
      initial: 'low',
      op: '${_set('null')}\n  - {op: remove, path: "$_path"}',
      error: 'modules.type',
    ),
    (
      initial: 'low',
      op: '  - {op: append, path: "$_path.$_key", value: high}',
      error: 'modules.immutable',
    ),
    (
      initial: 'low',
      op: '  - {op: remove, path: "$_path.$_key"}',
      error: 'modules.immutable',
    ),
    (initial: '[]', op: _set('high'), error: ''),
    (initial: 'low', op: _set('{}'), error: ''),
    (initial: 'low', op: _set('high', _other), error: 'missing'),
  ];
  for (final row in operations) {
    final text = _book(value: row.initial);
    final patch = layer(row.op);
    final rule = row.error;
    final parts = [
      'team.yaml:4',
      if (rule == 'missing') 'chapter-v2' else '$_path.$_key',
      if (rule != null && rule != 'missing' && rule.isNotEmpty) '[$rule]',
      if (rule == 'modules.type') '"default"',
    ];
    final label =
        '${row.initial ?? 'absent'}: ${row.op.trim().replaceAll('\n', '; ')}';
    test('Dart patch from $label', () async {
      if (rule == null) {
        expect(
          _value(
            (await loadWorkflow(
              project: source(text),
              patches: [patch],
            )).codec.workflow,
          ),
          'high',
        );
        for (final setup in [false, true]) {
          expect(_value(_compile(text, [patch], setup)), 'high');
        }
      } else {
        final bad = _bad(parts, repair: rule == 'modules.type' || rule.isEmpty);
        await expectLater(
          loadWorkflow(project: source(text), patches: [patch]),
          bad,
        );
        for (final setup in [false, true]) {
          expect(() => _compile(text, [patch], setup), bad);
        }
      }
    });
    test('disk and setup from $label', () async {
      final dir = await sandbox();
      final session = Session();
      final file = File.fromUri(dir.uri.resolve('.dandori/workflow.yaml'));
      await file.parent.create(recursive: true);
      await file.writeAsString(text);
      await File.fromUri(dir.uri.resolve('team.yaml'))
          .writeAsBytes(patch.bytes);
      for (final args in [
        ['check'],
        ['setup', '--agent', 'codex'],
      ]) {
        final out = StringBuffer();
        var opened = false;
        final code = await runCli(
          [...args, '--patch', 'team.yaml', '--json'],
          workingDirectory: dir,
          terminal: session,
          now: () => session.now,
          openStore: (_) {
            opened = true;
            return session.store;
          },
          readText: (_) async => [],
          outSink: out,
          errSink: StringBuffer(),
        );
        expect(code, rule == null ? 0 : 1, reason: '$args $out');
        if (rule != null) {
          expect(opened, isFalse);
          final e = rows(jsonDecode(out.toString()) as Fields, 'errors').single;
          expect(e['rule'], 'workflow.invalid');
          for (final part in parts) {
            expect(e['reason'], contains(part));
          }
        }
      }
    });
  }
  test(
    'missing remains legal until submission; set inserts a new level',
    () async {
      final text = utf8
          .decode(bundledWorkflowBytes)
          .replaceFirst('        acceptanceMinimum: medium\n', '');
      final s = Project(
        await loadWorkflow(project: source(text, 'default.yaml')),
      );
      final id = await s.create(brief());
      refused(
        await s.write('submit', id, agent: author, code: 1),
        'proposal.acceptance_minimum_missing',
      );
      final patches = [
        layer(_set('high', _change), 'team.yaml'),
        layer(_set('low', _change), 'last.yaml'),
      ];
      s.runner = await loadWorkflow(
        project: source(text, 'default.yaml'),
        patches: patches,
      );
      final pin =
          data(await s.write('submit', id, agent: author))['acceptancePolicy']
              as Fields;
      expect(pin[_key], 'low');
      expect(pin['acceptanceMinimumRank'], 1);
      expect(pin['sources'], [
        for (final p in [source(text, 'default.yaml'), ...patches])
          {'name': p.name, 'sha256': digest(utf8.decode(p.bytes))},
      ]);
      final c = Scene(s, Trees(), id);
      await reopen(c, patches: [_thresholdHigh]);
      await releaseWork(c);
      expect(c.status, 'passed');
    },
  );
  test(
    'existing change submits under its own minimum, not the creation version',
    () async {
      final c = await proposalScene(submit: false);
      final text = utf8
          .decode(bundledWorkflowBytes)
          .replaceFirst('formatVersion: 1', 'formatVersion: 2')
          .replaceFirst(
            'createFormat: 1\n    formats:\n      - id: change-v1',
            '''createFormat: 2
    formats:
      - id: change-v2
        format: 2
        initial: another
        acceptanceMinimum: low
        hasOwner: true
        sections: [{id: story, name: Story, shape: prose}]
      - id: change-v1''',
          )
          .replaceFirst(
            '\nsteps:\n',
            '\nsteps:\n  - {id: another, formatRef: change-v2, status: fresh, terminal: true}\n',
          );
      c.s.runner = await loadWorkflow(project: source(text, 'default.yaml'));
      expect(c.s.runner.codec.workflow.creationFormatFor('change'), 2);
      expect(c.s.runner.codec.workflow.kinds['change']!.formatId, 'change-v2');
      final result = data(await c.s.write('submit', c.id, agent: author));
      expect((result['acceptancePolicy'] as Fields)[_key], 'medium');
      await releaseWork(c);
      expect(c.status, 'open');
    },
  );
}
