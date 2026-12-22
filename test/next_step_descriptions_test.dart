import 'support/seam_press.dart';

void main() {
  group('next-step evaluation', () {
    test(
      'the shipped prime description does not repeat the live check',
      () async {
        var calls = 0;
        final counter = WorkflowModule(
          id: 'counter',
          checks: {
            'countCandidate': ModuleCheck(
              snapshot: (_) {
                calls++;
                return null;
              },
            ),
          },
        );
        final yaml = chapter.replaceFirst(
          'to: checking}',
          'to: checking, gates: [ready]}',
        );
        final book = Book(
          await loadWorkflow(
            project: source('''${yaml}modules: [cycles, default, counter]
gates:
  - id: ready
    checks: [{id: probe, name: countCandidate}]
'''),
            modules: [counter],
          ),
        );
        await book.run(createChapter());
        calls = 0;
        final prime = data(await book.run(['prime', '--person', owner]));
        expect(rows(prime, 'agent').single['id'], book.id);
        expect(calls, 1);
      },
    );
  });

  test(
    'the shipped waiting description does not repeat the parent gate',
    () async {
      var calls = 0;
      final counter = WorkflowModule(
        id: 'counter',
        checks: {
          'countParent': ModuleCheck(
            snapshot: (_) {
              calls++;
              return null;
            },
          ),
        },
      );
      final yaml = newsroom
          .replaceFirst(
            'modules: [press]\ndesk: CITY',
            'modules: [cycles, default, counter]',
          )
          .replaceFirst(RegExp('readCommands:[^]*?kinds:'), 'kinds:')
          .replaceFirst(
            RegExp('        readSteps:[^]*?        sections:'),
            '        sections:',
          )
          .replaceAll('shape: deskCode', 'shape: prose')
          .replaceFirst(
            '    guards: [{id: matching, name: reviewVerdict}]\n',
            '',
          )
          .replaceFirst('to: printed}', 'to: printed, gates: [ready]}');
      final s = Project(
        await loadPress(
          yaml: '''${yaml}gates:
  - id: ready
    checks: [{id: probe, name: countParent}]
''',
          catalog: [counter],
        ),
      );
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      await s.write('take', a, agent: author);
      await s.write('file', a, agent: author);
      calls = 0;
      final next = data(await s.run(['next']));
      expect(rows(next, 'parents').single['id'], e);
      expect(calls, 1);
    },
  );
}
