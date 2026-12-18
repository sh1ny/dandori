import 'package:dandori/src/cli.dart';
import 'package:dandori/src/store.dart';

import 'support/native.dart';

class _ThrowingFormatStore implements Store {
  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) async {
    throw const FormatException('unrelated format failure');
  }
}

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

  test('store creation writes .dandori/.gitignore containing .lock', () async {
    final root = await sandbox();
    final store = markdownStore(root.path);
    await store.locked((snapshot) => snapshot.create(plan()));

    final gitignore = File.fromUri(root.uri.resolve('.dandori/.gitignore'));
    expect(gitignore.existsSync(), isTrue);
    expect(gitignore.readAsStringSync(), '.lock\n');
  });

  test(
    'StaleRevisionException is distinct from generic FormatException',
    () async {
      final root = await sandbox();
      final store = markdownStore(root.path);
      final initial = plan(status: 'draft');
      await store.locked((snapshot) => snapshot.create(initial));

      await expectLater(
        store.locked((snapshot) => snapshot.replace(planId, '0' * 64, initial)),
        throwsA(isA<StaleRevisionException>()),
      );

      await expectLater(
        runDandori(
          ['check', '--json'],
          store: _ThrowingFormatStore(),
          now: () => DateTime.utc(2028, 3, 1),
          terminal: Session(),
          readText: (_) async => const [],
        ),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test(
    'extractRootFlag preserves --root when passed as another option value',
    () {
      final extracted = extractRootFlag([
        'create',
        '--root',
        '/tmp/project',
        '--kind',
        'plan',
        '--summary',
        '--root',
        '--person',
        'alex',
        '--text-file',
        '-',
      ]);
      expect(extracted.error, isNull);
      expect(extracted.root, '/tmp/project');
      expect(extracted.forwarded, [
        'create',
        '--kind',
        'plan',
        '--summary',
        '--root',
        '--person',
        'alex',
        '--text-file',
        '-',
      ]);

      final reasonValue = extractRootFlag([
        'drop',
        planId,
        '--person',
        'alex',
        '--revision',
        'rev',
        '--reason',
        '--root',
      ]);
      expect(reasonValue.error, isNull);
      expect(reasonValue.root, isNull);
      expect(reasonValue.forwarded, [
        'drop',
        planId,
        '--person',
        'alex',
        '--revision',
        'rev',
        '--reason',
        '--root',
      ]);
    },
  );
}
