import 'support/seam_internal.dart';

import 'support/editorial.dart' show EditorialHost, grants, toolPath;
import 'support/seam_press.dart';
import 'support/skill_pack.dart' show entry, bookFiles;

void main() {
  test('resource resolution and read command copies keep typed settings, help and no-store rules', () async {
    final yaml =
        '${newsroom.replaceFirst('status: queued}', 'status: queued, skill: crossing}')}skills:\n  - ${entry('crossing', '1.0.0', 'A')}\n';
    final node = composeEffectiveWorkflow(
      project: source(yaml),
      patches: [layer('  - {op: set, path: desk, value: ARTS}')],
    ).document;
    final file = bookFiles().first;
    final compiled = compileWorkflowNode(
      node,
      resources: {file.name: file.bytes},
      modules: [press()],
    );
    final copy = withReadCommands(compiled.workflow, {'proof': 'deskRead'});
    for (final workflow in [compiled.workflow, copy]) {
      expect(workflow.extension('press', 'desk'), 'ARTS');
      expect(workflow.skills.single.id, 'crossing');
      final prime = await runPrime(
        codec: MarkdownCodec(workflow: workflow),
        registry: compiled.registry,
        store: null,
        person: null,
        personSource: 'ask',
        json: true,
        session: false,
      );
      expect(data(prime)['rules'], contains('consult_desk'));
    }
    final help = renderWorkflowHelp(copy, compiled.registry);
    expect(help, contains('proof <ID>'));
    expect(help, isNot(contains('inspect <ID>')));
    expect(
      renderWorkflowHelp(compiled.workflow, compiled.registry),
      contains('inspect <ID>'),
    );
  });
  test('setup validates local bindings offline; only a valid live load describes the provider', () async {
    final host = EditorialHost();
    const good = '${newsroom}providers:\n  - {id: editorial}\n';
    final bad = good.replaceFirst('step: deskRead', 'step: absentRead');
    Workflow setup(String yaml) => compileWorkflowNodeForSetup(
      composeEffectiveWorkflow(project: source(yaml)).document,
      modules: [press()],
    ).workflow;
    Future<ConfiguredWorkflow> live(String yaml) => loadWorkflow(
      project: source(yaml),
      modules: [press()],
      plugins: grants,
      host: host,
    );
    expect(setup(good).extension('press', 'desk'), 'CITY');
    final located = throwsA(
      isA<FormatException>().having(
        (e) => e.message,
        'binding',
        allOf(
          contains('fiction.yaml'),
          contains('readCommands'),
          contains('absentRead'),
        ),
      ),
    );
    expect(() => setup(bad), located);
    await expectLater(live(bad), located);
    expect(host.launches, isEmpty);
    expect(host.calls, isEmpty);
    final s = Project(await live(good));
    expect(host.launches, [toolPath]);
    expect(host.calls.single['method'], 'describe');
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    await s.run(['show', a]);
    await s.run(['next']);
    await s.run(['prime']);
    await s.run(['check']);
    expect(host.launches, [toolPath]);
    expect(host.calls.map((c) => c['method']), ['describe']);
  });
}
