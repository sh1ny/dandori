@Timeout(Duration(minutes: 5))
library;

import 'support/seam_receipts.dart';

void main() {
  test('red: count mismatch uses the bound code and field', () async {
    final b = await probeKeys();
    final view = await inspectClaims(b);
    final error = view.blockedDiagnosticsFor(b.id)!.single;
    expect((error.rule, error.field), ('note.count_mismatch', 'note'));
  });
  test('compat: pending parent edits point to the seal', () async {
    final b = await edition(true);
    b.s.store.rows.removeLast();
    editChecks(b);
    final error = (await inspectClaims(b)).blockedDiagnosticsFor(b.id)!.single;
    expect((error.rule, error.field), ('release.edited_root', 'seal'));
  });
  for (final value in ['empty', 'missing']) {
    test(
      '${value == 'missing' ? 'red' : 'compat'}: manual guidance with unrelated $value evidence',
      () async {
        final source = await edition(false, shapes[value]);
        // Leave only the completion guard as an obstacle to closing.
        final yaml = chapterWorkflow(false)
            .replaceFirst('from: ready, to: paused', 'from: draft, to: paused')
            .replaceFirst(
              'status: closed, terminal: true',
              'status: closed, terminal: true, role: done',
            )
            .replaceFirst(
              'status: delivered, terminal: true',
              'status: delivered, terminal: true, role: dropped',
            )
            .replaceFirst(
              '    edges: [{id: close,',
              '    guards: [{id: complete, name: parentChildrenComplete}]\n    edges: [{id: close,',
            );
        final b = Book(await compileBook(yaml: yaml), session: source.s);
        final p = data(await b.run(['prime', '--person', owner]));
        expect(rows(p, 'agent').map((r) => r['id']), [b.id]);
        final next = rows(p, 'agent').single['next'] as Fields;
        expect(next['mode'], 'breakdown');
        expect(next['command'], 'create');
        expect(
          next['argv'],
          containsAllInOrder(['--kind', 'proof', '--parent', b.id]),
        );
        await b.run(manual(b), text: proofText);
      },
    );
  }
  test('compat: repair creates the absent proof without rewriting the delivered one', () async {
    final b = await edition(true);
    await b.run([
      'deliver',
      proofA,
      '--person',
      owner,
      '--revision',
      b.s.revision(proofA),
    ]);
    final advanced = b.s.store.get(proofA)!;
    expect(advanced.item.fields['status'], 'delivered');
    final absent = b.s.store.rows.removeLast();
    expect(idOf(absent.item), proofB);
    final db = Audit(b.s.store.rows.map((r) => r.item));
    final args = [
      'pause',
      b.id,
      '--person',
      owner,
      '--revision',
      db.get(b.id)!.revision,
    ];
    final read = await command(b.runner, db, b.s, ['show', b.id]);
    expect(data(read)['releasePending'], [proofB]);
    final preview = await command(b.runner, db, b.s, [...args, '--dry-run']);
    expect(preview.code, 0, reason: preview.out);
    expect(db.ops, isEmpty);
    final write = await command(b.runner, db, b.s, args);
    expect(write.code, 0, reason: write.out);
    expect(db.ops, ['create $proofB', 'replace ${b.id}']);
    final encode = b.runner.codec.encode;
    expect(encode(db.get(proofA)!.item), encode(advanced.item));
    expect(encode(db.get(proofB)!.item), encode(absent.item));
  });
}

class Audit extends Memory {
  Audit(super.initial);
  final ops = <String>[];
  @override
  Future<Stored> create(Item item) {
    ops.add('create ${idOf(item)}');
    return super.create(item);
  }

  @override
  Future<Stored> replace(String id, String revision, Item item) {
    ops.add('replace $id');
    return super.replace(id, revision, item);
  }
}
