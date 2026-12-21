@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test(
    'nested children use the real root, not intermediate directories',
    () => inStore((c) async {
      c.put(newRoot, document(plan()));
      await c.store.locked((s) async {
        await s.create(work(epicId));
        await s.create(work(storyId, parent: epicId));
        await s.create(work(first, parent: storyId));
      });
      expect(
        c.files().keys,
        containsAll([
          newTask,
          '$plans/$parcel/epics/delivery-epic-e-22222222.md',
          '$plans/$parcel/stories/delivery-story-s-33333333.md',
        ]),
      );
      expect(data(await c.run(['show', first]))['id'], first);
    }),
  );
  for (final legacy in [true, false]) {
    test(
      'release repair inherits legacy=$legacy without duplicating siblings',
      () => inStore((c) async {
        final scene = await released(
          input: brief(bullets: ['simple | Read.', 'simple | Send.']),
        );
        final items = children(scene);
        final stem = legacy
            ? scene.id
            : 'reject-duplicates-${scene.id.substring(0, 10)}';
        final folder = '$plans/$stem';
        final file = c.put(
          '$folder/${legacy ? 'plan' : stem}.md',
          encodeMarkdown(scene.s.item(scene.id)),
        );
        String child(Item item, String slug) =>
            '$folder/tasks/${legacy ? idOf(item) : '$slug-${idOf(item).substring(0, 10)}'}.md';
        final sibling = c.put(
          child(items.first, 'read'),
          encodeMarkdown(items.first).replaceAll('\n', '\r\n'),
        );
        final kept = sibling.readAsBytesSync();
        await c.run(
          edit(decodeMarkdown(file.readAsStringSync())),
          text: 'Repaired',
          runner: scene.s.runner,
        );
        expect(sibling.readAsBytesSync(), kept);
        expect(
          c.at(child(items.last, 'send')).readAsStringSync(),
          encodeMarkdown(items.last),
        );
        expect(
          c.files().keys.where((p) => p.contains('/tasks/')),
          hasLength(2),
        );
      }),
    );
  }
}
