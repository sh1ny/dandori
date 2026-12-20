import 'support/guard.dart';

class Repairs extends Memory {
  Repairs(super.initial);
  final written = <String>[];
  @override
  Future<Stored> create(Item item) async {
    final row = await super.create(item);
    written.add(idOf(item));
    return row;
  }

  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async {
    final row = await super.replace(id, expectedRevision, item);
    written.add(id);
    return row;
  }
}

List<String> route(String name, Memory db) {
  final target = db.get(planId)!;
  return switch (name) {
    'create' => [
      'create',
      '--kind',
      'plan',
      '--summary',
      'Another',
      '--text-file',
      '-',
      '--person',
      owner,
      '--agent',
      author,
    ],
    'replace' => edit(target),
    'import' => ['import', planId, '--person', owner, '--reason', 'Correct'],
    _ => [
      'submit',
      planId,
      '--person',
      owner,
      '--agent',
      author,
      '--revision',
      target.revision,
    ],
  };
}

void main() {
  for (final name in ['create', 'replace', 'import', 'submit']) {
    for (final drift in [false, true]) {
      test(
        '$name checks configuration before repair and again before publication, drift=$drift',
        () async {
          final c = await released();
          final db = Repairs([c.s.item(c.id)]);
          db.rows.add(
            saved(plan(status: 'draft'), name == 'import' ? ['Notes'] : []),
          );
          final missing = idOf(children(c).single);
          final observations = <List<String>>[];
          final runner = await loadWorkflow(
            rereadSources: () async {
              expect(db.held, true);
              observations.add([...db.written]);
              return [if (drift || db.written.isNotEmpty) source('new')];
            },
          );
          final result = await command(
            runner,
            db,
            c.s,
            route(name, db),
            text: name == 'create' ? body(proposal()) : 'Updated',
          );
          refused(result, 'workflow.configuration_changed');
          expect(db.written, [if (!drift) missing]);
          expect(observations.first, isEmpty);
          if (!drift) expect(observations.last, [missing]);
        },
      );
    }
    for (final reverse in [false, true]) {
      test(
        'bad root does not block $name or its healthy neighbor, reverse=$reverse',
        () async {
          final pair = [await released(), await released()]
            ..sort((a, b) => a.id.compareTo(b.id));
          final bad = reverse ? pair.last : pair.first;
          final good = reverse ? pair.first : pair.last;
          final broken = altered(
            bad.s.item(bad.id),
            (r) => rows(r, 'children').first['digest'] = '0' * 64,
          );
          final db = Repairs([broken, good.s.item(good.id)]);
          db.rows.add(
            saved(plan(status: 'draft'), name == 'import' ? ['Notes'] : []),
          );
          final out = await command(
            good.s.runner,
            db,
            good.s,
            route(name, db),
            text: name == 'create' ? body(proposal()) : 'Updated',
            split: true,
          );
          expect(out.code, 0, reason: out.out);
          expect(out.out, contains(bad.id));
          expect(out.out, contains('release.digest_mismatch'));
          expect(db.written, [idOf(children(good).single), data(out)['id']]);
          expect(db.get(bad.id)!.item, broken);
          expect(db.get(idOf(children(bad).single)), isNull);
        },
      );
    }
  }
  test(
    'an edited pending root cannot be imported, but unrelated work is live',
    () async {
      final c = await released();
      final root = c.s.item(c.id);
      final db = Repairs([plan()]);
      final dirty = saved(change(root, text: {'Notes': 'Hand edit'}), [
        'Notes',
      ]);
      db.rows.add(dirty);
      final args = [
        'import',
        c.id,
        '--person',
        owner,
        '--reason',
        'Keep my changes',
      ];
      final out = await command(c.s.runner, db, c.s, args);
      refused(out, 'release.edited_root');
      expect(db.written, isEmpty);
      expect(db.get(c.id), dirty);
      final other = await command(
        c.s.runner,
        db,
        c.s,
        edit(db.get(planId)!),
        text: 'Independent',
      );
      expect(other.code, 0);
      expect(db.written, [planId]);
      expect(db.get(c.id), dirty);
      db.rows[1] = saved(root);
      final restored = await command(
        c.s.runner,
        db,
        c.s,
        edit(db.get(planId)!),
        text: 'Recover',
      );
      expect(restored.code, 0);
      expect(db.written, [planId, idOf(children(c).single), planId]);
      db.rows[1] = dirty;
      final imported = await command(c.s.runner, db, c.s, args);
      // The shipped change format does not allow import in open. Repair
      // cannot grant new edit rights. Restore and use the permitted edit.
      refused(imported, 'states.import');
      expect(db.get(c.id), dirty);
      db.rows[1] = saved(root);
      final applied = await command(
        c.s.runner,
        db,
        c.s,
        edit(db.rows[1]),
        text: 'Hand edit',
      );
      expect(applied.code, 0, reason: applied.out);
      expect(db.get(c.id)!.item.sections['Notes'], 'Hand edit');
    },
  );
  for (final ambiguous in [false, true]) {
    test(
      'reserved prefix participates in global resolution, ambiguous=$ambiguous',
      () async {
        final c = await released();
        final broken = altered(c.s.item(c.id), (receipt) {
          rows(receipt, 'children').single['id'] = first;
          rows(receipt, 'children').single['digest'] = '0' * 64;
        });
        final db = Repairs([
          broken,
          plan(),
          if (ambiguous) work('t-44444444${'a' * 24}'),
        ]);
        final result = await command(c.s.runner, db, c.s, [
          'start',
          't-44444444',
          '--person',
          owner,
          '--revision',
          '0' * 64,
        ]);
        refused(
          result,
          ambiguous ? 'discovery.ambiguous_id' : 'release.digest_mismatch',
        );
        expect(result.out, contains(first));
        expect(db.written, isEmpty);
      },
    );
  }
  for (final generated in [false, true]) {
    test(
      'ID allocation skips missing reserved ID, generated=$generated',
      () async {
        final pending = await released();
        final blocked = altered(pending.s.item(pending.id), (receipt) {
          rows(receipt, 'children').single['id'] = first;
          rows(receipt, 'children').single['digest'] = '0' * 64;
        });
        final c = await proposalScene();
        final db = Repairs([blocked, plan(), c.s.item(c.id)]);
        final ids = [first, second].iterator;
        final args = generated
            ? publish(c)
            : [
                'create',
                '--kind',
                'task',
                '--parent',
                planId,
                '--person',
                owner,
                '--agent',
                author,
                '--summary',
                'Independent task',
                '--field',
                'complexity="simple"',
                '--text-file',
                '-',
              ];
        final result = await command(
          c.s.runner,
          db,
          c.s,
          args,
          text: generated ? payload(c) : body(taskBody()),
          split: true,
          nextId: (prefix) {
            expect(prefix, 't');
            expect(ids.moveNext(), true, reason: 'Unexpected extra allocation');
            return ids.current;
          },
        );
        expect(result.code, 0, reason: result.out);
        expect(db.written, [if (generated) c.id, second]);
        expect(db.get(first), isNull);
        expect(
          db.get(second)!.item.fields['parent'],
          generated ? c.id : planId,
        );
      },
    );
  }
  test('reserved child IDs and their parent stay blocked without overwriting progress', () async {
    final c = await released(
      input: brief(bullets: ['simple | Read.', 'simple | Send.']),
    );
    final tasks = children(c);
    final missing = idOf(tasks.last);
    final broken = altered(
      c.s.item(c.id),
      (r) => rows(r, 'children').last['digest'] = '0' * 64,
    );
    final db = Repairs([broken, tasks.first]);
    for (final args in [
      edit(db.rows.first),
      edit(db.rows.last),
      ['start', missing, '--revision', '0' * 64, '--person', owner],
      [
        'create',
        '--kind',
        'task',
        '--parent',
        c.id,
        '--summary',
        'Additional',
        '--person',
        owner,
        '--agent',
        author,
        '--field',
        'complexity="simple"',
        '--text-file',
        '-',
      ],
    ]) {
      final out = await command(
        c.s.runner,
        db,
        c.s,
        args,
        text: args.first == 'create' ? body(taskBody()) : 'Edit',
      );
      refused(out, 'release.digest_mismatch');
      expect(db.written, isEmpty);
    }
  });
  test(
    'two roots reserving the same missing ID do not race to fill it',
    () async {
      final a = await released();
      final b = await released();
      final duplicate = rows(receiptOf(a.s.item(a.id)), 'children').first['id'];
      final bad = altered(
        b.s.item(b.id),
        (r) => rows(r, 'children').first['id'] = duplicate,
      );
      final db = Repairs([a.s.item(a.id), bad, plan()]);
      final out = await command(
        a.s.runner,
        db,
        a.s,
        edit(db.get(planId)!),
        text: 'Independent',
      );
      expect(out.code, 0);
      expect(db.written, [planId]);
      expect(out.out, contains(a.id));
      expect(out.out, contains(b.id));
    },
  );
  test(
    'changed-section order is frozen even on an isolated edited root',
    () async {
      final c = await released();
      final s = Session([plan(status: 'passed')]);
      final changes = ['Notes', 'Work'];
      s.store.rows.add(saved(c.s.item(c.id), changes));
      s.answer = 'accept $planId';
      s.duringPrompt = () => changes.setAll(0, ['Work', 'Notes']);
      refused(
        await s.write('accept', planId, code: 1),
        'store.snapshot_changed',
      );
      expect(s.prompts, hasLength(1));
      expect(s.store.writes, 0);
    },
  );
}
