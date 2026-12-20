import 'package:dandori/src/engine.dart' show DandoriEngine;

import 'support/guard.dart';

class IncompatibleCodec extends MarkdownCodec {
  IncompatibleCodec(Workflow workflow) : super(workflow: workflow);
  @override
  String encode(Item item) {
    if (item.fields['kind'] == 'task')
      throw const FormatException('Unsupported generated format');
    return super.encode(item);
  }
}

final notesLayer = layer(
  '  - {op: set, path: "kinds[id=task].formats[id=task-v3].sections[id=notes].defaultText", value: Reissued}',
  'generation.yaml',
);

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
    final rules = rows(
      jsonDecode(result.out) as Fields,
      'errors',
    ).map((e) => e['rule']);
    expect(rules, contains('release.source_drift'));
    expect(rules, isNot(contains('release.digest_mismatch')));
    for (final value in [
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
  test(
    'valid receipt with an incompatible encoder reports derivation failure',
    () async {
      final c = await released();
      final db = Memory([c.s.item(c.id)]);
      final engine = DandoriEngine(
        codec: IncompatibleCodec(c.s.runner.codec.workflow),
      );
      final result = await engine.run(
        [...edit(db.rows.single), '--json'],
        store: db,
        terminal: c.s,
        now: () => c.s.now,
        readText: (_) async => utf8.encode('Retry'),
      );
      expect(result.code, 1);
      expect(
        rows(jsonDecode(result.out) as Fields, 'errors').map((e) => e['rule']),
        ['release.derivation_failed'],
      );
      expect(db.writes, 0);
    },
  );
  test(
    'an occupied ID under a different parent is not a completed release',
    () async {
      final c = await released();
      final expected = idOf(children(c).single);
      final occupant = work(expected, parent: planId);
      final db = Memory([plan(), occupant, c.s.item(c.id)]);
      final result = await repair(c.s.runner, db, c.s, c.id);
      refused(result, 'release.wrong_parent');
      expect(db.get(expected)!.item, occupant);
      expect(db.writes, 0);
    },
  );
  test('legacy rows without receipts do not acquire generated children or rewrites', () async {
    final db = Memory([
      plan(),
      work(epicId),
      work(storyId, parent: epicId),
      work(first, parent: storyId),
    ]);
    final prior = db.rows.skip(1).map((r) => encodeMarkdown(r.item)).toList();
    final out = await repair(await loadWorkflow(), db, Session(), planId);
    expect(out.code, 0, reason: out.out);
    expect(db.writes, 1);
    expect(db.rows.skip(1).map((r) => encodeMarkdown(r.item)), prior);
    expect(
      history(db.get(planId)!.item).every((e) => !e.containsKey('release')),
      true,
    );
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
        final rule = switch (fault) {
          'digest' => 'release.digest_mismatch',
          'count' => 'release.count_mismatch',
          'duplicate' => 'release.duplicate_id',
          _ => 'release.invalid_receipt',
        };
        expect(
          rows(
            jsonDecode(result.out) as Fields,
            'errors',
          ).map((e) => e['rule']),
          [rule],
        );
        if (fault == 'digest') {
          expect(result.out, contains(idOf(children(c).last)));
        }
      },
    );
  }
}
