@Tags(['pending'])
library;

import 'support/triage.dart';

void main() {
  Future<Project> open() async => Project(
    await loadWorkflow(
      patches: [
        formats(['task']),
      ],
    ),
    [plan()],
  );
  test(
    'full local detail under a legacy parent; immutable ratings reach handoff',
    () async {
      final s = await open();
      final id = await s.task(
        planId,
        hit: 'boundary',
        answer: 'unsure',
        complexity: 'involved',
      );
      expect(s.item(id).fields['format'], 2);
      expect(s.item(id).fields['complexity'], 'involved');
      for (final cmd in [
        ['show', id],
        ['next'],
      ]) {
        final view = data(await s.run(cmd));
        expect(view['risk'], 'high');
        expect(view['tier'], 'full');
        expect(jsonEncode(view), contains('src/scan.dart:14'));
        expect((await s.run(cmd, json: false)).out, contains('involved'));
      }
      for (final name in ['Triage', 'Design detail']) {
        await s.write(
          'replace',
          id,
          agent: author,
          args: ['--section', name],
          text: taskBody().sections[name],
          code: 1,
        );
      }
      await s.write('start', id);
      await s.write('finish', id, reason: 'Parcel delivered');
      expect(s.item(id).fields['status'], 'done');
    },
  );
  test(
    'no implicit low rating, missing detail or unrelated design reference',
    () async {
      final s = await open();
      await s.create(taskBody(), parent: planId, code: 1);
      await s.task(planId, complexity: 'unknown', code: 1);
      for (final hit in triggers) {
        await s.task(
          planId,
          text: body(taskBody(hit: hit, detailed: false)),
          code: 1,
        );
      }
      await s.task(
        planId,
        text: body(taskBody())
            .replaceFirst('Local context evidence.', '$planId#db'),
        extra: ['--design', '$planId#db'],
        code: 1,
      );
      expect(s.store.writes, 0);
      final id = await s.task(planId);
      final item = s.item(id);
      for (final invalid in [
        change(item, fields: {'complexity': 'unknown'}),
        change(item, text: {'Triage': checklist('state')}),
      ]) {
        await Project(s.runner, [plan(), invalid]).run(['check'], code: 1);
      }
    },
  );
  test('a typed reference must be declared and resolve to the right accepted block', () async {
    final s = Project(
      await loadWorkflow(
        patches: [
          formats(['plan', 'task']),
        ],
      ),
    );
    final id = await s.create(proposal());
    await s.write('submit', id, agent: author);
    await s.write(
      'pass',
      id,
      agent: reviewer,
      text: jsonEncode(report(s, id: id)),
      args: ['--review', 'ok'],
    );
    s.answer = 'accept $id';
    await s.write('accept', id);
    final text = body(taskBody())
        .replaceFirst('Local context evidence.', '$id#context');
    await s.task(id, text: text, code: 1);
    final t = await s.task(id, text: text, extra: ['--design', '$id#context']);
    expect(s.item(t).fields['design'], ['$id#context']);
    await s.task(id, hit: 'state');
    await s.run(['check']);
  });
}
