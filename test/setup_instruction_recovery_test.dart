@Timeout(Duration(minutes: 5))
library;

import 'dart:async';

import 'support/prime_host.dart';

const _install = ['setup', '--agent', 'codex'];
const _remove = ['setup', '--uninstall'];

Future<File> _stopBeforeReceipt(Directory root) async {
  final instructions = at(root, 'AGENTS.md');
  final receipt = at(root, '.dandori-setup.json');
  final journal = at(root, '.dandori-skills-setup-journal.json');
  final outer = Zone.current;
  var stopped = false;
  final result = await IOOverrides.runZoned(
    () => host(root, _install, code: 3),
    createFile: (path) {
      if (path.endsWith('/.dandori-setup.json') ||
          path.endsWith(r'\.dandori-setup.json')) {
        if (journal.existsSync() && instructions.existsSync()) {
          stopped = true;
          throw FileSystemException('Interrupted receipt write', path);
        }
      }
      return outer.run(() => File(path));
    },
  );
  expect(stopped, isTrue);
  expect(jsonDecode(result.out)['errors'][0]['rule'], 'setup.io');
  expect(instructions.lengthSync(), greaterThan(0));
  expect(receipt.existsSync(), isFalse);
  return journal;
}

void main() {
  for (final stops in [1, 2]) {
    test(
      'uninstall removes instructions created across $stops stops',
      () async {
        final root = await sandbox();
        for (var i = 0; i < stops; i++) {
          await _stopBeforeReceipt(root);
        }
        await host(root, _install);
        await host(root, _remove);
        expect(at(root, 'AGENTS.md').existsSync(), isFalse);
      },
    );
  }

  test('retry preserves an existing empty file', () async {
    final root = await sandbox();
    final file = await at(root, 'AGENTS.md').create();
    await _stopBeforeReceipt(root);
    await host(root, _install);
    await host(root, _remove);
    expect(file.readAsBytesSync(), isEmpty);
  });

  test('uninstall preserves bytes added after recovery', () async {
    final root = await sandbox();
    final file = at(root, 'AGENTS.md');
    await _stopBeforeReceipt(root);
    await host(root, _install);
    final extra = utf8.encode('local\r\nno final newline');
    await file.writeAsBytes(extra, mode: FileMode.append);
    await host(root, _remove);
    expect(file.readAsBytesSync(), extra);
  });

  test('legacy journal alone cannot authorize file deletion', () async {
    final root = await sandbox();
    final journal = await _stopBeforeReceipt(root);
    final fields = jsonDecode(journal.readAsStringSync()) as Fields;
    fields.remove('instructionsCreatedFile');
    await journal.writeAsString(jsonEncode(fields));
    await host(root, _install);
    await host(root, _remove);
    expect(at(root, 'AGENTS.md').readAsBytesSync(), isEmpty);
  });

  for (final fault in ['changed bytes', 'bad flag', 'missing digest']) {
    test('retry refuses $fault before publication', () async {
      final root = await sandbox();
      final file = at(root, 'AGENTS.md');
      final journal = await _stopBeforeReceipt(root);
      if (fault == 'changed bytes') {
        await file.writeAsString('mine', mode: FileMode.append);
      } else {
        final fields = jsonDecode(journal.readAsStringSync()) as Fields;
        fields['instructionsCreatedFile'] = fault == 'bad flag' ? 'yes' : true;
        if (fault == 'missing digest') fields.remove('instructionsAfterRaw');
        await journal.writeAsString(jsonEncode(fields));
      }
      final before = file.readAsBytesSync();
      final evidence = journal.readAsBytesSync();
      final result = await host(root, _install, code: 1);
      expect(jsonDecode(result.out)['errors'][0]['rule'], 'setup.refused');
      expect(file.readAsBytesSync(), before);
      expect(journal.readAsBytesSync(), evidence);
      expect(at(root, '.dandori-setup.json').existsSync(), isFalse);
    });
  }
}
