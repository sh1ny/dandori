@Tags(['pending'])
@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';
import 'support/compiled.dart';

void main() {
  group('planning skill contracts', () {
    final manifest = parseWorkflowYaml((
      name: 'default.yaml',
      bytes: bundledWorkflowBytes,
    ));
    final pins = {
      for (final row in rows(manifest, 'skills')) row['id'] as String: row,
    };
    void checkPin(Object? skill, String id) {
      final value = skill as Fields;
      expect(value['id'], id);
      expect(value['version'], pins[id]!['version']);
    }

    test('new pins install under both roots and bad bytes cannot ship', () async {
      final root = await sandbox();
      await standalone(root, [
        'setup',
        '--root',
        root.path,
        '--agent',
        'claude',
        '--agent',
        'codex',
      ]);
      for (final name in [
        'plan',
        'plan-review',
        'breakdown',
        'task-work',
        'code-review',
        'correctness',
        'code-submit',
        'closure',
      ]) {
        final id = 'dandori-$name';
        final pin = pins[id]!;
        expect(pin['version'], isNot('1.0.0'), reason: id);
        for (final dir in ['.claude', '.agents']) {
          final installed = File.fromUri(
            root.uri.resolve('$dir/skills/$id/SKILL.md'),
          );
          expect(
            digest((await installed.readAsString()).replaceAll('\r\n', '\n')),
            pin['sha256'],
          );
        }
      }
      await expectLater(
        loadWorkflow(
          patches: [
            layer(
              '  - {op: set, path: "skills[id=dandori-plan].sha256", value: "${'0' * 64}"}',
            ),
          ],
        ),
        throwsA(invalidDefinition),
      );
    });
    test(
      'discovery and role packet identify installed versions through the cycle',
      () async {
        final c = await proposalScene(submit: false);
        final s = c.s;
        Future<void> check(String id, String skill) async {
          checkPin(data(await s.run(['show', id]))['skill'], skill);
          final plain = await s.run(['show', id], json: false);
          expect(plain.out, contains(skill));
          expect(plain.out, contains(pins[skill]!['version']));
        }

        await check(planId, 'dandori-breakdown');
        await check(c.id, 'dandori-plan');
        await s.write('submit', c.id, agent: author);
        await check(c.id, 'dandori-plan-review');
        await releaseWork(c);
        await lockFiles(c, input: manifest(candidate, files: []));
        final task = idOf(children(c).single);
        await check(task, 'dandori-task-work');
        checkPin(
          data(await s.run(['next', '--plan', c.id]))['skill'],
          'dandori-task-work',
        );
        await completeGenerated(c);
        await check(c.id, 'dandori-code-submit');
        await c.submit();
        await check(c.id, 'dandori-code-review');
        final packet = await c.packet('correctness');
        checkPin(packet['skill'], 'dandori-correctness');
        expect(
          digest(packet['instructions'] as String),
          pins['dandori-correctness']!['sha256'],
        );
        await c.verdict();
        await check(c.id, 'dandori-closure');
      },
    );
  }, skip: Platform.environment['CI'] != 'true');
}
