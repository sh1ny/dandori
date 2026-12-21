@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test('readable root symlink is rejected with store.symlink', () async {
    final root = await sandbox();
    final outside = Directory.fromUri(root.uri.resolve('outside'))
      ..createSync(recursive: true);
    final outsideDoc = File.fromUri(outside.uri.resolve('$parcel.md'));
    outsideDoc.writeAsStringSync(document(plan()));

    final linkPath = Directory.fromUri(root.uri.resolve('$plans/$parcel')).path;
    Directory.fromUri(root.uri.resolve(plans)).createSync(recursive: true);
    Link(linkPath).createSync(outside.path);

    final c = Checkout(root);
    diagnostic(await c.run(['check'], code: 1), 'store.symlink');
  }, skip: Platform.isWindows);

  test(
    'Windows junction in place of readable root is rejected with store.symlink',
    () async {
      final root = await sandbox();
      final outside = Directory.fromUri(root.uri.resolve('outside'))
        ..createSync(recursive: true);
      File.fromUri(outside.uri.resolve('$parcel.md'))
          .writeAsStringSync(document(plan()));

      final plansDir = Directory.fromUri(root.uri.resolve(plans))
        ..createSync(recursive: true);
      final junctionPath = '${plansDir.path}\\$parcel';
      final mklink = Process.runSync('cmd', [
        '/c',
        'mklink',
        '/J',
        junctionPath,
        outside.path,
      ]);
      expect(mklink.exitCode, 0, reason: '${mklink.stdout} ${mklink.stderr}');

      final c = Checkout(root);
      diagnostic(await c.run(['check'], code: 1), 'store.symlink');
    },
    skip: !Platform.isWindows,
  );

  test(
    'case-only alias of an existing stem is rejected with store.case_alias',
    () => inStore((c) async {
      c.put(newRoot, document(plan()));
      c.put(newTask, document(work(first)));
      // Add a case-only alias for the task file in the same directory.
      final aliasTask = '$plans/$parcel/tasks/Delivery-task-t-44444444.md';
      c.put(aliasTask, document(work(second)));
      diagnostic(await c.run(['check'], code: 1), 'store.case_alias');

      // Also check a case-only alias for a root folder.
      c.at(aliasTask).deleteSync();
      const upperRoot = 'Parcel-tracking-p-12345678';
      c.put('$plans/$upperRoot/$upperRoot.md', document(plan(id: otherPlan)));
      diagnostic(await c.run(['check'], code: 1), 'store.case_alias');
    }),
  );

  test(
    'exact rule IDs for mixed root, duplicate, foreign child, occupied target and unknown show',
    () => inStore((c) async {
      // Mixed root: legacy child under readable root.
      c.put(newRoot, document(plan()));
      c.put('$plans/$parcel/tasks/$first.md', document(work(first)));
      diagnostic(await c.run(['check'], code: 1), 'store.mixed_layout');

      // Clean up mixed child, test unknown show rule IDs.
      c.at('$plans/$parcel/tasks/$first.md').deleteSync();
      diagnostic(
        await c.run(['show', 'aardvark'], code: 2),
        'discovery.prefix_syntax',
      );
      diagnostic(
        await c.run(['show', 'p-99999999'], code: 1),
        'discovery.not_found',
      );

      // Duplicate child and foreign child rule IDs.
      c.put(newTask, document(work(first)));
      c.put('$plans/$otherPlan/plan.md', document(plan(id: otherPlan)));
      c.put(
        '$plans/$parcel/tasks/foreign-task-t-55555555.md',
        document(work(second, parent: otherPlan)),
      );
      diagnostic(await c.run(['check'], code: 1), 'store.misplaced');
      c.at('$plans/$parcel/tasks/foreign-task-t-55555555.md').deleteSync();
      c.put('$plans/$otherPlan/tasks/$first.md', document(work(first)));
      diagnostic(await c.run(['check'], code: 1), 'graph.duplicate_id');
      c.at('$plans/$otherPlan/tasks/$first.md').deleteSync();

      // Occupied target: all 25 stem lengths (8..32 hex) occupied for a root.
      final targetId = 'p-${'a' * 32}';
      final hex = 'a' * 32;
      for (var len = 8; len <= 32; len++) {
        c
            .at('$plans/occupied-p-${hex.substring(0, len)}')
            .parent
            .createSync(recursive: true);
        Directory(c.at('$plans/occupied-p-${hex.substring(0, len)}').path)
            .createSync(recursive: true);
      }
      final occupiedItem = plan(
        id: targetId,
        title: 'Occupied',
        status: 'draft',
      );
      await expectLater(
        () => c.store.locked((s) => s.create(occupiedItem)),
        throwsA(isA<Exception>()),
      );
    }),
  );
}
