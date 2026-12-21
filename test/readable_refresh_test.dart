@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test(
    'legacy absence warns, conflict and stale bytes are repaired only on request',
    () => inStore((c) async {
      c.put(oldRoot, document(plan()));
      final missing = await c.run(['check']);
      expect(
        jsonDecode(missing.out)['warnings'],
        contains(containsPair('rule', 'store.index_stale')),
      );
      expect(c.at(indexPath).existsSync(), isFalse);
      await c.index(preview: true);
      expect(c.at(indexPath).existsSync(), isFalse);
      await c.index();
      final valid = c.files();
      final index = c.at(indexPath);
      final text = index.readAsStringSync();
      for (final bad in [
        text.replaceFirst(planId, otherPlan),
        '<<<<<<< HEAD\n$text=======\n$text>>>>>>> topic\n',
      ]) {
        c.put(indexPath, bad);
        diagnostic(await c.run(['check'], code: 1), 'store.index_stale');
        expect(index.readAsStringSync(), bad);
        await c.index();
        expect(c.files(), valid);
      }
    }),
  );
  test(
    'root publication and submit refresh the tracked row, list ignores absence',
    () => inStore((c) async {
      final id = await c.create(proposal());
      final index = c.at(indexPath);
      expect(index.readAsStringSync(), contains(id));
      final rev = data(await c.run(['show', id]))['revision'] as String;
      await c.run(['submit', id, ...delegate, '--revision', rev]);
      expect(
        index.readAsLinesSync().singleWhere((s) => s.contains(id)),
        matches(RegExp(r'\|\s*review\s*\|')),
      );
      final wire = (await c.run(['list'])).out;
      index.deleteSync();
      expect((await c.run(['list'])).out, wire);
      diagnostic(await c.run(['check'], code: 1), 'store.index_stale');
    }),
  );
  test(
    'user index blocks preview, apply and writes without taking ownership',
    () => inStore((c) async {
      c.put(oldRoot, document(plan()));
      final file = c.put(indexPath, 'user data\r\n');
      final before = c.files();
      for (final args in [
        ['check'],
        ['reindex', ...delegate, '--dry-run'],
        ['reindex', ...delegate],
        edit(decodeMarkdown(c.at(oldRoot).readAsStringSync())),
      ]) {
        diagnostic(
          await c.run(args, code: 1, text: 'Changed'),
          'store.index_occupied',
          path: indexPath,
        );
        expect(c.files(), before);
      }
      file.renameSync(c.at('.dandori/user.md').path);
      await c.index();
      expect(file.readAsStringSync(), contains(planId));
      expect(c.at('.dandori/user.md').readAsBytesSync(), before[indexPath]);
    }),
  );
  test(
    'foreign index refusal precedes pending release repair',
    () => inStore((c) async {
      final scene = await released();
      final root = c.put(
        '$plans/${scene.id}/plan.md',
        encodeMarkdown(scene.s.item(scene.id)),
      );
      final args = edit(decodeMarkdown(root.readAsStringSync()));
      final index = c.put(indexPath, 'mine');
      final before = c.files();
      diagnostic(
        await c.run(args, code: 1, text: 'Note', runner: scene.s.runner),
        'store.index_occupied',
        path: indexPath,
      );
      expect(c.files(), before);
      index.deleteSync();
      await c.run(args, text: 'Note', runner: scene.s.runner);
      expect(
        c
            .at('$plans/${scene.id}/tasks/${idOf(children(scene).single)}.md')
            .existsSync(),
        isTrue,
      );
      expect(index.readAsStringSync(), contains(scene.id));
      await c.run(['check']);
    }),
  );
}
