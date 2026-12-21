@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  for (var cut = 0; cut <= 5; cut++) {
    final prefix = cut;
    test(
      'resume durable rename prefix $prefix without losing a record',
      () async {
        final c = Checkout(await sandbox());
        final folder = prefix == 0
            ? planId
            : prefix == 5
            ? parcel
            : '.moving-$parcel';
        final root = c.put(
          '$plans/$folder/${prefix < 2 ? 'plan' : parcel}.md',
          document(plan()),
        );
        final task = c.put(
          '$plans/$folder/tasks/${prefix < 3 ? first : delivery}.md',
          document(work(first)),
        );
        const later = 'delivery-task-t-55555555';
        final otherTask = c.put(
          '$plans/$folder/tasks/${prefix < 4 ? second : later}.md',
          document(work(second)),
        );
        final expected = {
          newRoot: root.readAsBytesSync(),
          newTask: task.readAsBytesSync(),
          '$plans/$parcel/tasks/$later.md': otherTask.readAsBytesSync(),
        };
        if (prefix > 0 && prefix < 5) {
          final before = c.files();
          diagnostic(
            await c.run(['check'], code: 1),
            'store.migration_pending',
          );
          expect(data(await c.run(['show', first]))['id'], first);
          diagnostic(await c.index(code: 1), 'store.migration_pending');
          await c.run(
            edit(decodeMarkdown(root.readAsStringSync())),
            text: 'No',
            code: 1,
          );
          expect(c.files(), before);
        }
        await c.migrate();
        await c.run(['check']);
        final moved = c.files();
        expect(moved..remove(indexPath), expected);
        final before = c.files();
        await c.migrate();
        expect(c.files(), before);
      },
    );
  }
  test(
    'an occupied target, foreign file or impossible staged suffix prevents all moves',
    () => inStore((c) async {
      c.put(oldRoot, document(plan()));
      for (final path in [
        '$plans/$parcel/$parcel.md',
        '$plans/$planId/extra.bin',
        '$plans/.moving-$parcel/plan.md',
      ]) {
        final collision = c.put(path, 'occupied');
        final before = c.files();
        await c.migrate(code: 1);
        expect(c.files(), before);
        collision.deleteSync();
        if (path != '$plans/$planId/extra.bin') collision.parent.deleteSync();
      }
      c.at(oldRoot).parent.renameSync(c.at('$plans/.moving-$parcel').path);
      c.put('$plans/.moving-$parcel/tasks/$delivery.md', document(work(first)));
      final before = c.files();
      await c.migrate(code: 1);
      expect(c.files(), before);
    }),
  );
}
