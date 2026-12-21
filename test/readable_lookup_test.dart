@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test(
    'decoded ID beats slug order and suffix ambiguity',
    () => inStore((c) async {
      c.put(newRoot, document(plan()));
      c.put(newTask, document(work(first)));
      const stem = 'aardvark-p-12345678';
      c.put(
        '$plans/$stem/$stem.md',
        document(plan(id: otherPlan, title: 'Aardvark')),
      );
      expect(rows(data(await c.run(['list'])), 'items').map((r) => r['id']), [
        planId,
        first,
        otherPlan,
      ]);
      for (final id in [first, 't-44444444', '44444444']) {
        expect(data(await c.run(['show', id]))['id'], first);
      }
      diagnostic(
        await c.run(['show', 'p-12345678'], code: 1),
        'discovery.ambiguous_id',
      );
      expect(data(await c.run(['show', 'p-12345678a']))['id'], otherPlan);
      await c.run(['show', 'aardvark'], code: 2);
      c.put(oldRoot, document(plan()));
      diagnostic(await c.run(['check'], code: 1), 'graph.duplicate_id');
    }),
  );
  test(
    'a valid-looking child in the wrong root cannot become its child',
    () => inStore((c) async {
      c.put(newRoot, document(plan()));
      c.put('$plans/$otherPlan/plan.md', document(plan(id: otherPlan)));
      c.put(newTask, document(work(first, parent: otherPlan)));
      diagnostic(await c.run(['check'], code: 1), 'store.misplaced');
      c.put(newTask, document(work(second)));
      diagnostic(await c.run(['check'], code: 1), 'store.filename_mismatch');
    }),
  );
}
