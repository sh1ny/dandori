import 'package:dandori/src/modules/default/cycles.dart'
    show cycleConfigOf, stepCycleOf, stepEffectiveRoundLimitOf;

import 'support/planning.dart';

Future<Item> _roundTwoRequestFixture() async {
  final s = Session([
    change(reviewPlan(), text: {'What': 'Keep this line\nDelete this line'}),
  ]);
  await verdict(s);
  await s.write('revise', planId, agent: author);
  await resubmit(s, {'What': 'Inserted line\nKeep this line'});
  await verdict(
    s,
    request: true,
    findings: [finding(at: citation(side: 'new', line: 3))],
  );
  return s.item(planId);
}

Item _mutateHistory(Item item, void Function(List<Fields>) mutate) {
  final events = (jsonDecode(jsonEncode(history(item))) as List).cast<Fields>();
  mutate(events);
  return change(item, fields: {'history': events});
}

void main() {
  test('replay rejects a forged round-2 request citing an unchanged line at major severity', () async {
    final item = await _roundTwoRequestFixture();
    final forged = _mutateHistory(item, (h) {
      (h.last['report'] as Map)['findings'] = [
        finding(at: citation(side: 'new', line: 4)),
      ];
    });
    expect(() => decodeMarkdown(document(forged)), throwsFormatException);
  });

  test(
    'replay rejects a forged round-2 finding citing a non-deleted old line',
    () async {
      final item = await _roundTwoRequestFixture();
      final forged = _mutateHistory(item, (h) {
        (h.last['report'] as Map)['findings'] = [
          finding(at: citation(side: 'old', line: 3)),
        ];
      });
      expect(() => decodeMarkdown(document(forged)), throwsFormatException);
    },
  );

  test('replay rejects a UTF-8 BOM inside a stored snapshot title', () async {
    final item = await _roundTwoRequestFixture();
    final forged = _mutateHistory(item, (h) {
      ((h.last['report'] as Map)['snapshot'] as List)[0]['text'] =
          '\uFEFFParcel tracking';
    });
    expect(() => decodeMarkdown(document(forged)), throwsFormatException);
  });

  test('format 1 rejects an unexpected report field on pass', () {
    final legacy = plan(status: 'passed');
    final forged = _mutateHistory(legacy, (h) {
      h.last['report'] = <String, Object?>{};
    });
    expect(() => decodeMarkdown(document(forged)), throwsFormatException);
  });

  test('submit refused at round limit leaves store.writes unchanged for plan and code cycles', () async {
    final planWorkflow = await loadWorkflow(
      patches: [
        layer('  - {op: set, path: reviewCycles.plan.rounds, value: 1}'),
      ],
    );
    final s = Project(planWorkflow, [proposal()]);
    await resubmit(s);
    await verdict(s);
    await s.write('revise', planId, agent: author);
    final planWritesBefore = s.store.writes;
    refused(
      await s.write('submit', planId, agent: author, code: 1),
      'review.round_limit',
    );
    expect(s.store.writes, planWritesBefore);

    final c = await Scene.open(
      patches: [
        layer(
          '''
  - {op: set, path: reviewCycles.code.rounds, value: 1}
  - {op: remove, path: "transitions[id=story-v2-request-code].edges[id=to-handoff]"}
  - {op: remove, path: "transitions[id=story-v2-request-code].edges[id=to-decision]"}''',
        ),
      ],
    );
    await c.submit();
    await c.verdict(request: true, findings: [issue()]);
    expect(c.status, 'fixing');
    final codeWritesBefore = c.s.store.writes;
    refused(await c.submit(code: 1), 'code_review.round_limit');
    expect(c.s.store.writes, codeWritesBefore);
  });

  test('bootstrapped review withdrawn before verdict stays unpinned on legacyRounds', () async {
    final workflow = await loadWorkflow(
      patches: [
        layer('''
  - {op: set, path: reviewCycles.plan.rounds, value: 5}
  - {op: set, path: reviewCycles.plan.legacyRounds, value: 1}'''),
      ],
    );
    final s = Project(workflow, [reviewPlan()]);
    await s.write('withdraw', planId, agent: author);
    await resubmit(s);
    expect(history(s.item(planId)).last, isNot(contains('cyclePolicy')));
    await verdict(s);
    await s.write('revise', planId, agent: author);
    final writesBefore = s.store.writes;
    refused(
      await s.write('submit', planId, agent: author, code: 1),
      'review.round_limit',
    );
    expect(s.store.writes, writesBefore);
  });

  test('replay rejects unknown keys alongside optional cyclePolicy', () async {
    final s = Project(await loadWorkflow(), [proposal()]);
    await resubmit(s);
    final forged = _mutateHistory(s.item(planId), (h) {
      h.last['bogus'] = 1;
    });
    final invalid = Project(s.runner, [forged]);
    refused(await invalid.run(['check'], code: 1), 'evidence.fields');
    expect(invalid.store.writes, 0);
  });

  test(
    'reviewCycleSubmit requires exactly one optional structuredJson field',
    () async {
      final base = chapter.replaceFirst(
        'status: checking}',
        'status: checking, cycle: editorial}',
      );
      final withCycle =
          '${base}reviewCycles:\n  editorial: {rounds: 2, legacyRounds: 2}\n'
          'evidenceFields:\n'
          '  - {id: firstPin, kind: structuredJson}\n'
          '  - {id: secondPin, kind: structuredJson}\n';
      final noOptional = withCycle.replaceFirst(
        '    actor: author\n    edges:',
        '    actor: author\n    guards:\n      - {id: cycle-submit, name: reviewCycleSubmit}\n    edges:',
      );
      await expectLater(
        compileBook(yaml: noOptional),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('optional structuredJson'),
          ),
        ),
      );
      final twoOptional = withCycle.replaceFirst(
        '    actor: author\n    edges:',
        '    actor: author\n    optionalFields: [firstPin, secondPin]\n    guards:\n      - {id: cycle-submit, name: reviewCycleSubmit}\n    edges:',
      );
      await expectLater(
        compileBook(yaml: twoOptional),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('multiple optional structuredJson'),
          ),
        ),
      );
      final oneOptional = withCycle.replaceFirst(
        '    actor: author\n    edges:',
        '    actor: author\n    optionalFields: [firstPin]\n    guards:\n      - {id: cycle-submit, name: reviewCycleSubmit}\n    edges:',
      );
      await compileBook(yaml: oneOptional);
    },
  );

  test(
    'optionalFields rejects unknown fields and overlaps with requiredFields',
    () async {
      final unknownOptional =
          '${chapter}evidenceFields:\n  - {id: notePin, kind: structuredJson}\n'
              .replaceFirst(
                '    actor: author\n    edges:',
                '    actor: author\n    optionalFields: [missingField]\n    edges:',
              );
      await expectLater(
        compileBook(yaml: unknownOptional),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('unknown optionalField'),
          ),
        ),
      );
      final overlapOptional =
          '${chapter}evidenceFields:\n  - {id: notePin, kind: structuredJson}\n'
              .replaceFirst(
                '    actor: author\n    edges:',
                '    actor: author\n    requiredFields: [notePin]\n    optionalFields: [notePin]\n    edges:',
              );
      await expectLater(
        compileBook(yaml: overlapOptional),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('both requiredFields and optionalFields'),
          ),
        ),
      );
    },
  );

  test('camelCase evidenceField IDs are accepted while invalid IDs fail', () async {
    final validCamel =
        '${chapter}evidenceFields:\n  - {id: customPolicyPin, kind: structuredJson}\n';
    final compiled = await compileBook(yaml: validCamel);
    expect(compiled.codec.workflow.evidenceFields, contains('customPolicyPin'));

    for (final badId in ['CustomPolicy', 'custom_policy', '1policy']) {
      final invalid =
          '${chapter}evidenceFields:\n  - {id: $badId, kind: structuredJson}\n';
      await expectLater(compileBook(yaml: invalid), throwsFormatException);
    }
  });

  test(
    'patcher materializes only the four cycle-related optional scalar leaves',
    () async {
      final yaml = '${chapter}reviewCycles:\n  editorial: {legacyRounds: 2}\n';
      final patched = await compileBook(
        yaml: yaml,
        patches: [
          layer('''
  - {op: set, path: "steps[id=checking].cycle", value: editorial}
  - {op: set, path: "steps[id=checking].roundLimit", value: 4}
  - {op: set, path: reviewCycles.editorial.rounds, value: 5}
  - {op: set, path: reviewCycles.editorial.legacyRounds, value: 3}'''),
        ],
      );
      expect(stepCycleOf(patched.codec.workflow, 'checking'), 'editorial');
      expect(stepEffectiveRoundLimitOf(patched.codec.workflow, 'checking'), 4);
      expect(cycleConfigOf(patched.codec.workflow, 'editorial')!.rounds, 5);
      expect(
        cycleConfigOf(patched.codec.workflow, 'editorial')!.legacyRounds,
        3,
      );

      await expectLater(
        compileBook(
          yaml: yaml,
          patches: [
            layer(
              '  - {op: set, path: "steps[id=checking].role", value: active}',
            ),
          ],
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'code replay rejects request-code routed to fixing at the round limit',
    () async {
      final c = await Scene.open(
        patches: [
          layer('  - {op: set, path: reviewCycles.code.rounds, value: 1}'),
        ],
      );
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      expect(c.status, 'handoff');

      final copy = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
      copy.last['to'] = 'fixing';
      final forged = Project(c.s.runner, [
        for (final r in c.s.store.rows)
          if (idOf(r.item) == c.id)
            change(r.item, fields: {'status': 'fixing', 'history': copy})
          else
            r.item,
      ]);
      refused(
        await forged.run(['check'], code: 1),
        'code_review.release_route',
      );
      expect(forged.store.writes, 0);
    },
  );

  test(
    'code replay rejects request-code routed to handoff before the round limit',
    () async {
      final c = await Scene.open(
        patches: [
          layer('  - {op: set, path: reviewCycles.code.rounds, value: 2}'),
        ],
      );
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      expect(c.status, 'fixing');

      final copy = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
      copy.last['to'] = 'handoff';
      final forged = Project(c.s.runner, [
        for (final r in c.s.store.rows)
          if (idOf(r.item) == c.id)
            change(r.item, fields: {'status': 'handoff', 'history': copy})
          else
            r.item,
      ]);
      refused(
        await forged.run(['check'], code: 1),
        'code_review.release_route',
      );
      expect(forged.store.writes, 0);
    },
  );

  test(
    'code replay rejects revise-code routed to fixing after the final pass',
    () async {
      final c = await Scene.open(
        patches: [
          layer('  - {op: set, path: reviewCycles.code.rounds, value: 1}'),
        ],
      );
      await c.submit();
      await c.verdict();
      await c.withdraw(passed: true);
      expect(c.status, 'handoff');

      final copy = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
      copy.last['to'] = 'fixing';
      final forged = Project(c.s.runner, [
        for (final r in c.s.store.rows)
          if (idOf(r.item) == c.id)
            change(r.item, fields: {'status': 'fixing', 'history': copy})
          else
            r.item,
      ]);
      refused(
        await forged.run(['check'], code: 1),
        'code_review.release_route',
      );
      expect(forged.store.writes, 0);
    },
  );

  test(
    'code replay rejects submit-code with batchRound above pinned roundLimit',
    () async {
      final c = await Scene.open(
        patches: [
          layer(
            '''
  - {op: set, path: reviewCycles.code.rounds, value: 2}
  - {op: remove, path: "transitions[id=story-v2-request-code].edges[id=to-handoff]"}
  - {op: remove, path: "transitions[id=story-v2-request-code].edges[id=to-decision]"}''',
          ),
        ],
      );
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      await c.submit();

      final copy = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
      final firstSubmit = copy.firstWhere((e) => e['action'] == 'submit-code');
      ((firstSubmit['report'] as Fields)['policy'] as Fields)['roundLimit'] = 1;
      final forged = Project(c.s.runner, [
        for (final r in c.s.store.rows)
          if (idOf(r.item) == c.id)
            change(r.item, fields: {'history': copy})
          else
            r.item,
      ]);
      refused(await forged.run(['check'], code: 1), 'code_review.round_limit');
      expect(forged.store.writes, 0);
    },
  );

  test('code replay rejects unpinned submit-code with batchRound above legacyRounds', () async {
    final patches = [
      layer(
        '''
  - {op: set, path: reviewCycles.code.rounds, value: 4}
  - {op: set, path: reviewCycles.code.legacyRounds, value: 1}
  - {op: remove, path: "transitions[id=story-v2-request-code].edges[id=to-handoff]"}
  - {op: remove, path: "transitions[id=story-v2-request-code].edges[id=to-decision]"}''',
      ),
    ];
    final c = await Scene.open(patches: patches);
    await c.submit();
    await c.verdict(request: true, findings: [issue()]);
    await c.submit();

    for (final removePolicy in [false, true]) {
      final copy = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
      final firstSubmit = copy.firstWhere((e) => e['action'] == 'submit-code');
      final report = firstSubmit['report'] as Fields;
      if (removePolicy) {
        report.remove('policy');
      } else {
        (report['policy'] as Fields).remove('roundLimit');
      }
      final forged = Project(c.s.runner, [
        for (final r in c.s.store.rows)
          if (idOf(r.item) == c.id)
            change(r.item, fields: {'history': copy})
          else
            r.item,
      ]);
      refused(await forged.run(['check'], code: 1), 'code_review.round_limit');
      expect(forged.store.writes, 0);
    }
  });
}
