import 'support/seam_press.dart';

void main() {
  Matcher located(String rule, String path, {String? file = 'fiction.yaml'}) =>
      throwsA(
        isA<FormatException>()
            .having((e) => e.message, 'rule', contains(rule))
            .having(
              (e) => e.message.replaceAll(rule, ''),
              'located path',
              allOf([contains(path), if (file != null) contains(file)]),
            ),
      );
  test('schema ownership, references and patched scalar errors identify rule, source and path', () async {
    final peer = WorkflowModule(
      id: 'copy',
      workflowFields: {'desk': (node) => node.value as String},
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, copy]'),
        catalog: [press(), peer],
      ),
      located('modules.duplicate_owner', 'desk'),
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('step: deskRead', 'step: absentRead'),
      ),
      located('modules.unknown_read_step', 'readCommands'),
    );
    await expectLater(
      loadPress(patches: [layer('  - {op: set, path: desk, value: 42}')]),
      located('desk.type', 'desk', file: 'team.yaml'),
    );
  });
  test('live checks and offline checks use the same local desk and never a global reviewer', () async {
    final city = Project(await loadPress());
    final arts = Project(
      await loadPress(
        patches: [layer('  - {op: set, path: desk, value: ARTS}')],
      ),
    );
    final e = await create(city, 'CITY');
    final a = await create(city, 'CITY', parent: e);
    final other = await create(arts, 'ARTS');
    final wrong = await create(arts, 'CITY', parent: other);
    expect(data(await arts.run(['inspect', other]))['assigned'], 'ARTS');
    expect(data(await city.run(['inspect', e]))['assigned'], 'CITY');
    refused(
      await arts.write('take', wrong, agent: author, code: 1),
      'desk.mismatch',
    );
    await city.write('take', a, agent: author);
    await city.run(['check']);
    final reopened = Project(
      arts.runner,
      city.store.rows.map((r) => r.item).toList(),
    );
    refused(await reopened.run(['check'], code: 1), 'desk.mismatch');
    expect(reopened.store.writes, 0);
    await city.run(['check']);
  });
  test('declared local slots cannot be shadowed by handlers or another catalog entry', () async {
    await expectLater(
      loadPress(catalog: [press(), press()]),
      located('modules.duplicate', 'press', file: null),
    );
    await expectLater(
      loadPress(
        handlers: [
          (
            name: 'reviewVerdict',
            kind: 'check',
            params: <String, Object?>{},
            outputs: <String, Object?>{},
            invoke: (_, _) => throw StateError('not invoked'),
          ),
        ],
      ),
      located('modules.shadow', 'reviewVerdict', file: null),
    );
    for (final (yaml, rule, path) in [
      (newsroom.replaceFirst('desk: CITY', 'desk: city'), 'desk.code', 'desk'),
      (newsroom.replaceFirst('desk: CITY', 'desk: 3'), 'desk.type', 'desk'),
      (
        newsroom.replaceFirst('desk: CITY', 'desk: CITY\nextraKey: true'),
        'modules.unknown_field',
        'extraKey',
      ),
      (newsroom.replaceFirst('[press]', '[]'), 'modules.unknown_field', 'desk'),
    ]) {
      await expectLater(loadPress(yaml: yaml), located(rule, path));
    }
  });
}
