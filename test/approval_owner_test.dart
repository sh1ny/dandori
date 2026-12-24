import 'seam_role_text_test.dart' as text;
import 'support/approval_owner.dart';

void main() {
  for (final (own, former) in [(true, 'casey'), (false, null)]) {
    test('the root owner approves a child without a purpose '
        '(own owner: $own)', () async {
      final (s, id, _, answer) = await certified('owner', own: own);
      final wire = ['--approval-channel', 'wire', '--approval-ref', 'item/9'];
      final subject =
          data(await s.run(['approval-request', id]))['subject'] as Fields;
      expect(subject['owner'], owner);

      Fields decision(String by, Object? named) => {
        'subject': {...subject, 'owner': named},
        'channel': 'wire',
        'reference': 'item/9',
        'approved': true,
        'owner': by,
        'decisionId': 'decision-9',
      };
      // Includes a decision saved for the former subject and not used yet.
      for (final (by, named) in [
        ('casey', owner),
        ('casey', former),
        (owner, former),
      ]) {
        answer(decision(by, named));
        final result = await copyOf(s).write('take', id, args: wire, code: 1);
        refused(result, 'approval.rejected');
      }
      for (final args in [<String>[], wire]) {
        answer(decision(owner, owner));
        final t = copyOf(s)..answer = 'take $id';
        final child = await t.write(
          'take',
          id,
          person: 'casey',
          args: args,
          code: 1,
        );
        refused(child, 'states.actor');
        await t.write('take', id, args: args);
        final receipt = history(t.item(id)).last['approval'] as Fields;
        expect((receipt['subject'] as Fields)['owner'], owner);
        await t.run(['check']);

        // Receipts saved before this rule replay, and work goes on from them.
        final done = t.item(id);
        for (final (approver, code) in [(former, 0), ('sam', 1)]) {
          final old = Project(t.runner, [
            for (final row in t.store.rows)
              idOf(row.item) == id ? withReceipt(done, approver) : row.item,
          ]);
          final result = await old.run(['check'], code: code);
          if (code == 0) {
            await old.write('file', id, person: 'casey');
          } else {
            refused(result, 'history.approval_subject');
          }
        }
      }
    });
  }

  for (final (actor, own) in [
    ('anyone', true),
    ('anyone', false),
    ('directPerson', true),
    ('authorOrOwner', true),
    ('assignee', true),
    ('creator', false),
  ]) {
    test(
      'only the root owner approves a child at a terminal ($actor, $own)',
      () async {
        final wire = ['--approval-channel', 'wire', '--approval-ref', 'item/9'];
        final (s, id, _, answer) = await certified(actor, own: own);
        final open = !['assignee', 'creator'].contains(actor);
        // Whether the role accepts the actor, before anyone approves.
        bool holds(String person, String? agent) => switch (actor) {
          'anyone' => true,
          'directPerson' => agent == null,
          'authorOrOwner' => agent == null && person != 'sam',
          'creator' => agent == null && person == 'casey',
          _ => person == 'casey',
        };
        s.answer = 'take $id';
        for (final (person, agent) in team) {
          final t = copyOf(s)..answer = 'take $id';
          final role = holds(person, agent);
          final code = role && person == owner ? 0 : 1;
          final result = await t.write(
            'take',
            id,
            person: person,
            agent: agent,
            code: code,
          );
          if (code == 0) {
            await t.run(['check']);
          } else {
            refused(result, role ? 'approval.rejected' : 'states.actor');
            expect(t.prompts, isEmpty);
          }
        }

        // Every hint works as printed, on the channel its reader can use.
        final who = open ? owner : 'casey';
        final channel = open ? 'tty' : 'wire';
        answer(
          approvedReply(data(await s.run(['approval-request', id]))['subject']),
        );
        final next = await primeRoute(s, id, 'casey');
        expect((next['requiredPerson'], next['terminal']), (who, open));
        final inspect = next['inspect'] as Fields;
        final asked = data(
          await s.run([
            inspect['command'] as String,
            ...filled(inspect['argv']),
          ]),
        );
        expect(asked['channel'], channel);
        final needs = rows(next, 'missingInputs').map((r) => r['option']);
        expect(needs, [if (!open) '--approval-ref']);
        for (final hint in [
          filled(data(await s.run(['show', id]))['command']),
          filled(data(await s.run(['next']))['command']),
          [next['command'] as String, ...filled(next['argv'])],
        ]) {
          final t = copyOf(s)..answer = 'take $id';
          await t.run(hint);
          final event = history(t.item(id)).last;
          expect((event['person'], event['channel']), (who, channel));
          await t.run(['check']);
        }

        // Another person may still run the step on the root owner's decision.
        await s.write('take', id, person: 'casey', args: wire);
        await s.run(['check']);

        // Receipts casey typed at a terminal before this rule still replay.
        for (final named in [own ? 'casey' : null, owner]) {
          final old = Project(s.runner, [
            for (final row in s.store.rows)
              idOf(row.item) == id
                  ? withReceipt(row.item, named, terminal: true)
                  : row.item,
          ]);
          await old.run(['check']);
          await old.write('file', id, person: 'casey');
        }
      },
    );
  }

  for (final (who, by, channel) in [
    ('casey', author, 'wire'),
    ('casey', 'Desk Writer', 'wire'),
    ('Casey Jones', 'Desk "Night" Writer', 'wire'),
    (owner, 'Desk Writer', 'tty'),
  ]) {
    test('an approval hint keeps the exact creator ($who, $by)', () async {
      final (s, id, _, answer) = await certified('creator', by: who, agent: by);
      s.answer = 'take $id';
      await s.run(['show', id], json: false);
      for (final viewer in [null, owner, 'casey']) {
        final next = await primeRoute(s, id, viewer);
        expect(next['mode'], 'waiting');
        expect(next['argv'], [id]);
        expect((next['requiredPerson'], next['requiredAgent']), (who, by));
        final inspect = next['inspect'] as Fields;
        final asked = data(
          await s.run([
            inspect['command'] as String,
            ...filled(inspect['argv']),
          ]),
        );
        expect(asked['channel'], channel);
        answer(approvedReply(asked['subject']));
      }
      final wire = ['--approval-channel', 'wire', '--approval-ref', 'item/9'];
      refused(
        await s.write('take', id, person: who, args: wire, code: 1),
        'states.actor',
      );
      for (final read in [
        ['show', id],
        ['next'],
      ]) {
        final t = copyOf(s)..answer = 'take $id';
        await t.run(filled(data(await s.run(read))['command']));
        final event = history(t.item(id)).last;
        expect((event['agent'], event['channel']), (by, channel));
        await t.run(['check']);
      }
    });
  }

  for (final (actor, agent) in [
    ('anyone', null),
    ('assignee', null),
    ('creator', null),
    ('creator', 'Desk Writer'),
  ]) {
    test('a parent hint names a usable channel ($actor, $agent)', () async {
      final (s, id, _, answer) = await certified(
        actor,
        agent: agent,
        notes: true,
      );
      final note = await makeItem(s, 'note', parent: id);
      final closed = data(await s.write('keep', note));
      final parent = closed['parent'] as Fields;
      final (person, channel) = actor == 'anyone'
          ? (owner, 'tty')
          : ('casey', 'wire');
      expect(parent['person'], person);
      expect(parent['prerequisite'], isNull);
      answer(
        approvedReply(data(await s.run(['approval-request', id]))['subject']),
      );
      s.answer = 'take $id';
      await s.run(filled(parent['command']));
      final event = history(s.item(id)).last;
      expect((event['person'], event['agent']), (person, agent));
      expect(event['channel'], channel);
      await s.run(['check']);
    });
  }

  test(
    'a terminal step is refused when its role is not the root owner',
    () async {
      final (s, id, _, _) = await certified('assignee', wire: false);
      s.answer = 'take $id';
      for (final (person, rule) in [
        ('casey', 'approval.rejected'),
        (owner, 'states.actor'),
      ]) {
        refused(await s.write('take', id, person: person, code: 1), rule);
      }
      refused(await s.run(['approval-request', id], code: 1), 'states.actor');
      expect(s.prompts, isEmpty);
      expect(data(await s.run(['show', id])).containsKey('command'), isFalse);
      expect(data(await s.run(['next']))['id'], isNull);
      final info = data(await s.run(['prime', '--person', 'casey']));
      final row = rows(info, 'waiting').singleWhere((r) => r['id'] == id);
      expect((row['next'] as Fields)['diagnosticCodes'], ['states.actor']);

      final (t, own, _, _) = await certified(
        'assignee',
        wire: false,
        assignee: owner,
      );
      t.answer = 'take $own';
      await t.write('take', own);
      await t.run(['check']);
    },
  );

  // Every hint of a terminal approval on a child. Only the root owner may give
  // it, so a role for one other person has to be theirs.
  for (final (identity, legacy, label, title) in const [
    ('any', 'author', 'author', 'author'),
    ('any', 'reviewer', 'reviewer', 'reviewer'),
    ('creator-pair', 'creator', 'author', 'author'),
    ('direct-person', 'directPerson', 'person', 'person'),
    ('root-owner', 'owner', 'owner', 'Owner'),
    ('effective-assignee', 'assignee', 'assignee', 'Assignee'),
    ('creator-or-owner', 'authorOrOwner', 'author or owner', 'author or owner'),
  ]) {
    for (final role in [legacy, if (legacy != 'reviewer') 'copyist']) {
      final own = role == legacy;
      final l = own ? label : role;
      final exact = identity == 'creator-pair';
      final agent = !['direct-person', 'root-owner'].contains(identity);
      test('$role ($identity) hints at the root owner', () async {
        final s = await text.loadRole(role, identity, 'terminal', null);
        final e = await text.make(s);
        final by = exact ? owner : text.creator;
        final to = identity == 'effective-assignee' ? owner : text.assignee;
        final pair = await text.make(s, parent: e, person: by, assigned: to);
        final solo = await text.make(
          s,
          parent: e,
          person: by,
          agent: null,
          assigned: to,
        );
        for (final (args, target) in [
          (['show', pair], pair),
          (['show', solo], solo),
          (['next'], anyOf(pair, solo)),
        ]) {
          final item = data(await s.run(args));
          final id = item['id'] as String;
          expect(id, target);
          final through = exact && id == pair ? ' --agent "$author"' : '';
          final command =
              'dandori take $id --person $owner$through --revision ${s.revision(id)} --reason WHY';
          final hint = !exact
              ? text.hints[identity]!.terminal
              : id == pair
              ? '{L} only ({P} through agent "$author"; must confirm at a terminal): {C}'
              : '{L} only ({P}; --agent is forbidden; must confirm at a terminal): {C}';
          final next = hint
              .replaceAll('{L}', l)
              .replaceAll('{T}', own ? title : role)
              .replaceAll('{P}', owner)
              .replaceAll('{C}', command);
          expect((item['command'], item['next']), (command, next));
          final plain = (await s.run(args, json: false)).out;
          expect(plain, contains('Next: $next\n'));
        }

        for (final viewer in [null, owner, text.creator, text.assignee]) {
          final as = [
            if (viewer != null) ...['--person', viewer],
          ];
          final info = data(await s.run(['prime', ...as]));
          for (final id in [pair, solo]) {
            final code = own ? 'actor.creator_required' : 'states.actor';
            expect(
              text.brief(info, id),
              exact && id == pair
                  ? 'waiting waiting show $id | $l $owner $author false [] [$code] approval-request'
                  : 'personOnly handoff take $id --person $owner --revision ${s.revision(id)} --reason WHY'
                        ' | $l $owner null true [--reason] [] approval-request',
              reason: '$viewer',
            );
          }
          final limited = rows(info, 'restrictedActions')
              .where((r) => r['kind'] == 'article' && r['command'] == 'take')
              .map((r) => (r['actor'], r['allowsAgent'], r['terminal']));
          expect(limited, [(l, agent, true)]);
        }
      });
    }
  }
}
