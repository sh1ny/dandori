@Timeout(Duration(minutes: 5))
library;

import 'dart:async';

import 'support/prime_host.dart';

void main() {
  const install = ['setup', '--agent', 'codex'];
  const remove = ['setup', '--uninstall'];

  test('interrupted uninstall resumes after rewriting AGENTS.md and refuses third state', () async {
    final root = await sandbox();
    final agents = at(root, 'AGENTS.md');
    final receipt = at(root, '.dandori-setup.json');
    const user = 'handwritten\r\n';
    await agents.writeAsString(user);
    await host(root, install);
    expect(receipt.existsSync(), isTrue);

    final outer = Zone.current;
    var stopped = false;
    await IOOverrides.runZoned(
      () => host(root, remove, code: 3),
      createFile: (path) {
        final normalized = path.replaceAll('\\', '/');
        if (!stopped &&
            normalized.endsWith('/.dandori-setup.json') &&
            agents.existsSync() &&
            agents.readAsStringSync() == user) {
          stopped = true;
          throw FileSystemException('stopped before receipt delete', path);
        }
        return outer.run(() => File(path));
      },
    );
    expect(stopped, isTrue);
    expect(agents.readAsStringSync(), user);
    expect(receipt.existsSync(), isTrue);

    // Third state after interruption must be refused without overwriting.
    await agents.writeAsString('edited after stop\n');
    await host(root, remove, code: 1);
    expect(agents.readAsStringSync(), 'edited after stop\n');

    // Restoring the journaled post-state allows uninstall to finish cleanly.
    await agents.writeAsString(user);
    await host(root, remove);
    expect(agents.readAsStringSync(), user);
    expect(receipt.existsSync(), isFalse);
    expect(
      at(root, '.dandori-skills-setup-journal.json').existsSync(),
      isFalse,
    );
    expect(data(await host(root, remove))['writes'], 0);
  });

  test(
    'interrupted uninstall resumes after deleting setup-created AGENTS.md',
    () async {
      final root = await sandbox();
      final agents = at(root, 'AGENTS.md');
      final receipt = at(root, '.dandori-setup.json');
      await host(root, install);
      expect(agents.existsSync(), isTrue);
      expect(receipt.existsSync(), isTrue);

      final outer = Zone.current;
      var stopped = false;
      await IOOverrides.runZoned(
        () => host(root, remove, code: 3),
        createFile: (path) {
          final normalized = path.replaceAll('\\', '/');
          if (!stopped &&
              normalized.endsWith('/.dandori-setup.json') &&
              !agents.existsSync()) {
            stopped = true;
            throw FileSystemException('stopped after AGENTS.md delete', path);
          }
          return outer.run(() => File(path));
        },
      );
      expect(stopped, isTrue);
      expect(agents.existsSync(), isFalse);
      expect(receipt.existsSync(), isTrue);

      await host(root, remove);
      expect(agents.existsSync(), isFalse);
      expect(receipt.existsSync(), isFalse);
      expect(
        at(root, '.dandori-skills-setup-journal.json').existsSync(),
        isFalse,
      );
      expect(data(await host(root, remove))['writes'], 0);
    },
  );
}
