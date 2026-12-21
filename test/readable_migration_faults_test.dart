@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/discovery.dart' show renderListPlain;
import 'package:dandori/src/store.dart' show MarkdownStore, StorageException;

import 'support/readable_store.dart';

void main() {
  test('real migrate-store fault between renames stops and resumes cleanly', () async {
    final c = Checkout(await sandbox());
    final origRoot = c.put(oldRoot, document(plan())).readAsBytesSync();
    final origTask = c.put(oldTask, document(work(first))).readAsBytesSync();
    final config = await loadWorkflow();

    var renameCalls = 0;
    final faulty = MarkdownStore(
      c.root.path,
      codec: config.codec,
      faultHook: (op, path) {
        if (op == 'migrate.rename') {
          renameCalls++;
          if (renameCalls == 3) {
            throw const StorageException(
              'Injected rename fault on step 3',
              location: 'migrate-store',
            );
          }
        }
      },
    );

    final interrupted = await command(config, faulty, c.session, [
      'migrate-store',
      ...delegate,
    ], json: true);
    expect(interrupted.code, 3, reason: interrupted.out);
    diagnostic(interrupted, 'store.migration_interrupted');
    final interruptedData = data(interrupted);
    expect(
      interruptedData['failedOp'],
      '$plans/.moving-$parcel/tasks/$first.md -> $plans/.moving-$parcel/tasks/$delivery.md',
    );
    expect(
      interruptedData['lastConfirmed'],
      '$plans/.moving-$parcel/plan.md -> $plans/.moving-$parcel/$parcel.md',
    );
    // Store is now in a valid pending staging prefix.
    diagnostic(await c.run(['check'], code: 1), 'store.migration_pending');
    expect(data(await c.run(['show', first]))['id'], first);

    // Resuming with a healthy store converges to exact final bytes.
    await c.migrate();
    await c.run(['check']);
    expect(c.at(newRoot).readAsBytesSync(), origRoot);
    expect(c.at(newTask).readAsBytesSync(), origTask);
  });

  test('lost acknowledgement reports last confirmed step without guessing undo and resumes', () async {
    final c = Checkout(await sandbox());
    final origRoot = c.put(oldRoot, document(plan())).readAsBytesSync();
    final origTask = c.put(oldTask, document(work(first))).readAsBytesSync();
    final config = await loadWorkflow();

    var ackCalls = 0;
    final lostAck = MarkdownStore(
      c.root.path,
      codec: config.codec,
      faultHook: (op, path) {
        if (op == 'migrate.ack') {
          ackCalls++;
          if (ackCalls == 2) {
            throw const StorageException(
              'Acknowledgement lost after rename',
              location: 'migrate-store',
            );
          }
        }
      },
    );

    final result = await command(config, lostAck, c.session, [
      'migrate-store',
      ...delegate,
    ], json: true);
    expect(result.code, 3, reason: result.out);
    diagnostic(result, 'store.migration_interrupted');
    // Step 1 (rename_dir) was confirmed; step 2 (plan.md -> parcel.md) lost
    // its ack, so structured fields report step 1 as lastConfirmed and step 2
    // as failedOp.
    final lostAckData = data(result);
    expect(
      lostAckData['lastConfirmed'],
      '$plans/$planId -> $plans/.moving-$parcel',
    );
    expect(
      lostAckData['failedOp'],
      '$plans/.moving-$parcel/plan.md -> $plans/.moving-$parcel/$parcel.md',
    );
    // The rename that happened before the lost ack is preserved on disk.
    expect(c.at('$plans/.moving-$parcel/$parcel.md').existsSync(), isTrue);

    // Resuming finishes cleanly.
    await c.migrate();
    await c.run(['check']);
    expect(c.at(newRoot).readAsBytesSync(), origRoot);
    expect(c.at(newTask).readAsBytesSync(), origTask);
  });

  test(
    'symlink inside a folder migration renames is rejected with store.symlink',
    () async {
      final root = await sandbox();
      final c = Checkout(root);
      c.put(oldRoot, document(plan()));
      final outside = File.fromUri(root.uri.resolve('outside.md'))
        ..writeAsStringSync(document(work(first)));
      final tasksDir = Directory.fromUri(
        root.uri.resolve('$plans/$planId/tasks'),
      )..createSync(recursive: true);
      Link('${tasksDir.path}/$first.md').createSync(outside.path);

      final before = outside.readAsBytesSync();
      diagnostic(await c.migrate(code: 1), 'store.symlink');
      expect(c.at(oldRoot).existsSync(), isTrue);
      expect(outside.readAsBytesSync(), before);
    },
    skip: Platform.isWindows,
  );

  test('Windows junction inside a folder migration renames is rejected with store.symlink', () async {
    final root = await sandbox();
    final c = Checkout(root);
    c.put(oldRoot, document(plan()));
    final outside = Directory.fromUri(root.uri.resolve('outside'))
      ..createSync(recursive: true);
    File.fromUri(outside.uri.resolve('$first.md'))
        .writeAsStringSync(document(work(first)));
    final junctionPath =
        '${Directory.fromUri(root.uri.resolve('$plans/$planId')).path}\\tasks';
    final mklink = Process.runSync('cmd', [
      '/c',
      'mklink',
      '/J',
      junctionPath,
      outside.path,
    ]);
    expect(mklink.exitCode, 0, reason: '${mklink.stdout} ${mklink.stderr}');

    diagnostic(await c.migrate(code: 1), 'store.symlink');
    expect(c.at(oldRoot).existsSync(), isTrue);
  }, skip: !Platform.isWindows);

  test('refusal after a confirmed rename returns exit 3 and leaves resumable staging', () async {
    final c = Checkout(await sandbox());
    final origRoot = c.put(oldRoot, document(plan())).readAsBytesSync();
    final origTask = c.put(oldTask, document(work(first))).readAsBytesSync();
    final config = await loadWorkflow();

    var ackCalls = 0;
    final racing = MarkdownStore(
      c.root.path,
      codec: config.codec,
      faultHook: (op, path) {
        if (op == 'migrate.ack') {
          ackCalls++;
          // After step 1 (dir moved to .moving-<parcel>) is confirmed,
          // occupy step 2's target so step 2 refuses with store.target_occupied
          // and exit 3.
          if (ackCalls == 1) {
            c.put('$plans/.moving-$parcel/$parcel.md', 'occupied');
          }
        }
      },
    );

    final result = await command(config, racing, c.session, [
      'migrate-store',
      ...delegate,
    ], json: true);
    expect(result.code, 3, reason: result.out);
    diagnostic(result, 'store.target_occupied');
    // Remove the intruder and resume cleanly.
    c.at('$plans/.moving-$parcel/$parcel.md').deleteSync();
    await c.migrate();
    await c.run(['check']);
    expect(c.at(newRoot).readAsBytesSync(), origRoot);
    expect(c.at(newTask).readAsBytesSync(), origTask);
  });

  test(
    'reindex preview agrees with live reindex on leftover temp without sweeping',
    () => inStore((c) async {
      c.put(newRoot, document(plan()));
      final leftover = c.put(
        '$plans/$parcel/.dandori-tmp-0123456789abcdef.tmp',
        'stale',
      );
      await c.index(preview: true);
      expect(leftover.existsSync(), isTrue);
      await c.index();
      expect(leftover.existsSync(), isFalse);
      await c.run(['check']);
    }),
  );

  test('reopenAndVerifyMigration returns exit 3 when post-move verification detects corruption', () async {
    final c = Checkout(await sandbox());
    c.put(oldRoot, document(plan()));
    final config = await loadWorkflow();

    var ackCount = 0;
    final tampered = MarkdownStore(
      c.root.path,
      codec: config.codec,
      faultHook: (op, path) {
        if (op == 'migrate.ack') {
          ackCount++;
          // After final directory publication (step 3: .moving-<parcel> -> <parcel>),
          // drop an unexpected file into the migrated root so reopenAndVerifyMigration
          // catches fresh storeDiagnostics and returns exit 3.
          if (ackCount == 3) {
            c.put('$plans/$parcel/unexpected.txt', 'tampered');
          }
        }
      },
    );

    final result = await command(config, tampered, c.session, [
      'migrate-store',
      ...delegate,
    ], json: true);
    expect(result.code, 3, reason: result.out);
    diagnostic(result, 'store.layout');
  });

  test(
    'exact rule IDs for occupied target, invalid staging, edit during staging, pending release, orphan legacy folder and leftover temp',
    () => inStore((c) async {
      // Refused pending release.
      final scene = await released();
      final pendingRoot = c.put(
        '$plans/${scene.id}/plan.md',
        encodeMarkdown(scene.s.item(scene.id)),
      );
      diagnostic(
        await c.migrate(code: 1, runner: scene.s.runner),
        'release.pending',
      );
      pendingRoot.parent.deleteSync(recursive: true);

      // Foreign staging content.
      c.put(oldRoot, document(plan()));
      c.put('$plans/.moving-$parcel/plan.md', 'foreign staging content');
      diagnostic(await c.migrate(code: 1), 'store.staging_invalid');
      Directory(c.at('$plans/.moving-$parcel').path)
          .deleteSync(recursive: true);

      // Impossible staging prefix (child renamed before plan.md).
      c.at(oldRoot).parent.renameSync(c.at('$plans/.moving-$parcel').path);
      c.put('$plans/.moving-$parcel/tasks/$delivery.md', document(work(first)));
      diagnostic(await c.migrate(code: 1), 'store.staging_invalid');
      Directory(c.at('$plans/.moving-$parcel/tasks').path)
          .deleteSync(recursive: true);

      // Edit during valid staging prefix refuses with store.migration_pending.
      final stagedRoot = c.at('$plans/.moving-$parcel/plan.md');
      diagnostic(
        await c.run(
          edit(decodeMarkdown(stagedRoot.readAsStringSync())),
          text: 'Blocked edit',
          code: 1,
        ),
        'store.migration_pending',
      );

      // Finish staging cleanly, then test orphan legacy folder (store.root_missing).
      await c.migrate();
      c.put(oldTask, document(work(second)));
      diagnostic(await c.migrate(code: 1), 'store.root_missing');
      Directory(c.at('$plans/$planId').path).deleteSync(recursive: true);

      // Leftover temp file is refused during maintenance (not swept).
      final leftover = c.put(
        '$plans/$parcel/.dandori-tmp-0123456789abcdef.tmp',
        'stale',
      );
      diagnostic(await c.migrate(preview: true, code: 1), 'store.layout');
      expect(leftover.existsSync(), isTrue);
      leftover.deleteSync();
      await c.run(['check']);
    }),
  );

  test('renderListPlain escapes backslashes and bidi controls and aligns non-ASCII widths', () {
    final text = renderListPlain([
      {
        'id': first,
        'kind': 'éé',
        'status': '😀ok',
        'title': 'Path\\dir \u202eRTL',
      },
      {'id': second, 'kind': 'task', 'status': 'open', 'title': 'Plain'},
    ]);
    final lines = const LineSplitter().convert(text);
    expect(lines, hasLength(3));
    expect(lines[1], contains(r'Path\\dir \u202eRTL'));
    expect(lines[1], isNot(contains('\u202e')));
    // '😀ok' has 3 scalar values (4 UTF-16 units); STATUS header has 6 -> 3 spaces pad.
    expect(lines[1], contains('😀ok   '));
  });

  test('post-move index refresh refusal returns exit 3 after verified moves', () async {
    final c = Checkout(await sandbox());
    final origRoot = c.put(oldRoot, document(plan())).readAsBytesSync();
    final config = await loadWorkflow();

    var ackCount = 0;
    final racingIndex = MarkdownStore(
      c.root.path,
      codec: config.codec,
      faultHook: (op, path) {
        if (op == 'migrate.ack') {
          ackCount++;
          // After final directory publication (step 3), drop a user-owned
          // INDEX.md so fresh.refreshIndex() refuses with store.index_occupied
          // and reopenAndVerifyMigration returns exit 3.
          if (ackCount == 3) {
            c.put(indexPath, 'user file raced in after moves\n');
          }
        }
      },
    );

    final result = await command(config, racingIndex, c.session, [
      'migrate-store',
      ...delegate,
    ], json: true);
    expect(result.code, 3, reason: result.out);
    diagnostic(result, 'store.index_occupied', path: indexPath);
    expect(c.at(newRoot).readAsBytesSync(), origRoot);
  });
}
