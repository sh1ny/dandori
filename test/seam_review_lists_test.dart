@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/modules/default/shipped_modules.dart';
import 'package:dandori/src/workflow_patches.dart' show applyPatchLayers;
import 'package:dandori/src/yaml_subset.dart' show parseWorkflowYamlNode;

import 'support/planning.dart';
import 'support/seam_internal.dart';

// A missing opt-in on the baseline must not prevent unrelated cases loading.
ModuleFragment _fragment(
  String key, {
  bool? grant,
  ModuleScope scope = ModuleScope.workflow,
  String? conflict,
}) => Function.apply(ModuleFragment.new, [], {
  #scope: scope,
  #key: key,
  #decode: (ModuleSchemaNode n) => n.value,
  if (grant != null) #patchableIdList: grant,
  if (conflict == 'scalar') #scalar: const ModuleField(type: String),
  if (conflict == 'fields') #fields: const {'x': ModuleField(type: int)},
  if (conflict == 'entryFields')
    #entryFields: const {'x': ModuleField(type: int)},
}) as ModuleFragment;
const _doc = '${chapter}modules: [press]\n';
WorkflowModule _press(ModuleFragment f) =>
    WorkflowModule(id: 'press', fragments: [f]);
WorkflowSource _append(String path, [String id = 'new']) =>
    layer('  - {op: append, path: "$path", value: {id: $id}}');
Matcher _bad(List<String> parts) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'diagnostic',
    allOf([for (final p in parts) contains(p)]),
  ),
);
const _att = 'reviewers[id=correctness].attachments[id=main]';
const _restore = '''  - {op: remove, path: "$_att"}
  - {op: append, path: "reviewers[id=correctness].attachments", value: {id: main, step: story-review, when: always}}''';
void main() {
  for (final key in ['reviewers', 'attachments']) {
    test('no implicit owner or append power for $key', () async {
      final body = '${chapter}modules: []\n$key: free\n';
      await expectLater(
        loadWorkflow(project: source(body)),
        _bad(['fiction.yaml:44:', '[modules.unknown_field]', key]),
      );
      final w = (await loadWorkflow(
        project: source('${_doc}$key: free\n'),
        modules: [_press(_fragment(key))],
      )).codec.workflow;
      expect(w.extension('press', key), 'free');
    });
    test('legacy $key retains remove and set but not name-based append', () async {
      final m = WorkflowModule(
        id: 'press',
        workflowFields: {'desk': (n) => n.value},
      );
      final input = source(
        '${_doc}desk: {$key: [{id: one, n: 1}, {id: two, n: 2}]}\n',
      );
      final r = await loadWorkflow(
        project: input,
        modules: [m],
        patches: [
          layer(
            '  - {op: remove, path: "desk.$key[id=two]"}\n  - {op: set, path: "desk.$key[id=one].n", value: 3}',
          ),
        ],
      );
      expect(r.codec.workflow.extension('press', 'desk'), {
        key: [
          {'id': 'one', 'n': 3},
        ],
      });
      await expectLater(
        loadWorkflow(
          project: input,
          modules: [m],
          patches: [_append('desk.$key')],
        ),
        _bad(['team.yaml:4:', 'desk.$key']),
      );
    });
    test('raw and unindexed $key no longer grant append', () {
      final patch = _append(key);
      expect(
        () => applyPatchLayers(parseWorkflowYamlNode(source(chapter)), [
          parseWorkflowYamlNode(patch),
        ]),
        _bad(['team.yaml:4:', key]),
      );
      expect(
        () => composeEffectiveWorkflow(
          project: source(chapter),
          patches: [patch],
        ),
        _bad(['team.yaml:4:', key]),
      );
    });
  }
  for (final opt in [null, false])
    test('opaque fragment stays closed opt=$opt', () async {
      final m = _press(_fragment('desk', grant: opt));
      for (final op in [
        'append, path: "desk.steps", value: {id: added}',
        'remove, path: "desk.steps[id=one]"',
        'set, path: "desk.steps[id=one].n", value: 3',
      ]) {
        await expectLater(
          loadWorkflow(
            project: source('${_doc}desk: {steps: [{id: one, n: 2}]}\n'),
            modules: [m],
            patches: [layer('  - {op: $op}')],
          ),
          _bad(['team.yaml:4:', '[modules.immutable]', 'desk.steps']),
        );
      }
    });
  for (final conflict in ['scalar', 'fields', 'entryFields'])
    test('opt-in conflicts with $conflict even on omission', () async {
      await expectLater(
        loadWorkflow(
          project: source(_doc),
          modules: [_press(_fragment('desk', grant: true, conflict: conflict))],
        ),
        _bad(['[modules.invalid_fragment]', 'press', 'desk']),
      );
    });
  for (final scope in [ModuleScope.workflow, ModuleScope.step])
    test('arbitrary nested edits at $scope agree across composition and compilation', () async {
      final m = _press(_fragment('editors', scope: scope, grant: true));
      final path = scope == ModuleScope.workflow ? '' : 'steps[id=checking]';
      final key = path.isEmpty ? 'editors' : '$path.editors';
      final input = source(_doc);
      final patches = [
        layer(
          '''  - {op: append, path: "$key", value: {id: first, opts: {flag: true}}}
  - {op: append, path: "$key", value: {id: second}}
  - {op: append, path: "$key[id=first].opts.staff", value: {id: bob, rank: 2}}''',
          'add.yaml',
        ),
        layer(
          '''  - {op: set, path: "$key[id=first].opts.staff[id=bob].rank", value: 3}
  - {op: remove, path: "$key[id=second]"}''',
          'edit.yaml',
        ),
      ];
      final doc = composeEffectiveWorkflow(
        project: input,
        modules: [m],
        patches: patches,
      );
      expect(doc.policySources, [
        for (final p in [input, ...patches])
          (name: p.name, sha256: digest(utf8.decode(p.bytes))),
      ]);
      for (final w in [
        compileWorkflowNode(doc.document, modules: [m]).workflow,
        compileWorkflowNodeForSetup(doc.document, modules: [m]).workflow,
        (await loadWorkflow(
          project: input,
          modules: [m],
          patches: patches,
        )).codec.workflow,
      ]) {
        final expected = [
          {
            'id': 'first',
            'opts': {
              'flag': true,
              'staff': [
                {'id': 'bob', 'rank': 3},
              ],
            },
          },
        ];
        expect(w.extension('press', 'editors', path: path), expected);
        expect(
          w.extension('press', 'editors', path: 'steps[id=printed]'),
          isNull,
        );
      }
    });
  for (final op in [
    'set, path: "roster[id=a].id", value: b',
    'set, path: "roster[id=a].type", value: b',
    'set, path: "roster[id=a].schema", value: 2',
    'set, path: "roster[id=a].n", value: true',
    'set, path: "roster[id=a].missing", value: 1',
    'set, path: roster, value: no',
    'set, path: "roster[id=a]", value: no',
    'remove, path: "roster[id=missing]"',
    'append, path: "roster[id=a].missing.items", value: {id: b}',
    'append, path: roster, value: {id: a}',
    'append, path: roster, value: {id: BAD}',
  ])
    test('generic operation keeps atomic refusal: $op', () {
      final input = source(
        '${_doc}roster: [{id: a, n: 1, type: x, schema: 1}]\n',
      );
      final modules = [_press(_fragment('roster', grant: true))];
      final start = composeEffectiveWorkflow(
        project: input,
        modules: modules,
      ).document.toPlain();
      final edit = layer(
        '  - {op: set, path: "roster[id=a].n", value: 2}\n  - {op: $op}',
      );
      final field = RegExp(r'\.(id|type|schema)"').firstMatch(op)?.group(1);
      expect(
        () => composeEffectiveWorkflow(
          project: input,
          modules: modules,
          patches: [edit],
        ),
        _bad([
          'team.yaml:5:',
          'operation [1]',
          field == null ? 'roster' : '"$field"',
        ]),
      );
      expect(
        composeEffectiveWorkflow(
          project: input,
          modules: modules,
        ).document.toPlain(),
        start,
      );
    });
  test(
    'a failed layer cannot publish its prefix into the supplied YAML tree',
    () {
      final tree = parseWorkflowYamlNode(source(chapter));
      final before = tree.toPlain();
      expect(
        () => applyPatchLayers(tree, [
          parseWorkflowYamlNode(
            layer(
              '  - {op: set, path: "steps[id=writing].status", value: other}\n  - {op: remove, path: "steps[id=absent]"}',
            ),
          ),
        ]),
        _bad(['team.yaml:5:', 'absent']),
      );
      expect(tree.toPlain(), before);
    },
  );
  test('temporary arbitrary child discarded before decode; retained typo points to append', () async {
    final wrong = _append('$_att.typo');
    final r = await loadWorkflow(patches: [wrong, layer(_restore, 'fix.yaml')]);
    final list = r.codec.workflow.extension('default', 'reviewers') as List;
    expect(list.cast<Map>().map((v) => v['id']), high);
    expect((list.first as Map)['attachments'], [
      {'id': 'story-v3', 'step': 'story-v3-review', 'when': 'always'},
      {'id': 'change-v1', 'step': 'change-v1-code-review', 'when': 'always'},
      {'id': 'main', 'step': 'story-review', 'when': 'always'},
    ]);
    await expectLater(
      loadWorkflow(patches: [wrong]),
      _bad([
        'team.yaml:4:',
        '[modules.unknown_field]',
        'default',
        'reviewers[0].attachments[0].typo',
      ]),
    );
  });
  test(
    'repair an incomplete reviewer by appending an omitted attachment list',
    () async {
      final result = await loadWorkflow(
        patches: [
          layer(
            '  - {op: append, path: reviewers, value: {id: extra, skill: dandori-correctness}}',
          ),
          layer(
            '  - {op: append, path: "reviewers[id=extra].attachments", value: {id: one, step: story-review, when: always, rank: null}}',
            'second.yaml',
          ),
        ],
      );
      final last =
          (result.codec.workflow.extension('default', 'reviewers') as List).last
              as Map;
      expect(last['id'], 'extra');
      expect((last['attachments'] as List).single, {
        'id': 'one',
        'step': 'story-review',
        'when': 'always',
      });
    },
  );
  for (final base in ['', 'reviewers: 3\n'])
    test('reviewers cannot be inserted or retyped by scalar set $base', () {
      expect(
        () => composeEffectiveWorkflow(
          project: source('${chapter}modules: [default]\n$base'),
          modules: [],
          patches: [layer('  - {op: set, path: reviewers, value: word}')],
        ),
        _bad(['team.yaml:4:', 'reviewers']),
      );
    });
  for (final (target, value, rule, line) in [
    ('reviewers[id=correctness].skill', 'missing', 'review.unknown_skill', 94),
    ('$_att.step', 'missing', 'review.unknown_step', 94),
    (
      'reviewers[id=simplicity].attachments[id=main].rank',
      '91',
      'review.invalid_rank',
      100,
    ),
  ])
    test('bad $target leads its definition, not the last edit', () async {
      try {
        await loadWorkflow(
          patches: [
            layer(
              '  - op: set\n    path: "$target"\n    value: $value',
              'fault.yaml',
            ),
            layer(
              '  - {op: set, path: "reviewCycles.code.rounds", value: 4}',
              'later.yaml',
            ),
          ],
        );
        fail('accepted invalid $target');
      } on FormatException catch (e) {
        expect(
          e.message,
          allOf(
            contains('later.yaml:4'),
            contains('[$rule]'),
            contains('Repair:'),
            contains(target.split('.').last),
          ),
        );
        final first = e.message.indexOf('fault.yaml:6:');
        expect(first, greaterThanOrEqualTo(0));
        expect(e.message.indexOf('default.yaml:$line:'), greaterThan(first));
      }
    });
  test('duplicate base reviewer identifies the second definition', () async {
    final doc = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst('  - id: simplicity\n', '  - id: correctness\n');
    await expectLater(
      loadWorkflow(project: source(doc)),
      _bad([
        '[review.duplicate_reviewer]',
        'fiction.yaml:100:',
        'default',
        'reviewers[1].id',
      ]),
    );
  });
  for (final (entry, rule, leaf, line) in [
    ('id: new', 'review.invalid_reviewer', 'skill', 7),
    (
      'id: new\n      skill: dandori-security\n      attachments:\n        - {id: a, step: story-review, when: minimum, rank: bad}',
      'review.invalid_attachment',
      'attachments[0].rank',
      10,
    ),
  ])
    test('appended reviewer $rule uses offending node', () async {
      await expectLater(
        loadWorkflow(
          patches: [
            layer(
              '  - op: append\n    path: reviewers\n    value:\n      $entry',
            ),
          ],
        ),
        _bad([
          '[$rule]',
          'team.yaml:$line:',
          'default',
          'reviewers[5].$leaf',
          'Repair:',
        ]),
      );
    });
  for (final (second, code, leaf) in [
    (
      'id: a, step: change-v1-code-review, when: always',
      'review.duplicate_attachment',
      'id',
    ),
    (
      'id: b, step: story-review, when: always',
      'review.duplicate_attachment',
      'step',
    ),
    (
      'id: b, step: story-v3-review, when: always, rank: 1',
      'review.invalid_attachment',
      'rank',
    ),
  ])
    test('second attachment $leaf has its own source', () async {
      final patch = layer('''  - op: append
    path: reviewers
    value:
      id: spare
      skill: dandori-security
      attachments:
        - {id: a, step: story-review, when: always}
        - {$second}''');
      await expectLater(
        loadWorkflow(patches: [patch]),
        _bad([
          '[$code]',
          'team.yaml:11:',
          'reviewers[5].attachments[1].$leaf',
          'default',
        ]),
      );
    });
  test('same-type scalar set on a malformed fragment can be discarded with its containing member', () async {
    final r = await loadWorkflow(
      patches: [
        layer('''  - {op: append, path: reviewers, value: {id: temp, skill: x, attachments: wrong}}
  - {op: set, path: \"reviewers[id=temp].attachments\", value: stillWrong}
  - {op: remove, path: \"reviewers[id=temp]\"}'''),
      ],
    );
    expect(
      (r.codec.workflow.extension('default', 'reviewers') as List)
          .cast<Map>()
          .map((e) => e['id']),
      high,
    );
  });
  test('installed default owns reviewers once and grants list edits', () {
    final m = shippedDefaultModule;
    expect(m.workflowFields, isNot(contains('reviewers')));
    final f = m.fragments.singleWhere(
      (f) => f.scope == ModuleScope.workflow && f.key == 'reviewers',
    );
    expect((f as dynamic).patchableIdList, isTrue);
  });
}
