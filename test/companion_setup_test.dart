@Timeout(Duration(minutes: 5))
library;

import 'support/compiled.dart';
import 'support/skill_pack.dart';

void main() {
  const args = ['setup', '--agent', 'codex', '--agent', 'omp', '--json'];
  const roots = ['.agents/skills', '.claude/skills'];
  const name = 'example.json';
  const original = '"first"\n';
  const update = '"second"\n';
  String pinned(
    String version,
    String value, {
    String main = 'A',
    String file = name,
    bool pair = false,
  }) => jsonEncode({
    ...jsonDecode(entry('crossing', version, main)) as Fields,
    'companions': [
      {'name': file, 'sha256': digest(value)},
      if (pair) {'name': 'other.json', 'sha256': digest('other: $value')},
    ],
  });
  String project(String value) => skillBook.replaceFirst(
    entry('crossing', '1.0.0', 'A'),
    pinned('1.0.0', value),
  );
  Future<File> put(Uri uri, String value) async {
    final f = File.fromUri(uri);
    await f.parent.create(recursive: true);
    return f.writeAsString(value);
  }

  Future<void> refused(
    Directory root,
    List<String> command,
    String rule,
  ) async {
    final result = await standalone(root, command, code: 1);
    final errors = (jsonDecode(result.out) as Fields)['errors'] as List;
    expect((errors.first as Fields)['rule'], rule, reason: result.out);
  }

  group('setup companion integrity', () {
    test('both installed examples match their own shipped pins', () async {
      final root = await sandbox();
      await standalone(root, args);
      final yaml = parseWorkflowYaml((
        name: 'default.yaml',
        bytes: bundledWorkflowBytes,
      ));
      final skill = (yaml['skills'] as List).cast<Fields>().singleWhere(
        (s) => s['id'] == 'dandori-code-review',
      );
      final pins = (skill['companions'] as List).cast<Fields>();
      for (final dir in roots) {
        for (final file in ['pass-code.json', 'request-code.json']) {
          final installed = File.fromUri(
            root.uri.resolve('$dir/dandori-code-review/$file'),
          );
          final pin = pins.singleWhere((p) => p['name'] == file);
          expect(digest(await installed.readAsString()), pin['sha256']);
        }
      }
      expect(data(await standalone(root, args))['writes'], 0);
    });

    test('disk declarations cannot escape or alias the main file', () async {
      final root = await sandbox();
      final config = await configure(root, skillBook);
      for (final f in bookFiles()) {
        await put(config.uri.resolve(f.name), utf8.decode(f.bytes));
      }
      final main = resource('crossing', 'A');
      await put(config.uri.resolve(name), original);
      final alias = File.fromUri(config.uri.resolve('crossing/skill.md'));
      if (!await alias.exists()) await alias.writeAsString(main);
      for (final (file, value) in [
        ('../$name', original),
        ('skill.md', main),
      ]) {
        await config.writeAsString(
          skillBook.replaceFirst(
            entry('crossing', '1.0.0', 'A'),
            pinned('1.0.0', value, file: file),
          ),
        );
        await refused(root, args, 'workflow.invalid');
        for (final dir in roots) {
          expect(
            await Directory.fromUri(root.uri.resolve(dir)).exists(),
            isFalse,
          );
        }
      }
    });

    test(
      'disk and patch installs validate both roots before writing',
      () async {
        final root = await sandbox();
        final config = await configure(root, project(original));
        for (final f in bookFiles()) {
          await put(config.uri.resolve(f.name), utf8.decode(f.bytes));
        }
        final input = await put(config.uri.resolve('crossing/$name'), update);
        await put(config.uri.resolve('crossing/unrelated.txt'), 'private');
        await refused(root, args, 'workflow.invalid');
        for (final dir in roots) {
          expect(
            await Directory.fromUri(root.uri.resolve(dir)).exists(),
            isFalse,
          );
        }
        await input.writeAsString(original.replaceAll('\n', '\r\n'));
        await standalone(root, args);
        File installed(String dir) =>
            File.fromUri(root.uri.resolve('$dir/crossing/$name'));
        for (final dir in roots) {
          expect(await installed(dir).readAsString(), original);
          expect(
            await File.fromUri(root.uri.resolve('$dir/crossing/unrelated.txt'))
                .exists(),
            isFalse,
          );
        }
        await config.writeAsString(project(update));
        await input.writeAsString(update);
        await refused(root, args, 'setup.refused');
        await config.writeAsString(project(original));
        await input.writeAsString(original);
        final patch = await put(
          root.uri.resolve('team/change.yaml'),
          utf8
              .decode(replacement('2.0.0', 'A').bytes)
              .replaceFirst(
                entry('crossing', '2.0.0', 'A'),
                pinned('2.0.0', update),
              ),
        );
        final upgrade = [...args, '--patch', patch.path];
        await put(
          patch.uri.resolve('crossing/SKILL.md'),
          resource('crossing', 'A'),
        );
        await refused(root, upgrade, 'workflow.invalid');
        await put(patch.uri.resolve('crossing/$name'), update);
        await installed(roots.last).writeAsString('mine');
        await refused(root, upgrade, 'setup.refused');
        expect(await installed(roots.first).readAsString(), original);
        expect(await installed(roots.last).readAsString(), 'mine');
        await installed(roots.last).writeAsString(original);
        await standalone(root, upgrade);
        for (final dir in roots) {
          expect(await installed(dir).readAsString(), update);
        }
        expect(data(await standalone(root, upgrade))['writes'], 0);
      },
    );

    for (final changedMain in [true, false]) {
      test(
        'resume a receipted upgrade between companions (main changed: $changedMain)',
        () async {
          final root = await sandbox();
          final old = entry('crossing', '1.0.0', 'A');
          final config = await configure(
            root,
            skillBook.replaceFirst(old, pinned('1.0.0', original, pair: true)),
          );
          for (final f in bookFiles()) {
            await put(config.uri.resolve(f.name), utf8.decode(f.bytes));
          }
          Future<void> inputs(String value) async {
            await put(config.uri.resolve('crossing/$name'), value);
            await put(
              config.uri.resolve('crossing/other.json'),
              'other: $value',
            );
          }

          await inputs(original);
          await standalone(root, args);

          final body = changedMain ? 'C' : 'A';
          final main = resource('crossing', body);
          await config.writeAsString(
            skillBook.replaceFirst(
              old,
              pinned('2.0.0', update, main: body, pair: true),
            ),
          );
          await put(config.uri.resolve('crossing/SKILL.md'), main);
          await inputs(update);
          final dir = root.uri.resolve('${roots.first}/crossing/');
          await put(dir.resolve('SKILL.md'), main);
          await put(dir.resolve(name), update);
          final remaining = File.fromUri(dir.resolve('other.json'));
          expect(await remaining.readAsString(), 'other: $original');
          await put(
            config.uri.resolve('.dandori-skills-setup-journal.json'),
            jsonEncode({
              'pendingRoots': {
                roots.first: {
                  'crossing': [digest(main)],
                },
              },
            }),
          );

          await standalone(root, args);
          expect(await remaining.readAsString(), 'other: $update');
          expect(await File.fromUri(dir.resolve(name)).readAsString(), update);
          expect(data(await standalone(root, args))['writes'], 0);
        },
      );
    }

    test('a journaled main file alone is not a completed skill', () async {
      final root = await sandbox();
      final config = await configure(root, project(original));
      for (final f in bookFiles()) {
        await put(config.uri.resolve(f.name), utf8.decode(f.bytes));
      }
      await put(config.uri.resolve('crossing/$name'), original);
      final main = resource('crossing', 'A');
      await put(root.uri.resolve('${roots.first}/crossing/SKILL.md'), main);
      await put(
        config.uri.resolve('.dandori-skills-setup-journal.json'),
        jsonEncode({
          'pendingRoots': {
            roots.first: {
              'crossing': [digest(main)],
            },
          },
        }),
      );
      await standalone(root, args);
      final file = File.fromUri(
        root.uri.resolve('${roots.first}/crossing/$name'),
      );
      expect(await file.readAsString(), original);
      expect(data(await standalone(root, args))['writes'], 0);
    });
  }, skip: Platform.environment['CI'] != 'true');
}
