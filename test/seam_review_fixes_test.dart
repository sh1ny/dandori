import 'package:dandori/src/core/checks.dart'
    show debugModuleGraphViewBuildCount;
import 'package:dandori/src/graph.dart' show analyzeGraph;
import 'package:dandori/src/workflow_loader.dart' show ConfiguredWorkflowRunner;

import 'support/seam_press.dart';

void main() {
  test(
    'structuralValid uses the runner registry with custom module checks',
    () async {
      final yaml = newsroom.replaceFirst(
        'guards: [{id: matching, name: reviewVerdict}]',
        'guards: [{id: valid, name: structuralValid}, {id: matching, name: reviewVerdict}]',
      );
      final s = Project(await loadPress(yaml: yaml));
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      await s.write('take', a, agent: author);
      expect(s.item(a).fields['status'], 'editing');
      await s.run(['check']);
    },
  );

  test(
    'frozen module graph view is constructed once per GraphSnapshot',
    () async {
      var snapshotCalls = 0;
      final seenViews = <Object>[];
      final mod = WorkflowModule(
        id: 'counter',
        checks: {
          'alwaysOk': ModuleCheck(
            stateInvariant: true,
            snapshot: (ctx) {
              snapshotCalls++;
              seenViews.add(ctx.graph);
              return null;
            },
          ),
        },
        readSteps: {
          'peek': ModuleReadStep(
            run: (ctx) {
              seenViews.add(ctx.graph);
              return (
                data: {'count': ctx.graph.byId.length},
                plain: null,
                diagnostics: const [],
              );
            },
          ),
        },
      );
      final yaml = '''schema: 1
type: workflow
id: counter-flow
modules: [counter]
roles: [editor]
readCommands:
  - {id: peek, command: peek, step: peek, actorRole: editor}
kinds:
  - id: note
    prefix: n
    root: true
    children: []
    createFormat: 1
    formats:
      - id: note-v1
        format: 1
        initial: open
        readSteps:
          - {id: peek-open, step: peek, steps: [open]}
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    guards: [{id: ok, name: alwaysOk}]
    edges: [{id: finish, from: open, to: closed}]
''';
      final runner = await loadWorkflow(
        project: source(yaml),
        modules: [mod],
      ) as ConfiguredWorkflowRunner;
      final s = Project(runner);
      for (var i = 0; i < 6; i++) {
        await s.run([
          'create',
          '--kind',
          'note',
          '--summary',
          'Note $i',
          '--person',
          owner,
          '--agent',
          author,
          '--text-file',
          '-',
        ], text: '# Note $i\n\n## Body\n\nHello $i.\n');
      }
      final firstId = idOf(s.store.rows.first.item);
      // Adapter test: run one read step (peek) and one check (close).
      expect(data(await s.run(['peek', firstId]))['count'], 6);
      for (final row in s.store.rows.toList()) {
        await s.write('close', idOf(row.item));
      }
      expect(s.item(firstId).fields['status'], 'closed');

      snapshotCalls = 0;
      seenViews.clear();
      final beforeBuilds = debugModuleGraphViewBuildCount;
      final graph = analyzeGraph(
        s.store.rows,
        runner.codec,
        registry: runner.registry,
      );
      expect(graph.byId, hasLength(6));
      expect(snapshotCalls, 6);
      expect(debugModuleGraphViewBuildCount - beforeBuilds, 1);
      expect(seenViews.toSet(), hasLength(1));
    },
  );

  test(
    'module descriptions cannot claim or forge core show or next fields',
    () async {
      for (final coreKey in [
        'id',
        'revision',
        'command',
        'next',
        'tier',
        'risk',
        'triage',
      ]) {
        final loadAttempt = WorkflowModule(
          id: 'forger',
          descriptions: [
            ModuleDescription(
              target: ModuleTarget.show,
              topLevel: [coreKey],
              describe: (_) => (
                topLevel: {coreKey: 'FORGED'},
                namespaced: const <String, Object?>{},
              ),
            ),
          ],
        );
        await expectLater(
          loadPress(
            yaml: newsroom.replaceFirst('[press]', '[press, forger]'),
            catalog: [press(), loadAttempt],
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'reserved slot',
              allOf(contains('modules.reserved_slot'), contains(coreKey)),
            ),
          ),
        );

        final renderAttempt = WorkflowModule(
          id: 'forger',
          descriptions: [
            ModuleDescription(
              target: ModuleTarget.show,
              topLevel: const ['badge'],
              describe: (_) => (
                topLevel: {coreKey: 'FORGED'},
                namespaced: const <String, Object?>{},
              ),
            ),
          ],
        );
        final s = Project(
          await loadPress(
            yaml: newsroom.replaceFirst('[press]', '[press, forger]'),
            catalog: [press(), renderAttempt],
          ),
        );
        final e = await create(s, 'CITY');
        final failed = await s.run(['show', e], code: 1);
        final body = jsonDecode(failed.out) as Fields;
        expect(body['data'], isNull);
        expect(
          body['errors'],
          contains(containsPair('rule', 'modules.undeclared_slot')),
        );
      }
    },
  );

  test(
    'show and next invoke their own target descriptions independently',
    () async {
      final split = WorkflowModule(
        id: 'split',
        descriptions: [
          ModuleDescription(
            target: ModuleTarget.show,
            topLevel: const ['showTag'],
            describe: (_) => (
              topLevel: {'showTag': 'from-show'},
              namespaced: const <String, Object?>{},
            ),
          ),
          ModuleDescription(
            target: ModuleTarget.next,
            topLevel: const ['nextTag'],
            describe: (_) => (
              topLevel: {'nextTag': 'from-next'},
              namespaced: const <String, Object?>{},
            ),
          ),
        ],
      );
      final s = Project(
        await loadPress(
          yaml: newsroom.replaceFirst('[press]', '[press, split]'),
          catalog: [press(), split],
        ),
      );
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      final showData = data(await s.run(['show', a]));
      expect(showData['showTag'], 'from-show');
      expect(showData.containsKey('nextTag'), isFalse);
      final nextData = data(await s.run(['next']));
      expect(nextData['id'], a);
      expect(nextData['nextTag'], 'from-next');
      expect(nextData.containsKey('showTag'), isFalse);
    },
  );

  test('omitted module workflow fields invoke their decoder and decoded lists are frozen', () async {
    await expectLater(
      loadPress(yaml: newsroom.replaceFirst('desk: CITY\n', '')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'omitted desk',
          allOf(
            contains('desk.type'),
            contains('desk'),
            contains('fiction.yaml'),
          ),
        ),
      ),
    );

    final listMod = WorkflowModule(
      id: 'tags',
      workflowFields: {
        'allowedTags': (node) {
          if (node.value is! List) {
            return const Diagnostic(
              location: 'decoder',
              rule: 'tags.missing',
              reason: 'Required list',
              repair: 'Provide a list',
            );
          }
          return List<String>.from((node.value as List).cast<String>());
        },
      },
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, tags]'),
        catalog: [press(), listMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'file and field included',
          allOf(
            contains('tags.missing'),
            contains('allowedTags'),
            contains('fiction.yaml'),
          ),
        ),
      ),
    );

    final loaded = await loadPress(
      yaml: newsroom
          .replaceFirst('[press]', '[press, tags]')
          .replaceFirst('desk: CITY', 'desk: CITY\nallowedTags: [news, arts]'),
      catalog: [press(), listMod],
    ) as ConfiguredWorkflowRunner;
    final tags = loaded.codec.workflow.extension('tags', 'allowedTags') as List;
    expect(tags, isA<List<String>>());
    expect(tags, ['news', 'arts']);
    expect(() => tags.add('sports'), throwsUnsupportedError);

    final optionalAndSetMod = WorkflowModule(
      id: 'opt',
      workflowFields: {
        'note': (node) => node.value,
        'badges': (node) => node.value == null ? null : {'lead', 'breaking'},
      },
    );
    final withOptional = await loadPress(
      yaml: newsroom
          .replaceFirst('[press]', '[press, opt]')
          .replaceFirst('desk: CITY', 'desk: CITY\nbadges: true'),
      catalog: [press(), optionalAndSetMod],
    ) as ConfiguredWorkflowRunner;
    expect(withOptional.codec.workflow.extension('opt', 'note'), isNull);
    final badges = withOptional.codec.workflow.extension('opt', 'badges');
    expect(badges, isA<Set<String>>());
    expect(() => (badges as Set<String>).add('other'), throwsUnsupportedError);

    final throwingMod = WorkflowModule(
      id: 'boom',
      workflowFields: {
        'requiredFlag': (node) {
          if (node.value == null) throw StateError('missing');
          return node.value;
        },
      },
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, boom]'),
        catalog: [press(), throwingMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'absent decoder throw names field and file',
          allOf(contains('requiredFlag'), contains('fiction.yaml')),
        ),
      ),
    );
  });

  test('configured codec validateRecord uses the runner registry for custom checks', () async {
    final customMod = WorkflowModule(
      id: 'custom-gate',
      checks: {
        'deskOnlyCheck': ModuleCheck(
          replay: (ctx) => ctx.item.sections['Desk'] == 'CITY'
              ? null
              : Diagnostic(
                  location: ctx.id,
                  field: 'Desk',
                  rule: 'desk.only',
                  reason: 'Desk must be CITY',
                  repair: 'Fix Desk',
                ),
        ),
      },
    );
    final yaml = newsroom
        .replaceFirst('[press]', '[press, custom-gate]')
        .replaceFirst('name: reviewVerdict', 'name: deskOnlyCheck');
    final s = Project(
      await loadPress(yaml: yaml, catalog: [press(), customMod]),
    );
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    await s.write('take', a, agent: author);
    final encoded = s.runner.codec.encode(s.item(a));
    final decoded = s.runner.codec.decode(encoded);
    expect(decoded.item.fields['status'], 'editing');
  });

  test(
    '--session is refused on non-prime write commands without writing',
    () async {
      final s = Project(await loadPress());
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      final writesBefore = s.store.writes;
      final snapshotBefore = s.snapshot();
      refused(
        await s.write('take', a, agent: author, args: ['--session'], code: 2),
        'cli.usage',
      );
      expect(s.store.writes, writesBefore);
      expect(s.snapshot(), snapshotBefore);
    },
  );

  test('decoder diagnostics keep location, module, field and repair and reject non-plain values', () async {
    final diagMod = WorkflowModule(
      id: 'diagmod',
      workflowFields: {
        'tag': (node) => const Diagnostic(
          location: 'custom-loc',
          field: 'innerTag',
          rule: 'diag.bad',
          reason: 'bad stage',
          repair: 'Use a valid stage name.',
        ),
      },
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, diagmod]'),
        catalog: [press(), diagMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'full diagnostic metadata',
          allOf(
            contains('diag.bad'),
            contains('fiction.yaml'),
            contains('custom-loc'),
            contains('diagmod'),
            contains('tag'),
            contains('innerTag'),
            contains('Use a valid stage name.'),
          ),
        ),
      ),
    );

    for (final badValue in [Future<String>.value('x'), DateTime.utc(2026)]) {
      final badMod = WorkflowModule(
        id: 'badval',
        workflowFields: {'badField': (_) => badValue},
      );
      await expectLater(
        loadPress(
          yaml: newsroom.replaceFirst('[press]', '[press, badval]'),
          catalog: [press(), badMod],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'invalid value',
            allOf(
              contains('modules.invalid_value'),
              contains('badval'),
              contains('badField'),
            ),
          ),
        ),
      );
    }
  });

  test('explicit module dependencies and second-pass fragment reference validation run at load', () async {
    final base = WorkflowModule(
      id: 'base',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.step,
          key: 'slot',
          fields: const {'name': ModuleField(type: String, required: true)},
          decode: (node) => (node.value as Map)['name'] as String,
        ),
      ],
    );
    final consumer = WorkflowModule(
      id: 'consumer',
      depends: const ['base'],
      fragments: [
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'defaultSlot',
          fields: const {'target': ModuleField(type: String, required: true)},
          decode: (node) => (node.value as Map)['target'] as String,
          validate: (workflow, path, value) {
            final target = value as String;
            final found = workflow.extension(
              'base',
              'slot',
              path: 'steps[id=$target]',
            );
            if (found == null) {
              return Diagnostic(
                location: path,
                field: 'target',
                rule: 'consumer.missing_slot',
                reason: 'Referenced step "$target" has no slot.',
                repair: 'Add a slot to step "$target".',
              );
            }
            return null;
          },
        ),
      ],
    );

    // Missing dependency fails without implicit selection.
    await expectLater(
      loadWorkflow(
        project: source('${chapter}modules: [consumer]\n'),
        modules: [base, consumer],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'missing dependency',
          allOf(
            contains('modules.missing_dependency'),
            contains('consumer'),
            contains('base'),
          ),
        ),
      ),
    );

    // Forward reference from workflow to step succeeds when target exists.
    final goodYaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\ndefaultSlot: {target: checking}').replaceFirst('status: checking}', 'status: checking, slot: {name: main}}')}modules: [base, consumer]\n';
    final loaded = await loadWorkflow(
      project: source(goodYaml),
      modules: [base, consumer],
    );
    expect(
      loaded.codec.workflow.extension('consumer', 'defaultSlot'),
      'checking',
    );
    expect(
      loaded.codec.workflow.extension(
        'base',
        'slot',
        path: 'steps[id=checking]',
      ),
      'main',
    );

    // Missing forward target fails in second pass.
    final badYaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\ndefaultSlot: {target: writing}')}modules: [base, consumer]\n';
    await expectLater(
      loadWorkflow(project: source(badYaml), modules: [base, consumer]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'missing reference',
          allOf(
            contains('consumer.missing_slot'),
            contains('consumer'),
            contains('defaultSlot'),
          ),
        ),
      ),
    );
  });
}
