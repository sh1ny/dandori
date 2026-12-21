@Timeout(Duration(minutes: 5))
library;

import 'support/git_checkout.dart';
import 'support/readable_store.dart';

void main() {
  test('a checkout which fits legacy paths refuses an over-budget destination before moving', () async {
    final base = await sandbox();
    final prefix = base.resolveSymbolicLinksSync();
    const targetLength = 174;
    expect(prefix.length, lessThan(targetLength - 3));
    final root = Directory(
      '$prefix${Platform.pathSeparator}😀${'a' * (targetLength - prefix.length - 3)}',
    )..createSync();
    final c = Checkout(root);
    final title = 'x' * 32;
    c.put(oldRoot, document(plan(title: title)));
    final before = c.files();
    final stem = '$title-p-12345678';
    expect(c.at('$plans/$stem/$stem.md').path.length, greaterThan(259));
    for (final preview in [true, false]) {
      final r = await c.migrate(preview: preview, code: 1);
      expect(
        rows(
          jsonDecode(r.out) as Fields,
          'errors',
        ).any((e) => e['location'].toString().contains(stem)),
        isTrue,
      );
      expect(c.files(), before);
    }
  }, skip: !Platform.isWindows);

  test(
    'a committed user index blocks migration before any move',
    () => withCheckout(
      verify: (source, git, start, reviewed, h, m) async {
        final c = Checkout(
          Directory(await git(['rev-parse', '--show-toplevel'])),
        );
        c.at('$plans/fixture/plan.md').parent.deleteSync(recursive: true);
        final original = c.put(oldRoot, document(plan())).readAsBytesSync();
        final user = c.put(indexPath, 'private catalog\r\n');
        await git(['add', '-A', '--', plans, indexPath]);
        final tree = await git(['write-tree']);
        final prior = await git([
          'commit-tree',
          tree,
          '-p',
          m,
          '-m',
          'User index',
        ]);
        await git(['update-ref', 'HEAD', prior]);
        final entry = (await source.tree(prior))[indexPath]!;
        for (final preview in [true, false]) {
          diagnostic(
            await c.migrate(preview: preview, code: 1),
            'store.index_occupied',
            path: indexPath,
          );
          expect(user.readAsBytesSync(), await source.blob(entry.object));
          expect(c.at(oldRoot).readAsBytesSync(), original);
          expect(c.at(newRoot).existsSync(), isFalse);
        }
        final saved = user.renameSync(c.at('.dandori/catalog.md').path);
        await git(['add', '-A', '--', '.dandori/catalog.md', indexPath]);
        final moved = await git(['write-tree']);
        final clear = await git([
          'commit-tree',
          moved,
          '-p',
          prior,
          '-m',
          'Keep catalog',
        ]);
        await git(['update-ref', 'HEAD', clear]);
        await c.migrate();
        expect(saved.readAsBytesSync(), await source.blob(entry.object));
        expect(c.at(newRoot).readAsBytesSync(), original);
        expect(user.readAsStringSync(), contains(planId));
      },
    ),
  );
  test(
    'preview reports directory moves, inherited paths and final identity mappings without mutation',
    () => inStore((c) async {
      c.put(oldTask, document(work(first)));
      c.put(oldRoot, document(plan()));
      final before = c.files();
      final a = await c.migrate(preview: true);
      final b = await c.migrate(preview: true);
      expect(a.out, b.out);
      final output = jsonEncode(data(a));
      for (final path in [
        oldRoot,
        oldTask,
        newRoot,
        newTask,
        '$plans/.moving-$parcel',
        indexPath,
      ]) {
        expect(output, contains(path));
      }
      expect(output, contains('"$planId"'));
      expect(output, contains('"$first"'));
      final plain = await c.migrate(preview: true, json: false);
      for (final path in [oldRoot, oldTask, newRoot, newTask]) {
        expect(plain.out, contains(path));
      }
      expect(c.files(), before);
    }),
  );
  test(
    'pending release and unimported edits cannot be repaired by maintenance',
    () => inStore((c) async {
      final scene = await released();
      final root = c.put(
        '$plans/${scene.id}/plan.md',
        encodeMarkdown(scene.s.item(scene.id)),
      );
      for (final preview in [true, false]) {
        final before = c.files();
        await c.migrate(preview: preview, code: 1, runner: scene.s.runner);
        expect(c.files(), before);
      }
      root.parent.deleteSync(recursive: true);
      c.put(
        oldRoot,
        document(plan(status: 'draft'))
            .replaceFirst('Find delayed parcels.', 'Edited.'),
      );
      final dirty = c.files();
      diagnostic(await c.migrate(code: 1), 'seal.unimported_edits');
      expect(c.files(), dirty);
    }),
  );
  test(
    'configuration drift stops migration before the first move',
    () => inStore((c) async {
      c.put(oldRoot, document(plan()));
      final before = c.files();
      final runner = await loadWorkflow(
        rereadSources: () async => [source('extra', 'late.yaml')],
      );
      diagnostic(
        await c.migrate(code: 1, runner: runner),
        'workflow.configuration_changed',
      );
      expect(c.files(), before);
    }),
  );
}
