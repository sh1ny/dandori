@Tags(['pending'])
library;

import 'support/planning.dart';

void main() {
  test(
    'low pass publishes the ordered task set once without owner action',
    () async {
      const scopes = ['Scan pallet.', 'Print label.', 'Check receipt.'];
      final c = await proposalScene(
        input: brief(bullets: [for (final v in scopes) 'simple | $v']),
      );
      final s = c.s;
      refused(
        await releaseWork(c, agent: author, code: 1),
        'evidence.self_review',
      );
      refused(
        await releaseWork(
          c,
          findings: [finding(at: citation(unit: 'Acceptance', line: 1))],
          code: 1,
        ),
        'review.verdict_mismatch',
      );
      await releaseWork(c, preview: true);
      expect(children(c), isEmpty);
      await releaseWork(c);
      expect(c.status, 'open');
      expect(s.prompts, isEmpty);
      expect(c.events.map((e) => e['action']), ['create', 'submit', 'pass']);
      expect(children(c), hasLength(3));
      final ids = children(c).map(idOf).toSet();
      expect(ids, hasLength(3));
      for (final child in children(c)) {
        expect(child.fields['kind'], 'task');
        expect(child.fields['complexity'], 'simple');
        expect(child.sections['Triage'], checklist());
        expect(
          child.sections['Acceptance'],
          c.s.item(c.id).sections['Acceptance'],
        );
        expect(
          child.fields['design'],
          containsAll([for (final key in light) '${c.id}#$key']),
        );
        expect(jsonEncode(c.events.last), contains(idOf(child)));
        for (final key in ['Work', 'Acceptance']) {
          refused(
            await s.write(
              'replace',
              idOf(child),
              agent: author,
              args: ['--section', key],
              text: '- Changed.',
              code: 1,
            ),
            'states.edit',
          );
        }
      }
      problem(
        await rejectCreate(s, taskBody(), parent: c.id),
        'generated tasks',
      );
      for (final id in [storyId, epicId]) {
        refused(
          await rejectCreate(s, work(id), parent: c.id),
          'graph.parent_kind',
        );
      }
      refused(
        await rejectCreate(
          s,
          taskBody(),
          parent: planId,
          extra: ['--design', '${c.id}#context'],
        ),
        'graph.foreign_design_ref',
      );
      refused(
        await rejectCreate(
          s,
          taskBody(),
          parent: planId,
          extra: ['--depends', ids.first],
        ),
        'graph.foreign_dependency',
      );
      final ordinary = await s.task(planId);
      await s.write(
        'replace',
        ordinary,
        agent: author,
        args: ['--section', 'Work'],
        text: 'Ordinary edit.',
      );
      expect(children(c).map((child) => child.sections['Work']), scopes);
      await reopen(c);
      await s.invalidHistory(
        c.id,
        (events) => events.removeWhere((e) => e['action'] == 'pass'),
      );
    },
  );
  for (final input in [
    brief(bullets: ['involved | Print.']),
    brief(hit: 'components'),
    brief(hit: 'state', answer: 'unsure'),
  ]) {
    test(
      'owner releases ${input.sections['Work']} ${input.sections['Design']!.contains('unsure')
          ? 'unsure'
          : input.sections['Design']!.contains('yes')
          ? 'hit'
          : 'rating'}',
      () async {
        final c = await proposalScene(input: input);
        final s = c.s;
        await releaseWork(c);
        expect(c.status, 'passed');
        expect(children(c), isEmpty);
        await reopen(c);
        refused(
          await s.write('accept', c.id, agent: author, code: 1),
          'states.actor',
        );
        refused(
          await s.write('accept', c.id, person: 'pat', code: 1),
          'states.actor',
        );
        refused(
          await s.write('accept', c.id, rev: '0' * 64, code: 1),
          'store.stale_revision',
        );
        s.answer = 'accept ${c.id}';
        await releaseWork(c, accept: true);
        expect(s.prompts.single, contains('medium'));
        expect(children(c), hasLength(1));
        expect(c.events.last['channel'], 'terminal');
        expect(c.status, 'open');
        await reopen(c);
      },
    );
  }
  test('a patched minimum changes release and records its source', () async {
    final patch = layer(
      '  - {op: set, path: "kinds[id=change].formats[id=change-v1].acceptanceMinimum", value: high}',
      'policy.yaml',
    );
    final c = await proposalScene(
      input: brief(hit: 'components'),
      patches: [patch],
    );
    await releaseWork(c);
    expect(c.status, 'open');
    expect(c.s.prompts, isEmpty);
    expect(children(c), hasLength(1));
    expect(jsonEncode(c.events), contains('policy.yaml'));
    await reopen(c, patches: [patch]);
  });
  test('blocking question and rejected owner answer release nothing', () async {
    final q = await proposalScene(
      input: brief(questions: '- [blocking] Which receipt?'),
    );
    refused(await releaseWork(q, code: 1), 'review.verdict_mismatch');
    expect(children(q), isEmpty);
    final c = await proposalScene(input: brief(hit: 'boundary'));
    await releaseWork(c);
    c.s.answer = 'accept $planId';
    refused(
      await releaseWork(c, accept: true, code: 1),
      'commands.confirm_mismatch',
    );
    expect(children(c), isEmpty);
    await c.s.write('revise', c.id, agent: author);
    expect(c.status, 'draft');
  });
}
