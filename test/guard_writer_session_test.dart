@Timeout(Duration(minutes: 5))
library;

import 'dart:async';

import 'package:dandori/src/store.dart';

import 'support/guard.dart';

// A nontransactional reference adapter. Each publication mutates the only copy.
class Writer implements Store {
  Writer(Iterable<Item> initial)
    : records = {for (final item in initial) idOf(item): saved(item)};
  final Map<String, Stored> records;
  Future<void> _tail = Future.value();
  int _epoch = 0;
  final attempts = <String>[];
  int? disconnect;
  bool persisted = false;
  Completer<void>? lost;
  Completer<void>? settled;
  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) async {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    await previous;
    try {
      return await use(_Session(this, ++_epoch));
    } finally {
      _epoch++;
      done.complete();
    }
  }
}

class _Session implements Snapshot {
  _Session(this.writer, this.epoch);
  final Writer writer;
  final int epoch;
  @override
  Stored? get(String id) => writer.records[id];
  @override
  Iterable<Stored> list() => writer.records.values;
  @override
  Future<Stored> create(Item item) => _publish(idOf(item), null, item);
  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) =>
      _publish(id, expectedRevision, item);
  Future<Stored> _publish(String id, String? expected, Item item) async {
    if (epoch != writer._epoch)
      throw StorageException('Stale session', location: id);
    if (expected == null && get(id) != null)
      throw StorageException('Occupied', location: id);
    if (get(id)?.revision != expected)
      throw StaleRevisionException('Stale revision', location: id);
    writer.attempts.add(id);
    if (writer.attempts.length == writer.disconnect) {
      if (writer.persisted) writer.records[id] = saved(item);
      writer.lost!.complete();
      await writer.settled!.future;
      throw StorageException('Lost reply', location: id);
    }
    return writer.records[id] = saved(item);
  }
}

void writerContract(Store Function() open) {
  test('exclusive handoff keeps the winner and rejects both older write capabilities', () async {
    final db = open();
    final ready = Completer<Snapshot>();
    final release = Completer<void>();
    final log = <String>[];
    final holder = db.locked((s) async {
      final saved = await s.create(plan(status: 'draft'));
      expect(s.get(planId)!.revision, saved.revision);
      log.add('created');
      ready.complete(s);
      await release.future;
      log.add('closed');
    });
    final late = await ready.future;
    final successor = db.locked((s) async {
      log.add('next');
      final before = s.get(planId)!;
      await expectLater(
        late.create(work(first)),
        throwsA(isA<StorageException>()),
      );
      await expectLater(
        late.replace(planId, before.revision, plan()),
        throwsA(isA<StorageException>()),
      );
      await expectLater(s.create(plan()), throwsA(isA<StorageException>()));
      final winner = await s.replace(planId, before.revision, plan());
      await expectLater(
        s.replace(planId, before.revision, plan(status: 'done')),
        throwsA(isA<StaleRevisionException>()),
      );
      expect(s.list().single.revision, winner.revision);
    });
    release.complete();
    await Future.wait([holder, successor]);
    expect(log, ['created', 'closed', 'next']);
    await db.locked((s) async {
      expect(s.list().single.item.fields['status'], 'accepted');
    });
  });
}

void main() {
  writerContract(() => Writer([]));
  for (final cut in [1, 2]) {
    for (final landed in [false, true]) {
      test(
        'disconnect on write $cut, persisted=$landed, holds successor until settled',
        () async {
          final c = await proposalScene();
          final db = Writer([c.s.item(c.id), plan()])
            ..disconnect = cut
            ..persisted = landed
            ..lost = Completer<void>()
            ..settled = Completer<void>();
          final request = command(
            c.s.runner,
            db,
            c.s,
            publish(c),
            text: payload(c),
            split: true,
          );
          await Future.any([
            db.lost!.future,
            request.then((out) => fail('No disconnect: ${out.out}')),
          ]);
          final order = <String>[];
          final inspect = db.locked((view) async {
            order.add('next');
            expect(
              view.get(c.id)!.item.fields['status'],
              cut == 1 && !landed ? 'review' : 'open',
            );
            expect(view.list().length, cut == 2 && landed ? 3 : 2);
          });
          order.add('settled');
          db.settled!.complete();
          final result = await request;
          await inspect;
          expect(order, ['settled', 'next']);
          expect(result.code, 3);
          expect(db.attempts, hasLength(cut));
          final next = await command(
            c.s.runner,
            db,
            c.s,
            edit(db.records[planId]!),
            text: 'New decision',
            split: true,
          );
          expect(next.code, 0, reason: next.out);
          expect(db.attempts.where((id) => id == c.id), hasLength(1));
          final children = db.records.values.where(
            (r) => r.item.fields['parent'] == c.id,
          );
          if (cut == 1 && !landed) {
            expect(children, isEmpty);
          } else {
            final receipt =
                history(db.records[c.id]!.item).last['release'] as Fields;
            expect(
              idOf(children.single.item),
              rows(receipt, 'children').single['id'],
            );
            expect(
              digest(encodeMarkdown(children.single.item)),
              rows(receipt, 'children').single['digest'],
            );
          }
        },
      );
    }
  }
}
