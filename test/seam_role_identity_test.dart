import 'support/seam_press.dart';

// Keep a legacy control for each case so setup failures cannot masquerade as
// red tests for the new role syntax. The child creator is not the root owner.
typedef _Pair = (String, String?);
const _creator = ('casey', author);
const _direct = ('casey', null);
const _owner = (owner, null);
const _delegate = (owner, author);
const _other = ('casey', reviewer);
const _rules = {
  'any': 'author',
  'creator-pair': 'creator',
  'direct-person': 'directPerson',
  'root-owner': 'owner',
  'effective-assignee': 'assignee',
  'creator-or-owner': 'authorOrOwner',
};

Future<(Project, String)> _article(
  String identity,
  bool legacy, {
  String? agent = author,
  String? assignee,
}) async {
  final role = legacy ? _rules[identity]! : 'copyist';
  final yaml = newsroom
      .replaceFirst(
        '[editor, publisher]',
        legacy
            ? '[editor, publisher]'
            : '[editor, publisher, {id: copyist, identity: $identity}]',
      )
      .replaceFirst('actor: assignee', 'actor: $role')
      .replaceFirst('actor: author', 'actor: $role')
      .replaceFirst(
        'initial: queued',
        'initial: queued\n        import: {steps: [queued], actor: $role, requiredFields: [sections]}',
      );
  final s = Project(
    await loadPress(
      yaml:
          '${yaml}evidenceFields:\n  - {id: sections, kind: orderedSectionList}\n',
    ),
  );
  final parent = await create(s, 'CITY');
  final result = await s.run([
    'create',
    '--kind',
    'article',
    '--summary',
    'Copy',
    '--person',
    'casey',
    if (agent != null) ...['--agent', agent],
    '--parent',
    parent,
    if (assignee != null) ...['--assignee', assignee],
    '--text-file',
    '-',
  ], text: '# Copy\n\n## Desk\n\nCITY\n');
  return (s, data(result)['id'] as String);
}

Future<void> _replay(Project s, String id, _Pair actor, String rule) async {
  final original = s.item(id);
  final events = [
    for (final event in history(original)) {...event},
  ];
  events.last
    ..['person'] = actor.$1
    ..['agent'] = actor.$2;
  final invalid = Project(s.runner, [
    for (final row in s.store.rows)
      if (idOf(row.item) == id)
        change(original, fields: {'history': events})
      else
        row.item,
  ]);
  refused(await invalid.run(['check'], code: 1), rule);
  expect(invalid.store.writes, 0);
}

void main() {
  for (final legacy in [true, false])
    group(legacy ? 'v1 control' : 'declared roles', () {
      for (final (identity, allowed, denied)
          in <(String, List<_Pair>, List<_Pair>)>[
            ('any', [_creator, _direct, _delegate, _other], []),
            ('creator-pair', [_creator], [_direct, _other, _delegate]),
            ('direct-person', [_direct, _owner], [_creator, _delegate]),
            ('root-owner', [_owner], [_delegate, _direct, _creator]),
            ('effective-assignee', [_owner, _delegate], [_creator, _direct]),
            (
              'creator-or-owner',
              [_owner, _creator],
              [_other, _direct, _delegate],
            ),
          ]) {
        for (final valid in allowed)
          test(
            '$identity permits $valid and rejects wrong pairs before publication and during replay',
            () async {
              final (s, id) = await _article(identity, legacy);
              for (final bad in denied) {
                refused(
                  await s.write(
                    'take',
                    id,
                    person: bad.$1,
                    agent: bad.$2,
                    code: 1,
                  ),
                  'states.actor',
                );
              }
              if (identity == 'any') {
                refused(
                  await s.write('take', id, person: ' ', code: 2),
                  'cli.usage',
                );
                refused(
                  await s.write('take', id, agent: ' ', code: 2),
                  'cli.usage',
                );
              }
              await s.write('take', id, person: valid.$1, agent: valid.$2);
              expect(s.item(id).fields['status'], 'editing');
              final event = history(s.item(id)).last;
              expect((event['person'], event['agent']), valid);
              await s.run(['check']);
              for (final bad in denied) {
                await _replay(s, id, bad, 'states.actor');
              }
              if (identity == 'any') {
                await _replay(s, id, (' ', null), 'evidence.person');
                await _replay(s, id, (owner, ' '), 'evidence.agent');
              }
            },
          );
      }
      test(
        'a direct creator cannot be replaced by an agent of the same person',
        () async {
          final (s, id) = await _article('creator-pair', legacy, agent: null);
          refused(
            await s.write('take', id, person: 'casey', agent: author, code: 1),
            'states.actor',
          );
          await s.write('take', id, person: 'casey');
          await s.run(['check']);
          await _replay(s, id, _creator, 'states.actor');
        },
      );
      test('explicit assignment supersedes inherited owner', () async {
        final (s, id) = await _article(
          'effective-assignee',
          legacy,
          assignee: 'sam',
        );
        refused(await s.write('take', id, code: 1), 'states.actor');
        await s.write('take', id, person: 'sam', agent: reviewer);
        await s.run(['check']);
        await _replay(s, id, _owner, 'states.actor');
      });
      for (final action in ['replace', 'import'])
        test('$action checks the creator pair again on replay', () async {
          final (s, id) = await _article('creator-pair', legacy);
          if (action == 'import') {
            s.store.rows[1] = saved(
              change(s.item(id), text: {'Desk': 'ARTS'}),
              ['Desk'],
            );
          }
          Future<Result> writeAs(String agent, int code) => s.write(
            action,
            id,
            person: 'casey',
            agent: agent,
            code: code,
            text: action == 'replace' ? 'ARTS' : null,
            args: action == 'replace' ? ['--section', 'Desk'] : [],
          );
          refused(await writeAs(reviewer, 1), 'states.actor');
          await writeAs(author, 0);
          expect(s.item(id).sections['Desk'], 'ARTS');
          expect(s.store.get(id)!.changed, isEmpty);
          await s.run(['check']);
          await _replay(s, id, _other, 'states.actor');
        });
    });
  test(
    'changing a bound identity during the approval prompt invalidates consent',
    () async {
      final yaml = utf8
          .decode(bundledWorkflowBytes)
          .replaceFirst(
            'id: plan-v1-accept\n    command: accept\n    actor: owner',
            'id: plan-v1-accept\n    command: accept\n    actor: custodian',
          );
      final initial = source(
        '${yaml.trimRight()}\nroles: [{id: custodian, identity: root-owner}]\n',
        'default.yaml',
      );
      var current = initial;
      final runner = await loadWorkflow(
        project: initial,
        rereadSources: () async => [current],
      );
      final s = Project(runner, [plan(status: 'passed')]);
      final before = s.snapshot();
      s.answer = 'accept $planId';
      s.duringPrompt = () {
        current = source(
          utf8.decode(initial.bytes).replaceFirst('root-owner', 'any'),
          initial.name,
        );
      };
      refused(
        await s.write('accept', planId, code: 1),
        'workflow.configuration_changed',
      );
      expect(s.prompts, hasLength(1));
      expect(s.snapshot(), before);
      expect(s.store.writes, 0);
    },
  );
}
