@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test(
    'cutover handles arriving roots and a clean post-merge rerun',
    () => inStore((c) async {
      c.put(oldRoot, document(plan()));
      c.put(oldTask, document(work(first)));
      await c.migrate();
      final firstPass = c.files();
      c.put(
        '$plans/$otherPlan/plan.md',
        document(plan(id: otherPlan, title: 'Next arrival')),
      );
      diagnostic(await c.run(['check'], code: 1), 'store.index_stale');
      await c.migrate();
      await c.index();
      await c.run(['check']);
      const arrived = 'next-arrival-p-12345678';
      final after = c.files();
      expect(after[newRoot], firstPass[newRoot]);
      expect(after[newTask], firstPass[newTask]);
      expect(after, contains('$plans/$arrived/$arrived.md'));
      final rows = c.at(indexPath).readAsLinesSync();
      for (final id in [planId, otherPlan]) {
        expect(rows.where((line) => line.contains(id)), hasLength(1));
      }
      final dry = data(await c.migrate(preview: true));
      expect(dry['operations'], isEmpty);
      await c.migrate();
      expect(c.files(), after);
    }),
  );
}
