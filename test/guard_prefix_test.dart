@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/store.dart' show StorageException;

import 'support/guard.dart';
import 'support/native.dart';

class Interrupted extends Memory {
  Interrupted(super.initial, this.cut, this.after);
  final int cut;
  final bool after;
  final attempts = <String>[];
  Future<Stored> attempt(String id, Future<Stored> Function() write) async {
    attempts.add(id);
    if (attempts.length != cut) return write();
    if (after) await write();
    throw StorageException('Connection lost', location: id);
  }

  @override
  Future<Stored> create(Item item) =>
      attempt(idOf(item), () => super.create(item));
  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) =>
      attempt(id, () => super.replace(id, expectedRevision, item));
}

const bullets = ['simple | Read.', 'simple | Send.', 'simple | Print.'];
void verifyChildren(Memory db, Item root) {
  final entries = rows(receiptOf(root), 'children');
  expect(
    db.rows
        .where((r) => r.item.fields['parent'] == idOf(root))
        .map((r) => idOf(r.item)),
    entries.map((e) => e['id']),
  );
  for (final entry in entries) {
    final child = db.get(entry['id'] as String)!.item;
    expect(digest(encodeMarkdown(child)), entry['digest']);
    expect(history(child).single['at'], receiptOf(root)['at']);
  }
}

void main() {
  for (final accept in [false, true]) {
    for (final after in [false, true]) {
      for (var cut = 1; cut <= 4; cut++) {
        final at = cut;
        test(
          '${accept ? 'approval' : 'direct'} cut $at after=$after is not success or a second decision',
          () async {
            final c = await proposalScene(
              input: brief(hit: accept ? 'components' : '', bullets: bullets),
            );
            if (accept) {
              await releaseWork(c);
              c.s.answer = 'accept ${c.id}';
            }
            final original = c.s.item(c.id);
            final db = Interrupted([original, plan()], at, after);
            final out = await command(
              c.s.runner,
              db,
              c.s,
              publish(c, accept: accept),
              text: payload(c),
            );
            expect(out.code, 3, reason: out.out);
            expect(db.attempts, hasLength(at));
            expect(db.attempts.first, c.id);
            void checkWriteFailure() {
              final error = rows(jsonDecode(out.out) as Fields, 'errors').first;
              expect(error['location'], db.attempts.last);
              expect(error['rule'], 'store.write_uncertain');
            }

            expect(db.writes, after ? at : at - 1);
            expect(c.s.prompts, hasLength(accept ? 1 : 0));
            if (db.writes == 0) {
              expect(db.get(c.id)!.item, original);
              checkWriteFailure();
              return;
            }
            final root = db.get(c.id)!.item;
            final sealed = encodeMarkdown(root);
            final expected = rows(
              receiptOf(root),
              'children',
            ).map((e) => e['id']).toList();
            expect(db.attempts.skip(1), expected.take(at - 1));
            final fresh = Memory(db.rows.map((r) => r.item));
            for (final args in [
              ['show', c.id],
              ['list'],
              ['check'],
              ['next'],
              [...edit(fresh.get(planId)!), '--dry-run'],
            ]) {
              final read = await command(
                c.s.runner,
                fresh,
                c.s,
                args,
                text: 'Preview',
              );
              expect(read.code, 0, reason: read.err);
              expect(fresh.writes, 0);
              if (['show', 'list', 'check'].contains(args.first)) {
                final missing = expected.skip(db.writes - 1).toList();
                if (missing.isEmpty) {
                  expect(data(read), isNot(contains('releasePending')));
                } else {
                  expect(
                    data(read)['releasePending'],
                    args.first == 'show'
                        ? missing
                        : [
                            {'root': c.id, 'missing': missing},
                          ],
                  );
                }
              }
            }
            for (final text in ['First', 'Second']) {
              final live = await command(
                c.s.runner,
                fresh,
                c.s,
                edit(fresh.get(planId)!),
                text: text,
              );
              expect(live.code, 0, reason: live.out);
              verifyChildren(fresh, root);
              expect(encodeMarkdown(fresh.get(c.id)!.item), sealed);
            }
            expect(fresh.writes, 4 - db.writes + 2);
            expect(c.s.prompts, hasLength(accept ? 1 : 0));
            checkWriteFailure();
          },
        );
      }
    }
  }
  for (final after in [false, true]) {
    for (final cut in [1, 2, 3]) {
      test(
        'interrupted repair $cut after=$after resumes from observed rows only',
        () async {
          final c = await released(input: brief(bullets: bullets));
          final root = c.s.item(c.id);
          final db = Interrupted([root], cut, after);
          final result = await command(
            c.s.runner,
            db,
            c.s,
            edit(db.rows.first),
            text: 'Never applied',
          );
          expect(result.code, isNot(0));
          expect(db.get(c.id)!.item, root);
          expect(db.attempts, hasLength(cut));
          final fresh = Memory([...db.rows.map((r) => r.item), plan()]);
          final retry = await command(
            c.s.runner,
            fresh,
            c.s,
            edit(fresh.get(planId)!),
            text: 'Next command',
          );
          expect(retry.code, 0);
          verifyChildren(fresh, root);
          expect(db.writes + fresh.writes, 4);
        },
      );
    }
  }
  test('Markdown restart fills a missing middle child and preserves existing bytes', () async {
    final c = await released(input: brief(bullets: bullets));
    final root = await sandbox();
    final tasks = children(c);
    final file = record(root, c.id);
    await file.parent.create(recursive: true);
    await file.writeAsString(encodeMarkdown(c.s.item(c.id)));
    final paths = [
      for (final item in tasks)
        File.fromUri(file.parent.uri.resolve('tasks/${idOf(item)}.md')),
    ];
    await paths.first.parent.create(recursive: true);
    for (final index in [0, 2]) {
      await paths[index].writeAsString(
        encodeMarkdown(tasks[index]).replaceAll('\n', '\r\n'),
      );
    }
    final kept = await paths.first.readAsBytes();
    await paths[1].writeAsString('occupied');
    final args = edit(c.s.store.get(c.id)!);
    args[args.indexOf('--revision') + 1] = decodeMarkdown(
      await file.readAsString(),
    ).revision;
    final failed = await command(
      c.s.runner,
      markdownStore(root.path),
      c.s,
      args,
      text: 'Try',
    );
    expect(failed.code, isNot(0));
    expect(await paths[1].readAsString(), 'occupied');
    await paths[1].delete();
    final out = await command(
      c.s.runner,
      markdownStore(root.path),
      c.s,
      args,
      text: 'Recovered',
    );
    expect(out.code, 0, reason: out.out);
    expect(await paths.first.readAsBytes(), kept);
    expect(await paths[1].readAsString(), encodeMarkdown(tasks[1]));
  });
}
