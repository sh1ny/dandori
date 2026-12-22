import 'package:dandori/src/core/checks.dart'
    show debugModuleGraphViewBuildCount;
import 'package:dandori/src/graph.dart' show analyzeGraph;
import 'package:dandori/src/workflow_loader.dart' show ConfiguredWorkflowRunner;

import 'support/editorial.dart' show EditorialHost, grants;
import 'support/seam_internal.dart'
    show compileWorkflowNodeForSetup, composeEffectiveWorkflow;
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
          'absent decoder throw names field, module and file',
          allOf(
            contains('boom'),
            contains('requiredFlag'),
            contains('fiction.yaml'),
          ),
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

  test('invalid ModuleCheck callbacks and snapshot-less gate checks fail at load', () async {
    final emptyCheckMod = WorkflowModule(
      id: 'empty-mod',
      checks: const {'noop': ModuleCheck()},
    );
    await expectLater(
      loadWorkflow(
        project: source('${chapter}modules: [empty-mod]\n'),
        modules: [emptyCheckMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'empty check',
          allOf(
            contains('modules.invalid_check'),
            contains('empty-mod'),
            contains('noop'),
          ),
        ),
      ),
    );

    final invariantNoSnap = WorkflowModule(
      id: 'inv-mod',
      checks: {
        'badInv': ModuleCheck(stateInvariant: true, replay: (_) => null),
      },
    );
    await expectLater(
      loadWorkflow(
        project: source('${chapter}modules: [inv-mod]\n'),
        modules: [invariantNoSnap],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'stateInvariant without snapshot',
          allOf(
            contains('modules.invalid_check'),
            contains('inv-mod'),
            contains('badInv'),
          ),
        ),
      ),
    );

    final replayOnlyMod = WorkflowModule(
      id: 'replay-mod',
      checks: {'replayOnly': ModuleCheck(replay: (_) => null)},
    );
    final gatedYaml =
        '${chapter.replaceFirst('to: checking}', 'to: checking, gates: [g1]}')}modules: [replay-mod]\ngates:\n  - id: g1\n    checks: [{id: c1, name: replayOnly}]\n';
    await expectLater(
      loadWorkflow(project: source(gatedYaml), modules: [replayOnlyMod]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'gate check without snapshot',
          allOf(
            contains('modules.invalid_gate_check'),
            contains('replay-mod'),
            contains('replayOnly'),
          ),
        ),
      ),
    );
  });

  test('module read step returning plain: null prints formatted JSON without --json', () async {
    final s = Project(await loadPress());
    final e = await create(s, 'CITY');
    final plainResult = await s.run(['inspect', e], json: false);
    expect(jsonDecode(plainResult.out), {'assigned': 'CITY'});
  });

  test('throwing module checks, throwing read steps and non-JSON read data return diagnostics without writing', () async {
    var failReplay = false;
    final faulty = WorkflowModule(
      id: 'faulty',
      checks: {
        'boomSnap': ModuleCheck(
          snapshot: (_) => throw StateError('snap exploded'),
        ),
        'boomReplay': ModuleCheck(
          replay: (_) {
            if (failReplay) throw StateError('replay exploded');
            return null;
          },
        ),
      },
      readSteps: {
        'boomRead': ModuleReadStep(
          run: (_) => throw StateError('read exploded'),
        ),
        'badJsonRead': ModuleReadStep(
          run: (_) => (
            data: {'when': DateTime.utc(2026)},
            plain: null,
            diagnostics: const [],
          ),
        ),
      },
    );
    final yaml = '''schema: 1
type: workflow
id: faulty-flow
modules: [faulty]
roles: [editor]
readCommands:
  - {id: r1, command: boom-read, step: boomRead, actorRole: editor}
  - {id: r2, command: bad-read, step: badJsonRead, actorRole: editor}
kinds:
  - id: doc
    prefix: d
    root: true
    children: []
    createFormat: 1
    formats:
      - id: doc-v1
        format: 1
        initial: open
        readSteps:
          - {id: rs1, step: boomRead, steps: [open]}
          - {id: rs2, step: badJsonRead, steps: [open]}
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: doc-v1, status: open}
  - {id: closed, formatRef: doc-v1, status: closed, role: done, terminal: true}
transitions:
  - id: fail-snap
    command: fail-snap
    actor: owner
    guards: [{id: g1, name: boomSnap}]
    edges: [{id: e1, from: open, to: closed}]
  - id: pass-then-fail-replay
    command: close
    actor: owner
    guards: [{id: g2, name: boomReplay}]
    edges: [{id: e2, from: open, to: closed}]
''';
    final s = Project(
      await loadWorkflow(project: source(yaml), modules: [faulty]),
    );
    final created = await s.run([
      'create',
      '--kind',
      'doc',
      '--summary',
      'Doc',
      '--person',
      owner,
      '--agent',
      author,
      '--text-file',
      '-',
    ], text: '# Doc\n\n## Body\n\nText.\n');
    final id = data(created)['id'] as String;
    final writesBefore = s.store.writes;
    final snapBefore = s.snapshot();

    final snapFail = await s.write('fail-snap', id, code: 1);
    final snapErr =
        ((jsonDecode(snapFail.out) as Fields)['errors'] as List).single
            as Fields;
    expect(snapErr['rule'], 'modules.check_failed');
    expect(snapErr['location'], id);
    expect(snapErr['reason'], allOf(contains('faulty'), contains('boomSnap')));
    expect(s.store.writes, writesBefore);
    expect(s.snapshot(), snapBefore);

    final readFail = await s.run(['boom-read', id], code: 1);
    final readErr =
        ((jsonDecode(readFail.out) as Fields)['errors'] as List).single
            as Fields;
    expect(readErr['rule'], 'modules.read_failed');
    expect(readErr['location'], id);
    expect(readErr['reason'], allOf(contains('faulty'), contains('boomRead')));

    final badJsonFail = await s.run(['bad-read', id], code: 1);
    final badJsonErr =
        ((jsonDecode(badJsonFail.out) as Fields)['errors'] as List).single
            as Fields;
    expect(badJsonErr['rule'], 'modules.invalid_read_data');
    expect(badJsonErr['location'], id);
    expect(
      badJsonErr['reason'],
      allOf(contains('faulty'), contains('badJsonRead')),
    );

    await s.write('close', id);
    failReplay = true;
    final checkFail = await s.run(['check'], code: 1);
    final checkErrs = (jsonDecode(checkFail.out) as Fields)['errors'] as List;
    expect(
      checkErrs,
      contains(
        allOf(
          containsPair('rule', 'modules.check_failed'),
          containsPair('location', id),
          containsPair(
            'reason',
            allOf(contains('faulty'), contains('boomReplay')),
          ),
        ),
      ),
    );
  });

  test('setup and live load refuse invalid local bindings before starting any provider', () async {
    final host = EditorialHost();
    final cases = [
      // params on reviewVerdict guard
      '${newsroom.replaceFirst('guards: [{id: matching, name: reviewVerdict}]', 'guards: [{id: matching, name: reviewVerdict, params: {k: v}}]')}'
          'providers:\n  - {id: editorial}\n',
      // structuralValid in a gate
      '${newsroom.replaceFirst('to: editing}', 'to: editing, gates: [g1]')}'
          'gates:\n  - id: g1\n    checks: [{id: c1, name: structuralValid}]\n'
          'providers:\n  - {id: editorial}\n',
      // reviewCycleVerdict on a step with no cycle
      '${chapter.replaceFirst('    command: return', '    command: return\n    guards: [{id: cv, name: reviewCycleVerdict}]')}'
          'modules: [cycles]\nproviders:\n  - {id: editorial}\n',
    ];
    for (final (i, badYaml) in cases.indexed) {
      final mods = i == 2 ? const <WorkflowModule>[] : [press()];
      expect(
        () => compileWorkflowNodeForSetup(
          composeEffectiveWorkflow(project: source(badYaml)).document,
          modules: i == 2 ? const [] : mods,
        ),
        throwsFormatException,
        reason: 'setup case $i',
      );
      await expectLater(
        loadWorkflow(
          project: source(badYaml),
          modules: mods,
          plugins: grants,
          host: host,
        ),
        throwsFormatException,
        reason: 'live case $i',
      );
      expect(host.launches, isEmpty, reason: 'no provider launch on case $i');
    }
  });

  test('mutating ModuleDescription slot lists after load cannot unlock undeclared keys', () async {
    final slots = <String>['badge'];
    var emitExtra = false;
    final mod = WorkflowModule(
      id: 'mut',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: slots,
          describe: (_) => (
            topLevel: {'badge': 'ok', if (emitExtra) 'injected': 'bad'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final s = Project(
      await loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, mut]'),
        catalog: [press(), mod],
      ),
    );
    slots.add('injected');
    emitExtra = true;
    final e = await create(s, 'CITY');
    final failed = await s.run(['show', e], code: 1);
    expect(
      (jsonDecode(failed.out) as Fields)['errors'],
      contains(containsPair('rule', 'modules.undeclared_slot')),
    );
  });

  test('negated gate check that throws fails the transition without writing', () async {
    final crashMod = WorkflowModule(
      id: 'crash-gate',
      checks: {
        'blocked': ModuleCheck(
          snapshot: (_) => throw StateError('blocked check crashed'),
        ),
      },
    );
    final yaml =
        '${chapter.replaceFirst('to: checking}', 'to: checking, gates: [g1]}')}modules: [crash-gate]\ngates:\n  - id: g1\n    checks: [{id: c1, name: "!blocked"}]\n';
    final b = Book(
      await loadWorkflow(project: source(yaml), modules: [crashMod]),
    );
    await b.run(createChapter());
    final writesBefore = b.s.store.writes;
    final beforeStatus = b.item.fields['status'];
    final res = await b.move('submit', agent: author, code: 1);
    final err =
        ((jsonDecode(res.out) as Fields)['errors'] as List).single as Fields;
    expect(err['rule'], 'modules.check_failed');
    expect(err['reason'], allOf(contains('crash-gate'), contains('blocked')));
    expect(b.s.store.writes, writesBefore);
    expect(b.item.fields['status'], beforeStatus);
  });

  test('ModuleFragment with no declared fields cannot be patched at workflow or step scope', () async {
    final unpatchable = WorkflowModule(
      id: 'seal-mod',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'badge',
          decode: (node) => node.value as String,
        ),
        ModuleFragment(
          scope: ModuleScope.step,
          key: 'badge',
          decode: (node) => node.value as String,
        ),
      ],
    );
    final wfYaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\nbadge: GOLD')}modules: [seal-mod]\n';
    await expectLater(
      loadWorkflow(
        project: source(wfYaml),
        modules: [unpatchable],
        patches: [layer('  - {op: set, path: badge, value: SILVER}')],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unpatchable workflow fragment',
          allOf(
            contains('modules.immutable'),
            contains('team.yaml'),
            contains('badge'),
          ),
        ),
      ),
    );

    final stepYaml =
        '${chapter.replaceFirst('status: draft}', 'status: draft, badge: GOLD}')}modules: [seal-mod]\n';
    await expectLater(
      loadWorkflow(
        project: source(stepYaml),
        modules: [unpatchable],
        patches: [
          layer(
            '  - {op: set, path: "steps[id=writing].badge", value: SILVER}',
          ),
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unpatchable step fragment',
          allOf(
            contains('modules.immutable'),
            contains('team.yaml'),
            contains('badge'),
          ),
        ),
      ),
    );
  });

  test('fragment validate failures include location, module, field, reason and repair', () async {
    final diagValidateMod = WorkflowModule(
      id: 'vdiag',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'ref',
          fields: const {'target': ModuleField(type: String, required: true)},
          decode: (node) => (node.value as Map)['target'] as String,
          validate: (_, path, _) => Diagnostic(
            location: path.isEmpty ? 'workflow' : path,
            field: 'target',
            rule: 'vdiag.bad_ref',
            reason: 'Missing target step',
            repair: 'Point target at a declared step.',
          ),
        ),
      ],
    );
    final yaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\nref: {target: nope}')}modules: [vdiag]\n';
    await expectLater(
      loadWorkflow(project: source(yaml), modules: [diagValidateMod]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'validate diagnostic',
          allOf(
            contains('vdiag.bad_ref'),
            contains('fiction.yaml'),
            contains('vdiag'),
            contains('ref'),
            contains('target'),
            contains('Missing target step'),
            contains('Point target at a declared step.'),
          ),
        ),
      ),
    );

    final throwValidateMod = WorkflowModule(
      id: 'vthrow',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'ref',
          fields: const {'target': ModuleField(type: String, required: true)},
          decode: (node) => (node.value as Map)['target'] as String,
          validate: (_, _, _) => throw StateError('validator crashed'),
        ),
      ],
    );
    await expectLater(
      loadWorkflow(
        project: source(yaml.replaceFirst('[vdiag]', '[vthrow]')),
        modules: [throwValidateMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'validate throw',
          allOf(
            contains('fiction.yaml'),
            contains('vthrow'),
            contains('ref'),
            contains('validator crashed'),
          ),
        ),
      ),
    );
  });

  test('closing last child succeeds and reports parent diagnostic when parent check crashes', () async {
    for (final negated in [false, true]) {
      final crashMod = WorkflowModule(
        id: 'parent-crash',
        checks: {
          'parentCheck': ModuleCheck(
            snapshot: (_) => throw StateError('parent check boom'),
          ),
        },
      );
      final checkExpr = negated ? '"!parentCheck"' : 'parentCheck';
      final yaml =
          '${newsroom.replaceFirst('[press]', '[press, parent-crash]').replaceFirst('{id: print, from: assembling, to: printed}', '{id: print, from: assembling, to: printed, gates: [g1]}')}gates:\n  - id: g1\n    checks: [{id: c1, name: $checkExpr}]\n';
      final s = Project(
        await loadPress(yaml: yaml, catalog: [press(), crashMod]),
      );
      final editionId = await create(s, 'CITY');
      final articleId = await create(s, 'CITY', parent: editionId);
      await s.write('take', articleId, agent: author);
      final writesBefore = s.store.writes;
      final fileRes = await s.write('file', articleId, agent: author);
      final data = (jsonDecode(fileRes.out) as Fields)['data'] as Fields;
      expect(data['status'], 'filed', reason: 'negated=$negated');
      expect(
        s.store.writes,
        greaterThan(writesBefore),
        reason: 'negated=$negated',
      );
      expect(
        s.item(articleId).fields['status'],
        'filed',
        reason: 'negated=$negated',
      );
      final parentGuidance = data['parent'] as Fields?;
      expect(parentGuidance, isNotNull, reason: 'negated=$negated');
      expect(
        parentGuidance!['prerequisite'],
        allOf(
          contains('parent-crash'),
          contains('parentCheck'),
          contains('parent check boom'),
        ),
        reason: 'negated=$negated',
      );
    }
  });

  test('next, prime and show stay exit 0 when one item has a crashing check and another is ready', () async {
    for (final mode in ['guard', 'gate', 'negated_gate']) {
      String? badId;
      final crashMod = WorkflowModule(
        id: 'item-crash',
        checks: {
          'itemCheck': ModuleCheck(
            snapshot: (ctx) {
              if (ctx.id == badId) {
                throw StateError('bad item boom');
              }
              if (mode == 'negated_gate') {
                // Negated gate passes when the inner check returns a Diagnostic.
                return Diagnostic(
                  location: ctx.id,
                  field: 'status',
                  rule: 'item-crash.not_blocked',
                  reason: 'not blocked',
                  repair: 'none',
                );
              }
              return null;
            },
          ),
        },
      );
      var yaml = newsroom.replaceFirst('[press]', '[press, item-crash]');
      if (mode == 'guard') {
        yaml = yaml.replaceFirst(
          'guards: [{id: matching, name: reviewVerdict}]',
          'guards: [{id: matching, name: reviewVerdict}, {id: g0, name: itemCheck}]',
        );
      } else {
        final checkExpr = mode == 'negated_gate' ? '"!itemCheck"' : 'itemCheck';
        yaml =
            '${yaml.replaceFirst('{id: begin, from: queued, to: editing}', '{id: begin, from: queued, to: editing, gates: [g1]}')}gates:\n  - id: g1\n    checks: [{id: c1, name: $checkExpr}]\n';
      }
      final s = Project(
        await loadPress(yaml: yaml, catalog: [press(), crashMod]),
      );
      final editionId = await create(s, 'CITY');
      badId = await create(s, 'CITY', parent: editionId);
      final goodId = await create(s, 'CITY', parent: editionId);

      final nextRes = await s.run(['next', '--person', owner]);
      final nextData = (jsonDecode(nextRes.out) as Fields)['data'] as Fields;
      expect(nextData['id'], goodId, reason: 'mode=$mode');

      final primeRes = await s.run(['prime', '--person', owner]);
      final primeData = (jsonDecode(primeRes.out) as Fields)['data'] as Fields;
      final agentList = (primeData['agent'] as List).cast<Fields>();
      final waitingList = (primeData['waiting'] as List).cast<Fields>();
      expect(
        agentList.map((e) => e['id']),
        contains(goodId),
        reason: 'mode=$mode',
      );
      expect(
        agentList.map((e) => e['id']),
        isNot(contains(badId)),
        reason: 'mode=$mode',
      );
      final badWaiting = waitingList.singleWhere((e) => e['id'] == badId);
      expect(
        badWaiting['next'].toString(),
        allOf(
          contains('item-crash'),
          contains('itemCheck'),
          contains('bad item boom'),
        ),
        reason: 'mode=$mode',
      );

      final showRes = await s.run(['show', badId]);
      final showData = (jsonDecode(showRes.out) as Fields)['data'] as Fields;
      final nextInfo = showData['next'];
      expect(nextInfo, isNotNull, reason: 'mode=$mode');
      expect(
        nextInfo.toString(),
        allOf(
          contains('item-crash'),
          contains('itemCheck'),
          contains('bad item boom'),
        ),
        reason: 'mode=$mode',
      );
    }
  });

  test('next reports open item is not ready and names check when sole open item has crashing gate', () async {
    for (final negated in [false, true]) {
      final crashMod = WorkflowModule(
        id: 'sole-crash',
        checks: {
          'soleGate': ModuleCheck(
            snapshot: (_) => throw StateError('sole gate boom'),
          ),
        },
      );
      final checkExpr = negated ? '"!soleGate"' : 'soleGate';
      final yaml =
          '${newsroom.replaceFirst('[press]', '[press, sole-crash]').replaceFirst('{id: begin, from: queued, to: editing}', '{id: begin, from: queued, to: editing, gates: [g1]}')}gates:\n  - id: g1\n    checks: [{id: c1, name: $checkExpr}]\n';
      final s = Project(
        await loadPress(yaml: yaml, catalog: [press(), crashMod]),
      );
      final editionId = await create(s, 'CITY');
      final articleId = await create(s, 'CITY', parent: editionId);

      final nextRes = await s.run(['next', '--person', owner]);
      final nextData = (jsonDecode(nextRes.out) as Fields)['data'] as Fields;
      expect(nextData['id'], isNull, reason: 'negated=$negated');
      final reason = nextData['reason'] as String?;
      expect(
        reason,
        allOf(
          isNotNull,
          contains(articleId),
          contains('not ready'),
          contains('sole-crash'),
          contains('soleGate'),
          contains('sole gate boom'),
          isNot(contains('closed')),
        ),
        reason: 'negated=$negated',
      );
    }
  });

  test('prime and show follow edge order when first edge of two-edge transition crashes', () async {
    for (final negated in [false, true]) {
      final crashMod = WorkflowModule(
        id: 'edge-crash',
        checks: {
          'firstEdgeCheck': ModuleCheck(
            snapshot: (_) => throw StateError('first edge boom'),
          ),
        },
      );
      final checkExpr = negated ? '"!firstEdgeCheck"' : 'firstEdgeCheck';
      final yaml =
          '${newsroom.replaceFirst('[press]', '[press, edge-crash]').replaceFirst('edges: [{id: begin, from: queued, to: editing}]', 'edges:\n      - {id: begin-gated, from: queued, to: editing, gates: [g1]}\n      - {id: begin-fallback, from: queued, to: filed}')}gates:\n  - id: g1\n    checks: [{id: c1, name: $checkExpr}]\n';
      final s = Project(
        await loadPress(yaml: yaml, catalog: [press(), crashMod]),
      );
      final editionId = await create(s, 'CITY');
      final articleId = await create(s, 'CITY', parent: editionId);

      // The real transition fails with exit 1 on the first edge's crash.
      await s.write('take', articleId, agent: author, code: 1);

      // prime must put the item in waiting (not agent) with the crash diagnostic.
      final primeRes = await s.run(['prime', '--person', owner]);
      final primeData = (jsonDecode(primeRes.out) as Fields)['data'] as Fields;
      final agentList = (primeData['agent'] as List).cast<Fields>();
      final waitingList = (primeData['waiting'] as List).cast<Fields>();
      expect(
        agentList.map((e) => e['id']),
        isNot(contains(articleId)),
        reason: 'negated=$negated',
      );
      final waitingRow = waitingList.singleWhere((e) => e['id'] == articleId);
      expect(
        waitingRow['next'].toString(),
        allOf(
          contains('edge-crash'),
          contains('firstEdgeCheck'),
          contains('first edge boom'),
        ),
        reason: 'negated=$negated',
      );

      // show must report the crash diagnostic rather than offering take as runnable.
      final showRes = await s.run(['show', articleId]);
      final showData = (jsonDecode(showRes.out) as Fields)['data'] as Fields;
      expect(
        showData['next'].toString(),
        allOf(
          contains('edge-crash'),
          contains('firstEdgeCheck'),
          contains('first edge boom'),
        ),
        reason: 'negated=$negated',
      );
    }
  });
}
