import 'support/approval_owner.dart';

void main() {
  for (final (identity, by, runs) in [
    ('any', author, team),
    ('creator-pair', author, [(owner, author)]),
    ('creator-pair', 'Desk Writer', [(owner, 'Desk Writer')]),
    ('creator-pair', null, [(owner, null)]),
    ('direct-person', author, team.where((a) => a.$2 == null)),
    ('creator-or-owner', author, [(owner, author)]),
    ('creator-or-owner', 'Desk Writer', [(owner, 'Desk Writer')]),
    ('creator-or-owner', null, [(owner, null)]),
    ('root-owner', author, <(String, String?)>[]),
    ('effective-assignee', author, <(String, String?)>[]),
  ]) {
    test('$identity works or refuses under a root without an owner '
        '(creator agent: $by)', () async {
      const rules =
          '        import: {steps: [assembling], actor: copyist, requiredFields: [sections]}\n'
          '        editRules: [{id: fix, actor: copyist, steps: [assembling], sections: [desk]}]\n';
      final bound = await loadPress(
        yaml:
            '${newsroom.replaceFirst('initial: assembling\n', 'initial: assembling\n        hasOwner: false\n$rules').replaceFirst('[editor, publisher]', '[{id: copyist, identity: $identity}]').replaceFirst(RegExp(r'readCommands:\n.*\n'), '').replaceFirst(RegExp(r'        readSteps:\n.*\n'), '').replaceAll(RegExp('actor: (author|assignee|owner)'), 'actor: copyist').replaceFirst('        allowsAssignee: true\n', rules.replaceAll('assembling', 'queued').split('\n').first + '\n')}evidenceFields:\n  - {id: sections, kind: orderedSectionList}\n',
      );
      final s = Project(bound);
      final root = await makeItem(s, 'edition', person: owner, agent: by);
      final id = await makeItem(
        s,
        'article',
        parent: root,
        person: owner,
        agent: by,
      );
      final stuck = runs.isEmpty;

      for (final (target, step) in [(root, 'publish'), (id, 'take')]) {
        for (final action in [step, 'replace', 'import']) {
          for (final actor in {...team, ...runs}) {
            final copy = Project(bound);
            copy.store.rows.addAll([
              for (final row in s.store.rows)
                if (action == 'import' && idOf(row.item) == target)
                  saved(change(row.item, text: {'Desk': 'ARTS'}), ['Desk'])
                else
                  row,
            ]);
            final code = runs.contains(actor) ? 0 : 1;
            final result = await copy.write(
              action,
              target,
              person: actor.$1,
              agent: actor.$2,
              text: action == 'replace' ? 'ARTS' : null,
              args: [
                if (action == 'replace') ...['--section', 'Desk'],
              ],
              code: code,
            );
            if (code == 0) {
              await copy.run(['check']);
            } else {
              refused(result, 'states.actor');
            }
          }
        }
        final shown = data(await s.run(['show', target]));
        expect((shown['context'] as Fields)['assignee'], isNull);
        expect(shown.containsKey('command'), !stuck);
        await s.run(['show', target], json: false);
        if (!stuck) {
          final t = copyOf(s);
          await t.run(filled(shown['command']));
          await t.run(['check']);
        }
      }

      for (final viewer in [null, owner, 'sam']) {
        final as = [
          if (viewer != null) ...['--person', viewer],
        ];
        expect(data(await s.run(['next', ...as]))['id'], stuck ? isNull : id);
        final info = data(await s.run(['prime', ...as]));
        final next = {
          for (final group in ['agent', 'personOnly', 'waiting'])
            for (final row in rows(info, group)) row['id']: row['next'],
        };
        for (final target in [root, id]) {
          final route = next[target] as Fields;
          expect(route['argv'], isNot(contains(null)));
          if (stuck) {
            expect(route['mode'], 'waiting');
            expect(route['diagnosticCodes'], ['states.actor']);
          } else if (identity.startsWith('creator')) {
            // Only the exact creator may act, so nobody is told to be them.
            final direct = by == null && viewer == owner;
            expect(route['mode'], direct ? 'handoff' : 'waiting');
            expect(
              (route['requiredPerson'], route['requiredAgent']),
              (owner, by),
            );
          }
          if ((route['mode'] as String) != 'waiting') {
            await copyOf(s)
                .run([route['command'] as String, ...filled(route['argv'])]);
          }
        }
      }

      // Closing the last child points at a parent step only if one can run.
      if (stuck) return;
      final (person, agent) = runs.first;
      await s.write('take', id, person: person, agent: agent);
      final closed = data(
        await s.write('file', id, person: person, agent: agent),
      );
      final parent = closed['parent'] as Fields;
      expect(rows(data(await s.run(['next'])), 'parents').single, parent);
      await s.run(['next'], json: false);
      await s.run(filled(parent['command']));
      await s.run(['check']);
    });
  }

  test('no hint asks for a parent step that needs a missing owner', () async {
    final yaml = newsroom.replaceFirst(
      'initial: assembling',
      'initial: assembling\n        hasOwner: false',
    );
    final s = Project(await loadPress(yaml: yaml));
    final root = await create(s, 'CITY');
    final id = await makeItem(s, 'article', parent: root, assignee: 'casey');
    await s.write('take', id, person: 'casey');
    final closed = data(await s.write('file', id, person: 'casey'));
    expect(closed.containsKey('parent'), isFalse);
    final next = data(await s.run(['next']));
    expect(next['id'], isNull);
    expect(next['parents'] ?? const <Object?>[], isEmpty);
    final shown = data(await s.run(['show', root]));
    expect(shown.containsKey('command'), isFalse);
  });

  test('nobody approves under a root without an owner', () async {
    final (s, id, host, _) = await certified('anyone', owned: false);
    refused(await s.run(['approval-request', id], code: 1), 'states.actor');
    final asked = host.calls.length;
    s.answer = 'take $id';
    for (final args in [
      <String>[],
      ['--approval-channel', 'wire', '--approval-ref', 'item/9'],
    ]) {
      refused(await s.write('take', id, args: args, code: 1), 'states.actor');
    }
    expect(s.prompts, isEmpty);
    expect(host.calls.length, asked);
    expect(data(await s.run(['next']))['id'], isNull);
  });
}
