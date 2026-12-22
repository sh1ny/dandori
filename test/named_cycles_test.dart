import 'package:dandori/src/modules/default/cycles.dart'
    show stepEffectiveRoundLimitOf;

import 'support/planning.dart';

Object? _pin(Fields event) => (event['cyclePolicy'] as Fields?)?['roundLimit'];

Future<int?> _editorial(String settings, String binding) async {
  final yaml = chapter.replaceFirst(
    'status: checking}',
    'status: checking, $binding}',
  );
  final book = await compileBook(
    yaml: '${yaml}reviewCycles:\n  editorial: $settings\n',
  );
  return stepEffectiveRoundLimitOf(book.codec.workflow, 'checking');
}

void main() {
  for (final id in ['story-review', 'plan-v3-review']) {
    test('$id requires a cycle binding', () async {
      final workflow = parseWorkflowYaml((
        name: 'default.yaml',
        bytes: bundledWorkflowBytes,
      ));
      final step = rows(workflow, 'steps').singleWhere((s) => s['id'] == id);
      Future<ConfiguredWorkflow> load() => loadWorkflow(
        patches: [
          layer('''
  - {op: remove, path: "steps[id=$id]"}
  - {op: append, path: steps, value: ${jsonEncode(step)}}'''),
        ],
      );
      await load();
      expect(step.remove('cycle'), isNotNull);
      await expectLater(load(), throwsFormatException);
    });
  }

  test('each cycle defaults to three without a step override', () async {
    final s = Project(await loadWorkflow(), [proposal()]);
    await resubmit(s);
    expect(_pin(history(s.item(planId)).last), 3);
    final c = await Scene.open();
    await c.submit();
    expect((c.submission['policy'] as Fields)['roundLimit'], 3);
  });

  test('step limits win above and below independent cycle limits', () async {
    final patch = layer('''
  - {op: set, path: reviewCycles.plan.rounds, value: 1}
  - {op: set, path: reviewCycles.code.rounds, value: 4}
  - {op: set, path: "steps[id=plan-v3-review].roundLimit", value: 2}
  - {op: set, path: "steps[id=story-review].roundLimit", value: 1}''');
    final s = Project(await loadWorkflow(patches: [patch]), [proposal()]);
    await resubmit(s);
    await verdict(s, request: true, findings: [finding()]);
    await resubmit(s);
    await verdict(s, decisions: [decision('1.1', 'resolved')]);
    await s.write('revise', planId, agent: author);
    refused(
      await s.write('submit', planId, agent: author, code: 1),
      'review.round_limit',
    );
    final c = await Scene.open(patches: [patch]);
    await c.submit();
    await c.verdict(request: true, findings: [issue()]);
    expect(c.status, 'handoff');
    final change = await proposalScene(patches: [patch]);
    expect(_pin(change.events.last), 1);
  });

  test('a code-only patch leaves the plan budget unchanged', () async {
    final patch = layer(
      '  - {op: set, path: reviewCycles.code.rounds, value: 5}',
    );
    final s = Project(await loadWorkflow(patches: [patch]), [proposal()]);
    await resubmit(s);
    expect(_pin(history(s.item(planId)).last), 3);
    final c = await Scene.open(patches: [patch]);
    await c.submit();
    expect((c.submission['policy'] as Fields)['roundLimit'], 5);
  });

  test('a plan-only patch leaves the code budget unchanged', () async {
    final patch = layer(
      '  - {op: set, path: reviewCycles.plan.rounds, value: 2}',
    );
    final s = Project(await loadWorkflow(patches: [patch]), [proposal()]);
    await resubmit(s);
    expect(_pin(history(s.item(planId)).last), 2);
    final c = await Scene.open(patches: [patch]);
    await c.submit();
    expect((c.submission['policy'] as Fields)['roundLimit'], 3);
  });

  test('a custom cycle needs neither a packet reader nor a roster', () async {
    const settings = '{rounds: 7, legacyRounds: 2}';
    expect(await _editorial(settings, 'cycle: editorial'), 7);
    expect(
      await _editorial('{legacyRounds: 2}', 'cycle: editorial, roundLimit: 4'),
      4,
    );
    await expectLater(
      _editorial(settings, 'cycle: unknown, roundLimit: 1'),
      throwsFormatException,
    );
    for (final bad in [
      '{legacyRounds: 2}',
      '{rounds: 7}',
      '{rounds: 7, legacyRounds: 0}',
      '{rounds: 7, legacyRounds: 2, limit: 1}',
      '7',
    ]) {
      await expectLater(
        _editorial(bad, 'cycle: editorial'),
        throwsFormatException,
      );
    }
  });

  test('overrides require a cycle and a positive integer', () async {
    Future<ConfiguredWorkflow> override(
      String step,
      String value,
    ) => loadWorkflow(
      patches: [
        layer(
          '  - {op: set, path: "steps[id=$step].roundLimit", value: $value}',
        ),
      ],
    );
    final valid = await override('plan-v3-review', '4');
    expect(
      stepEffectiveRoundLimitOf(valid.codec.workflow, 'plan-v3-review'),
      4,
    );
    await expectLater(override('plan-v3-draft', '4'), throwsFormatException);
    for (final bad in ['0', '-1', 'true', '"2"', 'null']) {
      await expectLater(override('plan-v3-review', bad), throwsFormatException);
    }
  });

  test('later sets win but an unknown leaf is not created', () async {
    final book = await loadWorkflow(
      patches: [
        layer('''
  - {op: set, path: "steps[id=story-review].roundLimit", value: 1}
  - {op: set, path: "steps[id=story-review].roundLimit", value: 6}'''),
      ],
    );
    expect(stepEffectiveRoundLimitOf(book.codec.workflow, 'story-review'), 6);
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "steps[id=story-review].roundLimt", value: 2}',
          ),
        ],
      ),
      throwsFormatException,
    );
  });

  for (final cycle in ['plan', 'code']) {
    test('$cycle rounds must be positive integers', () async {
      Future<ConfiguredWorkflow> load(String value) => loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: reviewCycles.$cycle.rounds, value: $value}',
          ),
        ],
      );
      await load('2');
      for (final bad in ['0', '-1', 'true', '"2"', 'null']) {
        await expectLater(load(bad), throwsFormatException);
      }
    });
  }
}
