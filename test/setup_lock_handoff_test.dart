@Timeout(Duration(minutes: 5))
library;

import 'dart:async';

import 'support/prime_host.dart';

void main() {
  test('an earlier opener excludes the next setup publisher', () async {
    final root = await sandbox();
    final lock = at(root, '.dandori-setup.lock');
    final instructions = at(root, 'AGENTS.md');
    final receipt = at(root, '.dandori-setup.json');
    const install = ['setup', '--agent', 'codex'];
    const remove = ['setup', '--uninstall', '--json'];
    await host(root, [...install, '--dry-run']);
    expect(lock.existsSync(), isFalse);

    // B opens A's lock during publication but only locks it after A exits.
    // Use a separate process for C: POSIX record locks are process-wide.
    final outer = Zone.current;
    RandomAccessFile? waiting;
    try {
      await IOOverrides.runZoned(
        () => host(root, install),
        createFile: (path) {
          if (path.endsWith('.dandori-skills-setup-journal.json')) {
            expect(lock.existsSync(), isTrue);
            waiting ??= lock.openSync(mode: FileMode.append);
          }
          return outer.run(() => File(path));
        },
      );
      final before = instructions.readAsBytesSync();
      final ownership = receipt.readAsBytesSync();
      waiting!.lockSync(FileLock.exclusive);
      final blocked = await cli(root, remove, code: 3);
      expect(jsonDecode(blocked.out)['errors'][0]['rule'], 'setup.locked');
      expect(instructions.readAsBytesSync(), before);
      expect(receipt.readAsBytesSync(), ownership);
    } finally {
      waiting?.closeSync();
    }
    expect(lock.existsSync(), isTrue);
    await cli(root, remove);
    expect(instructions.existsSync(), isFalse);
    expect(receipt.existsSync(), isFalse);
    expect(lock.existsSync(), isTrue);
  });
}
