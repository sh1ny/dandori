@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/cli.dart' show runCli;
import 'package:dandori/src/modules/default/shipped_modules.dart';

import 'support/editorial.dart' show EditorialHost, grants;
import 'support/native.dart' show File, sandbox;
import 'support/planning.dart';
import 'support/seam_internal.dart';

const _path = 'kinds[id=chapter].formats[id=chapter-v1]';
const _story = 'kinds[id=story].formats[id=story-v3]';
const _lock = '$_path.testLock';
const _map = '{directory: test, marker: PENDING}';
const _settings = {
  'directory': 'test',
  'marker': 'PENDING',
  'maxFiles': 128,
  'maxFileBytes': 2097152,
  'maxTotalBytes': 16777216,
  'excludeLockedFromSize': false,
};
String _yaml({
  String? map = _map,
  String modules = 'default',
  String? guard = 'testLockManifest',
  String? extra,
}) {
  var text = '${chapter}modules: [$modules]\n';
  if (map != null)
    text = text.replaceFirst(
      'initial: writing',
      'initial: writing\n        testLock: $map',
    );
  if (guard != null)
    text = text.replaceFirst(
      'command: submit',
      'command: submit\n    guards: [{id: seal, name: $guard}]',
    );
  if (extra != null)
    text = text.replaceFirst(
      'command: publish',
      'command: publish\n    guards: [{id: also, name: $extra}]',
    );
  return text;
}

Object? _setting(Workflow w, [String path = _path]) =>
    w.extension('default', 'testLock', path: path);
Workflow _compile(String text, List<WorkflowSource> patches, bool setup) {
  final node = composeEffectiveWorkflow(
    project: source(text),
    modules: [],
    patches: patches,
  ).document;
  return setup
      ? compileWorkflowNodeForSetup(
          node,
          modules: shippedModuleCatalog,
        ).workflow
      : compileWorkflowNode(node, modules: shippedModuleCatalog).workflow;
}

Matcher _error(List<String> parts, {bool repair = false}) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'located refusal',
    allOf([
      for (final p in parts) contains(p),
      if (repair) matches(RegExp(r'\S.* Repair: \S')),
    ]),
  ),
);
String _set(String leaf, String value) =>
    '  - {op: set, path: "$_lock.$leaf", value: $value}';

void main() {
  test(
    'the default profile keeps a frozen format setting through host copies',
    () async {
      final runner = await loadWorkflow();
      final original = runner.codec.workflow;
      for (final w in [
        defaultWorkflow,
        original,
        withReadCommands(original, original.readCommands),
      ]) {
        final value = _setting(w, _story);
        expect(value, {..._settings, 'marker': marker});
        expect(_setting(w, 'kinds[id=change].formats[id=change-v1]'), {
          ..._settings,
          'marker': marker,
          'excludeLockedFromSize': true,
        });
        expect(_setting(w, 'kinds[id=story].formats[id=story-v2]'), isNull);
        expect(
          () => (value as Map)['directory'] = 'other',
          throwsUnsupportedError,
        );
        expect(w.extension('default', 'testLock'), isNull);
      }
    },
  );
  for (final selection in ['default', 'default, cycles', 'cycles, default']) {
    test(
      'one transition with repeated guards and edges counts once: $selection',
      () async {
        final doc =
            _yaml(
              modules: selection,
              guard: 'testLockManifest}, {id: repeat, name: testLockManifest',
            ).replaceFirst(
              '  - id: return-chapter',
              '      - {id: recheck, from: checking, to: printed}\n  - id: return-chapter',
            );
        expect(
          _setting((await loadWorkflow(project: source(doc))).codec.workflow),
          _settings,
        );
      },
    );
  }
  for (final (label, text, target) in [
    ('setting alone', _yaml(guard: null), 'chapter-v1'),
    ('guard alone', _yaml(map: null), 'submit-chapter'),
    (
      'upgrade alone',
      _yaml(map: null, guard: 'testLockUpgrade'),
      'submit-chapter',
    ),
    ('grant alone', _yaml(map: null, guard: 'testLockGrant'), 'submit-chapter'),
    ('two manifests', _yaml(extra: 'testLockManifest'), 'print-chapter'),
    ('grant without purpose', _yaml(extra: 'testLockGrant'), 'print-chapter'),
  ]) {
    test(
      'all compilers reject $label at its definition before plugin launch',
      () async {
        final line =
            text
                .split('\n')
                .indexWhere(
                  (l) => target == 'chapter-v1'
                      ? l.trimLeft().startsWith('testLock:')
                      : l.trim() == '- id: $target',
                ) +
            1;
        expect(line, greaterThan(0));
        final path = target == 'chapter-v1' ? _path : 'transitions[id=$target]';
        final bad = _error([
          'fiction.yaml:$line:',
          '[test_lock.invalid_binding]',
          path,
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
      },
    );
  }
  test(
    'Dart registry refuses manifest guards on an unbound older version',
    () async {
      final runner = await loadWorkflow() as ConfiguredWorkflowRunner;
      final w = runner.codec.workflow;
      final stripped = Workflow(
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
        skills: w.skills,
        levels: w.levels,
        raiseRules: w.raiseRules,
        extensions: w.extensions,
        scopedExtensions: {
          ...w.scopedExtensions,
          'default': {
            ...?w.scopedExtensions['default'],
            'testLock': {...?w.scopedExtensions['default']?['testLock']}
              ..remove(_story),
          },
        },
      );
      runner.registry.validateWorkflow(w);
      expect(
        () => runner.registry.validateWorkflow(stripped),
        _error([
          '[test_lock.invalid_binding]',
          'transitions[id=story-v3-lock-tests]',
        ], repair: true),
      );
    },
  );
  for (final name in ['ancestorTestLocked', 'testLocked']) {
    test('$name needs no local manifest', () async {
      final w = (await loadWorkflow(
        project: source(_yaml(map: null, guard: name)),
      )).codec.workflow;
      expect(_setting(w), isNull);
      expect(w.kinds.keys, ['chapter']);
    });
  }
  for (final (map, leaf, rule) in [
    ('{marker: PENDING}', 'directory', 'modules.missing_field'),
    ('{directory: test}', 'marker', 'modules.missing_field'),
    ('{marker: null, directory: test}', 'marker', 'modules.type'),
    ('{marker: PENDING, directory: null}', 'directory', 'modules.type'),
    (
      '{directory: test, marker: PENDING, extra: true}',
      'extra',
      'modules.unknown_field',
    ),
    for (final tail in [
      'maxFiles: 0',
      'maxFileBytes: -1',
      'maxTotalBytes: 200',
    ])
      (
        '{directory: test, marker: PENDING, $tail}',
        tail.split(':').first,
        'test_lock.invalid_policy',
      ),
    (
      '{directory: " ", marker: PENDING}',
      'directory',
      'test_lock.invalid_policy',
    ),
    ('{directory: test, marker: " "}', 'marker', 'test_lock.invalid_policy'),
    for (final directory in ['test/', '/test', '../test'])
      (
        '{directory: "$directory", marker: PENDING}',
        'directory',
        'test_lock.invalid_policy',
      ),
    (
      r'{directory: test, marker: "WAIT\nHERE"}',
      'marker',
      'test_lock.invalid_policy',
    ),
  ]) {
    test('closed map refuses $map', () async {
      final owned = rule != 'modules.unknown_field';
      await expectLater(
        loadWorkflow(project: source(_yaml(map: map))),
        _error([
          '[$rule]',
          'fiction.yaml:',
          _lock,
          leaf,
          if (owned) '"default"',
        ], repair: owned),
      );
    });
  }
  const overrides = {
    'directory': 'checks',
    'marker': 'HOLD',
    'maxFiles': 7,
    'maxFileBytes': 4096,
    'maxTotalBytes': 4194304,
    'excludeLockedFromSize': true,
  };
  for (final MapEntry(:key, :value) in overrides.entries) {
    test(
      'set inserts omitted $key and repairs scalars by declared type',
      () async {
        for (final old in [null, 'null', value is String ? '42' : 'bad']) {
          final map =
              '{${[
                for (final k in ['directory', 'marker'])
                  if (k != key) '$k: ${_settings[k]}',
                if (old != null) '$key: $old',
              ].join(', ')}}';
          final text = _yaml(map: map);
          final patches = [layer(_set(key, '$value'))];
          for (final w in [
            _compile(text, patches, true),
            _compile(text, patches, false),
            (await loadWorkflow(
              project: source(text),
              patches: patches,
            )).codec.workflow,
          ]) {
            expect(_setting(w), {..._settings, key: value});
          }
        }
      },
    );
  }
  for (final value in ['[]', 'null', 'test']) {
    test('the policy itself must be a mapping: $value', () async {
      await expectLater(
        loadWorkflow(project: source(_yaml(map: value))),
        _error([
          'fiction.yaml:14:',
          '[modules.type]',
          _lock,
          '"default"',
        ], repair: true),
      );
    });
  }
  test(
    'a declaration on the create version cannot bind an older guard',
    () async {
      final doc = _yaml(map: null)
          .replaceFirst('createFormat: 1', 'createFormat: 2')
          .replaceFirst('steps:\n', '''      - id: chapter-v2
        format: 2
        initial: composing
        testLock: $_map
        sections: [{id: story, name: Story, shape: prose}]
steps:
  - {id: composing, formatRef: chapter-v2, status: composing}
  - {id: issued, formatRef: chapter-v2, status: issued, terminal: true}
''')
          .replaceFirst('loops:\n', '''  - id: issue
    command: issue
    actor: author
    guards: [{id: bind, name: testLockManifest}]
    edges: [{id: done, from: composing, to: issued}]
loops:
''');
      final bad = _error([
        'fiction.yaml:',
        '[test_lock.invalid_binding]',
        'transitions[id=submit-chapter]',
      ], repair: true);
      await expectLater(loadWorkflow(project: source(doc)), bad);
      final fixed = doc.replaceFirst(
        'initial: writing',
        'initial: writing\n        testLock: {directory: old, marker: WAIT}',
      );
      final w = (await loadWorkflow(project: source(fixed))).codec.workflow;
      expect(_setting(w), {..._settings, 'directory': 'old', 'marker': 'WAIT'});
      expect(
        _setting(w, 'kinds[id=chapter].formats[id=chapter-v2]'),
        _settings,
      );
    },
  );
  final badOps = [
    for (final MapEntry(:key, :value) in _settings.entries)
      (_set(key, value is String ? '1' : 'wrong'), 'modules.type', '.$key'),
    (_set('directory', 'null'), 'modules.type', '.directory'),
    (_set('extra', '1'), 'modules.unknown_field', '.extra'),
    ('  - {op: set, path: "$_lock", value: $_map}', 'modules.immutable', ''),
    ('  - {op: append, path: "$_lock", value: $_map}', 'modules.immutable', ''),
    ('  - {op: remove, path: "$_lock.marker"}', 'modules.immutable', '.marker'),
  ];
  for (final (op, rule, suffix) in badOps) {
    test('operation one cannot hide behind a removed format: $op', () async {
      final patch = layer('$op\n  - {op: remove, path: "$_path"}');
      final bad = _error([
        'team.yaml:4',
        '[$rule]',
        '$_lock$suffix',
        if (rule == 'modules.type') '"default"',
      ], repair: rule == 'modules.type');
      expect(
        () => composeEffectiveWorkflow(
          project: source(_yaml()),
          modules: [],
          patches: [patch],
        ),
        bad,
      );
      await expectLater(
        loadWorkflow(project: source(_yaml()), patches: [patch]),
        bad,
      );
    });
  }
  for (final map in [null, '{directory: [bad], marker: PENDING}']) {
    test(
      'set never synthesizes a map or overwrites a collection: $map',
      () async {
        final patches = [layer(_set('directory', 'test'))];
        final bad = _error([
          'team.yaml:4',
          '$_lock.directory',
          if (map != null) '"default"',
        ], repair: map != null);
        expect(() => _compile(_yaml(map: map), patches, true), bad);
        await expectLater(
          loadWorkflow(
            project: source(_yaml(map: map)),
            patches: patches,
          ),
          bad,
        );
      },
    );
  }
  test(
    'disk and setup apply the same operation before opening storage',
    () async {
      final root = await sandbox();
      final session = Session();
      final file = File.fromUri(root.uri.resolve('.dandori/workflow.yaml'));
      await file.parent.create(recursive: true);
      for (final (op, rule, suffix) in [
        ...badOps,
        (_set('marker', 'READY'), '', '.marker'),
      ]) {
        await file.writeAsString(_yaml(map: '{directory: test}'));
        await File.fromUri(root.uri.resolve('team.yaml'))
            .writeAsBytes(layer(op).bytes);
        for (final args in [
          ['check'],
          ['setup', '--agent', 'codex'],
        ]) {
          final out = StringBuffer();
          var opened = false;
          final code = await runCli(
            [...args, '--patch', 'team.yaml', '--json'],
            workingDirectory: root,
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
          expect(code, rule.isEmpty ? 0 : 1, reason: '$args $out');
          if (rule.isNotEmpty) {
            expect(opened, isFalse);
            final error = rows(
              jsonDecode(out.toString()) as Fields,
              'errors',
            ).single;
            expect(error['rule'], 'workflow.invalid');
            expect(
              error['reason'],
              allOf(
                contains('[$rule]'),
                contains('$_lock$suffix'),
                contains('team.yaml:4'),
              ),
            );
          }
        }
      }
    },
  );
  final custom = WorkflowModule(
    id: 'bindery',
    fragments: [
      ModuleFragment(
        scope: ModuleScope.format,
        key: 'testLock',
        scalar: const ModuleField(type: String, patchable: true),
        decode: (n) => 'press:${n.value}',
      ),
    ],
  );
  test('unowned and doubly owned keys fail for distinct reasons', () async {
    await expectLater(
      loadWorkflow(project: source(_yaml(modules: '', guard: null))),
      _error(['[modules.unknown_field]', 'testLock', 'fiction.yaml:']),
    );
    for (final modules in ['default, bindery', 'bindery, default']) {
      await expectLater(
        loadWorkflow(
          project: source(_yaml(modules: modules)),
          modules: [custom],
        ),
        _error(['[modules.duplicate_owner]', 'testLock']),
      );
    }
  });
  test('a different grammar and all five check spellings coexist without shipped pairing', () async {
    const names = [
      'testLockManifest',
      'testLockGrant',
      'testLockUpgrade',
      'testLocked',
      'ancestorTestLocked',
    ];
    final seen = <String>[];
    final other = WorkflowModule(
      id: 'proof',
      checks: {
        for (final name in names)
          name: ModuleCheck(
            snapshot: (ctx) {
              seen.add(name);
              return null;
            },
          ),
      },
    );
    final text = _yaml(
      modules: 'proof, bindery',
      map: 'BOOK',
      guard: names
          .asMap()
          .entries
          .map((e) => e.key == 0 ? e.value : '{id: g${e.key}, name: ${e.value}')
          .join('}, '),
    );
    final runner = await loadWorkflow(
      project: source(text),
      modules: [custom, other],
    );
    expect(_setting(runner.codec.workflow), isNull);
    expect(
      runner.codec.workflow.extension('bindery', 'testLock', path: _path),
      'press:BOOK',
    );
    final s = Project(runner);
    final id =
        data(await s.run(createChapter(), text: chapterBody))['id'] as String;
    await s.write('submit', id, agent: author);
    expect(seen, containsAllInOrder(names));
    await s.run(['check']);
  });
  for (final declared in [true, false]) {
    test('callback access to default settings, declared=$declared', () async {
      Object? observed;
      final consumer = WorkflowModule(
        id: 'reader',
        checks: {
          'observe': ModuleCheck(
            depends: [if (declared) 'default'],
            snapshot: (c) {
              observed = c.graph.workflow.extension(
                'default',
                'testLock',
                path: _path,
              );
              return null;
            },
          ),
        },
      );
      final alt = await loadWorkflow(
        project: source(
          _yaml(
            modules: 'reader, default',
            guard: 'observe',
            extra: 'testLockManifest',
          ),
        ),
        modules: [consumer],
      );
      final p = Project(alt);
      final id =
          data(await p.run(createChapter(), text: chapterBody))['id'] as String;
      final result = await p.write(
        'submit',
        id,
        agent: author,
        code: declared ? 0 : 1,
      );
      if (declared) {
        expect(observed, _settings);
        expect(() => (observed as Map).clear(), throwsUnsupportedError);
      } else {
        final e = rows(jsonDecode(result.out) as Fields, 'errors').single;
        expect(e['rule'], 'modules.check_failed');
        for (final token in ['"reader"', '"default"', '"testLock"', _path]) {
          expect(e['reason'], contains(token));
        }
        expect(
          e['repair'],
          allOf(
            contains('"default"'),
            contains('"reader"'),
            contains('"observe"'),
          ),
        );
      }
    });
  }
}
