@Tags(['pending'])
@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';
import 'support/compiled.dart';

void main() {
  test(
    'rated bullets and design tiers are validated on both writes and reads',
    () async {
      final s = Project(await loadWorkflow());
      for (final bullets in <List<String>>[
        [],
        ['simple | '],
        ['unknown | Scan.'],
        ['simple | Scan.', 'involved | Scan.'],
        [for (var i = 1; i <= 4; i++) 'simple | Scan $i.'],
      ]) {
        invalidField(await rejectCreate(s, brief(bullets: bullets)), 'Work');
      }
      final id = await s.create(brief());
      expect(id, startsWith('c-'));
      for (final (section, text) in [
        ('Work', '- unknown | Scan.'),
        ('Design', design('state', 'yes', false)),
      ]) {
        invalidField(
          await s.write(
            'replace',
            id,
            agent: author,
            args: ['--section', section],
            text: text,
            code: 1,
          ),
          section,
        );
      }
      invalidField(
        await Project(s.runner, [
          change(s.item(id), text: {'Work': '- simple | '}),
        ]).run(['check'], code: 1),
        'Work',
      );
    },
  );
  test(
    'a rating floor survives withdrawal and a smaller revised scope',
    () async {
      final c = await proposalScene(
        input: brief(bullets: ['simple | Read.', 'complex | Print.']),
      );
      final s = c.s;
      await s.write('withdraw', c.id, agent: author);
      await s.write(
        'replace',
        c.id,
        agent: author,
        args: ['--section', 'Work'],
        text: '- simple | Read.',
      );
      await s.write('submit', c.id, agent: author);
      expect(data(await s.run(['show', c.id]))['risk'], 'high');
      await reopen(c);
      expect(jsonEncode(data(await s.run(['review', c.id]))), contains('high'));
    },
  );
  test('proposal diff and open findings belong to the proposal only', () async {
    final c = await proposalScene();
    final s = c.s;
    await s.write(
      'request',
      c.id,
      agent: reviewer,
      reason: 'Wrong criterion',
      text: jsonEncode(
        report(
          s,
          id: c.id,
          findings: [finding(at: citation(unit: 'Acceptance', line: 1))],
        ),
      ),
    );
    expect(c.status, 'draft');
    await s.write(
      'replace',
      c.id,
      agent: author,
      args: ['--section', 'Acceptance'],
      text: '- Keep exactly one receipt.',
    );
    await s.write('submit', c.id, agent: author);
    final p = data(await s.run(['review', c.id]));
    expect(p['round'], 2);
    expect(jsonEncode(p['diff']), contains('Keep exactly one receipt.'));
    expect(jsonEncode(p['findings']), contains('1.1'));
    refused(await releaseWork(c, code: 1), 'review.decision_missing');
  });
  test('patched threshold and provenance remain visible after restart', () async {
    const path = 'kinds[id=change].formats[id=change-v1]';
    final patches = [
      for (final entry in [('team.yaml', 'low'), ('local.yaml', 'high')])
        layer(
          '  - {op: set, path: "$path.acceptanceMinimum", value: ${entry.$2}}',
          entry.$1,
        ),
    ];
    final c = await proposalScene(
      patches: patches,
      input: brief(bullets: ['involved | Print.']),
    );
    await reopen(c, patches: patches);
    final packet = jsonEncode(data(await c.s.run(['review', c.id])));
    for (final v in [
      'high',
      'team.yaml',
      'local.yaml',
      for (final p in patches) digest(utf8.decode(p.bytes)),
    ]) {
      expect(packet, contains(v));
    }
    expect(packet.indexOf('team.yaml'), lessThan(packet.indexOf('local.yaml')));
    for (final bad in [
      'acceptanceMinimum", value: missing',
      'minWork", value: 4',
      'maxWork", value: 0',
    ]) {
      await expectLater(
        loadWorkflow(patches: [layer('  - {op: set, path: "$path.$bad}')]),
        throwsA(invalidDefinition),
      );
    }
  });
  test('native patched prefix, field names, threshold and bounds are not engine constants', () async {
    final root = await sandbox();
    const path = 'kinds[id=change].formats[id=change-v1]';
    final patch = layer(
      '''  - {op: set, path: "kinds[id=change].prefix", value: z}
  - {op: set, path: "$path.sections[id=work].name", value: Edits}
  - {op: set, path: "$path.maxWork", value: 1}
  - {op: set, path: "$path.acceptanceMinimum", value: high}''',
    );
    final f = await File.fromUri(root.uri.resolve('scope.yaml'))
        .writeAsBytes(patch.bytes);
    final args = [
      '--root',
      root.path,
      '--patch',
      f.path,
      'create',
      '--kind',
      'change',
      '--person',
      owner,
      '--summary',
      'Scan',
      '--text-file',
      '-',
      '--json',
    ];
    final text = body(brief()).replaceFirst('## Work', '## Edits');
    invalidField(
      await standalone(
        root,
        args,
        input: text.replaceFirst('- simple', '- simple | More.\n- simple'),
        code: 1,
      ),
      'Edits',
    );
    final id = data(await standalone(root, args, input: text))['id'] as String;
    expect(id, startsWith('z-'));
    expect(
      (await standalone(root, ['--patch', f.path, 'show', id])).out,
      contains('Edits'),
    );
  });
}
