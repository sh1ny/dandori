import 'support/approval_owner.dart' show filled, primeRoute;
import 'support/seam_press.dart';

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
}) => loadPress(
  yaml:
      '${newsroom.replaceFirst('initial: assembling', 'initial: assembling\n        hasOwner: $owned').replaceFirst('[editor, publisher]', '[editor, {id: copyist, identity: $identity}]').replaceFirst('actor: author', 'actor: copyist').replaceFirst('actor: assignee', 'actor: copyist').replaceFirst('        allowsAssignee: true\n', '$fields        import: {steps: [queued], actor: copyist, requiredFields: [sections]}\n')}evidenceFields:\n  - {id: sections, kind: orderedSectionList}\n',
);

void main() {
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

  test('a root keeps its own terminal rule and hint', () async {
    final yaml =
        '${newsroom.replaceFirst('[editor, publisher]', '[editor, {id: anyone, identity: any}]').replaceFirst('canHaveChildrenIn: [assembling]', 'canHaveChildrenIn: [assembling]\n        lockedSections: [desk]').replaceFirst('  - {id: printed,', '  - {id: checked, formatRef: edition-v1, status: checked}\n  - {id: printed,').replaceFirst('  - id: publish\n', '''  - id: certify
    command: certify
    actor: anyone
    requiredFields: [seal]
    lockEffect: computeAndSet
    edges: [{id: seal, from: assembling, to: checked}]
  - id: publish
''').replaceFirst('''actor: owner
    edges: [{id: print, from: assembling''', '''actor: anyone
    approvals: [{id: tty, provider: terminal}]
    edges: [{id: print, from: checked''')}evidenceFields:\n  - {id: seal, kind: locksMap}\n';
    final s = Project(await loadPress(yaml: yaml));
    final id = await create(s, 'CITY');
    await s.write('certify', id);
    expect(
      data(await s.run(['show', id]))['command'],
      'dandori publish $id --person <anyone> --revision ${s.revision(id)}',
    );
    final next = await primeRoute(s, id, 'sam');
    expect((next['requiredPerson'], next['terminal']), ('sam', true));
    expect((next['inspect'] as Fields)['argv'], [id]);
    s.answer = 'publish $id';
    await s.run([next['command'] as String, ...filled(next['argv'])]);
    await s.run(['check']);
  });
}
