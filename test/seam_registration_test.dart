import 'support/publishing.dart';

void main() {
  for (final (kind, name, registration) in [
    (
      'check',
      'reviewVerdict',
      (String id) => WorkflowModule(
        id: id,
        checks: {
          'reviewVerdict': ModuleCheck(
            snapshot: (ctx) => Diagnostic(
              location: ctx.id,
              rule: 'desk.hold',
              reason: 'Publication on hold',
              repair: 'Contact the desk',
            ),
          ),
        },
      ),
    ),
    (
      'read step',
      'reviewPacket',
      (String id) => WorkflowModule(
        id: id,
        readSteps: {
          'reviewPacket': ModuleReadStep(
            run: (ctx) =>
                (data: {'id': ctx.id}, plain: null, diagnostics: const []),
          ),
        },
      ),
    ),
    (
      'section shape',
      'openQuestions',
      (String id) => WorkflowModule(
        id: id,
        sectionValidators: {'openQuestions': (ctx) => ctx.body.trim()},
      ),
    ),
  ]) {
    Future<ConfiguredWorkflow> load(String selection) => loadWorkflow(
      project: source('${chapter}modules: [$selection]\n'),
      modules: [registration('desk'), registration('press')],
    );

    test('only selected modules reserve the $kind name $name', () async {
      // The unselected peer and shipped catalog must not reserve this name.
      final book = Book(await load('desk'));
      await book.run(createChapter());
      expect(book.item.fields['status'], 'draft');
    });

    for (final pair in ['desk, press', 'default, desk']) {
      test('$pair cannot both own the $kind name $name', () async {
        await expectLater(
          load(pair),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'collision',
              allOf(contains('modules.duplicate_owner'), contains(name)),
            ),
          ),
        );
      });
    }
  }
}
