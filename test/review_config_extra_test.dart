import 'support/planning.dart';

/// Declares an editable `roster` at [scope].
WorkflowModule _press(ModuleScope scope) => WorkflowModule(
  id: 'press',
  fragments: [
    ModuleFragment(
      scope: scope,
      key: 'roster',
      patchableIdList: true,
      decode: (node) => node.value,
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
}
