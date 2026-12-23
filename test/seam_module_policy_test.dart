import 'support/editorial.dart' show EditorialHost, grants;
import 'support/planning.dart';
import 'support/skill_pack.dart' show entry, bookFiles;

void main() {
  final missing = throwsA(
    isA<FormatException>().having(
      (e) => e.message,
      'owning dependency',
      allOf(
        contains('modules.missing_dependency'),
        contains('default'),
        contains('cycles'),
        contains('fiction.yaml'),
      ),
    ),
  );
  for (final check in [
    'reviewVerdict',
    'codeReviewVerdict',
    'codeReviewSubmit',
  ]) {
    test('$check needs cycles even if no cycle field was provided', () async {
      final yaml = chapter.replaceFirst(
        '    command: return',
        '    command: return\n    requiredFields: [payload]\n    guards: [{id: record, name: $check}]',
      );
      final host = EditorialHost();
      await expectLater(
        loadWorkflow(
          project: source('''${yaml}modules: [default]
evidenceFields:
  - {id: payload, kind: structuredJson, cliOption: text-file, placeholder: FILE}
providers:
  - {id: editorial}
'''),
          plugins: grants,
          host: host,
        ),
        missing,
      );
      expect(host.launches, isEmpty);
    });
  }
  test(
    'review policy activates its own input without a verdict guard',
    () async {
      final yaml = chapter.replaceFirst(
        'status: checking}',
        'status: checking, selection: default, release: writing}',
      );
      final doc =
          '''${yaml}modules: [default]
skills:
  - ${entry('crossing', '1.0.0', 'A')}
reviewers:
  - id: copy
    skill: crossing
    attachments: [{id: attach, step: checking, when: always}]
''';
      await expectLater(
        loadWorkflow(project: source(doc), resources: [bookFiles().first]),
        missing,
      );
    },
  );
  test('questions and standalone cycles remain independent through a write and replay', () async {
    for (final selection in [
      'default',
      'cycles',
      'default, cycles',
      'cycles, default',
      '',
    ]) {
      final questions = selection != 'cycles';
      final cycles = selection != 'default';
      var yaml = chapter;
      if (questions)
        yaml = yaml.replaceFirst('shape: prose', 'shape: openQuestions');
      if (cycles)
        yaml =
            yaml.replaceFirst(
              'status: checking}',
              'status: checking, cycle: copy}',
            ) +
            'reviewCycles:\n  copy: {rounds: 4, legacyRounds: 2}\n';
      if (selection.isNotEmpty) yaml += 'modules: [$selection]\n';
      final book = Book(await compileBook(yaml: yaml));
      await book.run(
        createChapter(),
        text: questions
            ? chapterBody.replaceFirst(
                'Leave town.',
                '- [nonblocking] Which desk?',
              )
            : chapterBody,
      );
      await book.move('submit', agent: author);
      expect(book.item.fields['status'], 'checking');
      await book.run(['check']);
    }
  });
  test('both shipped orders and omission produce identical history and seals', () async {
    final prefixes = <String>[];
    for (final selection in ['', 'default, cycles', 'cycles, default']) {
      final runner = await loadWorkflow(
        project: selection.isEmpty
            ? null
            : source(
                '${utf8.decode(bundledWorkflowBytes).trimRight()}\nmodules: [$selection]\n',
                'default.yaml',
              ),
      );
      final s = Project(runner, [proposal()]);
      await resubmit(s);
      expect(history(s.item(planId)).last['cyclePolicy'], {'roundLimit': 3});
      await verdict(s);
      await s.run(['check']);
      expect(s.item(planId).fields['status'], 'passed');
      prefixes.add(runner.codec.encode(s.item(planId)));
    }
    expect(prefixes.toSet(), hasLength(1));
  });
}
