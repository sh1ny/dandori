import 'support/seam_press.dart';

const _team = [
  (owner, null),
  (owner, author),
  ('casey', null),
  ('casey', author),
  ('sam', null),
  ('sam', author),
];

Future<ConfiguredWorkflow> _bind(String identity, String fields) => loadPress(
  yaml:
      '${newsroom.replaceFirst('[editor, publisher]', '[editor, {id: copyist, identity: $identity}]').replaceFirst('actor: author', 'actor: copyist').replaceFirst('actor: assignee', 'actor: copyist').replaceFirst('        allowsAssignee: true\n', '$fields        import: {steps: [queued], actor: copyist, requiredFields: [sections]}\n')}evidenceFields:\n  - {id: sections, kind: orderedSectionList}\n',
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
      test(
        '$identity agrees live and on replay '
        '(own owner: $own, assignable: $assignable, to: $assignee)',
        () async {
          final open = await _bind('any', fields);
          final bound = await _bind(identity, fields);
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
            }
          }
        },
      );
    }
  }

  test('the root owner approves a child that has its own owner', () async {
    final git = Trees();
    final yaml = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirstMapped(
          RegExp(r'id: story-v3\n(\s+)format: 3'),
          (m) => '${m[0]}\n${m[1]}hasOwner: true',
        );
    final s = Project(
      await loadWorkflow(
        comparison: git,
        project: source(yaml, 'default.yaml'),
      ),
      [plan(), work(epicId)],
    );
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
  });
}
