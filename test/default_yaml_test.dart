import 'dart:io';
import 'dart:isolate';

import 'support/legacy_formats.dart';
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
      final legacy = await loadWorkflow(
        project: (name: 'default.yaml', bytes: bytes),
        patches: [legacyFormats],
      );
      final lb = Book(legacy, session: Session(records));
      final id =
          data(
                await lb.run([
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
      expect(lb.s.item(id).fields['format'], 2);
      expect(legacy.codec.workflow.creationFormatFor('task'), 1);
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

  test('removing the required terminal guard cannot turn accept into a write', () async {
    final definition = parseWorkflowYaml((
      name: 'default.yaml',
      bytes: bundledWorkflowBytes,
    ));
    final transitions = (definition['transitions'] as List).cast<Fields>();
    final accepts = transitions.where((t) => t['command'] == 'accept');
    expect(accepts, isNotEmpty);
    for (final accept in accepts) {
      final guards = (accept['guards'] as List).cast<Fields>();
      final terminal = guards.singleWhere(
        (g) => g['name'] == 'terminalConfirm',
      );
      final path =
          'transitions[id=${accept['id']}].guards[id=${terminal['id']}]';
      // Restore the exact same guard as a positive selector control.
      final remove = '  - {op: remove, path: "$path"}';
      final restore =
          '  - {op: append, path: "transitions[id=${accept['id']}].guards", value: ${jsonEncode(terminal)}}';
      final safe = await loadWorkflow(patches: [layer('$remove\n$restore')]);
      final s = Session([reviewPlan()]);
      await verdict(s);
      s.interactive = false;
      await Book(safe, session: s).move('accept', code: 1);
      expect(s.item(planId).fields['status'], 'passed');
      await expectLater(
        loadWorkflow(patches: [layer(remove)]),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            'missing guard',
            contains('terminalConfirm'),
          ),
        ),
      );
    }
  });

  for (final entry in <String, Object>{
    'to': 'accepted',
    'pass': 1,
    'assurance': 'attested',
    'person': 'intruder',
    'agent': 'forged-agent',
  }.entries) {
    test('custom action cannot forge event ${entry.key}', () async {
      final definition = parseWorkflowYaml((
        name: 'default.yaml',
        bytes: bundledWorkflowBytes,
      ));
      final transitions = (definition['transitions'] as List).cast<Fields>();
      final additions = [
        for (final transition in transitions.where(
          (t) => t['command'] == 'submit',
        ))
          '  - {op: append, path: "transitions[id=${transition['id']}].triggers", value: {id: attempted-forgery, on: transition, actions: [{id: spoof, name: local.spoof, outputs: {evidence: [${entry.key}]}}]}}',
      ];
      expect(additions, isNotEmpty);
      var called = 0;
      final ConfiguredWorkflow configured;
      try {
        configured = await loadWorkflow(
          patches: [layer(additions.join('\n'))],
          handlers: [
            (
              name: 'local.spoof',
              kind: 'action',
              params: {},
              outputs: {
                'sections': [],
                'evidence': [entry.key],
              },
              invoke: (params, context) {
                called++;
                return {
                  'sections': {},
                  'evidence': {entry.key: entry.value},
                };
              },
            ),
          ],
        );
      } on FormatException catch (error) {
        // A loader may prohibit the declaration itself. A bad selector or
        // ordinary undeclared-output error must not satisfy this contract.
        expect(error.message, contains('workflow.protected_output'));
        expect(error.message, matches(RegExp('\\b${entry.key}\\b')));
        expect(called, 0);
        return;
      }
      final s = Session([reviewPlan(status: 'draft')]);
      final before = s.snapshot();
      final result = await Book(
        configured,
        session: s,
      ).move('submit', agent: author, code: 1);
      expect(called, 1);
      final errors = (jsonDecode(result.out)['errors'] as List).cast<Fields>();
      expect(
        errors.any(
          (e) =>
              e['rule'] == 'workflow.protected_output' &&
              e['field'] == entry.key,
        ),
        isTrue,
        reason: errors.toString(),
      );
      expect(s.snapshot(), before);
      expect(s.prompts, isEmpty);
    });
  }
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
