@Timeout(Duration(minutes: 5))
library;

import 'dart:async';

import 'support/prime_host.dart';

void main() {
  const claude = ['setup', '--agent', 'claude'];
  const off = [...claude, '--no-session-hook'];
  const remove = ['setup', '--uninstall'];
  const settingsPath = '.claude/settings.local.json';

  test('interrupted hook opt-out removal cannot turn into install and resumes cleanly', () async {
    final root = await sandbox();
    final local = at(root, settingsPath);
    final receipt = at(root, '.dandori-setup.json');
    final journal = at(root, '.dandori-skills-setup-journal.json');
    await host(root, claude);
    expect(local.existsSync(), isTrue);

    final outer = Zone.current;
    var stopped = false;
    await IOOverrides.runZoned(
      () => host(root, off, code: 3),
      createFile: (path) {
        final normalized = path.replaceAll('\\', '/');
        if (!stopped &&
            normalized.contains('/.dandori-setup-') &&
            !local.existsSync()) {
          stopped = true;
          throw FileSystemException('stopped after hook delete', path);
        }
        return outer.run(() => File(path));
      },
    );
    expect(stopped, isTrue);
    expect(local.existsSync(), isFalse);
    expect(journal.existsSync(), isTrue);

    // Plain claude install must refuse rather than turning opt-out into install.
    await host(root, claude, code: 1);
    expect(local.existsSync(), isFalse);

    // Third state on settings file must be refused without overwriting.
    await local.parent.create(recursive: true);
    await local.writeAsString('{"env":{"USER":"kept"}}');
    await host(root, off, code: 1);
    expect(local.readAsStringSync(), '{"env":{"USER":"kept"}}');

    // Restoring journaled post-state lets --no-session-hook finish cleanly.
    await local.delete();
    await host(root, off);
    expect(local.existsSync(), isFalse);
    expect(journal.existsSync(), isFalse);
    final saved = jsonDecode(receipt.readAsStringSync()) as Fields;
    expect(saved['claudeSessionHook'], isFalse);
    expect(saved.containsKey('hook'), isFalse);

    // Subsequent plain upgrade preserves opt-out.
    await host(root, claude);
    expect(local.existsSync(), isFalse);
  });

  test('interrupted uninstall after hook removal resumes cleanly', () async {
    final root = await sandbox();
    final local = at(root, settingsPath);
    final receipt = at(root, '.dandori-setup.json');
    final journal = at(root, '.dandori-skills-setup-journal.json');
    await host(root, claude);
    expect(local.existsSync(), isTrue);

    final outer = Zone.current;
    var stopped = false;
    await IOOverrides.runZoned(
      () => host(root, remove, code: 3),
      createFile: (path) {
        final normalized = path.replaceAll('\\', '/');
        if (!stopped &&
            normalized.endsWith('/.dandori-setup.json') &&
            !local.existsSync()) {
          stopped = true;
          throw FileSystemException('stopped after hook uninstall', path);
        }
        return outer.run(() => File(path));
      },
    );
    expect(stopped, isTrue);
    expect(local.existsSync(), isFalse);
    expect(receipt.existsSync(), isTrue);

    await host(root, remove);
    expect(local.existsSync(), isFalse);
    expect(receipt.existsSync(), isFalse);
    expect(journal.existsSync(), isFalse);
  });
}
