@Timeout(Duration(minutes: 5))
library;

import 'support/prime_host.dart';

void main() {
  const install = ['setup', '--agent', 'codex'];
  const remove = ['setup', '--uninstall'];

  test('setup keeps the empty lock file right after install, failure, and uninstall', () async {
    final root = await sandbox();
    final lock = at(root, '.dandori-setup.lock');

    await host(root, [...install, '--dry-run']);
    expect(lock.existsSync(), isFalse);

    await host(root, install);
    expect(lock.existsSync(), isTrue);
    expect(lock.readAsBytesSync(), isEmpty);

    // Refused install must also leave the lock file in place.
    await at(root, 'AGENTS.md').writeAsString('<!-- dandori:begin -->\n');
    await host(root, install, code: 1);
    expect(lock.existsSync(), isTrue);
    expect(lock.readAsBytesSync(), isEmpty);

    // Restore valid managed file and uninstall; lock file stays by design.
    await at(root, 'AGENTS.md').delete();
    await at(root, '.dandori-setup.json').delete();
    await host(root, install);
    await host(root, remove);
    expect(at(root, 'AGENTS.md').existsSync(), isFalse);
    expect(lock.existsSync(), isTrue);
    expect(lock.readAsBytesSync(), isEmpty);
  });
}
