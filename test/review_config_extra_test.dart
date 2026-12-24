import 'package:dandori/src/workflow.dart' show LevelSpec, TriageTriggerSpec;
import 'package:dandori/src/workflow_loader.dart' show ConfiguredWorkflowRunner;

import 'support/planning.dart';
import 'support/seam_review_host.dart' show host, slot;

/// Declares an editable `roster` at [scope].
WorkflowModule _press(
  ModuleScope scope, {
  Object? Function(ModuleSchemaNode node)? decode,
}) => WorkflowModule(
  id: 'press',
  fragments: [
    ModuleFragment(
      scope: scope,
      key: 'roster',
      patchableIdList: true,
      decode: decode ?? (node) => node.value,
    ),
  ],
);

Matcher diagnosed(String text) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', contains(text)),
);

void main() {
  const format = 'kinds[id=chapter].formats[id=chapter-v1]';
  for (final (scope, path) in [
    (ModuleScope.kind, 'kinds[id=chapter]'),
    (ModuleScope.format, format),
    (ModuleScope.section, '$format.sections[id=story]'),
    (ModuleScope.transition, 'transitions[id=submit-chapter]'),
  ]) {
    test('a ${scope.name} list takes nested edits', () async {
      final runner = await loadWorkflow(
        project: source('${chapter}modules: [press]\n'),
        modules: [_press(scope)],
        patches: [
          layer('''  - {op: append, path: "$path.roster", value: {id: a, n: 1}}
  - {op: append, path: "$path.roster", value: {id: b}}
  - {op: append, path: "$path.roster[id=a].staff", value: {id: c}}
  - {op: set, path: "$path.roster[id=a].n", value: 2}
  - {op: remove, path: "$path.roster[id=b]"}'''),
        ],
      );
      expect(runner.codec.workflow.extension('press', 'roster', path: path), [
        {
          'id': 'a',
          'n': 2,
          'staff': [
            {'id': 'c'},
          ],
        },
      ]);
    });
  }

  // The step, its roster and each named value start on different lines.
  const list = """
      - {id: a, desk: city}
      - id: b.c
        desk: 5
      - id: "d[0]"
        desk: 5""";
  const map = """
      city: Rome
      desk: 5""";
  for (final (roster, field, location) in [
    (list, 'roster[3].desk', 'team.yaml:8:'),
    (list, 'roster[id=b.c].desk', 'fiction.yaml:27:'),
    (list, 'roster[id=d[0]].desk', 'fiction.yaml:29:'),
    (list, 'rosterTotal', 'fiction.yaml:25:'),
    (map, 'roster.desk', 'fiction.yaml:26:'),
    (map, 'roster.desktop', 'fiction.yaml:25:'),
  ])
    test('a decoder that reports $field points at $location', () async {
      const step =
          '  - {id: checking, formatRef: chapter-v1, status: checking}';
      expect(chapter, contains(step));
      await expectLater(
        loadWorkflow(
          project: source(
            '${chapter.replaceFirst(step, """  - id: checking
    roster:
$roster
    formatRef: chapter-v1
    status: checking""")}modules: [press]\n',
          ),
          modules: [
            _press(
              ModuleScope.step,
              decode: (node) => Diagnostic(
                location: node.location,
                field: 'steps[id=checking].$field',
                rule: 'press.bad',
                reason: 'Bad.',
                repair: 'Fix it.',
              ),
            ),
          ],
          patches: [
            if (roster == list)
              layer("""  - op: append
    path: "steps[id=checking].roster"
    value:
      id: b
      desk: 5"""),
          ],
        ),
        diagnosed('[press.bad] $location'),
      );
    });

  // The bad key is on line 13, after every valid setting it could be taken for.
  for (final key in [
    'skill.typo',
    'step.typo',
    'attachments[0]',
    'attachments[0].id',
    'attachments[99999999999999999999999999999999]',
    '[0]',
    '.typo',
    '',
  ])
    for (final (owner, indent) in [('reviewer', 6), ('attachment', 10)])
      test(
        'an unknown $owner key "$key" is reported on its own line',
        () async {
          await expectLater(
            loadWorkflow(
              patches: [
                layer("""  - op: append
    path: reviewers
    value:
      id: spare
      skill: dandori-security
      attachments:
        - id: main
          step: story-review
          when: always
${' ' * indent}"$key": 5"""),
              ],
            ),
            diagnosed('[modules.unknown_field] team.yaml:13:'),
          );
        },
      );

  test('an unknown key above the valid key it starts with is found', () async {
    await expectLater(
      loadWorkflow(
        patches: [
          layer("""  - op: append
    path: reviewers
    value:
      id: spare
      "skill.typo": 5
      skill: dandori-security
      attachments: []"""),
        ],
      ),
      diagnosed('[modules.unknown_field] team.yaml:8:'),
    );
  });

  // Another module's field may have a name that looks like a path.
  for (final (scope, key, valid, bad) in [
    (
      ModuleScope.workflow,
      'kinds[id=change]',
      'acceptanceMinimum: medium',
      'acceptanceMinimum: missing',
    ),
    (
      ModuleScope.kind,
      'formats[id=change-v1]',
      'acceptanceMinimum: medium',
      'acceptanceMinimum: missing',
    ),
    (
      ModuleScope.workflow,
      'reviewers[0]',
      'skill: dandori-correctness',
      'skill: 5',
    ),
    (
      ModuleScope.workflow,
      'reviewers[id=correctness]',
      'skill: dandori-correctness',
      'skill: missing',
    ),
  ])
    test('a field named $key does not hide the line of $bad', () async {
      final text = utf8
          .decode(bundledWorkflowBytes)
          .replaceAll('\r\n', '\n')
          .replaceFirst(valid, bad)
          .replaceFirst(
            scope == ModuleScope.kind ? '  - id: change\n' : '\nkinds:\n',
            scope == ModuleScope.kind
                ? '  - id: change\n    "$key": 5\n'
                : '\n"$key": 5\nkinds:\n',
          );
      final lines = text.split('\n');
      expect(lines.where((line) => line.contains('"$key": 5')), hasLength(1));
      final line = lines.indexWhere((line) => line.trim() == bad) + 1;
      expect(line, isPositive);
      await expectLater(
        loadWorkflow(
          project: source('${text}modules: [cycles, default, press]\n'),
          modules: [
            WorkflowModule(
              id: 'press',
              fragments: [
                ModuleFragment(
                  scope: scope,
                  key: key,
                  decode: (node) => node.value,
                ),
              ],
            ),
          ],
        ),
        diagnosed('fiction.yaml:$line:'),
      );
    });

  const review = 'steps[id=story-review]';
  for (final (operations, start) in [
    (
      '  - {op: append, path: "$review.choices", value: {id: absent}}',
      'team.yaml:4: [review.unknown_choice] default.yaml:523:',
    ),
    (
      """  - {op: append, path: "$review.choices", value: {id: security}}
  - {op: remove, path: "reviewers[id=security].attachments[id=main]"}""",
      'team.yaml:4: [review.unattached_choice] default.yaml:523:',
    ),
    (
      """  - op: set
    path: "$review.release"
    value: story-v3-handoff""",
      'team.yaml:6: [review.invalid_release] default.yaml:523:',
    ),
  ])
    test('a bad step reference leads its definition: $start', () async {
      await expectLater(
        loadWorkflow(patches: [layer(operations)]),
        diagnosed(start),
      );
    });

  for (final (fields, error) in [
    (
      'kind: pluginBinding, level: high, trigger: 5',
      '[modules.type] edit.yaml:6',
    ),
    ('level: high', '[modules.missing_field] edit.yaml:6'),
    ('kind: 5, level: high', '[modules.type] edit.yaml:6'),
    (
      'kind: pathSegment, level: high, segments: [5]',
      '[modules.type] edit.yaml:6',
    ),
  ])
    test('a raise rule with "$fields" reports $error', () async {
      await expectLater(
        loadWorkflow(
          patches: [
            layer("""  - op: append
    path: raiseRules
    value: {id: extra, $fields}""", 'edit.yaml'),
          ],
        ),
        diagnosed(error),
      );
    });

  test(
    'a bad raise rule supplied only in the scoped slot is refused',
    () async {
      final runner = await loadWorkflow() as ConfiguredWorkflowRunner;
      final w = runner.codec.workflow;
      final supplied = host(
        w,
        globals: {
          ...w.extensions,
          'default': {...?w.extensions['default']}..remove('raiseRules'),
        },
        slots: slot(w, 'raiseRules', [
          {'id': 'extra', 'kind': 'pluginBinding', 'level': 'absent'},
        ]),
      );
      expect(
        () => runner.registry.validateWorkflow(supplied),
        diagnosed('[review.invalid_raise_rule]'),
      );
    },
  );

  for (final (field, level, trigger) in [
    ('level', ' ', 'harm'),
    ('trigger', 'low', ' '),
  ])
    test('a blank $field is refused even if a spec has that ID', () async {
      final runner = await loadWorkflow() as ConfiguredWorkflowRunner;
      Workflow supply(String level, String trigger) => Workflow(
        formatVersion: 1,
        summaryMaxScalarLength: 240,
        summaryFieldName: 'summary',
        fieldOrder: const [],
        cliChannel: 'cli',
        bootstrapChannel: 'bootstrap',
        createAction: 'create',
        editAction: 'edit',
        editSectionField: 'section',
        importAction: 'import',
        lockExtraFields: const [],
        identityLockFields: const [],
        evidenceFields: const {},
        kinds: const {},
        levels: const [
          LevelSpec(id: 'low', rank: 1),
          LevelSpec(id: ' ', rank: 2),
        ],
        triageTriggers: const [
          TriageTriggerSpec(id: 'harm', minimumLevel: 'low'),
          TriageTriggerSpec(id: ' ', minimumLevel: 'low'),
        ],
        extensions: {
          'default': {
            'raiseRules': [
              {
                'id': 'extra',
                'kind': 'pluginBinding',
                'level': level,
                'trigger': trigger,
              },
            ],
          },
        },
      );
      runner.registry.validateWorkflow(supply('low', 'harm'));
      expect(
        () => runner.registry.validateWorkflow(supply(level, trigger)),
        diagnosed('[review.invalid_raise_rule] raiseRules[id=extra]:'),
      );
    });

  for (final (field, rest) in [
    ('level', 'trigger: harm'),
    ('trigger', 'level: high'),
  ])
    test('a blank $field in YAML is reported on its own line', () async {
      await expectLater(
        loadWorkflow(
          patches: [
            layer("""  - op: append
    path: raiseRules
    value:
      id: extra
      kind: pluginBinding
      $field: " "
      $rest""", 'edit.yaml'),
          ],
        ),
        diagnosed('edit.yaml:9: [review.invalid_raise_rule] edit.yaml:7:'),
      );
    });
}
