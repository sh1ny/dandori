import 'dart:io';
import 'dart:isolate';

import 'support/publishing.dart';
import 'support/review_round.dart';

void main() {
  test(
    'bundle matches shipped bytes and preserves mixed record formats',
    () async {
      final uri = await Isolate.resolvePackageUri(
        Uri.parse('package:dandori/workflows/default.yaml'),
      );
      final bytes = await File.fromUri(uri!).readAsBytes();
      expect(bundledWorkflowBytes, bytes);
      final compiled = await loadWorkflow(
        project: (name: 'default.yaml', bytes: bytes),
      );
      final records = [
        plan(id: otherPlan),
        reviewPlan(),
        work(first, parent: otherPlan),
      ];
      final b = Book(compiled, session: Session(records));
      final before = b.s.snapshot();
      await b.run(['check']);
      expect(b.s.snapshot(), before);
      expect(b.s.store.writes, 0);
      for (final item in records) {
        final text = document(item);
        expect(compiled.codec.encode(compiled.codec.decode(text).item), text);
        expect(encodeMarkdown(decodeMarkdown(text).item), text);
      }
      final id =
          data(
                await b.run([
                  'create',
                  '--kind',
                  'plan',
                  '--person',
                  owner,
                  '--summary',
                  'New plan',
                  '--text-file',
                  '-',
                ], text: body(reviewPlan(status: 'draft'))),
              )['id']
              as String;
      expect(b.s.item(id).fields['format'], 2);
      expect(defaultWorkflow.creationFormatFor('task'), 1);
    },
  );

  test('default enforces independent review, verdict, locks and typed owner consent', () async {
    final s = Session([reviewPlan()]);
    final b = Book(await loadWorkflow(), session: s);
    Future<Result> pass(String agent, String severity, int code) => b.run(
      [
        'pass',
        planId,
        '--person',
        owner,
        '--agent',
        agent,
        '--review',
        'case/42',
        '--revision',
        s.revision(planId),
        '--text-file',
        '-',
      ],
      text: jsonEncode(report(s, findings: [finding(severity: severity)])),
      code: code,
    );
    await pass(author, 'suggestion', 1);
    await pass(reviewer, 'major', 1);
    await pass(reviewer, 'suggestion', 0);
    expect(b.item.sections['Notes'], contains('1.1'));
    expect(b.item.fields['locks'], contains('Risk'));
    final corrupt = change(
      b.item,
      text: {'Risk': risk.replaceFirst('50', '51')},
    );
    await Book(b.runner, session: Session([corrupt])).run(['check'], code: 1);
    final events = history(b.item).map((e) => {...e}).toList();
    events.last.remove('report');
    await Book(
      b.runner,
      session: Session([
        change(b.item, fields: {'history': events}),
      ]),
    ).run(['check'], code: 1);
    s.answer = 'accept $planId';
    s.interactive = false;
    await b.move('accept', code: 1);
    s.interactive = true;
    await b.move('accept', agent: author, code: 1);
    s.answer = 'yes';
    await b.move('accept', code: 1);
    s.answer = 'accept $planId';
    await b.move('accept');
    expect(s.prompts.last, contains('1.1'));
    expect(history(b.item).last['assurance'], 'attested');
  });

  for (final guard in [
    'terminalConfirm',
    'distinctReviewer',
    'locksMatchLatestPass',
    'immediatelyAfterPass',
    'reviewVerdict',
    'structuralValid',
  ]) {
    test('$guard cannot be installed as a negated predicate', () async {
      final yaml =
          chapter.replaceFirst(
            'to: checking}',
            'to: checking, gates: [unsafe]}',
          ) +
          'gates:\n  - id: unsafe\n    checks: [{id: bypass, name: "!$guard"}]\n';
      await expectLater(compileBook(yaml: yaml), throwsA(invalidDefinition));
    });
  }
}
