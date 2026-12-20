@Timeout(Duration(minutes: 5))
library;

import 'dart:async';

import 'support/prime_host.dart';

void main() {
  const install = ['setup', '--agent', 'codex', '--agent', 'omp'];
  const remove = ['setup', '--uninstall'];
  const roots = ['.agents/skills', '.claude/skills'];
  const companion = 'dandori-code-review/pass-code.json';

  test(
    'uninstall preflights both roots and works without the installing workflow',
    () async {
      final root = await sandbox();
      final file = at(root, 'AGENTS.md');
      await file.writeAsString('mine\r\n');
      await host(root, install);
      final original = file.readAsBytesSync();
      final user = at(root, '${roots.first}/dandori-code-review/mine.txt');
      await user.writeAsString('mine');
      final edited = at(root, '${roots.last}/$companion');
      final old = edited.readAsBytesSync();
      await edited.writeAsString('local');
      await host(root, remove, code: 1);
      expect(file.readAsBytesSync(), original);
      expect(at(root, '${roots.first}/$companion').readAsBytesSync(), old);
      expect(edited.readAsStringSync(), 'local');
      await edited.writeAsBytes(old);
      final config = at(root, '.dandori/workflow.yaml');
      await config.parent.create(recursive: true);
      await config.writeAsString('broken: [');
      final preview = data(await host(root, [...remove, '--dry-run']));
      expect(preview['writes'], 0);
      expect(file.readAsBytesSync(), original);
      for (final dir in roots) {
        expect(jsonEncode(preview), contains('$dir/$companion'));
        expect(at(root, '$dir/$companion').existsSync(), isTrue);
      }
      await host(root, remove);
      expect(file.readAsStringSync(), 'mine\r\n');
      expect(user.readAsStringSync(), 'mine');
      expect(config.readAsStringSync(), 'broken: [');
      for (final dir in roots) {
        for (final leaf in [
          companion,
          'dandori-code-review/SKILL.md',
          '.dandori-skills-receipt.json',
        ]) {
          expect(at(root, '$dir/$leaf').existsSync(), isFalse);
        }
      }
      expect(at(root, '.dandori-setup.json').existsSync(), isFalse);
      expect(data(await host(root, remove))['writes'], 0);
    },
  );

  test('receiptless clone removal owns the span but not the file', () async {
    final root = await sandbox();
    await host(root, install);
    final block = at(
      root,
      'AGENTS.md',
    ).readAsStringSync().replaceAll('\r\n', '\n');
    for (final user in ['', 'local\nno final newline']) {
      final copy = await Directory.fromUri(
        root.uri.resolve(user.isEmpty ? 'one/' : 'two/'),
      ).create();
      final file = at(copy, 'AGENTS.md');
      await file.writeAsString(block.replaceAll('\n', '\r\n') + user);
      await host(copy, ['--root', copy.path, ...remove]);
      expect(file.readAsStringSync(), user);
    }
  });

  test(
    'failure after publication preserves subsequent edits until resolved',
    () async {
      final root = await sandbox();
      final published = [for (final dir in roots) at(root, '$dir/$companion')];
      final outer = Zone.current;
      File? interrupted;
      await IOOverrides.runZoned(
        () => host(root, install, code: 3),
        createFile: (path) {
          if (interrupted == null) {
            for (var i = 0; i < roots.length; i++) {
              if (published[i].existsSync() &&
                  !published[1 - i].existsSync() &&
                  path.replaceAll('\\', '/').contains('/${roots[1 - i]}/')) {
                interrupted = published[i];
                throw FileSystemException('publication stopped', path);
              }
            }
          }
          return outer.run(() => File(path));
        },
      );
      expect(interrupted, isNotNull);
      final before = interrupted!.readAsBytesSync();
      await interrupted!.writeAsString('edited after stop');
      await host(root, install, code: 1);
      expect(interrupted!.readAsStringSync(), 'edited after stop');
      await interrupted!.writeAsBytes(before);
      await host(root, install);
      for (final file in published) {
        expect(file.readAsBytesSync(), before);
      }
      await host(root, remove);
      expect(at(root, 'AGENTS.md').existsSync(), isFalse);
    },
  );
}
