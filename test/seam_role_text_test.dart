import 'support/seam_press.dart';

const creator = 'cora';
const assignee = 'drew';

// Every hint a role can print. {L} is its label, {T} its title, {P} the person
// it suggests and {C} the command. `prime` lists what each viewer gets, in the
// order nobody, owner, creator, assignee. `?` asks for a person, `!` waits for
// the right one, `>` hands off and `+` delegates. `solo` is for a record its
// creator made without an agent.
const _open = '{C} (optional [--agent AGENT])';
const _gated = '{T} {P} must confirm at a terminal: $_open';
const _summary = '{L} ({P}; optional [--agent AGENT])';
const hints = {
  'any': (
    text: _open,
    terminal: _gated,
    summary: _summary,
    prime: '? +alex +cora +drew',
    solo: '? +alex +cora +drew',
    primeTerminal: '> >alex >cora >drew',
  ),
  'creator-pair': (
    text: _open,
    terminal: _gated,
    summary: _summary,
    prime: '!cora !cora !cora !cora',
    solo: '!cora !cora >cora !cora',
    primeTerminal: '>cora >cora >cora >cora',
  ),
  'direct-person': (
    text: 'Direct {L} only ({P}; --agent is forbidden): {C}',
    terminal: 'Direct {L} only ({P}; --agent is forbidden; must confirm at a terminal): {C}',
    summary: 'direct {L} only ({P}; --agent is forbidden)',
    prime: '> >alex >cora >drew',
    solo: '> >alex >cora >drew',
    primeTerminal: '> >alex >cora >drew',
  ),
  'root-owner': (
    text: '{T}-only ({P}; --agent is forbidden): {C}',
    terminal:
        '{T}-only ({P}; --agent is forbidden; must confirm at a terminal): {C}',
    summary: '{L}-only ({P}; --agent is forbidden)',
    prime: '>alex >alex >alex >alex',
    solo: '>alex >alex >alex >alex',
    primeTerminal: '>alex >alex >alex >alex',
  ),
  'effective-assignee': (
    text: '{C} ({L}: {P} acting directly, or add [--agent AGENT] when acting for {P})',
    terminal: '{T} {P} must confirm at a terminal: {C} (optional [--agent AGENT] when acting for {P})',
    summary: '{L} ({P} acting directly, or with optional [--agent AGENT])',
    prime: '?drew !drew !drew +drew',
    solo: '?drew !drew !drew +drew',
    primeTerminal: '>drew >drew >drew >drew',
  ),
  'creator-or-owner': (
    text: _open,
    terminal: _gated,
    summary: _summary,
    prime: '?alex >alex !cora !cora',
    solo: '?alex >alex >cora !cora',
    primeTerminal: '>alex >alex >alex >alex',
  ),
};

/// Needs an actor, so guidance cannot settle a route that uses it.
final probe = WorkflowModule(
  id: 'probe',
  checks: {
    'known': ModuleCheck(
      snapshot: (ctx) => ctx.actor != null
          ? null
          : Diagnostic(
              location: ctx.id,
              rule: 'copy.actor',
              reason: 'Missing actor.',
              repair: 'Specify actor.',
            ),
    ),
  },
);

/// A terminal route keeps every role as it is while it has a [purpose].
Future<Project> loadRole(
  String role,
  String identity, [
  String route = 'plain',
  String? purpose = 'proof',
]) async {
  final approval = route == 'terminal'
      ? '\n    approvals: [{id: press, provider: terminal}]'
            '${purpose == null ? '' : '\n    approvalPurpose: $purpose'}'
      : '';
  var yaml = newsroom
      .replaceFirst('[press]', '[press, probe]')
      .replaceFirst(
        '[editor, publisher]',
        role == 'copyist'
            ? '[editor, {id: copyist, identity: $identity}]'
            : '[editor]',
      )
      .replaceFirst(
        'actor: assignee',
        'actor: $role\n    requiredFields: [reason]$approval',
      )
      .replaceFirst('actor: owner', 'actor: $role')
      .replaceFirst('actor: author', 'actor: $role')
      .replaceFirst(
        '        editRules:',
        '        import: {steps: [queued], actor: $role, requiredFields: [reason]}\n        editRules:',
      );
  if (route == 'conditional') {
    yaml = yaml.replaceFirst(
      'to: editing}',
      'to: editing, gates: [ready]}, {id: end, from: queued, to: filed, gates: [ready]}',
    );
    yaml += 'gates:\n  - {id: ready, checks: [{id: known, name: known}]}\n';
  }
  yaml += 'evidenceFields:\n  - {id: reason, kind: nonblankText, cliOption: reason, placeholder: WHY}\n';
  return Project(await loadPress(yaml: yaml, catalog: [press(), probe]));
}

Future<String> make(
  Project s, {
  String? parent,
  String person = owner,
  String? agent = author,
  String assigned = assignee,
  String desk = 'CITY',
}) async {
  final made = await s.run([
    ...['create', '--summary', 'Copy', '--text-file', '-', '--person', person],
    ...['--kind', parent == null ? 'edition' : 'article'],
    if (agent != null) ...['--agent', agent],
    if (parent != null) ...['--parent', parent, '--assignee', assigned],
  ], text: '# Copy\n\n## Desk\n\n$desk\n');
  return data(made)['id'] as String;
}

/// One line for what `prime` tells a viewer to do with [id].
String brief(Fields info, String id) {
  for (final group in ['agent', 'personOnly', 'waiting']) {
    for (final row in rows(info, group)) {
      if (row['id'] != id) continue;
      final n = row['next'] as Fields;
      final needs = rows(n, 'missingInputs').map((r) => r['option']).toList();
      return '$group ${n['mode']} ${n['command']} ${(n['argv'] as List).join(' ')}'
          ' | ${n['actorRole']} ${n['requiredPerson']} ${n['requiredAgent']}'
          ' ${n['terminal']} $needs ${n['diagnosticCodes']}'
          ' ${(n['inspect'] as Fields?)?['command']}';
    }
  }
  return 'absent';
}

void main() {
  for (final (identity, legacy, label, title, suggested, code) in const [
    ('any', 'author', 'author', 'author', '<author>', ''),
    ('any', 'reviewer', 'reviewer', 'reviewer', '<reviewer>', ''),
    (
      'creator-pair',
      'creator',
      'author',
      'author',
      creator,
      'creator_required',
    ),
    ('direct-person', 'directPerson', 'person', 'person', '<person>', ''),
    ('root-owner', 'owner', 'owner', 'Owner', owner, ''),
    (
      'effective-assignee',
      'assignee',
      'assignee',
      'Assignee',
      assignee,
      'different_assignee',
    ),
    (
      'creator-or-owner',
      'authorOrOwner',
      'author or owner',
      'author or owner',
      owner,
      'author_or_owner_required',
    ),
  ]) {
    for (final role in [legacy, if (legacy != 'reviewer') 'copyist']) {
      final own = role == legacy;
      final l = own ? label : role;
      final p = !own && suggested.startsWith('<') ? '<copyist>' : suggested;
      final hint = hints[identity]!;
      final agent = !hint.summary.contains('forbidden');
      final mismatch = own ? 'actor.$code' : 'states.actor';
      String fill(String text, String person, [String command = '']) => text
          .replaceAll('{L}', l)
          .replaceAll('{T}', own ? title : role)
          .replaceAll('{P}', person)
          .replaceAll('{C}', command);

      for (final route in ['plain', 'conditional', 'terminal']) {
        final terminal = route == 'terminal';
        final cond = route == 'conditional' ? 'conditional_' : '';
        test('$role ($identity) prints its $route hints', () async {
          final s = await loadRole(role, identity, route);
          final e = await make(s);
          final pair = await make(s, parent: e, person: creator);
          final solo = await make(s, parent: e, person: creator, agent: null);
          for (final (args, target) in [
            (['show', pair], pair),
            (['show', solo], solo),
            if (cond.isEmpty) (['next'], anyOf(pair, solo)),
          ]) {
            final item = data(await s.run(args));
            final id = item['id'] as String;
            expect(id, target);
            final command =
                'dandori take $id --person $p --revision ${s.revision(id)} --reason WHY';
            final text = fill(terminal ? hint.terminal : hint.text, p, command);
            expect((item['command'], item['next']), (command, text));
            final plain = (await s.run(args, json: false)).out;
            expect(plain, contains('Next: $text\n'));
          }

          for (final (i, viewer) in [null, owner, creator, assignee].indexed) {
            final as = [
              if (viewer != null) ...['--person', viewer],
            ];
            final info = data(await s.run(['prime', ...as]));
            for (final (id, maker, wants) in [
              (pair, author, hint.prime),
              (solo, null, hint.solo),
            ]) {
              final want = (terminal ? hint.primeTerminal : wants).split(
                ' ',
              )[i];
              final who = want.length == 1 ? null : want.substring(1);
              final only = identity == 'effective-assignee' ? null : maker;
              final need = identity == 'any' ? null : who;
              final tail = '--revision ${s.revision(id)} --reason WHY | $l';
              expect(brief(info, id), switch (want[0]) {
                '?' =>
                  'waiting waiting show $id | $l $who null false [--person] [identity.required] null',
                '!' =>
                  'waiting waiting show $id | $l $who $only false [] [$mismatch] null',
                '+' =>
                  'agent ${cond}delegated take $id --person $who --agent <agent> $tail $need null false [--agent, --reason] [] null',
                _ =>
                  'personOnly ${cond}handoff take $id --person ${who ?? '<person>'} $tail $who null $terminal [--reason] [] ${terminal ? 'approval-request' : null}',
              }, reason: '$viewer, $maker');
            }
            final limited = rows(info, 'restrictedActions')
                .where((r) => r['kind'] == 'article' && r['command'] != 'file')
                .map(
                  (r) => [
                    r['command'],
                    r['actor'],
                    r['allowsAgent'],
                    r['terminal'],
                  ].join(' '),
                );
            expect(limited, [
              if (!agent || terminal) 'take $l $agent $terminal',
              if (!agent) ...['import $l false false', 'edit $l false false'],
            ]);
          }

          final help = (await s.run(['--help'], json: false)).out;
          final flag = agent ? ' [--agent <AGENT>]' : '';
          final note = 'actor: $l${agent ? '' : ', --agent forbidden'}';
          for (final line in [
            ', $note)  --person <PERSON>$flag --revision <REV> --reason <WHY>\n',
            'Import edited sections ($note) --person <PERSON>$flag --reason <WHY>\n',
            'Replace a section --section <SECTION> --text-file <FILE> --person <PERSON>$flag --revision',
          ]) {
            expect(help, contains(line));
          }
        });
      }

      test('$role ($identity) prints its hint on a parent', () async {
        final roles = own ? '' : ', {id: copyist, identity: $identity}';
        final yaml = newsroom
            .replaceFirst(', publisher', roles)
            .replaceFirst('actor: owner', 'actor: $role');
        final s = Project(await loadPress(yaml: yaml));
        final e = await make(s);
        final a = await make(s, parent: e);
        for (final step in ['take', 'file']) {
          await s.write(step, a, person: assignee, agent: author);
        }
        final who = p.startsWith('<') ? p : owner;
        final parent = rows(data(await s.run(['next'])), 'parents').single;
        expect((parent['role'], parent['person']), (l, who));
        final plain = (await s.run(['next'], json: false)).out;
        expect(plain, contains(', ${fill(hint.summary, who)}\n'));
        final run =
            'dandori publish $e --person $who --revision ${s.revision(e)}';
        expect(plain, contains('run: $run\n'));
      });
    }
  }

  test('an unmet check wraps the role hint', () async {
    final s = await loadRole('owner', 'root-owner');
    final a = await make(s, parent: await make(s), desk: 'WIRE');
    final item = data(await s.run(['show', a]));
    expect(
      item['next'],
      'Wrong desk (Owner-only (alex; --agent is forbidden): ${item['command']})',
    );
  });

  for (final (role, identity, agent, refusal) in [
    ('creator', 'creator-pair', author, 'not the item author (cora, writer).'),
    ('creator', 'creator-pair', null, 'not the item author (cora, null).'),
    ('copyist', 'creator-pair', null, 'not the item copyist (cora, null).'),
    (
      'authorOrOwner',
      'creator-or-owner',
      author,
      'neither the author nor the owner "alex".',
    ),
    (
      'copyist',
      'creator-or-owner',
      null,
      'neither the creator nor the root owner "alex".',
    ),
  ]) {
    test('$role ($identity, $agent) refuses all but its creator', () async {
      final s = await loadRole(role, identity);
      final e = await make(s);
      final a = await make(s, parent: e, person: creator, agent: agent);
      Future<Result> take(String person, String? agent, int code) => s.write(
        'take',
        a,
        person: person,
        agent: agent,
        reason: 'Mine',
        code: code,
      );
      problem(await take(assignee, null, 1), 'actor (drew, null) is $refusal');
      await take(creator, agent, 0);
      expect(s.item(a).fields['status'], 'editing');
    });
  }
}
