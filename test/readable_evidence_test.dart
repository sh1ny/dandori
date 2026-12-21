@Timeout(Duration(minutes: 5))
library;

import 'support/git_checkout.dart';
import 'support/readable_store.dart';

void main() {
  test(
    'actual test-lock and release history replay from byte-identical relocated records',
    () => inStore((c) async {
      final scene = await ready();
      await scene.submit();
      await scene.verdict();
      await scene.finish();
      expect(
        scene.events.map((e) => e['action']),
        containsAllInOrder([
          'lock-tests',
          'submit-code',
          'pass-code',
          'finish',
        ]),
      );
      final original = <String, List<int>>{};
      for (final row in scene.s.store.rows) {
        final item = row.item;
        final id = idOf(item);
        final parent = item.fields['parent'];
        final path = parent == null
            ? '$plans/$id/plan.md'
            : '$plans/$parent/tasks/$id.md';
        final text = encodeMarkdown(item);
        final file = c.put(
          path,
          parent == null ? text.replaceAll('\n', '\r\n') : text,
        );
        original[id] = file.readAsBytesSync();
      }
      scene.git.trees.clear();
      scene.git.blobs.clear();
      final calls = scene.git.calls;
      Future<Result> list() => c.run(['list'], runner: scene.s.runner);
      final before = await list();
      await c.migrate(runner: scene.s.runner);
      await c.run(['check'], runner: scene.s.runner);
      expect((await list()).out, before.out);
      final observed = <String, List<int>>{};
      for (final entry in c.files().entries.where(
        (e) => e.key.startsWith('$plans/'),
      )) {
        final stored = decodeMarkdown(
          utf8.decode(entry.value).replaceAll('\r\n', '\n'),
        );
        final id = idOf(stored.item);
        expect(observed.containsKey(id), isFalse);
        observed[id] = entry.value;
        expect(entry.key, isNot(contains(id)));
        expect(stored.item.fields['history'], history(scene.s.item(id)));
        expect(stored.item.fields['locks'], scene.s.item(id).fields['locks']);
      }
      expect(observed, original);
      expect(scene.git.calls, calls);
    }),
  );
  test(
    'Git still resolves old paths at the recorded commit, with the same blobs and modes',
    () => withCheckout(
      verify: (source, git, start, reviewed, h, m) async {
        final root = Directory(await git(['rev-parse', '--show-toplevel']));
        final c = Checkout(root);
        c.at('$plans/fixture/plan.md').parent.deleteSync(recursive: true);
        c.put(oldRoot, document(plan()).replaceAll('\n', '\r\n'));
        c.put(oldTask, document(work(first)));
        Future<String> save(String parent) async {
          await git(['add', '-A', '--', plans]);
          final tree = await git(['write-tree']);
          return git([
            'commit-tree',
            tree,
            '-p',
            parent,
            '-m',
            'Store fixture',
          ]);
        }

        final original = await save(m);
        await c.migrate();
        final moved = await source.tree(await save(original));
        final historical = await source.tree(original);
        for (final (from, to) in [(oldRoot, newRoot), (oldTask, newTask)]) {
          expect(moved, isNot(contains(from)));
          expect(moved[to], historical[from]!);
          expect(
            await source.blob(historical[from]!.object),
            c.at(to).readAsBytesSync(),
          );
        }
      },
    ),
  );
}
