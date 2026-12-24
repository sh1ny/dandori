@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/default_workflow_bundle.dart'
    show bundledDefaultSkills;
import 'package:dandori/src/modules/default/shipped_modules.dart';
import 'package:dandori/src/setup.dart' show loadDiskWorkflow;

import 'support/editorial.dart' show EditorialHost, editorial, grants;
import 'support/native.dart' show sandbox, File;
import 'support/seam_review_host.dart';

const _path = 'steps[id=checking]';
const _story = 'steps[id=story-review]';
String _doc(String fields, {String modules = 'default, cycles'}) =>
    '${chapter.replaceFirst('status: checking}', 'status: checking${fields.isEmpty ? '' : ', $fields'}}')}modules: [$modules]\n';
Object? _value(Workflow w, String key, [String path = _story]) =>
    w.extension('default', key, path: path);
WorkflowSource _choices(String id) =>
    layer('  - {op: append, path: "$_story.choices", value: {id: $id}}');
String _bundle(String change) => utf8
    .decode(bundledWorkflowBytes)
    .replaceFirst(
      'selection: default, cycle: code, release: story-v2-handoff',
      change,
    );
void main() {
  test(
    'step settings and typed fallback leave exported signatures',
    () => noReviewApi({
      'selection',
      'choices',
      'release',
      'verdictRole',
      'VerdictRole',
      'reviewers',
      'attachments',
      'ReviewerSpec',
      'ReviewerAttachmentSpec',
    }),
  );
  for (final (key, value) in [
    ('selection', 'auto'),
    ('choices', '[]'),
    ('release', 'writing'),
  ]) {
    for (final modules in ['', 'cycles'])
      test('$key without owner, modules=[$modules]', () async {
        await expectLater(
          loadWorkflow(project: source(_doc('$key: $value', modules: modules))),
          diagnostic('modules.unknown_field', ['fiction.yaml:23:', key]),
        );
      });
    test('an unrelated module reclaims $key as an integer', () async {
      final m = WorkflowModule(
        id: 'press',
        fragments: [
          ModuleFragment(
            scope: ModuleScope.step,
            key: key,
            scalar: const ModuleField(type: int, patchable: true),
            decode: (n) => n.value,
          ),
        ],
      );
      final input = source(_doc('$key: 1', modules: 'press'));
      final a = await loadWorkflow(
        project: input,
        modules: [m],
        patches: [editSetting('$_path.$key', '7')],
      );
      final b = await loadWorkflow(project: input, modules: [m]);
      expect(b.codec.workflow.extension('press', key, path: _path), 1);
      expect(a.codec.workflow.extension('press', key, path: _path), 7);
      expect(_value(a.codec.workflow, key, _path), isNull);
      await expectLater(
        loadWorkflow(
          project: source(_doc('', modules: 'default, press')),
          modules: [m],
        ),
        diagnostic('modules.duplicate_owner', ['press', key]),
      );
    });
  }
  for (final (fields, code, leaf) in [
    ('selection: null', 'modules.type', 'selection'),
    ('selection: 1', 'modules.type', 'selection'),
    ('selection: " auto "', 'review.invalid_selection', 'selection'),
    ('selection: ""', 'review.invalid_selection', 'selection'),
    ('selection: bogus', 'review.invalid_selection', 'selection'),
    ('choices: null', 'modules.type', 'choices'),
    ('choices: {}', 'modules.type', 'choices'),
    ('choices: [foo]', 'modules.type', 'choices[0]'),
    ('choices: [{}]', 'modules.missing_field', 'choices[0]'),
    ('choices: [{id: null}]', 'modules.type', 'choices[0].id'),
    ('choices: [{id: BAD}]', 'review.invalid_choice', 'choices[0].id'),
    (
      'choices: [{id: rev, label: user}]',
      'modules.unknown_field',
      'choices[0].label',
    ),
    (
      'choices: [{id: rev}, {id: rev}]',
      'review.duplicate_choice',
      'choices[1]',
    ),
    ('release: null', 'modules.type', 'release'),
    ('release: 4', 'modules.type', 'release'),
    ('release: " "', 'review.invalid_release', 'release'),
    ('release: missing', 'review.invalid_release', 'release'),
  ])
    test('step YAML $fields: $code before any provider', () async {
      final h = EditorialHost();
      final input = source(_doc(fields));
      final matcher = diagnostic(code, [
        'fiction.yaml:23:',
        leaf,
        'Repair:',
        if (code.startsWith('modules.') || !fields.endsWith('missing'))
          'default',
      ]);
      await expectLater(loadWorkflow(project: input, host: h), matcher);
      expect(h.launches, isEmpty);
      final doc = composeEffectiveWorkflow(
        project: input,
        modules: [],
      ).document;
      expect(
        () => compileWorkflowNodeForSetup(doc, modules: shippedModuleCatalog),
        matcher,
      );
    });
  for (final order in ['cycles, default', 'default, cycles'])
    test(
      'scope order $order: omitted and empty are distinct, neither activates',
      () async {
        final w = (await loadWorkflow(
          project: source(_doc('choices: []', modules: order)),
        )).codec.workflow;
        expect(_value(w, 'choices', _path), []);
        expect(_value(w, 'choices', 'steps[id=printed]'), isNull);
        for (final key in ['selection', 'release']) {
          expect(_value(w, key, _path), isNull);
        }
      },
    );
  for (final field in ['selection: default', 'release: printed'])
    for (final order in ['cycles, default', 'default, cycles'])
      test('$field alone activates reviewer requirements: $order', () async {
        await expectLater(
          loadWorkflow(project: source(_doc(field, modules: order))),
          diagnostic('review.missing_always_reviewer', [
            'fiction.yaml:23:',
            'checking',
          ]),
        );
      });
  test(
    'a valid target is not a requirement for forward-only routing',
    () async {
      for (final id in ['story-review', 'story-v2-handoff', 'story-v2-open']) {
        final w = (await loadWorkflow(
          patches: [editSetting('$_story.release', id)],
        )).codec.workflow;
        expect(_value(w, 'release'), id);
      }
    },
  );
  for (final (key, v) in [
    ('selection', 'auto'),
    ('release', 'story-v2-handoff'),
  ]) {
    for (final wrong in [null, 'null', '3', 'false'])
      test(
        'set $key repairs ${wrong ?? 'absence'} on an older format through setup',
        () {
          final input = source(
            _bundle(
              'cycle: code, ${key == 'selection' ? 'release: story-v2-handoff' : 'selection: default'}${wrong == null ? '' : ', $key: $wrong'}',
            ),
            'default.yaml',
          );
          final node = composeEffectiveWorkflow(
            project: input,
            modules: [],
            patches: [editSetting('$_story.$key', v)],
          ).document;
          final w = compileWorkflowNodeForSetup(
            node,
            modules: shippedModuleCatalog,
            defaultSelection: ['cycles', 'default'],
            bundledSkills: bundledDefaultSkills,
          ).workflow;
          expect(_value(w, key), v);
          expect(
            _value(w, 'selection', 'steps[id=story-v3-review]'),
            'default',
          );
        },
      );
    test('invalid $key type fails at set even before a repair', () async {
      await expectLater(
        loadWorkflow(
          patches: [
            editSetting('$_story.$key', '4'),
            editSetting('$_story.$key', v, 'fix.yaml'),
          ],
        ),
        diagnostic('modules.type', [
          'edit.yaml:4:',
          'operation [0]',
          '$_story.$key',
          'default',
          'Repair:',
        ]),
      );
      final r = await loadWorkflow(
        patches: [
          editSetting('$_story.$key', 'invalid'),
          editSetting('$_story.$key', v, 'fix.yaml'),
        ],
      );
      expect(_value(r.codec.workflow, key), v);
    });
  }
  test(
    'wrong format release wins before policy and points at the patched value',
    () async {
      await expectLater(
        loadWorkflow(
          patches: [
            editSetting('$_story.release', 'story-v3-handoff'),
            layer(
              '  - {op: remove, path: "reviewers[id=correctness]"}',
              'later.yaml',
            ),
          ],
        ),
        diagnostic('review.invalid_release', [
          'edit.yaml:6:',
          'default.yaml:523:',
          'story-v3-handoff',
          'later.yaml:4',
        ]),
      );
    },
  );
  test(
    'step decoder order precedes format, skill and later fragment failures',
    () async {
      for (final (fields, code) in [
        (
          'selection: broken, choices: null, release: null',
          'review.invalid_selection',
        ),
        ('choices: [{id: BAD}], release: null', 'review.invalid_choice'),
        ('release: ""', 'review.invalid_release'),
      ]) {
        final doc = _doc(fields).replaceFirst(
          'formatRef: chapter-v1, status: checking',
          'formatRef: lost, skill: gone, status: checking',
        );
        await expectLater(
          loadWorkflow(project: source(doc)),
          diagnostic(code, ['fiction.yaml:23:']),
        );
      }
    },
  );
  test('unknown scope key precedes decoding a bad selection', () async {
    await expectLater(
      loadWorkflow(project: source(_doc('selection: bogus, absentKey: x'))),
      diagnostic('modules.unknown_field', ['fiction.yaml:23:', 'absentKey']),
    );
  });
  test(
    'selection still needs the cycles owner, even without attachments',
    () async {
      await expectLater(
        loadWorkflow(
          project: source(_doc('selection: default', modules: 'default')),
        ),
        diagnostic('modules.missing_dependency', [
          'fiction.yaml:23:',
          'default',
          'cycles',
        ]),
      );
    },
  );
  test('default-only empty choices and standalone cycle do not require a reviewer', () async {
    await loadWorkflow(
      project: source(_doc('choices: []', modules: 'default')),
    );
    final r = await loadWorkflow(
      project: source(
        '${_doc('cycle: writing', modules: 'cycles')}reviewCycles: {writing: {rounds: 2, legacyRounds: 1}}\n',
      ),
    );
    expect(
      r.codec.workflow.extension('cycles', 'cycle', path: _path),
      'writing',
    );
  });
  for (final mode in ['default', 'auto', 'explicit'])
    test('choice outside or inside explicit mode is checked: $mode', () async {
      await expectLater(
        loadWorkflow(
          patches: [
            editSetting('$_story.selection', mode),
            _choices('absent'),
            editSetting('reviewCycles.code.rounds', '6', 'late.yaml'),
          ],
        ),
        diagnostic('review.unknown_choice', [
          'team.yaml:4:',
          'default.yaml:523:',
          'absent',
          'late.yaml:4',
        ]),
      );
      await expectLater(
        loadWorkflow(
          patches: [
            editSetting('$_story.selection', mode),
            _choices('security'),
            layer(
              '  - {op: remove, path: "reviewers[id=security].attachments[id=main]"}',
              'remove.yaml',
            ),
          ],
        ),
        diagnostic('review.unattached_choice', [
          'team.yaml:4:',
          'security',
          'story-review',
        ]),
      );
    });
  test('disk, host copy and independent loads preserve ordered immutable step slots', () async {
    final root = await sandbox();
    final file = File.fromUri(root.uri.resolve('desk.yaml'));
    final p = layer(
      '''  - {op: set, path: "$_story.selection", value: explicit}
  - {op: append, path: "$_story.choices", value: {id: performance}}
  - {op: append, path: "$_story.choices", value: {id: security}}
  - {op: remove, path: "$_story.choices[id=performance]"}
  - {op: append, path: "$_story.choices", value: {id: performance}}''',
      'desk.yaml',
    );
    await file.writeAsBytes(p.bytes);
    final w = (await loadDiskWorkflow(
      patches: [
        (
          source: (name: p.name, bytes: await file.readAsBytes()),
          fullPath: file.path,
        ),
      ],
      projectRoot: root.path,
    )).codec.workflow;
    final other = (await loadWorkflow()).codec.workflow;
    for (final copy in [w, withReadCommands(w, w.readCommands)]) {
      expect(_value(copy, 'selection'), 'explicit');
      expect(_value(copy, 'release'), 'story-v2-handoff');
      final choices = _value(copy, 'choices') as List;
      expect(choices, [
        {'id': 'security'},
        {'id': 'performance'},
      ]);
      expect(() => choices.clear(), throwsUnsupportedError);
      expect(() => (choices.first as Map).clear(), throwsUnsupportedError);
    }
    expect(_value(other, 'choices'), isNull);
    expect(_value(other, 'selection'), 'default');
  });
  test('only authorized module callbacks see supplied modes, choices and targets', () async {
    final doc =
        '${_bundle('cycle: code, selection: explicit, choices: [], release: story-v2-handoff')}modules: [default, cycles, press]\nobserve: true\n';
    final seen = <Object?>[];
    WorkflowModule observer(bool allowed) => WorkflowModule(
      id: 'press',
      fragments: [
        ModuleFragment(
          key: 'observe',
          scope: ModuleScope.workflow,
          depends: allowed ? ['default'] : [],
          decode: (n) => n.value,
          validate: (view, path, value) {
            for (final key in ['selection', 'choices', 'release']) {
              seen.add(view.extension('default', key, path: _story));
            }
            return null;
          },
        ),
      ],
    );
    await loadWorkflow(
      project: source(doc, 'default.yaml'),
      modules: [observer(true)],
    );
    expect(seen, ['explicit', [], 'story-v2-handoff']);
    seen.clear();
    await expectLater(
      loadWorkflow(
        project: source(doc, 'default.yaml'),
        modules: [observer(false)],
      ),
      diagnostic('modules.missing_dependency', [
        'press',
        'default',
        'selection',
        _story,
      ]),
    );
    expect(seen, isEmpty);
  });
  test(
    'a broken target stops a configured provider before discovery',
    () async {
      final h = EditorialHost();
      final text = editorial.replaceFirst(
        'status: checking}',
        'status: checking, release: gone}',
      );
      await expectLater(
        loadWorkflow(project: source(text), plugins: grants, host: h),
        diagnostic('review.invalid_release', ['fiction.yaml:23:', 'gone']),
      );
      expect(h.launches, isEmpty);
    },
  );
  test('multiple faults respect fragment order and local binding before reference validation', () async {
    for (final (order, rule) in [
      ('default, cycles', 'review.invalid_selection'),
      ('cycles, default', 'cycles.invalid_id'),
    ]) {
      final input = _doc('cycle: BAD, selection: nope', modules: order);
      await expectLater(
        loadWorkflow(project: source(input)),
        diagnostic(rule, ['fiction.yaml:23:']),
      );
    }
    final input = _doc('release: nowhere').replaceFirst(
      'command: submit',
      'command: submit\n    guards: [{id: submit, name: reviewCycleSubmit}]',
    );
    await expectLater(
      loadWorkflow(project: source(input)),
      diagnostic('cycles.missing_step_cycle', ['checking']),
    );
  });
  test(
    'choices in a legacy object cannot inherit append from the shipped name',
    () async {
      final m = WorkflowModule(
        id: 'press',
        workflowFields: {'options': (n) => n.value},
      );
      await expectLater(
        loadWorkflow(
          project: source('${_doc('', modules: 'press')}options: {}\n'),
          modules: [m],
          patches: [
            layer(
              '  - {op: append, path: \"options.choices\", value: {id: more}}',
            ),
          ],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'operation',
            allOf(contains('team.yaml:4:'), contains('options.choices')),
          ),
        ),
      );
    },
  );
  for (final (field, code, line) in [
    (
      'selection: auto, release: story-v2-handoff',
      'cycles.missing_step_cycle',
      1166,
    ),
    ('cycle: code', 'review.missing_release', 523),
  ])
    test('binding and attachment activation: missing setting $code', () async {
      final text = _bundle(field);
      await expectLater(
        loadWorkflow(project: source(text, 'default.yaml')),
        diagnostic(code, ['default.yaml:$line:', 'story-review']),
      );
    });
  test(
    'duplicate choice location follows the second member, not the parent',
    () async {
      final input = _bundle(
        'cycle: code, release: story-v2-handoff, choices: [{id: security}, {id: security}]',
      );
      await expectLater(
        loadWorkflow(project: source(input, 'default.yaml')),
        diagnostic('review.duplicate_choice', [
          'default.yaml:523:',
          'choices[1]',
        ]),
      );
    },
  );
  test('a wrong intermediate type cannot be hidden by deleting the containing step', () {
    final input = source(_doc('selection: auto'));
    expect(
      () => composeEffectiveWorkflow(
        project: input,
        modules: [],
        patches: [
          editSetting('$_path.selection', 'null'),
          layer('  - {op: remove, path: \"$_path\"}'),
        ],
      ),
      diagnostic('modules.type', [
        'edit.yaml:4:',
        '$_path.selection',
        'default',
      ]),
    );
  });
  test('choices is no longer an unindexed append target', () {
    expect(
      () => composeEffectiveWorkflow(patches: [_choices('security')]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'operation',
          allOf(contains('team.yaml:4:'), contains('$_story.choices')),
        ),
      ),
    );
  });
}
