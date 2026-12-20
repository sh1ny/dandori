import 'support/planning.dart';

final notesLayer = layer(
  '  - {op: set, path: "kinds[id=task].formats[id=task-v3].sections[id=notes].defaultText", value: Reissued}',
  'generation.yaml',
);

Fields receiptOf(Item root) =>
    history(root).lastWhere((e) => e.containsKey('release'))['release']
        as Fields;
Item altered(Item root, void Function(Fields) mutate) {
  final copy = change(
    root,
    fields: {'history': jsonDecode(jsonEncode(history(root)))},
  );
  mutate(receiptOf(copy));
  return copy;
}

Future<Result> repair(
  ConfiguredWorkflow runner,
  Memory memory,
  Session s,
  String id,
) => runner.run(
  [
    'replace',
    id,
    '--person',
    owner,
    '--revision',
    memory.get(id)!.revision,
    '--section',
    'Notes',
    '--text-file',
    '-',
    '--json',
  ],
  store: memory,
  now: () => s.now,
  terminal: s,
  readText: (_) async => utf8.encode('Reopened'),
);

void main() {
  test(
    'release uses loaded generation rules, not first-submit sources',
    () async {
      final c = await proposalScene();
      await c.s.write('withdraw', c.id, agent: author);
      await reopen(c, patches: [notesLayer]);
      await c.s.write('submit', c.id, agent: author);
      await releaseWork(c);
      final child = children(c).single;
      expect(child.sections['Notes'], 'Reissued');
      final db = Memory([c.s.item(c.id)]);
      final repaired = await repair(c.s.runner, db, c.s, c.id);
      expect(repaired.code, 0, reason: repaired.out);
      expect(repaired.out, isNot(contains('release.source_drift')));
      expect(encodeMarkdown(db.get(idOf(child))!.item), encodeMarkdown(child));
    },
  );
  test('source changes alone cannot make complete records or reproducible prefixes stale', () async {
    final c = await released();
    final child = children(c).single;
    final policies = [
      v3,
      formats(['plan']),
    ];
    for (final patches in [policies, policies.reversed.toList()]) {
      final loaded = await loadWorkflow(patches: patches);
      final db = Memory([c.s.item(c.id)]);
      final out = await repair(loaded, db, c.s, c.id);
      expect(out.code, 0, reason: out.out);
      expect(out.out, isNot(contains('release.source_drift')));
      expect(encodeMarkdown(db.get(idOf(child))!.item), encodeMarkdown(child));
    }
    final complete = Memory([c.s.item(c.id), child]);
    final changed = await loadWorkflow(patches: [notesLayer]);
    expect((await repair(changed, complete, c.s, c.id)).code, 0);
    expect(complete.writes, 1);
    expect(complete.get(idOf(child))!.item.sections['Notes'], 'None.');
  });
  test(
    'embedded submission without source identities still recovers',
    () async {
      final s = Session();
      final id = await s.create(brief());
      await s.write('submit', id, agent: author);
      await s.run([
        'pass',
        id,
        '--person',
        owner,
        '--agent',
        reviewer,
        '--revision',
        s.revision(id),
        '--review',
        'r/1',
        '--text-file',
        '-',
      ], text: jsonEncode(report(s, id: id)));
      final db = Memory([s.item(id)]);
      final out = await repair(await loadWorkflow(), db, s, id);
      expect(out.code, 0, reason: out.out);
      expect(out.out, isNot(contains('source_drift')));
      final child = s.store.rows.last.item;
      expect(encodeMarkdown(db.get(idOf(child))!.item), encodeMarkdown(child));
    },
  );
  test('a differing recipe explains failure, then original rules recover without resealing', () async {
    final c = await released();
    final root = c.s.item(c.id);
    final db = Memory([root]);
    final wrong = await loadWorkflow(patches: [notesLayer]);
    final result = await repair(wrong, db, c.s, c.id);
    final entry = rows(receiptOf(root), 'children').single;
    final event = history(root).last;
    expect(result.code, 1);
    expect(db.writes, 0);
    for (final value in [
      'release.digest_mismatch',
      'release.source_drift',
      c.id,
      entry['id'],
      entry['digest'],
      notesLayer.name,
      digest(utf8.decode(notesLayer.bytes)),
      event['at'],
      event['person'],
      event['agent'],
    ]) {
      expect(result.out, contains(value), reason: result.out);
    }
    expect((await repair(c.s.runner, db, c.s, c.id)).code, 0);
    expect(db.writes, 2);
  });
  for (final fault in ['digest', 'count', 'duplicate', 'malformed']) {
    test(
      'reject $fault before creating even the first missing child',
      () async {
        final c = await released(
          input: brief(
            bullets: ['simple | Read.', 'simple | Send.', 'simple | Verify.'],
          ),
        );
        final root = altered(c.s.item(c.id), (receipt) {
          final entries = rows(receipt, 'children');
          switch (fault) {
            case 'digest':
              entries.last['digest'] = '0' * 64;
            case 'count':
              entries.removeLast();
            case 'duplicate':
              entries[1]['id'] = entries.first['id'];
            case 'malformed':
              entries[1].remove('digest');
          }
        });
        final db = Memory([root, if (fault == 'digest') children(c).last]);
        final result = await repair(c.s.runner, db, c.s, c.id);
        expect(result.code, 1, reason: result.out);
        expect(db.writes, 0);
        expect(result.out, contains(c.id));
        expect(result.out, isNot(contains('release.source_drift')));
        if (fault == 'digest') {
          expect(result.out, contains('release.digest_mismatch'));
          expect(result.out, contains(idOf(children(c).last)));
        }
      },
    );
  }
}
