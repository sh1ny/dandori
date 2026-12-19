@Timeout(Duration(minutes: 5))
library;

import 'support/compiled.dart';
import 'support/skill_pack.dart';

void main() {
  group('workflow setup', () {
    test(
      'resume between published roots without rewriting the completed one',
      () async {
        final root = await sandbox();
        final args = ['setup', '--root', root.path, '--json'];
        await standalone(root, [...args, '--agent', 'claude']);
        final a = File.fromUri(
          root.uri.resolve('.claude/skills/dandori-security/SKILL.md'),
        );
        final b = File.fromUri(
          root.uri.resolve('.agents/skills/dandori-security/SKILL.md'),
        );
        final installed = await a.readAsBytes();
        expect(await b.exists(), isFalse);
        final resumed = data(
          await standalone(root, [
            ...args,
            '--agent',
            'claude',
            '--agent',
            'codex',
          ]),
        );
        expect(await b.readAsBytes(), installed);
        expect(resumed['updatedRoots'], ['.agents/skills']);
      },
    );
    test(
      'a linked source cannot supply a skill even with the pinned bytes',
      () async {
        final root = await sandbox();
        final config = await configure(root, skillBook);
        for (final f in bookFiles()) {
          final file = File.fromUri(config.uri.resolve(f.name));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(f.bytes);
        }
        final dir = Directory.fromUri(config.uri.resolve('crossing/'));
        final outside = await dir.rename(
          root.uri.resolve('elsewhere').toFilePath(),
        );
        final link = await Link(dir.path).create(outside.path);
        addTearDown(link.delete);
        await standalone(root, ['setup', '--agent', 'agy'], code: 1);
        expect(
          await Directory.fromUri(root.uri.resolve('.agents/skills/')).exists(),
          isFalse,
        );
      },
    );
    test(
      'native default installs every pinned file once per shared root',
      () async {
        final root = await sandbox();
        final args = [
          'setup',
          '--root',
          root.path,
          '--json',
          for (final agent in ['claude', 'omp', 'codex', 'agy']) ...[
            '--agent',
            agent,
          ],
        ];
        await standalone(root, [...args, '--dry-run']);
        expect(await root.list().toList(), isEmpty);
        await standalone(root, args);
        final manifest = parseWorkflowYaml((
          name: 'default.yaml',
          bytes: bundledWorkflowBytes,
        ));
        for (final dir in ['.claude', '.agents']) {
          for (final skill in (manifest['skills'] as List).cast<Fields>()) {
            final file = File.fromUri(
              root.uri.resolve('$dir/skills/${skill['id']}/SKILL.md'),
            );
            expect(
              digest((await file.readAsString()).replaceAll('\r\n', '\n')),
              skill['sha256'],
            );
          }
        }
        expect(data(await standalone(root, args))['writes'], 0);
      },
    );
    test('patch upgrade repairs missing managed files, not user edits or other skills', () async {
      final root = await sandbox();
      final config = await configure(
        root,
        '${skillBook}providers: [{id: never-launch}]\n',
      );
      Future<File> put(Uri uri, List<int> bytes) async {
        final f = File.fromUri(uri);
        await f.parent.create(recursive: true);
        return f.writeAsBytes(bytes);
      }

      for (final f in bookFiles()) {
        await put(config.uri.resolve(f.name), f.bytes);
      }
      final unrelated = await put(
        root.uri.resolve('.agents/skills/mine/SKILL.md'),
        [5],
      );
      final args = ['setup', '--agent', 'agy', '--agent', 'omp', '--json'];
      await standalone(root, args);
      File installed(String dir) =>
          File.fromUri(root.uri.resolve('$dir/skills/crossing/SKILL.md'));
      final a = installed('.agents'), b = installed('.claude');
      expect(await a.readAsString(), resource('crossing', 'A'));
      await b.delete();
      await standalone(root, args);
      expect(await b.readAsBytes(), await a.readAsBytes());
      final patch = await put(
        root.uri.resolve('team/change.yaml'),
        replacement('2.0.0', 'C').bytes,
      );
      await put(
        patch.uri.resolve('crossing/SKILL.md'),
        utf8.encode(resource('crossing', 'C')),
      );
      final update = [...args, '--patch', patch.path];
      await a.writeAsString('mine');
      await standalone(root, update, code: 1);
      expect(await a.readAsString(), 'mine');
      expect(await b.readAsString(), resource('crossing', 'A'));
      await a.delete();
      await standalone(root, update);
      expect(await a.readAsString(), resource('crossing', 'C'));
      expect(await b.readAsBytes(), await a.readAsBytes());
      await patch.writeAsBytes(replacement('2.0.0', 'D').bytes);
      await put(
        patch.uri.resolve('crossing/SKILL.md'),
        utf8.encode(resource('crossing', 'D')),
      );
      await standalone(root, update, code: 1);
      expect(await a.readAsString(), resource('crossing', 'C'));
      await config.writeAsString(chapter);
      await standalone(root, args);
      expect(await a.exists(), isFalse);
      expect(await b.exists(), isFalse);
      expect(await unrelated.readAsBytes(), [5]);
    });
    test('linked installation root cannot receive writes', () async {
      final root = await sandbox();
      final target = await Directory.fromUri(root.uri.resolve('outside/'))
          .create();
      final link = await Link.fromUri(root.uri.resolve('.agents'))
          .create(target.path);
      addTearDown(link.delete);
      await standalone(root, [
        'setup',
        '--root',
        root.path,
        '--agent',
        'codex',
      ], code: 1);
      expect(await target.list().toList(), isEmpty);
    });
  }, skip: Platform.environment['CI'] != 'true');
}
