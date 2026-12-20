@Timeout(Duration(minutes: 5))
library;

import 'dart:async';

import 'support/guard.dart';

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
