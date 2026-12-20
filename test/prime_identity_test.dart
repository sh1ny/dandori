@Timeout(Duration(minutes: 5))
library;

import 'support/prime_host.dart';
import 'support/publishing.dart';

void main() {
  test(
    'account choice crosses projects but never supplies a write identity',
    () async {
      final home = await sandbox();
      final a = await Directory.fromUri(home.uri.resolve('a/')).create();
      final b = await Directory.fromUri(home.uri.resolve('b/')).create();
      final pref = at(home, 'dandori/person.json');
      Future<Fields> read(
        Directory root, [
        List<String> extra = const [],
      ]) async =>
          data(await isolated(home, root, ['prime', '--json', ...extra]));
      final fresh = await read(a);
      expect(fresh['store'], 'absent');
      expect(fresh['person'], isNull);
      expect(fresh['personSource'], 'ask');
      expect(fresh['rules'], isNotEmpty);
      for (final group in ['agent', 'personOnly', 'waiting']) {
        expect(fresh[group], isEmpty);
      }
      const save = ['setup', '--default-person', owner, '--json'];
      await isolated(home, a, [...save, '--dry-run']);
      expect(pref.existsSync(), isFalse);
      await isolated(home, a, save);
      final savedBytes = pref.readAsBytesSync();
      expect((await read(b))['person'], owner);
      final override = await read(b, ['--person', 'second user']);
      expect(override['personSource'], 'explicit');
      expect(override['person'], 'second user');
      expect((await read(a))['personSource'], 'saved');
      expect(pref.readAsBytesSync(), savedBytes);
      expect(a.listSync(), isEmpty);
      expect(b.listSync(), isEmpty);
      final passed = plan(status: 'passed');
      final file = await seed(b, passed);
      final original = file.readAsBytesSync();
      final accept = [
        'accept',
        planId,
        '--revision',
        digest(document(passed)),
        '--json',
      ];
      await isolated(home, b, accept, code: 2);
      for (final extra in [
        ['--agent', 'assistant'],
        <String>[],
      ]) {
        final denied = await isolated(home, b, [
          ...accept,
          '--person',
          owner,
          ...extra,
        ], code: 1);
        expect(jsonDecode(denied.out)['ok'], isFalse);
        expect(file.readAsBytesSync(), original);
      }
      await isolated(home, b, ['setup', '--clear-person', '--dry-run']);
      expect(pref.readAsBytesSync(), savedBytes);
      await isolated(home, b, ['setup', '--clear-person']);
      expect((await read(a))['personSource'], 'ask');
      expect(pref.existsSync(), isFalse);
    },
  );

  test('malformed preferences are neither trusted nor overwritten', () async {
    final root = await sandbox();
    final file = at(root, 'dandori/person.json');
    await file.parent.create();
    for (final value in [
      '{"version":1,"person":"a","person":"b"}',
      '{"version":2,"person":"x"}',
      'x' * 4097,
    ]) {
      await file.writeAsString(value);
      await isolated(root, root, ['prime', '--json'], code: 1);
      await isolated(root, root, ['setup', '--default-person', owner], code: 1);
      expect(await file.readAsString(), value);
    }
    final explicit = data(
      await isolated(root, root, ['prime', '--person', owner, '--json']),
    );
    expect(explicit['person'], owner);
  });

  test('setup cannot compile a workflow that shadows prime', () async {
    final root = await sandbox();
    final config = at(root, '.dandori/workflow.yaml');
    await config.parent.create();
    await config.writeAsString(
      chapter.replaceFirst('command: submit', 'command: prime'),
    );
    final result = await host(root, ['setup', '--agent', 'codex'], code: 1);
    expect(jsonDecode(result.out)['errors'][0]['rule'], 'workflow.invalid');
    expect(at(root, 'AGENTS.md').existsSync(), isFalse);
  });
}
