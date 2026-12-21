@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';
import 'support/compiled.dart';

class Publication extends Memory {
  Publication(super.initial);
  final published = <String>[];
  String? firstReceipt;
  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async {
    final result = await super.replace(id, expectedRevision, item);
    published.add(id);
    firstReceipt ??= jsonEncode(history(item).last);
    return result;
  }

  @override
  Future<Stored> create(Item item) async {
    final result = await super.create(item);
    published.add(idOf(item));
    return result;
  }
}

void main() {
  test(
    'the release receipt reaches storage before any generated task',
    () async {
      final c = await proposalScene();
      final store = Publication(c.s.store.rows.map((r) => r.item));
      final result = await c.s.runner.run(
        [
          'pass',
          c.id,
          '--person',
          owner,
          '--agent',
          reviewer,
          '--review',
          'r/1',
          '--revision',
          c.s.revision(c.id),
          '--text-file',
          '-',
        ],
        store: store,
        now: () => c.s.now,
        terminal: c.s,
        readText: (_) async => utf8.encode(jsonEncode(report(c.s, id: c.id))),
      );
      expect(result.code, 0, reason: '${result.out} ${result.err}');
      expect(store.published.first, c.id);
      expect(store.published, hasLength(2));
      expect(store.firstReceipt, contains(store.published.last));
    },
  );
  test('a checkout with just a release receipt is readable and the next write recovers missing IDs', () async {
    final c = await released(
      input: brief(bullets: ['simple | Read.', 'simple | Send.']),
    );
    final root = await sandbox();
    final tasks = children(c);
    final rootFile = File.fromUri(
      root.uri.resolve('.dandori/plans/${c.id}/plan.md'),
    );
    await rootFile.parent.create(recursive: true);
    await rootFile.writeAsString(encodeMarkdown(c.s.item(c.id)));
    final original = await rootFile.readAsBytes();
    final files = [
      for (final item in tasks)
        File.fromUri(rootFile.parent.uri.resolve('tasks/${idOf(item)}.md')),
    ];
    for (final cmd in [
      ['show', c.id],
      ['list'],
      ['check'],
    ]) {
      final result = await standalone(root, cmd);
      expect(result.out.toLowerCase(), contains('release pending'));
      expect(await rootFile.readAsBytes(), original);
      for (final f in files) {
        expect(await f.exists(), isFalse);
      }
    }
    await files.first.parent.create(recursive: true);
    await files.first.writeAsString(encodeMarkdown(tasks.first));
    final bytes = await files.first.readAsBytes();
    final note = [
      'replace',
      c.id,
      '--person',
      owner,
      '--agent',
      author,
      '--section',
      'Notes',
      '--revision',
      decodeMarkdown(await rootFile.readAsString()).revision,
      '--text-file',
      '-',
    ];
    await standalone(root, note, input: 'Check delivery.');
    expect(await files.first.readAsBytes(), bytes);
    expect(
      encodeMarkdown(decodeMarkdown(await files.last.readAsString()).item),
      encodeMarkdown(tasks.last),
    );
    await standalone(root, ['check']);
    final listing = data(await standalone(root, ['list', '--json']));
    expect(
      rows(listing, 'items').map((r) => r['id']),
      unorderedEquals([c.id, ...tasks.map(idOf)]),
    );
    await files.last.writeAsString('unrelated data');
    final rev = decodeMarkdown(await rootFile.readAsString()).revision;
    problem(
      await standalone(
        root,
        [
          for (final arg in note)
            arg == note[note.indexOf('--revision') + 1] ? rev : arg,
          '--json',
        ],
        input: 'Different note.',
        code: 1,
      ),
      idOf(tasks.last),
    );
    expect(await files.last.readAsString(), 'unrelated data');
  });
}
