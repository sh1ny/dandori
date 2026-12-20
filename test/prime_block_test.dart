@Timeout(Duration(minutes: 5))
library;

import 'support/prime_host.dart';

void main() {
  const install = ['setup', '--agent', 'codex'];
  const begin = '<!-- dandori:begin -->';
  const end = '<!-- dandori:end -->';
  test(
    'preview, shared targets and clone adoption preserve raw surroundings',
    () async {
      final root = await sandbox();
      final file = at(root, 'AGENTS.md');
      final receipt = at(root, '.dandori-setup.json');
      final preview = data(await host(root, [...install, '--dry-run']));
      expect(preview['writes'], 0);
      expect(jsonEncode(preview), contains('AGENTS.md'));
      expect(root.listSync(), isEmpty);
      const user = 'first\r\nsecond\nfinal café';
      final bom = [0xef, 0xbb, 0xbf];
      await file.writeAsBytes([...bom, ...utf8.encode(user)]);
      await host(root, install);
      final bytes = file.readAsBytesSync();
      expect(bytes.take(3), bom);
      final installed = utf8.decode(bytes.skip(3).toList());
      expect(installed, startsWith('$begin\r\n'));
      expect(installed, endsWith('$end\r\n$user'));
      final span = installed.substring(0, installed.length - user.length);
      expect(span.replaceAll('\r\n', ''), isNot(contains('\n')));
      expect(receipt.existsSync(), isTrue);
      await host(root, ['setup', '--agent', 'omp', '--agent', 'agy']);
      expect(file.readAsBytesSync(), bytes);
      expect(at(root, '.claude/settings.local.json').existsSync(), isFalse);
      expect(
        Directory.fromUri(root.uri.resolve('.dandori/')).existsSync(),
        isFalse,
      );
      for (final eol in ['\n', '\r\n']) {
        final copy = utf8.encode(
          'prefix\n${span.replaceAll('\r\n', eol)}$user',
        );
        await file.writeAsBytes(copy);
        await receipt.delete();
        await host(root, [...install, '--dry-run']);
        expect(receipt.existsSync(), isFalse);
        await host(root, install);
        expect(receipt.existsSync(), isTrue);
        expect(file.readAsBytesSync(), copy);
        expect(data(await host(root, install))['writes'], 0);
      }
    },
  );

  test(
    'ambiguous instructions fail before any skill or receipt write',
    () async {
      final root = await sandbox();
      final file = at(root, 'AGENTS.md');
      for (final bytes in [
        utf8.encode('$begin\n$end\n'),
        utf8.encode('$begin\n'),
        utf8.encode('$end\n$begin\n'),
        utf8.encode('$begin\n$begin\n$end\n$end\n'),
        [0xff],
        List.filled(1048577, 65),
      ]) {
        await file.writeAsBytes(bytes);
        await host(root, install, code: 1);
        expect(file.readAsBytesSync(), bytes);
        expect(
          at(root, '.agents/skills/.dandori-skills-receipt.json').existsSync(),
          isFalse,
        );
        expect(at(root, '.dandori-setup.json').existsSync(), isFalse);
      }
    },
  );

  test('an altered or removed instruction is not an absent hook', () async {
    final root = await sandbox();
    await host(root, install);
    final file = at(root, 'AGENTS.md');
    final original = file.readAsStringSync();
    for (final edit in [
      original.replaceFirst(end, 'local\n$end'),
      original + original,
      'unmanaged\n',
    ]) {
      await file.writeAsString(edit);
      await host(root, install, code: 1);
      expect(file.readAsStringSync(), edit);
    }
  });
}
