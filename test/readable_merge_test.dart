@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test(
    'directory rename detection strands a legacy child under a readable root',
    () => inStore((c) async {
      c.put(newRoot, document(plan()));
      c.put(newTask, document(work(first)));
      const arrived = '$plans/$parcel/tasks/$second.md';
      const moved = '$plans/$parcel/tasks/arrival-t-55555555.md';
      final incoming = c.put(
        arrived,
        document(work(second, title: 'Arrival')).replaceAll('\n', '\r\n'),
      );
      final before = c.files();
      await c.run(['check'], code: 1);
      await c.run(
        edit(decodeMarkdown(c.at(newRoot).readAsStringSync())),
        text: 'Wait',
        code: 1,
      );
      final preview = jsonEncode(data(await c.migrate(preview: true)));
      expect(preview, contains(arrived));
      expect(preview, contains(moved));
      expect(preview, isNot(contains('.moving-')));
      expect(c.files(), before);
      await c.migrate();
      expect(incoming.existsSync(), isFalse);
      final after = c.files();
      expect(after[moved], before[arrived]);
      expect(after[newTask], before[newTask]);
      expect(after[newRoot], before[newRoot]);
      expect(data(await c.run(['show', second]))['id'], second);
      await c.run(['check']);
      await c.migrate();
      expect(c.files(), after);
    }),
  );
  test(
    'duplicate and foreign children never enter the recovery exception',
    () => inStore((c) async {
      c.put(newRoot, document(plan()));
      c.put(newTask, document(work(first)));
      c.put('$plans/$otherPlan/plan.md', document(plan(id: otherPlan)));
      for (final item in [work(first), work(second, parent: otherPlan)]) {
        final file = c.put(
          '$plans/$parcel/tasks/${idOf(item)}.md',
          document(item),
        );
        final before = c.files();
        await c.migrate(code: 1);
        expect(c.files(), before);
        file.deleteSync();
      }
    }),
  );
}
