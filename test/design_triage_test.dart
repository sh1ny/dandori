@Tags(['pending'])
library;

import 'support/triage.dart';

void main() {
  Future<Project> open() async => Project(
    await loadWorkflow(
      patches: [
        formats(['plan']),
      ],
    ),
  );
  test('every hit or uncertainty requires all full blocks, light needs both basics', () async {
    final s = await open();
    final lightId = await s.create(proposal());
    expect(s.item(lightId).fields['format'], 3);
    for (final hit in triggers) {
      for (final answer in ['yes', 'unsure']) {
        await s.create(proposal(hit, answer, false), code: 1);
        final draft = proposal(hit, answer);
        final id = await s.create(draft);
        final view = data(await s.run(['show', id]));
        expect(view['tier'], 'full');
        expect(view['risk'], hit == 'components' ? 'medium' : 'high');
      }
    }
    for (final block in full) {
      final original = body(proposal('harm'));
      await s.create(
        proposal(),
        text: original.replaceFirst('[$block]', '[other]'),
        code: 1,
      );
    }
    await s.run(['check']);
  });
  test('triage shape, import and whole-design edits fail atomically', () async {
    final s = await open();
    final id = await s.create(proposal());
    final lines = checklist().split('\n');
    for (final bad in [
      lines.skip(1).join('\n'),
      lines.reversed.join('\n'),
      '${checklist()}\n${lines.last}',
      checklist().replaceFirst('state:', 'unknown:'),
      checklist().replaceFirst('no |', 'maybe |'),
      checklist().replaceFirst('src/scan.dart:14', ' '),
      checklist().replaceFirst(
        'Checked components against the parcel handler.',
        ' ',
      ),
    ]) {
      await s.write(
        'replace',
        id,
        agent: author,
        args: ['--section', 'Design#triage'],
        text: bad,
        code: 1,
      );
    }
    await s.write(
      'replace',
      id,
      agent: author,
      args: ['--section', 'Design#triage'],
      text: checklist('volume'),
      code: 1,
    );
    final invalid = change(
      s.item(id),
      text: {'Design': design('state', 'yes', false)},
    );
    s.store.rows[0] = saved(invalid, ['Design']);
    await s.write('import', id, reason: 'Inspect state', code: 1);
    expect(
      () => s.runner.codec.decode(
        document(invalid, blocks: invalid.sections['Design']!),
      ),
      throwsFormatException,
    );
  });
  test('triage changes are reviewed and locked, not just displayed', () async {
    final s = await open();
    final id = await s.create(proposal());
    await s.write('submit', id, agent: author);
    await s.write(
      'request',
      id,
      agent: reviewer,
      reason: 'Recheck',
      text: jsonEncode(report(s, id: id, findings: [finding()])),
    );
    await s.write(
      'replace',
      id,
      agent: author,
      args: ['--section', 'Design'],
      text: design('state'),
    );
    await s.write('submit', id, agent: author);
    final diff = data(await s.run(['review', id]))['diff'];
    expect(jsonEncode(diff), contains('Design#triage'));
    expect(jsonEncode(diff), contains('state: yes'));
    await s.write(
      'pass',
      id,
      agent: reviewer,
      args: ['--review', 'r2'],
      text: jsonEncode(
        report(s, id: id, decisions: [decision('1.1', 'resolved')]),
      ),
    );
    final passed = s.item(id);
    expect(passed.fields['locks'], locks(passed));
    final bad = change(passed, text: {'Design': design('harm')});
    await Project(s.runner, [bad]).run(['check'], code: 1);
  });
}
