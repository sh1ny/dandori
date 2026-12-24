@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/comparison_scope.dart'
    show compareSubmission, TreeComparisonResult;
import 'package:dandori/src/cli.dart' show runCli;

import 'support/editorial.dart' show EditorialHost, editorial, grants;
import 'support/native.dart' show Directory, File, sandbox;
import 'support/seam_review_host.dart';

const _path = 'src/AuTh/run.dart';
const _lines = 'callPlugin(\nname: org.call\n';
const _rules = <Fields>[
  {'id': 'lines', 'kind': 'changedLines', 'threshold': 2, 'level': 'medium'},
  {
    'id': 'part',
    'kind': 'pathSegment',
    'segments': ['Auth', ' X '],
    'level': 'high',
    'trigger': 'harm',
  },
  {
    'id': 'exact',
    'kind': 'exactPath',
    'paths': [_path],
    'level': 'high',
  },
  {
    'id': 'call',
    'kind': 'addedText',
    'literal': 'callPlugin(',
    'level': 'medium',
  },
  {
    'id': 'binding',
    'kind': 'pluginBinding',
    'level': 'high',
    'trigger': 'boundary',
  },
];
const _levels =
    'levels: [{id: low, rank: 1}, {id: medium, rank: 2}, {id: high, rank: 3}]\ntriageTriggers: [{id: harm, minimum: high}, {id: boundary, minimum: high}]\n';
String _doc(String rules, {String modules = 'default'}) =>
    '${chapter}modules: [$modules]\n$_levels\nraiseRules: $rules\n';
WorkflowSource _append(String rule) =>
    layer('  - {op: append, path: raiseRules, value: $rule}');
Workflow _override(Workflow w, Object? value) =>
    host(w, slots: slot(w, 'raiseRules', value));

class _Trace extends Trees {
  final log = <String>[];
  @override
  Future<String> head() {
    log.add('head');
    return super.head();
  }

  @override
  Future<Map<String, TreeEntry>> tree(String id) {
    log.add('tree:$id');
    return super.tree(id);
  }

  @override
  Future<List<int>> blob(String id) {
    log.add('blob:$id');
    return super.blob(id);
  }

  @override
  Future<int> blobSize(String id) {
    log.add('size:$id');
    return super.blobSize(id);
  }

  @override
  Future<bool> isAncestor(String a, String b) {
    log.add('ancestor');
    return super.isAncestor(a, b);
  }

  @override
  Future<List<String>> parents(String id) {
    log.add('parents:$id');
    return super.parents(id);
  }
}

Future<TreeComparisonResult> _compare(
  Workflow w, {
  bool empty = false,
  Map<String, int>? ranks,
  Set<String> exclude = const {},
  String path = _path,
  String text = _lines,
  _Trace? trace,
}) async {
  final git = trace ?? _Trace();
  git.add(candidate, {file: original, path: text}, [base]);
  final r = await compareSubmission(
    comparison: git,
    workflow: w,
    id: storyId,
    base: base,
    candidate: candidate,
    raiseRules: empty ? const [] : null,
    levelRanks: ranks,
    sizeExcludedPaths: exclude,
  );
  expect(r.error, isNull);
  return r.cumulative!;
}

void main() {
  late Workflow w;
  late ConfiguredWorkflowRunner runner;
  setUpAll(() async {
    runner = await loadWorkflow() as ConfiguredWorkflowRunner;
    w = runner.codec.workflow;
  });
  test(
    'no raise grammar or API on host or callback shapes',
    () => noReviewApi({'raiseRules', 'RaiseRuleSpec'}),
  );
  for (final modules in ['', 'cycles'])
    test(
      'unselected raiseRules is not core even when empty: $modules',
      () async {
        await expectLater(
          loadWorkflow(project: source(_doc('[]', modules: modules))),
          diagnostic('modules.unknown_field', [
            'fiction.yaml:47:',
            'raiseRules',
          ]),
        );
      },
    );
  test(
    'an unrelated module can bind a string with no comparison effect',
    () async {
      final m = WorkflowModule(
        id: 'press',
        fragments: [
          ModuleFragment(
            scope: ModuleScope.workflow,
            key: 'raiseRules',
            scalar: const ModuleField(type: String, patchable: true),
            decode: (n) => n.value,
          ),
        ],
      );
      final r = await loadWorkflow(
        project: source(_doc('local', modules: 'press')),
        modules: [m],
        patches: [editSetting('raiseRules', 'editor')],
      );
      expect(r.codec.workflow.extension('press', 'raiseRules'), 'editor');
      expect((await _compare(r.codec.workflow)).signals, isEmpty);
      await expectLater(
        loadWorkflow(
          project: source(_doc('[]', modules: 'default, press')),
          modules: [m],
        ),
        diagnostic('modules.duplicate_owner', ['press', 'raiseRules']),
      );
    },
  );
  test('absent is not empty, and a declared list needs neither cycles nor reviewers', () async {
    final omitted = await loadWorkflow(
      project: source('${chapter}modules: [default]\n'),
    );
    final empty = await loadWorkflow(project: source(_doc('[]')));
    expect(omitted.codec.workflow.extension('default', 'raiseRules'), isNull);
    expect(empty.codec.workflow.extension('default', 'raiseRules'), []);
    final input = source('${chapter}modules: [default]\n$_levels');
    final r = await loadWorkflow(
      project: input,
      patches: [
        _append('{id: one, kind: changedLines, threshold: 1, level: medium}'),
        layer('''  - {op: set, path: "raiseRules[id=one].threshold", value: 2}
  - {op: append, path: raiseRules, value: {id: two, kind: pluginBinding, level: low}}
  - {op: remove, path: "raiseRules[id=two]"}''', 'second.yaml'),
      ],
    );
    expect(r.codec.workflow.extension('default', 'raiseRules'), [
      {'id': 'one', 'kind': 'changedLines', 'threshold': 2, 'level': 'medium'},
    ]);
    expect((await _compare(r.codec.workflow)).maxRuleRank, 2);
  });
  test(
    'frozen ordered maps preserve whitespace through copies and final repair',
    () async {
      final r = await loadWorkflow(
        project: source(
          _doc(
            '[{id: word, kind: addedText, literal: " Add ", level: low}, {id: part, kind: pathSegment, segments: [" X ", Auth], level: high}]',
          ),
        ),
        patches: [
          _append(
            '{id: last, kind: changedLines, level: medium, threshold: 0}',
          ),
          editSetting('raiseRules[id=last].threshold', '3'),
        ],
      );
      for (final copy in [
        r.codec.workflow,
        withReadCommands(r.codec.workflow, {}),
      ]) {
        final list = copy.extension('default', 'raiseRules') as List;
        expect(list.cast<Map>().map((e) => e['id']), ['word', 'part', 'last']);
        expect((list.first as Map)['literal'], ' Add ');
        final nested = (list[1] as Map)['segments'] as List;
        expect(nested, [' X ', 'Auth']);
        expect(() => nested.clear(), throwsUnsupportedError);
        expect(() => (list.first as Map).clear(), throwsUnsupportedError);
        expect(() => list.clear(), throwsUnsupportedError);
      }
    },
  );
  test(
    'raw composition and legacy maps lose accidental raise append',
    () async {
      final add = _append('{id: more, kind: pluginBinding, level: low}');
      expect(
        () => composeEffectiveWorkflow(patches: [add]),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'path',
            contains('raiseRules'),
          ),
        ),
      );
      final m = WorkflowModule(
        id: 'press',
        workflowFields: {'options': (n) => n.value},
      );
      await expectLater(
        loadWorkflow(
          project: source('${chapter}modules: [press]\noptions: {}\n'),
          modules: [m],
          patches: [
            layer(
              '  - {op: append, path: "options.raiseRules", value: {id: more}}',
            ),
          ],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'path',
            contains('options.raiseRules'),
          ),
        ),
      );
    },
  );
  const bad = 'review.invalid_raise_rule';
  for (final (rule, code, leaf) in [
    ('{}', 'modules.missing_field', 'raiseRules[0]'),
    ('bad', 'modules.type', 'raiseRules[0]'),
    ('{id: a, kind: pluginBinding}', 'modules.missing_field', 'level'),
    ('{id: badName, kind: pluginBinding, level: low}', bad, 'id'),
    ('{id: a, kind: mystery, level: low}', bad, 'kind'),
    (
      '{id: a, kind: pluginBinding, level: low, extra: true}',
      'modules.unknown_field',
      'extra',
    ),
    ('{id: a, kind: pluginBinding, level: absent}', bad, 'level'),
    (
      '{id: a, kind: pluginBinding, level: low, trigger: absent}',
      bad,
      'trigger',
    ),
    (
      '{id: a, kind: changedLines, level: low, threshold: false}',
      'modules.type',
      'threshold',
    ),
    ('{id: a, kind: changedLines, level: low, threshold: 0}', bad, 'threshold'),
    ('{id: a, kind: addedText, level: low, literal: " "}', bad, 'literal'),
    for (final (kind, key) in [
      ('pathSegment', 'segments'),
      ('exactPath', 'paths'),
    ])
      for (final list in ['[]', '[a, a]', '[" "]'])
        ('{id: a, kind: $kind, level: low, $key: $list}', bad, key),
    for (final (k, v) in [
      ('threshold', '2'),
      ('literal', 'str'),
      ('paths', '[]'),
      ('segments', '[]'),
    ])
      ('{id: a, kind: pluginBinding, level: low, $k: $v}', bad, k),
  ])
    test('YAML $rule: $code identifies $leaf', () async {
      final input = source(_doc('\n  - $rule'));
      await expectLater(
        loadWorkflow(project: input),
        diagnostic(code, ['fiction.yaml:48:', leaf, 'Repair:']),
      );
    });
  for (final (kind, field) in [
    ('changedLines', 'threshold'),
    ('addedText', 'literal'),
    ('pathSegment', 'segments'),
    ('exactPath', 'paths'),
  ])
    test('missing $field differs from a null of the wrong type', () async {
      for (final (suffix, code) in [
        ('', 'modules.missing_field'),
        (', $field: null', 'modules.type'),
      ]) {
        await expectLater(
          loadWorkflow(
            project: source(
              _doc('[{id: test, kind: $kind, level: low$suffix}]'),
            ),
          ),
          diagnostic(code, ['fiction.yaml:47:', field]),
        );
      }
    });
  test('duplicate reports second occurrence, not first or list', () async {
    await expectLater(
      loadWorkflow(
        project: source(
          _doc(
            '\n  - {id: one, kind: pluginBinding, level: low}\n  - {id: one, kind: pluginBinding, level: high}',
          ),
        ),
      ),
      diagnostic('review.duplicate_raise_rule', [
        'fiction.yaml:49:',
        'raiseRules[1]',
        'default',
      ]),
    );
  });
  for (final value in ['null', 'word', '{}'])
    test('present nonlist $value is not omission', () async {
      await expectLater(
        loadWorkflow(project: source(_doc(value))),
        diagnostic('modules.type', [
          'raiseRules',
          'fiction.yaml:47:',
          'default',
        ]),
      );
    });
  test(
    'faults surface at decode, binding and reference phases in that order',
    () async {
      const malformed =
          '[{id: x, kind: changedLines, threshold: 0, level: absent}]';
      final base = _doc(malformed).replaceFirst(
        'status: checking}',
        'status: checking, selection: bogus}',
      );
      await expectLater(
        loadWorkflow(project: source(base)),
        diagnostic(bad, ['threshold', 'fiction.yaml:47:']),
      );
      await expectLater(
        loadWorkflow(project: source('${base}reviewers: null\n')),
        diagnostic('modules.type', ['reviewers', 'fiction.yaml:48:']),
      );
      final late = _doc(
        '[{id: x, kind: pluginBinding, level: missing}]',
      ).replaceFirst('status: checking}', 'status: checking, release: gone}');
      await expectLater(
        loadWorkflow(project: source(late)),
        diagnostic('review.invalid_release', ['fiction.yaml:23:']),
      );
    },
  );
  for (final order in ['default, cycles', 'cycles, default'])
    test('unknown cycle precedes an unknown rule level: $order', () async {
      final pending = _doc(
        '[{id: x, kind: pluginBinding, level: missing}]',
        modules: order,
      ).replaceFirst('status: checking}', 'status: checking, cycle: lost}');
      await expectLater(
        loadWorkflow(project: source(pending)),
        diagnostic('cycles.unknown_cycle', ['fiction.yaml:23']),
      );
    });
  test('nested reference reports bad patch first, definition second, final operation only as context', () async {
    try {
      await loadWorkflow(
        patches: [
          editSetting('raiseRules[id=size-high].level', 'gone'),
          editSetting('reviewCycles.code.rounds', '4', 'unrelated.yaml'),
        ],
      );
      fail('missing level accepted');
    } on FormatException catch (e) {
      expect(
        e.message,
        allOf(
          contains('[$bad]'),
          contains('level'),
          contains('size-high'),
          contains('unrelated.yaml:4'),
        ),
      );
      final at = e.message.indexOf('edit.yaml:6:');
      expect(at, greaterThanOrEqualTo(0));
      expect(e.message.indexOf('default.yaml:126:'), greaterThan(at));
    }
  });
  test('invalid settings fail before plugin discovery', () async {
    final h = EditorialHost();
    await expectLater(
      loadWorkflow(
        project: source(
          '${editorial}modules: [default]\n${_levels}raiseRules: [{id: a, kind: pluginBinding, level: missing}]\n',
        ),
        plugins: grants,
        host: h,
      ),
      diagnostic(bad, ['missing']),
    );
    expect(h.launches, isEmpty);
  });
  test('disk CLI diagnoses the threshold at its patched value before reading records', () async {
    final root = await sandbox();
    await Directory.fromUri(root.uri.resolve('.dandori/')).create();
    final file = File.fromUri(root.uri.resolve('risk.yaml'));
    await file.writeAsBytes(
      editSetting('raiseRules[id=size-medium].threshold', '0').bytes,
    );
    final out = StringBuffer();
    final exit = await runCli(
      ['--patch', file.path, 'check', '--json'],
      workingDirectory: root,
      outSink: out,
      errSink: StringBuffer(),
    );
    expect(exit, 1);
    final e = rows(jsonDecode(out.toString()) as Fields, 'errors').single;
    expect(e['rule'], 'workflow.invalid');
    expect(
      e['reason'],
      allOf(
        contains('[$bad]'),
        contains('risk.yaml:6:'),
        contains('threshold'),
      ),
    );
  });
  for (final yaml in [true, false])
    test(
      'Dart registry validates effective slots including present null, fromYaml=$yaml',
      () {
        final validate = runner.registry.validateWorkflow;
        for (final (value, code) in <(Object?, String)>[
          (null, 'modules.type'),
          ('wrong', 'modules.type'),
          ([null], 'modules.type'),
          ([{}], 'modules.missing_field'),
          ([_rules.first, _rules.first], 'review.duplicate_raise_rule'),
          (
            [
              {
                'id': 'test',
                'kind': 'pluginBinding',
                'level': 'low',
                'unknown': false,
              },
            ],
            'modules.unknown_field',
          ),
          (
            [
              {..._rules.first, 'threshold': 0},
            ],
            bad,
          ),
          (
            [
              {..._rules.first, 'level': 'absent'},
            ],
            bad,
          ),
          (
            [
              {..._rules.first, 'trigger': 'absent'},
            ],
            bad,
          ),
          (
            [
              {
                ..._rules[1],
                'segments': ['z', 'z'],
              },
            ],
            bad,
          ),
          (
            [
              {..._rules[2], 'paths': []},
            ],
            bad,
          ),
          (
            [
              {..._rules[3], 'literal': ' '},
            ],
            bad,
          ),
          (
            [
              {..._rules.last, 'literal': 'extra'},
            ],
            bad,
          ),
        ]) {
          final globals = {
            ...w.extensions,
            'default': {...?w.extensions['default'], 'raiseRules': value},
          };
          final scoped = {
            ...w.scopedExtensions,
            'default': {...?w.scopedExtensions['default']}
              ..remove('raiseRules'),
          };
          expect(
            () =>
                validate(host(w, yaml: yaml, slots: scoped, globals: globals)),
            diagnostic(code, ['raiseRules']),
            reason: 'global $value',
          );
          expect(
            () => validate(
              host(w, yaml: yaml, slots: slot(w, 'raiseRules', value)),
            ),
            diagnostic(code, ['raiseRules']),
            reason: 'scoped $value',
          );
          validate(
            host(
              w,
              yaml: yaml,
              slots: slot(w, 'raiseRules', _rules),
              globals: globals,
            ),
          );
        }
      },
    );
  test(
    'every irrelevant operand is rejected even when null or empty',
    () async {
      for (final key in ['threshold', 'paths', 'segments', 'literal']) {
        final v = key == 'paths' || key == 'segments' ? '[]' : 'null';
        final f = loadWorkflow(
          project: source(
            _doc('[{id: r, kind: pluginBinding, level: low, $key: $v}]'),
          ),
        );
        await expectLater(
          f,
          diagnostic(v == 'null' ? 'modules.type' : bad, [
            'fiction.yaml:47:',
            key,
          ]),
        );
      }
    },
  );
  for (final rule in _rules)
    test('${rule['kind']} alone raises rank and records its trigger', () async {
      final fields = {
        ...rule,
        'trigger': 'harm',
      }.entries.map((e) => '${e.key}: ${jsonEncode(e.value)}').join(', ');
      final runner = await loadWorkflow(project: source(_doc('[{$fields}]')));
      final result = await _compare(runner.codec.workflow);
      expect(result.maxRuleRank, rule['level'] == 'medium' ? 2 : 3);
      expect(result.triggeredIds, {'harm'});
    });
  test('all five predicates: exact bytes, rank, hits, order, digests and Git calls', () async {
    final g = _Trace();
    final r = await _compare(_override(w, _rules), trace: g);
    expect(r.changedLines, 2);
    expect(r.rawChangedLines, 2);
    expect(r.maxRuleRank, 3);
    expect(r.triggeredIds.toList(), ['harm', 'boundary']);
    expect(
      jsonEncode(r.signals),
      jsonEncode([
        for (final rule in _rules)
          {
            'rule': rule['id'],
            'kind': rule['kind'],
            'level': rule['level'],
            if (rule['id'] == 'lines') 'lines': 2 else 'path': _path,
            if (rule.containsKey('trigger')) 'trigger': rule['trigger'],
          },
      ]),
    );
    expect(
      r.treeDigest,
      '1634ec80063e50b455d2ec5f99993431979f880b9830eb99e75ddd2ab28d1f9d',
    );
    expect(
      r.candidateTreeDigest,
      '65dbaaad6aa7b30a1c8e8f4cc45542a8b7fb3840d0f91b9fb512b85011776f64',
    );
    expect(g.log, [
      'head',
      'ancestor',
      'parents:$candidate',
      'ancestor',
      'tree:$base',
      'tree:$candidate',
      'blob:${digest(_lines).substring(0, 40)}',
      'head',
    ]);
  });
  test(
    'the shipped default keeps matching order when made stricter by patch',
    () async {
      final r = await loadWorkflow(
        patches: [
          editSetting('raiseRules[id=size-medium].threshold', '2'),
          _append(
            '{id: source, kind: exactPath, paths: [\"$_path\"], level: medium}',
          ),
        ],
      );
      final actual = await _compare(r.codec.workflow);
      expect(actual.signals.map((s) => s['rule']), [
        'size-medium',
        'sensitive-path',
        'plugin-call-text',
        'plugin-binding-text',
        'source',
      ]);
      expect(actual.maxRuleRank, 3);
      expect(actual.triggeredIds.toList(), ['harm', 'boundary']);
      final explicit = await _compare(r.codec.workflow, empty: true);
      expect(explicit.signals, isEmpty);
      expect(explicit.maxRuleRank, 1);
    },
  );
  test(
    'dynamic levels and triggers are validated even without submit guards',
    () async {
      final custom = (await loadWorkflow(
        project: source(_doc('[]')),
      )) as ConfiguredWorkflowRunner;
      final original = custom.codec.workflow;
      for (final key in ['level', 'trigger']) {
        final invalid = _override(original, [
          {..._rules[1], key: 'absent'},
        ]);
        expect(
          () => custom.registry.validateWorkflow(invalid),
          diagnostic(bad, ['raiseRules', 'absent']),
        );
      }
    },
  );
  test('a selected observer reads a supplied empty raise list, never a synthetic default', () async {
    final seen = <Object?>[];
    final observer = WorkflowModule(
      id: 'press',
      depends: ['default'],
      fragments: [
        ModuleFragment(
          key: 'observe',
          scope: ModuleScope.workflow,
          decode: (n) => n.value,
          validate: (view, path, value) {
            seen.add(view.extension('default', 'raiseRules'));
            return null;
          },
        ),
      ],
    );
    for (final rules in ['', 'raiseRules: []\n']) {
      await loadWorkflow(
        project: source(
          '${chapter}modules: [default, press]\n${rules}observe: true\n',
        ),
        modules: [observer],
      );
    }
    expect(seen, [null, []]);
  });
  test(
    'an explicit empty rule list and supplied ranks beat workflow defaults',
    () async {
      final custom = _override(w, _rules);
      final empty = await _compare(custom, empty: true);
      expect(empty.signals, isEmpty);
      expect(empty.maxRuleRank, 1);
      final remap = await _compare(
        custom,
        ranks: {'low': 3, 'medium': 7, 'high': 9},
      );
      expect(remap.maxRuleRank, 9);
      final hidden = await _compare(_override(w, []));
      expect(hidden.signals, isEmpty);
      expect(hidden.maxRuleRank, 1);
    },
  );
  test(
    'case, whitespace, token boundaries and counted exclusions remain distinct',
    () async {
      final custom = _override(w, _rules);
      final excluded = await _compare(custom, exclude: {_path});
      expect(excluded.changedLines, 0);
      expect(excluded.rawChangedLines, 2);
      expect(excluded.signals.map((s) => s['rule']), [
        'part',
        'exact',
        'call',
        'binding',
      ]);
      for (final count in [1, 2, 3]) {
        final r = await _compare(
          custom,
          path: 'src/authz/run.dart',
          text: 'CallPlugin( noname: org.call\n' * count,
        );
        expect(r.signals.map((s) => s['rule']), [if (count >= 2) 'lines']);
      }
      final exact = await _compare(
        custom,
        path: 'src/auth/run.dart',
        text: 'callplugin(\n',
      );
      expect(exact.signals.map((s) => s['rule']), ['part']);
      final erased = _Trace()..add(base, {file: original, _path: _lines}, []);
      final r = await _compare(custom, trace: erased, text: 'clean\n');
      expect(r.signals.map((s) => s['rule']), ['lines', 'part', 'exact']);
    },
  );
  test(
    'first submission rules, not newly raised thresholds, decide a later diff',
    () async {
      final patch = editSetting('raiseRules[id=size-high].threshold', '3');
      final c = await Scene.open(patches: [patch]);
      await c.submit();
      expect(c.submission['rank'], 1);
      final policy = c.submission['policy'] as Fields;
      expect(rows(policy, 'raiseRules')[1]['threshold'], 3);
      await c.verdict(request: true, findings: [issue()]);
      await c.restart();
      checkout(
        c,
        fix,
        {},
        code: 'caller();\nnewCall();\nmore();\n',
        parent: candidate,
      );
      await c.submit();
      expect(c.submission['rank'], 3);
      expect(rows(c.submission, 'signals').single, {
        'rule': 'size-high',
        'kind': 'changedLines',
        'level': 'high',
        'lines': 3,
      });
      expect(rows(c.submission, 'reviewers').map((r) => r['id']), high);
      expect(c.submission, isNot(contains('policy')));
      await c.restart();
      expect((await c.packet('security'))['candidate'], fix);
    },
  );
  for (final (scenario, rank) in [
    ('no policy', 3),
    ('remapped ranks', 9),
    ('non-string trigger', 3),
  ])
    test('resubmitting 450 changed lines with $scenario', () async {
      final c = await Scene.open();
      await c.submit();
      final events = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
      final report = events.last['report'] as Fields;
      final policy = report['policy'] as Fields;
      switch (scenario) {
        case 'no policy':
          report.remove('policy');
        case 'remapped ranks':
          policy['levels'] = {'low': 1, 'medium': 5, 'high': 9};
          for (final reviewer in rows(policy, 'reviewers')) {
            if (reviewer.containsKey('rank')) {
              reviewer['rank'] = reviewer['rank'] == 2 ? 5 : 9;
            }
          }
        case 'non-string trigger':
          rows(policy, 'raiseRules')[1]['trigger'] = 5;
      }
      final restored = Scene(
        Project(c.s.runner, [
          for (final row in c.s.store.rows)
            if (idOf(row.item) == c.id)
              change(row.item, fields: {'history': events})
            else
              row.item,
        ]),
        c.git,
        c.id,
      );
      await restored.verdict(request: true, findings: [issue()]);
      checkout(
        restored,
        fix,
        {},
        code: 'caller();\n${'added();\n' * 449}',
        parent: candidate,
      );
      await restored.submit();
      expect(restored.submission['rank'], rank);
      expect(rows(restored.submission, 'reviewers').map((r) => r['id']), high);
    });
  test('new settings cannot introduce signals after an empty pin', () async {
    final remove = layer(
      [
        for (final key in [
          'size-medium',
          'size-high',
          'sensitive-path',
          'plugin-transport-path',
          'plugin-call-text',
          'plugin-binding-text',
        ])
          '  - {op: remove, path: "raiseRules[id=$key]"}',
      ].join('\n'),
    );
    final c = await Scene.open(patches: [remove]);
    await c.submit();
    expect((c.submission['policy'] as Map)['raiseRules'], []);
    await c.verdict(request: true, findings: [issue()]);
    await c.restart(
      patches: [editSetting('raiseRules[id=size-high].threshold', '1')],
    );
    await c.submit();
    expect(c.submission['rank'], 1);
    expect(c.submission, isNot(contains('signals')));
    expect(rows(c.submission, 'reviewers').map((r) => r['id']), core);
  });
}
