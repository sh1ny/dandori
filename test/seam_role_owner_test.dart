import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;
import 'package:dandori/src/core/checks.dart'
    show CheckRegistry, RegisteredCheck;
import 'package:dandori/src/workflow_loader.dart' show ConfiguredWorkflowRunner;

import 'support/approval_owner.dart' hide team;
import 'support/editorial.dart' show EditorialHost, grants;

const _team = [
  (owner, null),
  (owner, author),
  ('casey', null),
  ('casey', author),
  ('sam', null),
  ('sam', author),
];

// The project's items, with other fields on the root. Null removes its owner.
List<Item> _reroot(Project s, String root, Fields? fields) => [
  for (final row in s.store.rows)
    if (idOf(row.item) != root)
      row.item
    else
      (
        fields: {...row.item.fields, ...?fields}
          ..removeWhere((key, _) => fields == null && key == 'owner'),
        title: row.item.title,
        sections: row.item.sections,
      ),
];

Future<ConfiguredWorkflow> _bind(
  String identity,
  String fields, {
  bool owned = true,
  String guard = 'reviewVerdict',
}) => loadPress(
  yaml:
      '${newsroom.replaceFirst('name: reviewVerdict', 'name: $guard').replaceFirst('initial: assembling', 'initial: assembling\n        hasOwner: $owned').replaceFirst('[editor, publisher]', '[editor, {id: copyist, identity: $identity}]').replaceFirst('actor: author', 'actor: copyist').replaceFirst('actor: assignee', 'actor: copyist').replaceFirst('        allowsAssignee: true\n', '$fields        import: {steps: [queued], actor: copyist, requiredFields: [sections]}\n')}evidenceFields:\n  - {id: sections, kind: orderedSectionList}\n',
);

/// An article casey made with [agent], certified and ready to take, under
/// [yaml]. Its approvals never reach the provider.
Future<(Project, String, EditorialHost)> _sealed(
  String yaml, {
  String? agent = 'Desk Writer',
  String? assignee = 'casey',
}) async {
  final host = EditorialHost()
    ..response = (_) => {
      'id': 'editorial',
      'checks': <Object>[],
      'actions': <Object>[],
      'approvals': [
        {'name': 'answer'},
      ],
    };
  final s = Project(
    await loadWorkflow(
      project: source(yaml),
      modules: [press()],
      plugins: grants,
      host: host,
    ),
  );
  final id = await makeItem(
    s,
    'article',
    parent: await create(s, 'CITY'),
    agent: agent,
    assignee: assignee,
  );
  await s.write('certify', id);
  return (s, id, host);
}

Object? repair(Result result) =>
    rows(jsonDecode(result.out) as Fields, 'errors').single['repair'];

/// [loaded] with a gate check that asks for a terminal. The loader accepts no
/// such check in a gate, so only a registry built in Dart can hold one.
ConfiguredWorkflow _typed(ConfiguredWorkflowRunner loaded) {
  final old = loaded.registry;
  final workflow = loaded.codec.workflow;
  final registry = CheckRegistry(
    {
      for (final kind in workflow.allKindSpecs)
        for (final transition in kind.effectiveTransitions)
          for (final name in transition.checks) name: old.lookup(name),
      'reviewVerdict': const RegisteredCheck(requiresInteractiveTerminal: true),
    },
    readSteps: {'deskRead': old.lookupReadStep('deskRead')},
    sectionShapes: old.sectionShapes,
    sectionValidators: old.sectionValidators,
  );
  return ConfiguredWorkflowRunner(
    codec: CoreMarkdownCodec(
      workflow: workflow,
      sectionValidators: registry.sectionValidators,
      boundRegistry: registry,
    ),
    registry: registry,
  );
}

void main() {
  for (final (agent, who) in [
    ('Desk Writer', 'casey through agent "Desk Writer"'),
    (null, 'casey; --agent is forbidden'),
  ]) {
    test('a plain parent hint keeps the exact creator ($agent)', () async {
      final (s, id, _, _) = await certified(
        'creator',
        agent: agent,
        notes: true,
      );
      final note = await makeItem(s, 'note', parent: id);
      final args = ['keep', note, '--person', owner, '--revision'];
      final closed = await s.run([...args, s.revision(note)], json: false);
      for (final plain in [
        closed,
        await s.run(['next'], json: false),
        await s.run(['prime', '--person', 'sam'], json: false),
      ]) {
        expect(plain.out, contains('author only ($who)'));
      }
    });
  }

  // An approval by the exact creator at each kind of channel. A blocked step
  // keeps them too.
  const tty = '{id: tty, provider: terminal}';
  const wire = '{id: wire, provider: editorial.answer}';
  const post = '{id: post, provider: editorial.answer}';
  const guard = '    guards: [{id: typed, name: terminalConfirm}]\n';
  for (final (label, channels, extra, channel, reason) in [
    ('external only', [wire], '', null, ''),
    ('two external', [tty, wire, post], '', 'wire', ''),
    ('guarded', [tty, wire], guard, 'wire', ''),
    ('gated', [tty, wire], '', 'wire', ''),
    (
      'blocked',
      [tty, wire],
      '    guards: [{id: matching, name: reviewVerdict}]\n',
      'wire',
      'Wrong desk ',
    ),
  ]) {
    test('hints of a closed terminal keep creator and channel '
        '($label)', () async {
      var yaml = approvedYaml('creator')
          .replaceFirst('[$tty, $wire]', '[${channels.join(', ')}]')
          .replaceFirst(
            '    edges: [{id: begin,',
            '$extra    edges: [{id: begin,',
          );
      if (reason.isNotEmpty)
        yaml = yaml.replaceFirst('desk: CITY', 'desk: ARTS');
      final gated = label == 'gated';
      if (gated) {
        yaml = yaml.replaceFirst(
          'to: editing}',
          'to: editing, gates: [typed]}',
        );
        yaml =
            '${yaml}gates: [{id: typed, checks: [{id: typed, name: reviewVerdict}]}]\n';
      }
      final (s, id, _) = await _sealed(yaml);
      if (gated) s.runner = _typed(s.runner as ConfiguredWorkflowRunner);
      final shown = data(await s.run(['show', id]));
      final end = channel == null
          ? ''
          : ' --approval-channel $channel --approval-ref <reference>';
      final command =
          'dandori take $id --person casey --agent "Desk Writer" --revision ${s.revision(id)}$end';
      final hint = 'author only (casey through agent "Desk Writer"): $command';
      expect(shown['command'], command);
      expect(shown['next'], reason.isEmpty ? hint : '$reason($hint)');
      if (reason.isNotEmpty) return;
      final next = await primeRoute(s, id, owner);
      expect((next['requiredAgent'], next['terminal']), ('Desk Writer', false));
      expect((next['inspect'] as Fields)['argv'], [
        id,
        if (channel != null) ...['--approval-channel', channel],
      ]);
    });
  }

  // A hint of an approval without a purpose quotes a name with a space.
  for (final (role, purpose, person, end) in [
    (
      'assignee',
      '',
      '"Casey Jones"',
      ' --approval-channel wire --approval-ref <reference>',
    ),
    ('assignee', '    approvalPurpose: proof\n', 'Casey Jones', ''),
    ('anyone', '', '"Alex Kim"', ''),
    ('owner', '', '"Alex Kim"', ''),
  ]) {
    test('a hint names $person ($role)', () async {
      final yaml = approvedYaml(role).replaceFirst(
        '    edges: [{id: begin,',
        '$purpose    edges: [{id: begin,',
      );
      final (made, id, _) = await _sealed(yaml, assignee: 'Casey Jones');
      final parent = made.item(id).fields['parent'] as String;
      final s = Project(
        made.runner,
        _reroot(made, parent, {'owner': 'Alex Kim'}),
      );
      expect(
        data(await s.run(['show', id]))['command'],
        'dandori take $id --person $person --revision ${s.revision(id)}$end',
      );
    });
  }

  // Only a terminal can approve hold, declared before the named step. The edits
  // let both complete the article unsuggested, make take wait for a check or a
  // gate, move hold to another status, or add a step from the given status.
  const done = (
    'to: editing}]',
    'to: editing}, {id: end, from: queued, to: filed}]\n    suggest: false',
  );
  const waits = ('desk: CITY', 'desk: ARTS');
  const gated = (
    'begin, from: checked, to: editing}]',
    'begin, from: checked, to: editing, gates: [shut]}]',
  );
  const shut = (
    'evidenceFields:',
    'gates: [{id: shut, checks: [{id: no, name: "!reviewVerdict"}]}]\n'
        'evidenceFields:',
  );
  const away = ('held, from: checked', 'held, from: queued');
  String extra(String id, String from, [String to = 'editing']) =>
      '  - id: $id\n    command: $id\n    actor: anyone\n'
      '    edges: [{id: $id, from: $from, to: $to}]\n';
  final early = (
    '{id: held, from: checked, to: editing}]\n',
    '{id: held, from: checked, to: editing}, '
        '{id: kin, from: queued, to: editing}]\n${extra('early', 'queued')}',
  );
  final end = (
    '  - id: take\n',
    '${extra('early', 'queued', 'filed')}  - id: take\n',
  );
  final late = ('  - id: file\n', '${extra('late', 'checked')}  - id: file\n');
  for (final (actor, wire, before, edits, step, code) in [
    ('assignee', true, 'take', [], 'take', null),
    ('assignee', true, 'file', [], 'take', null),
    ('assignee', true, 'take', [done], 'take', null),
    ('assignee', true, 'take', [waits], 'take', null),
    ('assignee', true, 'take', [early], 'take', null),
    ('assignee', true, 'take', [done, end], 'take', null),
    ('assignee', true, 'take', [away], 'take', null),
    ('assignee', true, 'take', [late, waits], 'late', null),
    ('assignee', true, 'take', [late, gated, shut], 'late', null),
    ('anyone', true, 'take', [away], 'take', null),
    ('anyone', true, 'take', [], 'hold', 'approval.unavailable'),
    ('assignee', false, 'take', [], null, 'states.actor'),
    ('assignee', false, 'take', [done], null, 'states.actor'),
  ]) {
    test('a step nobody can run is no choice '
        '($step before $before, $code, $edits)', () async {
      var yaml = notedYaml(approvedYaml('assignee', wire: wire))
          .replaceFirst('  - id: $before\n', '''
  - id: hold
    command: hold
    actor: $actor
    approvals: [$tty]
    edges: [{id: held, from: checked, to: editing}]
  - id: $before
    guards: [{id: matching, name: reviewVerdict}]
''');
      for (final (from, to) in edits) {
        yaml = yaml.replaceAll(from, to);
      }
      final (s, id, _) = await _sealed(yaml);
      String? action(Object? hint) => (hint as String?)?.split(' ')[1];
      final shown = data(await s.run(['show', id]))['command'];
      expect(action(shown), edits.contains(done) ? null : step);
      final route = await primeRoute(s, id, 'sam');
      expect(
        (route['diagnosticCodes'] as List).contains('states.actor'),
        step == null && !edits.contains(done),
      );
      final inspect = route['inspect'] as Fields?;
      final request = await s.run([
        'approval-request',
        ...(inspect?['argv'] as List? ?? [id]).cast<String>(),
      ], code: code == null ? 0 : 1);
      if (code != null) refused(request, code);
      // A first step that somebody can run elsewhere still decides for next.
      final elsewhere = actor == 'anyone' && edits.contains(away);
      final waiting = edits.singleOrNull == waits;
      final ready = step != null && !waiting && !elsewhere;
      expect(data(await s.run(['next']))['id'], ready ? id : null);
      final other = data(await s.run(['next', '--person', 'sam']))['reason'];
      expect('$other'.contains('"hold"'), step == null);
      final plan = await create(s, 'CITY');
      await makeItem(s, 'article', parent: plan, assignee: 'casey');
      final open = data(await s.run(['next', '--plan', plan]));
      final forSam = await s.run(['next', '--plan', plan, '--person', 'sam']);
      if (open['id'] == null) {
        expect(open['reason'], data(forSam)['reason']);
        if (waiting) expect(open['reason'], other);
      }
      final note = await makeItem(s, 'note', parent: id);
      final parent = data(await s.write('keep', note))['parent'] as Fields?;
      expect(action(parent?['command']), step);
    });
  }

  test('a refused terminal names a route that works', () async {
    for (final (role, wire, route) in [
      ('anyone', true, '"$owner"'),
      ('assignee', true, '"wire"'),
      ('assignee', false, null),
    ]) {
      final (s, id, _, _) = await certified(role, wire: wire);
      final result = await s.write('take', id, person: 'casey', code: 1);
      refused(result, 'approval.rejected');
      if (route != null) {
        expect(repair(result), contains(route));
        continue;
      }
      final request = await s.run(['approval-request', id], code: 1);
      expect(repair(result), repair(request));
    }
  });

  for (final own in [true, false]) {
    test('an approval purpose keeps its own rules (own owner: $own)', () async {
      final yaml = approvedYaml('assignee', own: own).replaceFirst(
        '    edges: [{id: begin,',
        '    approvalPurpose: proof\n    edges: [{id: begin,',
      );
      final (s, id, _) = await _sealed(yaml);
      final request = data(await s.run(['approval-request', id]));
      expect((request['subject'] as Fields)['owner'], own ? 'casey' : null);
      final next = await primeRoute(s, id, 'casey');
      expect((next['requiredPerson'], next['terminal']), ('casey', true));
      expect(next['argv'], isNot(contains('--approval-channel')));
    });
  }

  for (final purpose in ['', '    approvalPurpose: proof\n']) {
    for (final own in [true, false]) {
      test('nobody approves under a root without an owner '
          '(own owner: $own, "${purpose.trim()}")', () async {
        final yaml = approvedYaml('anyone', own: own, owned: false)
            .replaceFirst(
              '    edges: [{id: begin,',
              '$purpose    edges: [{id: begin,',
            );
        final (s, id, host) = await _sealed(yaml);
        final asked = host.calls.length;
        s.answer = 'take $id';
        final before = s.revision(id);
        for (final args in [
          <String>[],
          ['--approval-channel', 'wire', '--approval-ref', 'item/9'],
        ]) {
          final channel = args.take(2);
          refused(
            await s.run(['approval-request', id, ...channel], code: 1),
            'states.actor',
          );
          refused(
            await s.write('take', id, args: args, code: 1),
            'states.actor',
          );
        }
        expect((s.prompts.length, host.calls.length), (0, asked));
        expect(s.revision(id), before);
        final shown = data(await s.run(['show', id]));
        expect(shown.containsKey('command'), isFalse);
        final next = await primeRoute(s, id, owner);
        expect(next['diagnosticCodes'], ['states.actor']);
      });
    }
  }

  test('a missing assignee gets its own advice only when one helps', () async {
    const own = '        allowsAssignee: true\n';
    final yaml = await _bind('effective-assignee', own, owned: false);
    final s = Project(yaml);
    final parent = await create(s, 'CITY');
    final bare = await makeItem(s, 'article', parent: parent);
    final given = await makeItem(s, 'article', parent: parent, assignee: 'sam');
    final advice = repair(await s.write('take', bare, person: 'sam', code: 1));
    final other = repair(await s.write('take', given, person: 'rae', code: 1));
    expect(advice, isNot(other));
    await s.write('take', given, person: 'sam');

    // An assignee does not help a step with approvals or one for the root
    // owner. Both give the same advice, whoever runs them.
    final o = Project(await _bind('root-owner', own, owned: false));
    final item = await makeItem(o, 'article', parent: await create(o, 'CITY'));
    final ownerless = {
      repair(await o.write('take', item, person: 'sam', code: 1)),
    };
    for (final assignee in [null, 'sam']) {
      final (t, id, _) = await _sealed(
        approvedYaml('assignee', owned: false),
        assignee: assignee,
      );
      ownerless
        ..add(repair(await t.run(['approval-request', id], code: 1)))
        ..add(repair(await t.write('take', id, person: 'sam', code: 1)));
    }
    expect(ownerless, hasLength(1));
    expect(ownerless.intersection({advice, other}), isEmpty);
  });

  for (final (identity, agent, person, who, by, typed) in [
    ('creator-or-owner', author, 'casey', 'casey', ' --agent "$author"', false),
    ('creator-or-owner', null, 'casey', 'casey', '', false),
    ('creator-or-owner', null, 'casey', 'casey', '', true),
    ('creator-or-owner', null, 'Casey Jones', '"Casey Jones"', '', false),
    ('any', null, 'casey', '<copyist>', '', false),
  ]) {
    test('plain hints work without a root owner '
        '($identity, $person, $agent, typed: $typed)', () async {
      final yaml = await _bind(
        identity,
        '        allowsAssignee: true\n',
        owned: false,
        guard: typed ? 'terminalConfirm' : 'reviewVerdict',
      );
      final s = Project(yaml);
      final id = await makeItem(
        s,
        'article',
        parent: await create(s, 'CITY'),
        person: person,
        agent: agent,
      );
      final note = typed ? '; must confirm at a terminal' : '';
      final exact = switch ((identity, agent)) {
        ('any', _) => '',
        (_, null) => 'copyist only ($person; --agent is forbidden$note): ',
        _ => 'copyist only ($person through agent "$author"): ',
      };
      final next =
          'Next: ${exact}dandori take $id --person $who$by --revision ${s.revision(id)}';
      final brief = await s.run(['prime', '--person', person], json: false);
      expect(brief.out, contains(exact.replaceFirst('$note): ', ')')));
      for (final args in [
        ['show', id],
        ['next'],
        ['next', '--person', 'sam'],
      ]) {
        final plain = (await s.run(args, json: false)).out;
        expect(plain, contains('Assignee: none\n'));
        expect(plain, contains(next));
        expect(plain, isNot(contains('null')));
      }
      if (!typed) return;
      final route = await primeRoute(s, id, 'sam');
      expect((route['requiredPerson'], route['terminal']), (person, true));
      expect(route['argv'], containsAllInOrder(['--person', person]));
    });
  }

  // The root's owner is gone in the last two rows. Any person may approve, so
  // only the owner in the receipt decides.
  for (final (own, owned, named, code) in [
    (true, true, null, 1),
    (true, false, 'casey', 0),
    (true, false, 'sam', 1),
  ]) {
    test('a receipt that names $named exits with $code '
        '(owned root: $owned)', () async {
      final (s, id, _, _) = await certified('anyone', own: own);
      s.answer = 'take $id';
      await s.write('take', id);
      final parent = s.item(id).fields['parent'] as String;
      final (bare, _, _, _) = await certified('anyone', own: own, owned: owned);
      final old = Project(bare.runner, [
        for (final item
            in owned
                ? [for (final row in s.store.rows) row.item]
                : _reroot(s, parent, null))
          idOf(item) == id ? withReceipt(item, named) : item,
      ]);
      final result = await old.run(['check'], code: code);
      if (code != 0) refused(result, 'history.approval_subject');
    });
  }

  // An article casey created under alex's edition, and its effective assignee.
  for (final (own, assignable, assignee, effective) in [
    (false, false, null, owner),
    (false, true, null, owner),
    (false, true, 'sam', 'sam'),
    (true, false, null, 'casey'),
    (true, true, null, 'casey'),
    (true, true, 'sam', 'sam'),
  ]) {
    final fields = [
      if (own) '        hasOwner: true\n',
      if (assignable) '        allowsAssignee: true\n',
    ].join();
    for (final (identity, hint, allowed) in [
      ('any', '<copyist>', _team),
      ('creator-pair', 'casey', [('casey', author)]),
      ('direct-person', '<copyist>', _team.where((a) => a.$2 == null)),
      ('root-owner', owner, [(owner, null)]),
      (
        'effective-assignee',
        effective,
        [(effective, null), (effective, author)],
      ),
      ('creator-or-owner', owner, [(owner, null), ('casey', author)]),
    ]) {
      test('$identity agrees live and on replay '
          '(own owner: $own, assignable: $assignable, to: $assignee)', () async {
        final open = await _bind('any', fields);
        final bound = await _bind(identity, fields);
        final ownerless = await _bind(identity, fields, owned: false);
        final s = Project(open);
        final parent = await create(s, 'CITY');
        final made = await s.run([
          ...['create', '--kind', 'article', '--summary', 'Copy'],
          ...['--person', 'casey', '--agent', author, '--parent', parent],
          if (assignee != null) ...['--assignee', assignee],
          ...['--text-file', '-'],
        ], text: '# Copy\n\n## Desk\n\nCITY\n');
        final id = data(made)['id'] as String;
        s.runner = bound;
        expect(
          data(await s.run(['show', id]))['command'],
          contains('--person $hint '),
        );
        for (final action in ['take', 'replace', 'import']) {
          for (final actor in _team) {
            Future<Project> write(ConfiguredWorkflow runner, int code) async {
              final copy = Project(runner);
              copy.store.rows.addAll([
                for (final row in s.store.rows)
                  if (action == 'import' && idOf(row.item) == id)
                    saved(change(row.item, text: {'Desk': 'ARTS'}), ['Desk'])
                  else
                    row,
              ]);
              final result = await copy.write(
                action,
                id,
                person: actor.$1,
                agent: actor.$2,
                text: action == 'replace' ? 'ARTS' : null,
                args: [
                  if (action == 'replace') ...['--section', 'Desk'],
                ],
                code: code,
              );
              if (code != 0) refused(result, 'states.actor');
              return copy;
            }

            final code = allowed.contains(actor) ? 0 : 1;
            await write(bound, code);
            final history = await write(open, 0);
            history.runner = bound;
            final result = await history.run(['check'], code: code);
            if (code != 0) refused(result, 'states.actor');

            // Without a root owner, only the other permitted actors remain.
            final needsOwner =
                identity.endsWith('owner') && actor.$1 == owner ||
                identity == 'effective-assignee' && effective == owner;
            final left = needsOwner ? 1 : code;
            final orphan = await Project(
              ownerless,
              _reroot(history, parent, null),
            ).run(['check'], code: left);
            if (left != 0) refused(orphan, 'states.actor');
            // An agent is refused before the root loads, so no owner is named.
            if (left != 0 && identity == 'creator-or-owner') {
              const refusal = 'is neither the creator nor the root owner';
              String text(String end) =>
                  '$refusal${actor.$2 == null ? end : ''}.';
              if (code != 0) problem(result, text(' "$owner"'));
              problem(orphan, text(': the root record has no owner'));
            }
          }
        }
      });
    }
  }

  test('check settles or reports every missing root owner', () async {
    const own = '        allowsAssignee: true\n';
    final open = await _bind('any', own);
    final bound = await _bind('root-owner', own);
    final s = Project(open);
    final parent = await create(s, 'CITY');
    final id = await create(s, 'CITY', parent: parent);
    await s.write('take', id, person: 'sam');
    for (final (items, rule) in [
      (_reroot(s, parent, {'owner': null}), 'record.format'),
      (_reroot(s, parent, {'owner': 42}), 'record.format'),
      (_reroot(s, parent, null), 'record.format'),
      ([s.item(id)], 'graph.missing_parent'),
    ]) {
      final result = await Project(bound, items).run(['check'], code: 1);
      refused(result, rule);
      expect(result.out, isNot(contains('states.actor')));
    }
    final blank = Project(bound, _reroot(s, parent, {'owner': ''}));
    refused(await blank.run(['check'], code: 1), 'record.format');
    await s.write('publish', parent);
    final ownerless = await _bind('any', own, owned: false);
    final root = Project(ownerless, _reroot(s, parent, null));
    refused(await root.run(['check'], code: 1), 'states.actor');
  });

  test('the root owner approves a child that has its own owner', () async {
    final git = Trees();
    final yaml = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirstMapped(
          RegExp(r'id: story-v3\n(\s+)format: 3'),
          (m) => '${m[0]}\n${m[1]}hasOwner: true',
        );
    Future<ConfiguredWorkflow> load(String yaml) =>
        loadWorkflow(comparison: git, project: source(yaml, 'default.yaml'));
    final s = Project(await load(yaml), [plan(), work(epicId)]);
    git.locked = () => s.store.held;
    final made = await s.run([
      ...['create', '--kind', 'story', '--summary', 'Scan', '--parent', epicId],
      ...['--person', 'casey', '--assignee', owner, '--text-file', '-'],
    ], text: body(work(storyId)));
    final c = Scene(s, git, data(made)['id'] as String);
    checkout(c, other, {spec: assertion});
    await s.write(
      'lock-tests',
      c.id,
      person: 'casey',
      text: jsonEncode(
        manifest(
          other,
          files: [
            {'path': spec},
          ],
        ),
      ),
    );
    checkout(c, fix, {spec: correction});
    s.answer = 'approve-test ${c.id}';
    await approve(c, assertion, fix);
    expect(c.events.last['channel'], 'terminal');
    await s.run(['check']);

    // Any person may approve here, but the receipt names an owner that is gone.
    final open = yaml.replaceAll('actor: owner', 'actor: directPerson');
    final root = plan();
    root.fields.remove('owner');
    final sealed = locks(root);
    root.fields['locks'] = sealed;
    for (final event in root.fields['history'] as List<Fields>) {
      if (event.containsKey('locks')) event['locks'] = sealed;
    }
    final ownerless = Project(
      await load(open.replaceFirst('hasOwner: true', 'hasOwner: false')),
      [root, s.item(epicId), s.item(c.id)],
    );
    final result = await ownerless.run(['check'], code: 1);
    refused(result, 'history.approval_subject');
  });

  for (final (actor, person) in [('anyone', '<anyone>'), ('creator', owner)]) {
    test('a root keeps its own terminal rule and hint ($actor)', () async {
      final yaml =
          '${newsroom.replaceFirst('[editor, publisher]', '[editor, {id: anyone, identity: any}]').replaceFirst('canHaveChildrenIn: [assembling]', 'canHaveChildrenIn: [assembling]\n        lockedSections: [desk]').replaceFirst('  - {id: printed,', '  - {id: checked, formatRef: edition-v1, status: checked}\n  - {id: printed,').replaceFirst('  - id: publish\n', '''  - id: certify
    command: certify
    actor: anyone
    requiredFields: [seal]
    lockEffect: computeAndSet
    edges: [{id: seal, from: assembling, to: checked}]
  - id: publish
''').replaceFirst('''actor: owner
    edges: [{id: print, from: assembling''', '''actor: $actor
    approvals: [{id: tty, provider: terminal}]
    edges: [{id: print, from: checked''')}evidenceFields:\n  - {id: seal, kind: locksMap}\n';
      final s = Project(await loadPress(yaml: yaml));
      final id = await create(s, 'CITY');
      await s.write('certify', id);
      expect(
        data(await s.run(['show', id]))['command'],
        'dandori publish $id --person $person --revision ${s.revision(id)}',
      );
      final next = await primeRoute(s, id, 'sam');
      final open = actor == 'anyone';
      expect(
        (next['requiredPerson'], next['terminal']),
        (open ? 'sam' : owner, true),
      );
      expect((next['requiredAgent'], next['mode']), (null, 'handoff'));
      expect((next['inspect'] as Fields)['argv'], [id]);
      if (!open) return;
      s.answer = 'publish $id';
      await s.run([next['command'] as String, ...filled(next['argv'])]);
      await s.run(['check']);
    });
  }
}
