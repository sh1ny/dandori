import 'support/editorial.dart' show EditorialHost, grants, toolPath;
import 'support/seam_internal.dart';
import 'support/seam_press.dart';

const _base = '${chapter}modules: [consumer]\n';
const _guard =
    '  - {op: append, path: "transitions[id=submit-chapter].guards", value: {id: required, name: verifyCopy}}';
const _remove =
    '  - {op: remove, path: "transitions[id=submit-chapter].guards[id=required]"}';
final _bound = _base.replaceFirst(
  '    command: submit',
  '    command: submit\n    guards: [{id: required, name: verifyCopy}]',
);
WorkflowModule _consumer({
  List<String> needs = const ['source'],
  List<String> always = const [],
  void Function()? validate,
}) => WorkflowModule(
  id: 'consumer',
  depends: always,
  checks: {'verifyCopy': ModuleCheck(depends: needs, snapshot: (_) => null)},
  readSteps: {
    'inspectCopy': ModuleReadStep(
      depends: needs,
      run: (_) => (data: {'okCopy': true}, plain: null, diagnostics: []),
    ),
  },
  fragments: [
    ModuleFragment(
      scope: ModuleScope.step,
      key: 'copyRef',
      depends: needs,
      decode: (n) => n.value,
      validate: (w, p, v) {
        validate?.call();
        return null;
      },
    ),
  ],
);
final _missing = throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'missing owner',
    allOf(
      contains('modules.missing_dependency'),
      contains('consumer'),
      contains('source'),
      contains('fiction.yaml'),
    ),
  ),
);
void main() {
  final gate =
      '${_base.replaceFirst('to: checking}', 'to: checking, gates: [quality]}')}gates:\n  - id: quality\n    checks: [{id: test, name: verifyCopy}]\n';
  final read =
      '${_base.replaceFirst('initial: writing', 'initial: writing\n        readSteps: [{id: inspection, step: inspectCopy, steps: [writing]}]')}roles: [editor]\nreadCommands:\n  - {id: inspect, command: inspect, step: inspectCopy, actorRole: editor}\n';
  final supplied = _base.replaceFirst(
    'status: draft}',
    'status: draft, copyRef: checking}',
  );
  for (final (name, yaml) in [
    ('guard', _bound),
    ('gate', gate),
    ('read', read),
    ('fragment', supplied),
  ]) {
    for (final phase in ['sync', 'setup', 'live'])
      test('$name requires an owner before $phase binding completes', () async {
        var calls = 0;
        final modules = [
          _consumer(validate: () => calls++),
          const WorkflowModule(id: 'source'),
        ];
        final doc = composeEffectiveWorkflow(
          project: source(yaml),
          modules: modules,
        ).document;
        final host = EditorialHost();
        switch (phase) {
          case 'sync':
            expect(() => compileWorkflowNode(doc, modules: modules), _missing);
          case 'setup':
            expect(
              () => compileWorkflowNodeForSetup(doc, modules: modules),
              _missing,
            );
          case 'live':
            await expectLater(
              loadWorkflow(
                project: source('${yaml}providers:\n  - {id: editorial}\n'),
                modules: modules,
                plugins: grants,
                host: host,
              ),
              _missing,
            );
        }
        expect(host.launches, isEmpty);
        expect(calls, 0);
      });
    test('$name works with the owner selected later', () async {
      var calls = 0;
      final runner = await loadWorkflow(
        project: source(yaml.replaceFirst('[consumer]', '[consumer, source]')),
        modules: [
          const WorkflowModule(id: 'source'),
          _consumer(validate: () => calls++),
        ],
      );
      final book = Book(runner);
      await book.run(createChapter());
      if (name == 'read')
        expect(data(await book.run(['inspect', book.id]))['okCopy'], true);
      await book.move('submit');
      expect(book.item.fields['status'], 'checking');
      expect(calls, name == 'fragment' ? 1 : 0);
    });
  }
  for (final invalid in [
    ['consumer'],
    ['source', 'source'],
    ['bad_id'],
    [''],
  ]) {
    for (final unconditional in [true, false])
      test(
        'invalid requirement $invalid on ${unconditional ? 'module' : 'registration'}',
        () async {
          final modules = [
            _consumer(
              needs: unconditional ? [] : invalid,
              always: unconditional ? invalid : [],
            ),
            const WorkflowModule(id: 'source'),
          ];
          await expectLater(
            loadWorkflow(
              project: source(
                _bound.replaceFirst('[consumer]', '[consumer, source]'),
              ),
              modules: modules,
            ),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'consumer',
                contains('consumer'),
              ),
            ),
          );
        },
      );
  }
  test(
    'unconditional requirements precede patch application even without uses',
    () {
      expect(
        () => composeEffectiveWorkflow(
          project: source(_base),
          modules: [
            _consumer(always: ['source']),
          ],
          patches: [layer('  - {op: remove, path: "steps[id=missing]"}')],
        ),
        _missing,
      );
    },
  );
  test('a patch adding the first guard activates its dependency', () async {
    final host = EditorialHost();
    await expectLater(
      loadWorkflow(
        project: source('${_base}providers:\n  - {id: editorial}\n'),
        modules: [_consumer()],
        patches: [layer(_guard)],
        plugins: grants,
        host: host,
      ),
      _missing,
    );
    expect(host.launches, isEmpty);
  });
  for (final (name, yaml, patches) in [
    ('unused', _base, <WorkflowSource>[]),
    ('removed', _bound, [layer(_remove)]),
    ('temporary', _base, [layer(_guard), layer(_remove, 'last.yaml')]),
  ]) {
    test(
      '$name requirement does not run or discover a provider twice',
      () async {
        final host = EditorialHost();
        final runner = await loadWorkflow(
          project: source('${yaml}providers:\n  - {id: editorial}\n'),
          modules: [_consumer()],
          patches: patches,
          plugins: grants,
          host: host,
        );
        final book = Book(runner);
        await book.run(createChapter());
        await book.move('submit');
        await book.run(['check']);
        expect(host.launches, [toolPath]);
        expect(host.calls.single['method'], 'describe');
      },
    );
  }
  test(
    'mutual requirements do not reorder the selected registrations',
    () async {
      WorkflowModule peer(String id, String other) => WorkflowModule(
        id: id,
        depends: [other],
        primeRules: [
          ModuleRule(
            id: 'read_$id',
            after: 'follow_skill_and_checks',
            text: 'Consult desk.',
            applies: (_) => true,
          ),
        ],
      );
      for (final selection in [
        ['east', 'west'],
        ['west', 'east'],
      ]) {
        final runner = await loadWorkflow(
          project: source('${chapter}modules: [${selection.join(', ')}]\n'),
          modules: [peer('west', 'east'), peer('east', 'west')],
        );
        final info = data(await Project(runner).run(['prime']));
        expect(
          info['rules'],
          containsAllInOrder(selection.map((id) => 'read_$id').toList()),
        );
      }
    },
  );
}
