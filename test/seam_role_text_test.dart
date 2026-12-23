import 'support/seam_press.dart';

const creator = 'cora';
const assignee = 'drew';

/// Loads the newsroom with [role] in place of [actor] on one transition.
Future<Project> loadRole(String actor, String role, String identity) async =>
    Project(
      await loadPress(
        yaml: newsroom
            .replaceFirst(
              '[editor, publisher]',
              role == 'copyist'
                  ? '[editor, {id: copyist, identity: $identity}]'
                  : '[editor]',
            )
            .replaceFirst('actor: $actor', 'actor: $role'),
      ),
    );

Future<String> make(
  Project s, {
  String? parent,
  String person = owner,
  String? agent = author,
}) async =>
    data(
          await s.run([
            'create',
            '--kind',
            parent == null ? 'edition' : 'article',
            '--summary',
            'Copy',
            '--person',
            person,
            if (agent != null) ...['--agent', agent],
            '--text-file',
            '-',
            if (parent != null) ...['--parent', parent, '--assignee', assignee],
          ], text: '# Copy\n\n## Desk\n\nCITY\n'),
        )['id']
        as String;

void main() {
  for (final (identity, legacy, person, agent) in [
    ('any', 'author', '<author>', true),
    ('any', 'reviewer', '<reviewer>', true),
    ('creator-pair', 'creator', creator, true),
    ('direct-person', 'directPerson', '<person>', false),
    ('root-owner', 'owner', owner, false),
    ('effective-assignee', 'assignee', assignee, true),
    ('creator-or-owner', 'authorOrOwner', owner, true),
  ]) {
    for (final role in [legacy, 'copyist']) {
      if (role == 'copyist' && legacy == 'reviewer') continue;
      final shown = role == 'copyist' && person.startsWith('<')
          ? '<copyist>'
          : person;
      test('$role ($identity) names its person and agent option', () async {
        final s = await loadRole('assignee', role, identity);
        final a = await make(s, parent: await make(s), person: creator);
        for (final args in [
          ['show', a],
          ['next'],
        ]) {
          final item = data(await s.run(args));
          expect(item['id'], a);
          expect(item['command'], contains(' --person $shown '));
          expect((item['next'] as String).contains('[--agent AGENT]'), agent);
          final plain = (await s.run(args, json: false)).out;
          expect(plain, contains('dandori take $a --person $shown '));
          expect(plain.contains('[--agent AGENT]'), agent);
        }
      });
      test('$role ($identity) keeps its agent option on a parent', () async {
        final s = await loadRole('owner', role, identity);
        final e = await make(s);
        final a = await make(s, parent: e);
        await s.write('take', a, person: assignee, agent: author);
        await s.write('file', a, person: assignee, agent: author);
        final plain = (await s.run(['next'], json: false)).out;
        expect(plain, contains('dandori publish $e '));
        expect(plain.contains('[--agent AGENT]'), agent);
      });
    }
  }
  test('v1 roles keep their terminal hint, refusals and codes', () async {
    for (final (role, code, refusal) in [
      (
        'creator',
        'actor.creator_required',
        'actor (drew, null) is not the item author (cora, writer).',
      ),
      (
        'authorOrOwner',
        'actor.author_or_owner_required',
        'actor (drew, null) is neither the author nor the owner "alex".',
      ),
    ]) {
      final s = await loadRole('assignee', role, '');
      final a = await make(s, parent: await make(s), person: creator);
      final info = data(await s.run(['prime', '--person', assignee]));
      final next =
          rows(info, 'waiting').singleWhere((r) => r['id'] == a)['next']
              as Fields;
      expect(next['diagnosticCodes'], [code]);
      problem(
        await s.write('take', a, person: assignee, agent: null, code: 1),
        refusal,
      );
    }
    final s = Project(
      await loadPress(
        yaml: newsroom.replaceFirst(
          'actor: assignee',
          'actor: creator\n    approvals: [{id: press, provider: terminal}]',
        ),
      ),
    );
    final a = await make(s, parent: await make(s), person: creator);
    final item = data(await s.run(['show', a]));
    expect(
      item['next'],
      'author cora must confirm at a terminal: ${item['command']} (optional [--agent AGENT])',
    );
  });
  for (final identity in ['creator-pair', 'creator-or-owner']) {
    test('prime offers $identity to a creator without an agent', () async {
      final s = await loadRole('assignee', 'copyist', identity);
      final a = await make(
        s,
        parent: await make(s),
        person: creator,
        agent: null,
      );
      final next =
          rows(
                data(await s.run(['prime', '--person', creator])),
                'personOnly',
              ).singleWhere((r) => r['id'] == a)['next']
              as Fields;
      expect(next['command'], 'take');
      expect(next['requiredPerson'], creator);
      expect(next['argv'], isNot(contains('--agent')));
      problem(
        await s.write('take', a, person: assignee, agent: null, code: 1),
        identity == 'creator-pair'
            ? 'actor (drew, null) is not the item copyist (cora, null).'
            : 'actor (drew, null) is neither the creator nor the root owner "alex".',
      );
      await s.write('take', a, person: creator, agent: null);
      expect(s.item(a).fields['status'], 'editing');
    });
  }
}
