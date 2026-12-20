import 'support/native.dart';
import 'support/planning.dart';
import '../tool/test_target.dart' show verifyCommittedStoreMatchesWorkingTree;

void main() {
  test(
    'upgrade-lock on an empty manifest uses test_lock.empty_manifest',
    () async {
      final c = await story();
      checkout(c, other, {spec: assertion});
      await lockFiles(c, input: manifest(other, files: []));
      final result = await c.s.write(
        'upgrade-lock',
        c.id,
        agent: author,
        code: 1,
        text: jsonEncode({
          'commit': other,
          'manifestDigest':
              (c.events.last['report'] as Fields)['manifestDigest'],
          'files': const <Object?>[],
        }),
      );
      refused(result, 'test_lock.empty_manifest');
    },
  );

  test('upgrade-lock is allowed from non-open live story statuses', () async {
    final c = await story();
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    final manifestDigest =
        (c.events.last['report'] as Fields)['manifestDigest'];
    final t = await c.s.task(c.id);
    await c.s.write('block', c.id, agent: 'maker', reason: 'Waiting');
    await c.s.write(
      'upgrade-lock',
      c.id,
      agent: author,
      text: jsonEncode({
        'commit': other,
        'manifestDigest': manifestDigest,
        'files': [
          {'path': spec, 'task': t},
        ],
      }),
    );
    expect(c.status, 'blocked');
    expect(c.events.last['action'], 'upgrade-lock');
  });

  test('verifyCommittedStoreMatchesWorkingTree rejects dirty, added, or deleted store files', () async {
    final root = await sandbox();
    final planFile = File.fromUri(
      root.uri.resolve('.dandori/plans/p-test/plan.md'),
    );
    await planFile.parent.create(recursive: true);
    await planFile.writeAsString('committed plan\n');
    final lockFile = File.fromUri(root.uri.resolve('.dandori/.lock'));
    await lockFile.writeAsString('transient lock');

    final trees = Trees()
      ..add(other, {'.dandori/plans/p-test/plan.md': 'committed plan\n'}, []);
    trees.current = other;

    await verifyCommittedStoreMatchesWorkingTree(
      rootPath: root.path,
      source: trees,
      checkout: other,
    );

    // Modified tracked store file fails.
    await planFile.writeAsString('dirty plan\n');
    await expectLater(
      verifyCommittedStoreMatchesWorkingTree(
        rootPath: root.path,
        source: trees,
        checkout: other,
      ),
      throwsFormatException,
    );
    await planFile.writeAsString('committed plan\n');

    // Untracked extra store file fails.
    final extra = File.fromUri(
      root.uri.resolve('.dandori/plans/p-test/extra.md'),
    );
    await extra.writeAsString('extra\n');
    await expectLater(
      verifyCommittedStoreMatchesWorkingTree(
        rootPath: root.path,
        source: trees,
        checkout: other,
      ),
      throwsFormatException,
    );
    await extra.delete();

    // Missing committed store file fails.
    await planFile.delete();
    await expectLater(
      verifyCommittedStoreMatchesWorkingTree(
        rootPath: root.path,
        source: trees,
        checkout: other,
      ),
      throwsFormatException,
    );
  });
}
