@Timeout(Duration(minutes: 5))
library;

import 'support/native.dart';
import 'support/code_review.dart';

void main() {
  test('local Git reads committed objects, both merge parents and raw bytes outside the work tree', () async {
    final root = await sandbox();
    final env = {
      for (final key in ['PATH', 'SystemRoot', 'TEMP', 'TMP', 'TMPDIR'])
        if (Platform.environment[key] case final value?) key: value,
      'HOME': root.path,
      'USERPROFILE': root.path,
      'GIT_CONFIG_NOSYSTEM': '1',
      'GIT_CONFIG_GLOBAL': root.uri.resolve('empty.config').toFilePath(),
      'GIT_AUTHOR_NAME': 'Fixture',
      'GIT_AUTHOR_EMAIL': 'fixture@example.org',
      'GIT_COMMITTER_NAME': 'Fixture',
      'GIT_COMMITTER_EMAIL': 'fixture@example.org',
      'GIT_AUTHOR_DATE': '2025-01-01T00:00:00Z',
      'GIT_COMMITTER_DATE': '2025-01-01T00:00:00Z',
    };
    Future<String> git(List<String> args) async {
      final result = await Process.run(
        'git',
        args,
        workingDirectory: root.path,
        environment: env,
        includeParentEnvironment: false,
      );
      expect(result.exitCode, 0, reason: result.stderr.toString());
      return result.stdout.toString().trim();
    }

    await git(['init', '--template=', '.']);
    await git(['config', 'core.autocrlf', 'false']);
    Future<String> commit(List<String> parents) async {
      final tree = await git(['write-tree']);
      final id = await git([
        'commit-tree',
        tree,
        for (final p in parents) ...['-p', p],
        '-m',
        'Fixture',
      ]);
      await git(['update-ref', 'HEAD', id]);
      return id;
    }

    final src = File.fromUri(root.uri.resolve(file));
    await src.parent.create();
    await src.writeAsString(original);
    await git(['add', file]);
    final start = await commit([]);
    await src.writeAsString(changed);
    await git(['add', file]);
    final reviewed = await commit([start]);
    final recordFile = File.fromUri(
      root.uri.resolve('.dandori/plans/fixture/plan.md'),
    );
    await recordFile.parent.create(recursive: true);
    await recordFile.writeAsString('Record only');
    await git(['add', '.dandori']);
    final h = await commit([reviewed]);
    final m = await commit([start, h]);
    await src.writeAsString('Uncommitted');
    final adapter = gitComparison(root.path);
    expect(await adapter.head(), m);
    expect(await adapter.parents(m), [start, h]);
    expect(await adapter.isAncestor(reviewed, m), isTrue);
    expect(await adapter.isAncestor(m, h), isFalse);
    final tree = await adapter.tree(m);
    expect(tree[file]!.mode, '100644');
    expect(await adapter.blob(tree[file]!.object), utf8.encode(changed));
    await git(['update-ref', 'HEAD', reviewed]);
    final c = await Scene.open(source: adapter);
    await c.submit(from: start, sha: reviewed);
    await git(['update-ref', 'HEAD', h]);
    await c.verdict(input: c.envelope(sha: reviewed));
    await c.finish(
      input: {
        ...c.evidence(),
        'candidate': reviewed,
        'head': h,
        'tested': m,
        'checkout': 'pr-merge',
        'pr': 17,
      },
    );
    expect(c.status, 'done');
  });
}
