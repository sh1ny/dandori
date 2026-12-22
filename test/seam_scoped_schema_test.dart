import 'support/publishing.dart';

// One publisher setting has identical syntax on all six definitions. The
// decoded value is deliberately different from the source mapping.
const _kind = 'kinds[id=chapter]';
const _format = '$_kind.formats[id=chapter-v1]';
const _sites = {
  ModuleScope.workflow: ('', 'id: publishing'),
  ModuleScope.kind: (_kind, '  - id: chapter'),
  ModuleScope.format: (_format, '      - id: chapter-v1'),
  ModuleScope.section: (
    '$_format.sections[id=story]',
    'name: Story, shape: prose',
  ),
  ModuleScope.step: (
    'steps[id=writing]',
    'formatRef: chapter-v1, status: draft',
  ),
  ModuleScope.transition: (
    'transitions[id=submit-chapter]',
    '  - id: submit-chapter',
  ),
};

String _document(ModuleScope scope, String value) {
  final (_, anchor) = _sites[scope]!;
  final separator = switch (scope) {
    ModuleScope.workflow => '\n',
    ModuleScope.kind || ModuleScope.transition => '\n    ',
    ModuleScope.format => '\n        ',
    ModuleScope.section || ModuleScope.step => ', ',
  };
  return '${chapter.replaceFirst(anchor, '${anchor}${separator}edition: $value')}modules: [press]\n';
}

WorkflowModule _press(
  Iterable<ModuleScope> scopes, {
  void Function()? onDecode,
}) => WorkflowModule(
  id: 'press',
  fragments: [
    for (final scope in scopes)
      ModuleFragment(
        scope: scope,
        key: 'edition',
        fields: const {
          'copies': ModuleField(type: int, required: true, patchable: true),
          'desk': ModuleField(type: String, required: true, patchable: false),
          'extra': ModuleField(type: int, patchable: true),
        },
        decode: (node) {
          onDecode?.call();
          final values = node.value as Map;
          return <String>[
            values['desk'] as String,
            ((values['copies'] as int) + (values['extra'] as int? ?? 0))
                .toString(),
          ];
        },
      ),
  ],
);

void main() {
  test(
    'the same key stays local to the definition targeted by the patch',
    () async {
      final yaml = _document(ModuleScope.workflow, '{copies: 1, desk: HOME}')
          .replaceFirst(
            'status: draft}',
            'status: draft, edition: {copies: 2, desk: CITY}}',
          )
          .replaceFirst(
            'status: checking}',
            'status: checking, edition: {copies: 3, desk: ARTS}}',
          );
      final runner = await loadWorkflow(
        project: source(yaml),
        modules: [
          _press([ModuleScope.workflow, ModuleScope.step]),
        ],
        patches: [
          layer(
            '  - {op: set, path: "steps[id=writing].edition.copies", value: 4}',
          ),
        ],
      );
      final workflow = runner.codec.workflow;
      expect(workflow.extension('press', 'edition'), ['HOME', '1']);
      expect(
        workflow.extension('press', 'edition', path: 'steps[id=writing]'),
        ['CITY', '4'],
      );
      expect(
        workflow.extension('press', 'edition', path: 'steps[id=checking]'),
        ['ARTS', '3'],
      );
      expect(
        workflow.extension('press', 'edition', path: 'steps[id=printed]'),
        isNull,
      );
    },
  );
  for (final scope in _sites.keys) {
    final (path, _) = _sites[scope]!;
    final key = path.isEmpty ? 'edition' : '$path.edition';
    const valid = '{copies: 3, desk: CITY}';
    Future<Workflow> load({
      String value = valid,
      List<(String, String)> operations = const [],
      void Function()? onDecode,
    }) async {
      final runner = await loadWorkflow(
        project: source(_document(scope, value)),
        modules: [
          _press([scope], onDecode: onDecode),
        ],
        patches: [
          if (operations.isNotEmpty)
            layer(
              [
                for (final (leaf, scalar) in operations)
                  '  - {op: set, path: "$key.$leaf", value: $scalar}',
              ].join('\n'),
            ),
        ],
      );
      return runner.codec.workflow;
    }

    Object? result(Workflow workflow) => path.isEmpty
        ? workflow.extension('press', 'edition')
        : workflow.extension('press', 'edition', path: path);
    Matcher located(String file, String leaf) => throwsA(
      isA<FormatException>().having(
        (e) => e.message,
        'source and leaf',
        allOf(contains(file), contains('edition'), contains(leaf)),
      ),
    );
    group(scope.name, () {
      test(
        'compiles to an immutable typed value at the selected definition',
        () async {
          final workflow = await load();
          final value = result(workflow);
          expect(value, isA<List<String>>());
          expect(value, ['CITY', '3']);
          expect(
            () => (value as List<String>).add('oops'),
            throwsUnsupportedError,
          );
          if (path.isNotEmpty)
            expect(workflow.extension('press', 'edition'), isNull);
        },
      );
      for (final (reason, input, leaf) in [
        ('wrong scalar type', '{copies: "3", desk: CITY}', 'copies'),
        ('unknown child', '{copies: 3, desk: CITY, hidden: true}', 'hidden'),
        ('missing required child', '{copies: 3}', 'desk'),
      ]) {
        test('rejects $reason before decoding', () async {
          var decoded = false;
          await expectLater(
            load(
              value: input,
              onDecode: () {
                decoded = true;
              },
            ),
            located('fiction.yaml', leaf),
          );
          expect(decoded, isFalse);
        });
      }
      test(
        'later set wins and can materialize a declared optional leaf',
        () async {
          final workflow = await load(
            operations: [('copies', '5'), ('copies', '7'), ('extra', '2')],
          );
          expect(result(workflow), ['CITY', '9']);
        },
      );
      for (final (leaf, scalar) in [
        ('desk', 'ARTS'),
        ('copies', '"5"'),
        ('hidden', '1'),
      ]) {
        test('refuses invalid patch of $leaf', () async {
          await expectLater(
            load(operations: [(leaf, scalar)]),
            located('team.yaml', leaf),
          );
        });
      }
    });
  }
}
