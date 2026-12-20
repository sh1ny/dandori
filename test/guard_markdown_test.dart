@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/store.dart';

import 'support/native.dart';
import 'support/guard.dart';

void main() {
  test(
    'a different ID winning lazy initialization invalidates the empty view',
    () async {
      final root = await sandbox();
      final store = markdownStore(root.path);
      await expectLater(
        store.locked((empty) async {
          expect(empty.list(), isEmpty);
          await store.locked((winner) => winner.create(plan(id: otherPlan)));
          return empty.create(plan());
        }),
        throwsA(isA<StorageException>()),
      );
      await store.locked((fresh) async {
        expect(fresh.list().map((row) => idOf(row.item)), [otherPlan]);
      });
      expect(await record(root).exists(), false);
    },
  );
  test('same-ID contender cannot replace the winning root', () async {
    final root = await sandbox();
    final store = markdownStore(root.path);
    await expectLater(
      store.locked((empty) async {
        await store.locked((winner) => winner.create(plan(title: 'First')));
        return empty.create(plan(title: 'Late'));
      }),
      throwsA(isA<StorageException>()),
    );
    expect(
      decodeMarkdown(await record(root).readAsString()).item.title,
      'First',
    );
  });
  test('first live configuration check excludes another session, previews stay lazy', () async {
    final root = await sandbox();
    final store = markdownStore(root.path);
    final s = Session();
    final held = <bool>[];
    final runner = await loadWorkflow(
      rereadSources: () async {
        try {
          await markdownStore(root.path).locked((_) async {});
          held.add(false);
        } on StorageException {
          held.add(true);
        }
        return [];
      },
    );
    final args = [
      'create',
      '--kind',
      'plan',
      '--person',
      owner,
      '--agent',
      author,
      '--summary',
      'First plan',
      '--text-file',
      '-',
    ];
    final dir = Directory.fromUri(root.uri.resolve('.dandori/'));
    expect(
      (await command(runner, store, s, [
        ...args,
        '--dry-run',
      ], text: body(proposal()))).code,
      0,
    );
    expect(
      (await command(runner, store, s, args, text: 'invalid')).code,
      isNot(0),
    );
    expect(await dir.exists(), false);
    final result = await command(
      runner,
      store,
      s,
      args,
      text: body(proposal()),
    );
    expect(result.code, 0, reason: result.out);
    expect(held.last, true);
    await store.locked((fresh) async {
      expect(fresh.list().single.revision, data(result)['revision']);
    });
  });
  test(
    'CRLF is canonical but a late on-disk edit wins and releases the lock',
    () async {
      final root = await sandbox();
      final store = markdownStore(root.path);
      final row = await store.locked((s) => s.create(plan(status: 'draft')));
      final path = record(root);
      await path.writeAsString(
        (await path.readAsString())
            .replaceAll('\r\n', '\n')
            .replaceAll('\n', '\r\n'),
      );
      final winner = encodeMarkdown(plan(title: 'New', status: 'draft'));
      await expectLater(
        store.locked((s) async {
          expect(s.get(planId)!.revision, row.revision);
          await path.writeAsString(winner);
          return s.replace(planId, row.revision, row.item);
        }),
        throwsA(isA<StaleRevisionException>()),
      );
      await store.locked((s) async {
        expect(s.get(planId)!.item.title, 'New');
      });
      expect(await path.readAsString(), winner);
    },
  );
}
