import 'dart:io';

import 'support/seam_internal.dart';
import 'support/seam_press.dart';
import 'support/seam_role_output.dart';

void main() {
  test(
    '4940054 ordered role, read, approval, lock and session projections',
    () async {
      final expected = await File('test/support/seam_roles_4940054.json')
          .readAsString();
      expect(jsonEncode(await roleOutput()), expected.trim());
    },
  );
  for (final (rule, legacy, label, group, person, agent) in [
    ('root-owner', 'owner', 'owner', 'personOnly', owner, null),
    ('direct-person', 'directPerson', 'person', 'personOnly', owner, null),
    ('creator-pair', 'creator', 'author', 'waiting', owner, author),
    (
      'creator-or-owner',
      'authorOrOwner',
      'author or owner',
      'personOnly',
      owner,
      null,
    ),
    ('effective-assignee', 'assignee', 'assignee', 'agent', owner, null),
    ('any', 'author', 'author', 'agent', null, null),
  ]) {
    for (final alias in [false, true]) {
      final role = alias ? 'copyist' : legacy;
      final display = alias ? role : label;
      test(
        '$role ($rule) routes work without leaking an unauthorized agent option',
        () async {
          final yaml = newsroom
              .replaceFirst(
                '[editor, publisher]',
                alias
                    ? '[editor, publisher, {id: copyist, identity: $rule}]'
                    : '[editor, publisher]',
              )
              .replaceFirst('actor: assignee', 'actor: $role');
          final runner =
              await loadPress(yaml: yaml) as ConfiguredWorkflowRunner;
          final s = Project(runner);
          final e = await create(s, 'CITY');
          final a = await create(s, 'CITY', parent: e);
          final info = data(await s.run(['prime', '--person', owner]));
          final read =
              rows(info, 'agent').singleWhere((r) => r['id'] == e)['next']
                  as Fields;
          expect(read['actorRole'], 'editor');
          expect(read['command'], 'inspect');
          final hint =
              rows(info, group).singleWhere((r) => r['id'] == a)['next']
                  as Fields;
          expect(hint['actorRole'], display);
          expect(hint['requiredPerson'], person);
          expect(hint['requiredAgent'], agent);
          expect(hint['command'], group == 'waiting' ? 'show' : 'take');
          expect((hint['argv'] as List).contains('--agent'), group == 'agent');
          final restricted = rows(
            info,
            'restrictedActions',
          ).where((r) => r['command'] == 'take');
          final personOnly = rule == 'root-owner' || rule == 'direct-person';
          if (personOnly) {
            expect(restricted.single['actor'], display);
            expect(restricted.single['allowsAgent'], false);
            final help = renderWorkflowHelp(
              runner.codec.workflow,
              runner.registry,
            ).split('\n').singleWhere((l) => l.trimLeft().startsWith('take '));
            expect(help, contains(display));
            expect(help, isNot(contains('--agent <AGENT>')));
          } else {
            expect(restricted, isEmpty);
          }
          if (personOnly || rule == 'effective-assignee') {
            final offers = <String, bool>{};
            for (final cmd in [
              ['show', a],
              ['next'],
            ]) {
              final item = data(await s.run(cmd));
              expect(item['id'], a);
              expect(item['command'], startsWith('dandori take $a '));
              if (personOnly)
                expect(item['command'], isNot(contains('--agent')));
              offers[cmd.first] = (item['next'] as String).contains('[--agent');
            }
            expect(offers, {'show': !personOnly, 'next': !personOnly});
          }
        },
      );
    }
  }
  test('multiple actor-dependent routes stay conditional without probing the second winner', () async {
    var calls = 0;
    final probe = WorkflowModule(
      id: 'probe',
      checks: {
        'isCopyist': ModuleCheck(
          snapshot: (ctx) {
            calls++;
            if (ctx.actor?.person == owner) return null;
            return Diagnostic(
              location: ctx.id,
              rule: 'copy.actor',
              reason: 'Missing actor.',
              repair: 'Specify actor.',
            );
          },
        ),
      },
    );
    final yaml = newsroom
        .replaceFirst('[press]', '[press, probe]')
        .replaceFirst(
          '[editor, publisher]',
          '[editor, {id: publisher, identity: effective-assignee}]',
        )
        .replaceFirst('actor: assignee', 'actor: publisher')
        .replaceFirst(
          'edges: [{id: begin, from: queued, to: editing}]',
          'edges: [{id: begin, from: queued, to: editing, gates: [ready]}, {id: end, from: queued, to: filed, gates: [ready]}]',
        );
    final s = Project(
      await loadPress(
        yaml:
            '${yaml}gates:\n  - id: ready\n    checks: [{id: eligible, name: isCopyist}]\n',
        catalog: [press(), probe],
      ),
    );
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    calls = 0;
    final next =
        rows(
              data(await s.run(['prime', '--person', owner])),
              'agent',
            ).singleWhere((r) => r['id'] == a)['next']
            as Fields;
    expect(next['actorRole'], 'publisher');
    expect(next['mode'], 'conditional_delegated');
    expect(next['command'], 'take');
    expect(calls, 1);
    await s.write('take', a, agent: author);
    expect(s.item(a).fields['status'], 'editing');
  });
  test('parent choice uses its declared role once both after write and while waiting', () async {
    var calls = 0;
    final probe = WorkflowModule(
      id: 'probe',
      checks: {
        'eligible': ModuleCheck(
          snapshot: (_) {
            calls++;
            return null;
          },
        ),
      },
    );
    final yaml = newsroom
        .replaceFirst('[press]', '[press, probe]')
        .replaceFirst(
          '[editor, publisher]',
          '[editor, {id: publisher, identity: root-owner}]',
        )
        .replaceFirst('actor: owner', 'actor: publisher')
        .replaceFirst('to: printed}', 'to: printed, gates: [ready]}');
    final s = Project(
      await loadPress(
        yaml:
            '${yaml}gates:\n  - id: ready\n    checks: [{id: probe, name: eligible}]\n',
        catalog: [press(), probe],
      ),
    );
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    await s.write('take', a, agent: author);
    calls = 0;
    final parent =
        data(await s.write('file', a, agent: author))['parent'] as Fields;
    expect(calls, 1);
    expect(parent['role'], 'publisher');
    expect(parent['person'], owner);
    expect(
      parent['command'],
      allOf(startsWith('dandori publish $e '), isNot(contains('--agent'))),
    );
    calls = 0;
    expect(rows(data(await s.run(['next'])), 'parents').single, parent);
    expect(calls, 1);
    final plain = (await s.run(['next'], json: false)).out;
    expect(plain, contains('dandori publish $e '));
    expect(plain, isNot(contains('[--agent')));
  });
}
