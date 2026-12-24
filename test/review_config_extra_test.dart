import 'support/planning.dart';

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

  // The step, its list and the patched value all start on different lines.
  for (final (field, location) in [
    ('steps[id=checking].roster[1].desk', 'team.yaml:8:'),
    ('steps[id=checking].rosterTotal', 'fiction.yaml:25:'),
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
      - {id: a, desk: city}
    formatRef: chapter-v1
    status: checking""")}modules: [press]\n',
          ),
          modules: [
            _press(
              ModuleScope.step,
              decode: (node) => Diagnostic(
                location: node.location,
                field: field,
                rule: 'press.bad',
                reason: 'Bad.',
                repair: 'Fix it.',
              ),
            ),
          ],
          patches: [
            layer("""  - op: append
    path: "steps[id=checking].roster"
    value:
      id: b
      desk: 5"""),
          ],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('[press.bad] $location'),
          ),
        ),
      );
    });
}
