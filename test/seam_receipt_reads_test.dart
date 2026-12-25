@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart' show inStore, plans;
import 'support/seam_receipts.dart';
import 'support/seam_receipt_approval.dart';

void main() {
  approvalCases();
  test('red: the bound evidence key reserves the missing proof', () async {
    final b = await probeKeys();
    expect((await inspectClaims(b)).reservedIds, contains(proofA));
  });
  test(
    'compat: a malformed entry does not hide a later present proof',
    () async {
      final b = await edition(
        true,
        receipt([entry(proofB), false, entry(proofA)]),
        chapterId,
        true,
      );
      final graph = graphOf(b);
      expect(graph.diagnostics.map((d) => d.rule), isEmpty);
      expect(graph.orderedIds, [chapterId, proofB, proofA]);
    },
  );
  test(
    'compat: a later receipt cannot replace a malformed first map',
    () async {
      final b = await edition(true, shapes['ticket']);
      pauseWith(b, shapes['missing']!);
      expect(graphOf(b).diagnostics.map((d) => (d.rule, d.location)), [
        ('release.missing_receipt', b.id),
      ]);
    },
  );
  test(
    'compat: d44360f sealed publication, including child order and digests',
    () async {
      final b = await edition(true);
      // This workflow records no bundle pins or dependent revisions.
      expect(
        digest(b.runner.codec.encode(b.item)),
        'fa43241f49391cd0e4c5c3ad45c2ee75ff1c40b1ff60109a1629d9bb1d5148d7',
      );
      final g = graphOf(b);
      expect(g.orderedIds, [chapterId, proofA, proofB]);
      final receipt = history(b.item).last['release'] as Fields;
      expect(rows(receipt, 'children').map((e) => e['digest']), [
        for (final id in [proofA, proofB])
          digest(b.runner.codec.encode(b.s.item(id))),
      ]);
    },
  );
  for (final e in shapes.entries) {
    final name = e.key;
    test(
      '${name == 'empty' ? 'compat' : 'red'}: unrelated $name cannot claim a proof or block a move',
      () async {
        final b = await edition(false, e.value);
        expect(history(b.item).last['release'], e.value);
        final view = await inspectClaims(b);
        expect(view.blockedRoots, isEmpty);
        expect(view.reservedIds, {b.id});
        expect(view.blockedDiagnosticsFor(proofA), isNull);
        expect(completion(b), 'graph.no_done_child');
        for (final args in [
          ['show', b.id],
          ['list'],
          ['check'],
        ]) {
          expect(data(await b.run(args)), isNot(contains('releasePending')));
        }
        await b.run(manual(b), text: proofText);
        await b.move('pause');
        expect(history(b.item).last['to'], 'paused');
      },
    );
  }
  test(
    'red: ordinary evidence cannot prevent import of an actual edit',
    () async {
      final b = await edition(false, shapes['missing']);
      editChecks(b);
      await b.run(['import', b.id, '--person', owner]);
      expect(history(b.item).last['sections'], ['Checks']);
    },
  );
  test(
    'red: a legacy chapter with ordinary evidence can migrate',
    () => inStore((db) async {
      final b = await edition(false, shapes['missing']);
      final bytes = b.runner.codec.encode(b.item);
      final path = '$plans/${b.id}/plan.md';
      db.put(path, bytes);
      await db.migrate(runner: b.runner);
      expect(db.files(), isNot(contains(path)));
      expect(db.files().values.map(utf8.decode), contains(bytes));
    }),
  );
  test(
    'compat: incomplete scan retains only prefix owners and no reservations',
    () async {
      final b = await edition(true, shapes['tail']);
      final view = await inspectClaims(b);
      expect(view.reservedIds, {b.id});
      expect(view.blockedDiagnosticsFor(proofA)!.map((d) => d.rule), [
        'release.invalid_receipt',
      ]);
      expect(view.blockedDiagnosticsFor(proofB), isNull);
      final second = await edition(true, shapes['missing'], 'c-${'2' * 32}');
      b.s.store.rows.add(second.s.store.rows.single);
      final both = await inspectClaims(b);
      expect(both.reservedIds, {b.id, second.id, proofA});
      expect(both.blockedRoots[b.id]!.map((d) => d.rule), [
        'release.invalid_receipt',
        'release.duplicate_id',
      ]);
      expect(both.blockedRoots[second.id]!.single.rule, 'release.duplicate_id');
    },
  );
  test(
    'compat: duplicate continues, later maps cannot replace the first',
    () async {
      final b = await edition(true, shapes['duplicate']);
      pauseWith(b, shapes['empty']!);
      final view = await inspectClaims(b);
      expect(view.reservedIds, {b.id, proofA, proofB});
      expect(
        view.blockedDiagnosticsFor(proofB)!.single.rule,
        'release.duplicate_id',
      );
    },
  );
  for (final importing in [false, true]) {
    test(
      'red: failed read blocks ${importing ? 'import' : 'mutation'} once and leaves the claim intact',
      () async {
        final b = await edition(true);
        b.s.store.rows.removeLast();
        if (importing) editChecks(b);
        final original = b.s.snapshot();
        final writes = b.s.store.writes;
        final retained = <List<dynamic>>[];
        Never failRead(String id, List<dynamic> rows) {
          if (rows.isNotEmpty) retained.add(rows);
          throw StateError('reader unavailable');
        }

        final broken = withReceipts(b, read: failRead);
        final result = importing
            ? await broken.run(['import', b.id, '--person', owner], code: 1)
            : await broken.move('pause', code: 1);
        final d = rows(jsonDecode(result.out) as Fields, 'errors').single;
        expect(
          [d['rule'], d['location'], d['field']],
          ['record.format', b.id, 'release'],
        );
        expect(retained, isNotEmpty);
        for (final list in retained) {
          expect(list, hasLength(1));
          expect(() => list[0] = list.single, throwsUnsupportedError);
          expect(() => list.clear(), throwsUnsupportedError);
        }
        expect(b.s.store.writes, writes);
        expect(b.s.snapshot(), original);
        expect(
          history(b.item).where((e) => e.containsKey('release')),
          hasLength(1),
        );
        expect((await inspectClaims(b)).reservedIds, contains(proofB));
      },
    );
  }
}

void pauseWith(Book b, Fields evidence) {
  final events = history(b.item);
  final pause = {
    ...events.last,
    'action': 'pause',
    'to': 'paused',
    'release': evidence,
  };
  final item = change(
    b.item,
    fields: {
      'history': [...events, pause],
      'status': 'paused',
    },
  );
  final codec = b.runner.codec;
  b.s.store.rows[0] = codec.decode(codec.encode(item));
}
