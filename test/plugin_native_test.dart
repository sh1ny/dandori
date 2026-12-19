@Timeout(Duration(minutes: 5))
library;

import 'support/compiled.dart';
import 'support/editorial.dart';

void main() {
  test(
    'all store reads require a grant, but help outside the store does not',
    () async {
      final root = await sandbox();
      await standalone(root, ['--help']);
      await configure(root, editorial);
      for (final cmd in ['list', 'check']) {
        final denied = await standalone(root, [cmd, '--json'], code: 1);
        expect(denied.out, contains('editorial'));
      }
      final file = await executable('editorial');
      final grant = ['--plugin', 'editorial=${file.path}'];
      await standalone(root, ['check', ...grant, ...grant], code: 2);
    },
  );

  test('trusted native child checks and acts; protocol or exit failure cannot commit', () async {
    final root = await sandbox();
    await configure(root, editorial);
    final plugin = await executable('editorial');
    final grant = ['--plugin', 'editorial=${plugin.path}'];
    final created = await standalone(root, [
      ...createChapter(),
      ...grant,
      '--json',
    ], input: chapterBody);
    final id = data(created)['id'] as String;
    final file = record(root, id);
    final before = await file.readAsBytes();
    final args = [
      'submit',
      id,
      '--person',
      owner,
      '--agent',
      author,
      '--revision',
      data(created)['revision'] as String,
      '--json',
    ];
    for (final mode in ['bad', 'fail', 'good']) {
      final target = root.uri
          .resolve('$mode child${Platform.isWindows ? '.exe' : ''}')
          .toFilePath();
      final copy = await plugin.copy(target);
      final result = await standalone(root, [
        ...args,
        '--plugin',
        'editorial=${copy.path}',
      ], code: mode == 'good' ? 0 : 1);
      if (mode == 'good') {
        final warnings = (jsonDecode(result.out)['warnings'] as List)
            .cast<Fields>();
        final warning = warnings.singleWhere(
          (w) => w['rule'] == 'plugin.project_grant',
        );
        expect(warning['provider'], 'editorial');
        expect(warning['path'], copy.absolute.path);
        expect(data(result)['status'], 'checking');
        expect(await file.readAsString(), contains('Receipt: sent'));
      } else {
        expect(
          jsonDecode(result.out)['errors'].toString(),
          contains('editorial'),
        );
        expect(await file.readAsBytes(), before);
      }
      await copy.delete();
    }
    await standalone(root, ['check', ...grant]);
  });
}
