import 'package:analyzer/dart/element/element.dart';
import 'package:dandori/src/yaml_subset.dart' show parseWorkflowYamlNode;

import 'support/editorial.dart' show EditorialHost, grants;
import 'support/seam_contract_types.dart';
import 'support/seam_internal.dart';
import 'support/seam_press.dart';
import 'support/skill_pack.dart' show entry, bookFiles;

const _editor = '{id: editor, identity: creator-pair}';
String _roles(String roles) => '${chapter}modules: []\nroles: [$roles]\n';

void main() {
  test('the exported workflow does not expose host role constants through nested specs', () async {
    final exports = (await contractLibrary('lib/dandori.dart'))
        .exportNamespace
        .definedNames2;
    expect(
      policyLeaks([exports['Workflow']! as InterfaceElement], rolesOnly: true),
      isEmpty,
    );
  });
  test('only the composed v1 document grants legacy write authority', () {
    final raw = source('${chapter}modules: []\n');
    expect(
      () => compileWorkflowNode(parseWorkflowYamlNode(raw)),
      throwsA(invalidDefinition),
    );
    final host = compileWorkflowNode(
      composeEffectiveWorkflow(project: raw, modules: []).document,
    );
    expect(host.workflow.kinds.keys, ['chapter']);
  });
  for (final use in ['edit', 'import']) {
    test('bare read membership cannot authorize an $use', () async {
      final yaml = use == 'edit'
          ? newsroom.replaceFirst('actor: author', 'actor: editor')
          : newsroom.replaceFirst(
              'initial: queued',
              'initial: queued\n        import: {steps: [queued], actor: editor}',
            );
      await expectLater(loadPress(yaml: yaml), throwsA(invalidDefinition));
    });
  }
  for (final op in [
    'set, path: "roles[id=editor].identity", value: any',
    'remove, path: "roles[id=editor]"',
  ]) {
    test('declarations are immutable during composition: $op', () {
      // An unused role makes removal otherwise valid. No later compiler
      // refusal for an unresolved reference can satisfy this assertion.
      expect(
        () => composeEffectiveWorkflow(
          project: source(_roles(_editor)),
          modules: [],
          patches: [layer('  - {op: $op}')],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'patch source and selector',
            allOf(contains('team.yaml'), contains('roles')),
          ),
        ),
      );
    });
  }
  for (final roles in [
    'editor, $_editor',
    '$_editor, $_editor',
    '{id: editor, identity: absent}',
    '{id: editor, identity: any, admin: true}',
    '{id: editor}',
    '{id: bad_id, identity: any}',
    for (final name in [
      'owner',
      'author',
      'reviewer',
      'creator',
      'assignee',
      'authorOrOwner',
      'directPerson',
    ])
      '{id: $name, identity: any}',
  ]) {
    test('invalid or reserved role: $roles', () async {
      await expectLater(
        compileBook(yaml: _roles(roles)),
        throwsA(invalidDefinition),
      );
    });
  }
  for (final actor in ['editor', 'unknown']) {
    test('$actor cannot act on a patched write or launch a provider', () async {
      final host = EditorialHost();
      final yaml = '${_roles('editor')}providers:\n  - {id: editorial}\n';
      final patch = layer(
        '  - {op: set, path: "transitions[id=submit-chapter].actor", value: $actor}',
      );
      final node = composeEffectiveWorkflow(
        project: source(yaml),
        patches: [patch],
        modules: [],
      ).document;
      expect(
        () => compileWorkflowNodeForSetup(node),
        throwsA(invalidDefinition),
      );
      await expectLater(
        compileBook(yaml: yaml, patches: [patch], plugins: grants, host: host),
        throwsA(invalidDefinition),
      );
      expect(host.launches, isEmpty);
    });
  }
  test(
    'legacy read membership never weakens writes or becomes implicit',
    () async {
      final yaml = newsroom.replaceFirst(
        'actorRole: editor',
        'actorRole: owner',
      );
      await expectLater(loadPress(yaml: yaml), throwsA(invalidDefinition));
      final s = Project(
        await loadPress(
          yaml: yaml.replaceFirst('[editor, publisher]', '[owner]'),
        ),
      );
      final e = await create(s, 'CITY');
      refused(
        await s.write('publish', e, agent: author, code: 1),
        'states.actor',
      );
      expect(
        (rows(
              data(await s.run(['prime', '--person', owner])),
              'agent',
            ).single['next']
            as Fields)['actorRole'],
        'owner',
      );
    },
  );
  test('composition supplies old names and late-bound actors to sync, setup and live compilers', () async {
    final yaml = _roles('$_editor, observer')
        .replaceFirst('actor: author', 'actor: unresolved');
    final patches = [
      layer(
        '  - {op: set, path: "transitions[id=submit-chapter].actor", value: editor}',
      ),
    ];
    final composed = composeEffectiveWorkflow(
      project: source(yaml),
      patches: patches,
      modules: [],
    );
    final compiled = compileWorkflowNode(composed.document);
    final setup = compileWorkflowNodeForSetup(composed.document);
    for (final workflow in [compiled.workflow, setup.workflow]) {
      final line = renderWorkflowHelp(
        workflow,
        compiled.registry,
      ).split('\n').singleWhere((s) => s.trimLeft().startsWith('submit '));
      expect(line, contains('editor'));
    }
    final book = Book(await compileBook(yaml: yaml, patches: patches));
    await book.run(createChapter());
    refused(
      await book.move('submit', agent: reviewer, code: 1),
      'states.actor',
    );
    await book.move('submit', agent: author);
    expect(book.item.fields['status'], 'checking');
  });
  test('skill and read copies preserve editorial roles and original source digest', () async {
    final yaml =
        '${newsroom.replaceFirst('[editor, publisher]', '[$_editor, publisher]').replaceFirst('actor: owner', 'actor: editor').replaceFirst('status: queued}', 'status: queued, skill: crossing}')}skills:\n  - ${entry('crossing', '1.0.0', 'A')}\n';
    final resource = bookFiles().first;
    final compiled = compileWorkflowNode(
      composeEffectiveWorkflow(
        project: source(yaml),
        modules: [press()],
      ).document,
      modules: [press()],
      resources: {resource.name: resource.bytes},
    );
    final copy = withReadCommands(
      compiled.workflow,
      compiled.workflow.readCommands,
    );
    expect(copy.readCommandActorRoles['inspect'], 'editor');
    expect(copy.skills.single.id, 'crossing');
    expect(
      renderWorkflowHelp(
        copy,
        compiled.registry,
      ).split('\n').singleWhere((l) => l.trimLeft().startsWith('publish ')),
      contains('editor'),
    );
    final runner = await loadWorkflow(
      project: source(yaml),
      modules: [press()],
      resources: [resource],
    );
    expect(
      runner.codec.workflow.policySources.map((e) => e.sha256),
      contains(digest(yaml)),
    );
  });
  test(
    'two hosts bind the same ID independently even without modules',
    () async {
      Future<Book> bind(String identity) async => Book(
        await compileBook(
          yaml: _roles('{id: editor, identity: $identity}')
              .replaceFirst('actor: author', 'actor: editor'),
        ),
      );
      final firstBook = await bind('creator-pair');
      final secondBook = await bind('any');
      for (final b in [firstBook, secondBook]) {
        await b.run(createChapter());
      }
      await secondBook.move('submit', agent: reviewer);
      refused(
        await firstBook.move('submit', agent: reviewer, code: 1),
        'states.actor',
      );
      await firstBook.move('submit', agent: author);
      await secondBook.run(['check']);
    },
  );
}
