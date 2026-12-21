import 'package:dandori/src/store.dart';

import 'support/native.dart';

void main() {
  test(
    'sweeps stale store temp files under project lock without breaking check',
    () async {
      final root = await sandbox();
      final store = markdownStore(root.path);
      await store.locked((snapshot) async {
        await snapshot.create(plan());
        await snapshot.create(work(first));
      });
      final reindexed = await runDandori(
        ['reindex', '--json'],
        store: store,
        now: () => DateTime.utc(2028, 3, 1),
        terminal: Session(),
        readText: (_) async => const [],
      );
      expect(reindexed.code, 0, reason: reindexed.out);

      final planDir = record(root).parent;
      final stalePlanTemp = File.fromUri(
        planDir.uri.resolve('.dandori-tmp-0123456789abcdef.tmp'),
      );
      final staleTaskTemp = File.fromUri(
        planDir.uri.resolve('tasks/.dandori-tmp-fedcba9876543210.tmp'),
      );
      await stalePlanTemp.writeAsString('partial write');
      await staleTaskTemp.writeAsString('partial write');

      final result = await runDandori(
        ['check', '--json'],
        store: store,
        now: () => DateTime.utc(2028, 3, 1),
        terminal: Session(),
        readText: (_) async => const [],
      );
      expect(result.code, 0, reason: result.out);
      expect(stalePlanTemp.existsSync(), isFalse);
      expect(staleTaskTemp.existsSync(), isFalse);
    },
  );

  test(
    'non-create commands refuse a missing store without creating .dandori',
    () async {
      final root = await sandbox();
      final missing = Directory.fromUri(root.uri.resolve('missing/nested/'));

      for (final args in [
        ['check'],
        ['list'],
        ['show', planId],
        ['next'],
      ]) {
        final result = await runDandori(
          [...args, '--json'],
          store: markdownStore(missing.path),
          now: () => DateTime.utc(2028, 3, 1),
          terminal: Session(),
          readText: (_) async => const [],
        );
        expect(result.code, 1, reason: '$args: ${result.out}');
        final body = jsonDecode(result.out) as Map<String, Object?>;
        final errors = (body['errors'] as List).cast<Map<String, Object?>>();
        expect(errors.first['rule'], 'store.not_found');
        expect(missing.existsSync(), isFalse);
        expect(
          Directory.fromUri(missing.uri.resolve('.dandori/')).existsSync(),
          isFalse,
        );
      }
    },
  );

  test('writes .dandori/.gitignore only on first initialization and preserves existing state on replace', () async {
    final root = await sandbox();
    final initial = plan(status: 'draft');
    await seed(root, initial);
    final gitignore = File.fromUri(root.uri.resolve('.dandori/.gitignore'));
    expect(gitignore.existsSync(), isFalse);

    final store = markdownStore(root.path);
    final rev = digest(document(initial));
    final updated = change(initial, text: {'Why': 'Updated goal.'});
    history(updated).add(event('edit', 'draft', extra: {'section': 'Why'}));
    await store.locked((snapshot) => snapshot.replace(planId, rev, updated));
    expect(gitignore.existsSync(), isFalse);

    await gitignore.writeAsString('.lock\ncustom\n');
    final rev2 = digest(document(updated));
    final updated2 = change(updated, text: {'Why': 'Second goal.'});
    history(updated2).add(event('edit', 'draft', extra: {'section': 'Why'}));
    await store.locked((snapshot) => snapshot.replace(planId, rev2, updated2));
    expect(gitignore.readAsStringSync(), '.lock\ncustom\n');
  });

  test('first-create reloads store under lock before writing', () async {
    final root = await sandbox();
    final store = markdownStore(root.path);
    final existing = change(
      plan(status: 'draft'),
      fields: {'summary': 'Concurrent winner'},
    );
    final competing = change(
      plan(status: 'draft'),
      fields: {'summary': 'Late writer'},
    );

    await expectLater(
      store.locked((snapshot) async {
        await seed(root, existing);
        return snapshot.create(competing);
      }),
      throwsA(isA<StorageException>()),
    );

    final persisted = await File.fromUri(
      root.uri.resolve('.dandori/plans/$planId/plan.md'),
    ).readAsString();
    expect(persisted, contains('Concurrent winner'));
    expect(persisted, isNot(contains('Late writer')));
  });

  test(
    'MarkdownStore.replace throws StaleRevisionException on revision mismatch',
    () async {
      final root = await sandbox();
      final store = markdownStore(root.path);
      final initial = plan(status: 'draft');
      await store.locked((snapshot) => snapshot.create(initial));

      await expectLater(
        store.locked((snapshot) => snapshot.replace(planId, '0' * 64, initial)),
        throwsA(isA<StaleRevisionException>()),
      );
    },
  );
}
