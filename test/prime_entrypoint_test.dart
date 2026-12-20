@Timeout(Duration(minutes: 5))
library;

import 'support/compiled.dart';
import 'support/skill_pack.dart';

void main() {
  group('prime entry skill', () {
    const install = [
      'setup',
      '--agent',
      'claude',
      '--agent',
      'omp',
      '--agent',
      'codex',
      '--agent',
      'agy',
      '--json',
    ];
    const roots = ['.agents/skills', '.claude/skills'];
    test(
      'default entry is independently pinned and installed in both roots',
      () async {
        final root = await sandbox();
        final result = data(await standalone(root, install));
        final manifest = parseWorkflowYaml((
          name: 'default.yaml',
          bytes: bundledWorkflowBytes,
        ));
        final pin = (manifest['skills'] as List).cast<Fields>().singleWhere(
          (s) => s['id'] == 'dandori',
        );
        for (final dir in roots) {
          final path = '$dir/dandori/SKILL.md';
          expect(
            (result['destinations'] as List).where((p) => p == path),
            hasLength(1),
          );
          final file = File.fromUri(root.uri.resolve(path));
          expect(
            digest((await file.readAsString()).replaceAll('\r\n', '\n')),
            pin['sha256'],
          );
        }
        expect(data(await standalone(root, install))['writes'], 0);
      },
    );
    test('a custom skill pack does not inherit the default entry', () async {
      final root = await sandbox();
      final config = await configure(root, skillBook);
      for (final source in bookFiles()) {
        final file = File.fromUri(config.uri.resolve(source.name));
        await file.parent.create(recursive: true);
        await file.writeAsBytes(source.bytes);
      }
      final result = data(await standalone(root, install));
      expect(
        (result['skills'] as List).map((s) => s['id']),
        unorderedEquals(['crossing', 'proofing']),
      );
      for (final dir in roots) {
        expect(
          File.fromUri(root.uri.resolve('$dir/dandori/SKILL.md')).existsSync(),
          isFalse,
        );
      }
      expect(File.fromUri(root.uri.resolve('AGENTS.md')).existsSync(), isTrue);
    });
  }, skip: Platform.environment['CI'] != 'true');
}
