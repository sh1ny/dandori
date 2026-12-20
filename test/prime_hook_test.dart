@Timeout(Duration(minutes: 5))
library;

import 'support/prime_host.dart';

void main() {
  const claude = ['setup', '--agent', 'claude'];
  const omp = ['setup', '--agent', 'omp'];
  const off = [...claude, '--no-session-hook'];
  const on = [...claude, '--session-hook'];
  const remove = ['setup', '--uninstall'];
  const path = '.claude/settings.local.json';
  const command = 'dandori prime --session';
  const managed = {
    'hooks': [
      {'type': 'command', 'command': command},
    ],
  };
  Fields group(String cmd) => {
    'hooks': [
      {'type': 'command', 'command': cmd},
    ],
  };
  Fields settings(List<Fields> groups) => {
    'hooks': {'SessionStart': groups},
    'env': {'PERSONAL': 'keep'},
  };
  List<dynamic> groups(File file) =>
      jsonDecode(file.readAsStringSync())['hooks']['SessionStart'] as List;
  bool choice(Directory root) =>
      jsonDecode(
            at(root, '.dandori-setup.json').readAsStringSync(),
          )['claudeSessionHook']
          as bool;

  test(
    'explicit opt-out survives upgrades; enabling adds one working local hook',
    () async {
      final root = await sandbox();
      final local = at(root, path);
      final shared = at(root, '.claude/settings.json');
      await shared.parent.create();
      await shared.writeAsString('{"env":{"TEAM":"kept"}}');
      await host(root, off);
      final skill = at(root, '.claude/skills/dandori-plan/SKILL.md');
      final original = skill.readAsBytesSync();
      final block = at(root, 'AGENTS.md').readAsBytesSync();
      expect(choice(root), isFalse);
      await host(root, [...claude, '--agent', 'codex']);
      expect(local.existsSync(), isFalse);
      final preview = data(await host(root, [...on, '--dry-run']));
      expect(jsonEncode(preview), contains(path));
      expect(jsonEncode(preview), contains(command));
      expect(choice(root), isFalse);
      expect(local.existsSync(), isFalse);
      await host(root, on);
      await host(root, omp);
      expect(choice(root), isTrue);
      expect(groups(local), [managed]);
      expect(data(await host(root, on))['writes'], 0);
      final argv = (groups(local).single['hooks'][0]['command'] as String)
          .split(' ');
      final context = await isolated(root, root, argv.skip(1).toList());
      expect(context.out.trim(), isNotEmpty);
      await host(root, off);
      await host(root, claude);
      expect(local.existsSync(), isFalse);
      expect(choice(root), isFalse);
      expect(skill.readAsBytesSync(), original);
      expect(at(root, 'AGENTS.md').readAsBytesSync(), block);
      expect(shared.readAsStringSync(), '{"env":{"TEAM":"kept"}}');
      await host(root, remove);
      await host(root, claude);
      expect(groups(local), [managed]);
    },
  );

  test(
    'a deleted hook is absence, never implicit consent by other targets',
    () async {
      final root = await sandbox();
      final local = at(root, path);
      await host(root, omp);
      expect(local.existsSync(), isFalse);
      await host(root, claude);
      await local.delete();
      await host(root, [...claude, '--dry-run']);
      expect(local.existsSync(), isFalse);
      await host(root, claude);
      expect(groups(local), [managed]);
      final foreign = [
        group('dandori primer --session'),
        group('echo dandori prime'),
        group('dandori next'),
      ];
      final mine = settings(foreign);
      await local.writeAsString(jsonEncode(mine));
      await host(root, omp);
      expect(jsonDecode(local.readAsStringSync()), mine);
      await host(root, claude);
      expect(groups(local), [...foreign, managed]);
      await host(root, off);
      expect(jsonDecode(local.readAsStringSync()), mine);
      await host(root, on);
      await local.delete();
      await host(root, ['setup', '--agent', 'codex']);
      await Directory.fromUri(root.uri.resolve('.agents/skills/'))
          .delete(recursive: true);
      await host(root, remove);
      expect(local.existsSync(), isFalse);
      expect(at(root, '.dandori-setup.json').existsSync(), isFalse);
    },
  );

  test(
    'edited prime argv, duplicates and ambiguous JSON never authorize deletion',
    () async {
      final root = await sandbox();
      final local = at(root, path);
      await host(root, claude);
      final receipt = at(root, '.dandori-setup.json');
      final before = receipt.readAsBytesSync();
      for (final input in [
        jsonEncode(settings([group('dandori prime --json')])),
        jsonEncode(settings([managed, managed])),
        '{"hooks":{},"hooks":{}}',
        '{"hooks":{"SessionStart":{}}}',
        '{"deep":${'[' * 65}0${']' * 65}}',
      ]) {
        await local.writeAsString(input);
        await host(root, off, code: 1);
        expect(local.readAsStringSync(), input);
        expect(receipt.readAsBytesSync(), before);
      }
    },
  );

  test('local settings not owned by setup remain user data', () async {
    final root = await sandbox();
    final local = at(root, path);
    await local.parent.create();
    await local.writeAsString(jsonEncode(settings([managed])));
    await host(root, claude, code: 1);
    expect(groups(local), [managed]);
    const number = '123456789012345678901234567890123456789';
    const initial = '{"n":$number,"hooks":{"SessionStart":[]}}';
    await local.writeAsString(initial);
    await host(root, claude);
    expect(local.readAsStringSync(), contains(number));
    await host(root, remove);
    expect(groups(local), isEmpty);
    expect(local.readAsStringSync(), contains(number));
  });

  test('invalid flag combinations publish nothing', () async {
    final root = await sandbox();
    for (final args in [
      [...omp, '--session-hook'],
      [...off, '--session-hook'],
      [...on, '--session-hook'],
      [...remove, '--no-session-hook'],
    ]) {
      await host(root, args, code: 2);
    }
    expect(root.listSync(), isEmpty);
  });
}
