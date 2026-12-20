@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/guarded_commit.dart' show ReadOnlyStore;
import 'package:dandori/src/store.dart';

import 'support/guard.dart';
import 'support/native.dart';

class _RacedFirstCreateStore implements Store {
  _RacedFirstCreateStore(this.inner, this.onBeforePrepare);

  final Store inner;
  final Future<void> Function() onBeforePrepare;

  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) =>
      inner.locked((snapshot) async {
        await onBeforePrepare();
        return await use(snapshot);
      });
}

void main() {
  test('ReadOnlyStore blocks writes and forwards DiagnosticSnapshot', () async {
    final root = await sandbox();
    final store = markdownStore(root.path);
    final readOnly = ReadOnlyStore(store);

    await readOnly.locked((s) async {
      expect(s, isA<DiagnosticSnapshot>());
      final diag = s as DiagnosticSnapshot;
      expect(diag.storeExists, isFalse);
      expect(diag.storeDiagnostics, isEmpty);
      expect(s.list(), isEmpty);
      await expectLater(s.create(plan()), throwsStateError);
      await expectLater(s.replace(planId, '0' * 64, plan()), throwsStateError);
    });
    expect(
      await Directory.fromUri(root.uri.resolve('.dandori/')).exists(),
      isFalse,
    );
  });

  test('first-create race through engine reports store.snapshot_changed with exit 1', () async {
    final root = await sandbox();
    final realStore = markdownStore(root.path);
    var raced = false;
    final store = _RacedFirstCreateStore(realStore, () async {
      if (raced) return;
      raced = true;
      await markdownStore(root.path)
          .locked((winner) => winner.create(plan(id: otherPlan)));
    });

    final s = Session();
    final runner = await loadWorkflow(rereadSources: () async => const []);
    final result = await command(runner, store, s, [
      'create',
      '--kind',
      'plan',
      '--person',
      owner,
      '--agent',
      author,
      '--summary',
      'Late root',
      '--text-file',
      '-',
    ], text: body(proposal()));
    refused(result, 'store.snapshot_changed');
    expect(result.code, 1);
    await realStore.locked((fresh) async {
      expect(fresh.list().map((r) => idOf(r.item)), [otherPlan]);
    });
  });

  test('first-create race with simultaneous config drift reports workflow.configuration_changed under lock', () async {
    final root = await sandbox();
    final realStore = markdownStore(root.path);
    var raced = false;
    final store = _RacedFirstCreateStore(realStore, () async {
      if (raced) return;
      raced = true;
      await markdownStore(root.path)
          .locked((winner) => winner.create(plan(id: otherPlan)));
    });

    final held = <bool>[];
    final s = Session();
    final runner = await loadWorkflow(
      rereadSources: () async {
        try {
          await markdownStore(root.path).locked((_) async {});
          held.add(false);
        } on StorageException {
          held.add(true);
        }
        return [source('drifted', 'late.yaml')];
      },
    );
    final result = await command(runner, store, s, [
      'create',
      '--kind',
      'plan',
      '--person',
      owner,
      '--agent',
      author,
      '--summary',
      'Late root',
      '--text-file',
      '-',
    ], text: body(proposal()));
    refused(result, 'workflow.configuration_changed');
    expect(result.code, 1);
    expect(held, [true]);
    await realStore.locked((fresh) async {
      expect(fresh.list().map((r) => idOf(r.item)), [otherPlan]);
    });
  });
}
