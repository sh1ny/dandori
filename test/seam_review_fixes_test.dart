import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dandori/src/checks.dart' show defaultCheckRegistry;
import 'package:dandori/src/codec.dart'
    show
        CoreMarkdownCodec,
        DesignBlock,
        DesignSectionLines,
        ParsedBody,
        SectionDiagnosticException,
        validateSectionBody;
import 'package:dandori/src/core/checks.dart'
    show
        InternalWorkflowModule,
        RegisteredReadStep,
        SnapshotCheckContext,
        debugModuleGraphViewBuildCount,
        orderedCoreKeysForTarget,
        reservedSlotsForTarget,
        runSnapshotForRead;
import 'package:dandori/src/default_workflow_bundle.dart'
    show bundledSchemaV1Bytes;
import 'package:dandori/src/discovery.dart' show isTaskReady;
import 'package:dandori/src/engine.dart' show DandoriEngine;
import 'package:dandori/src/graph.dart' show analyzeGraph;
import 'package:dandori/src/graph_eval.dart' show evaluateTaskReadiness;
import 'package:dandori/src/integrity.dart'
    show assertRecordIntegrity, inspectRecordIntegrity, replayRecordHistory;
import 'package:dandori/src/modules/default/plan_review_verdict.dart'
    show
        ReviewCycleReplayState,
        ReviewHistoryState,
        reviewCycleStateKey,
        reviewStateKey;
import 'package:dandori/src/prime.dart' show runPrime;
import 'package:dandori/src/store.dart' show MarkdownStore;
import 'package:dandori/src/workflow.dart'
    show
        ActorRole,
        EditRule,
        EvidenceFieldSpec,
        EvidenceKind,
        KindSpec,
        LockEffect,
        SectionShape,
        SectionSpec,
        TransitionSpec,
        VerdictRole,
        Workflow,
        withReadCommands;
import 'package:dandori/src/workflow_loader.dart'
    show ConfiguredWorkflowRunner, compileWorkflowNode;
import 'package:dandori/src/yaml_subset.dart' show parseWorkflowYamlNode;

import '../tool/compare_workflow_replay.dart'
    show
        compareReplayPrefixes,
        defaultReplayStateMapping,
        evaluateReplayComparison,
        inventoryFrozenStore,
        runReplayComparison,
        verifyInventoryCounts;
import 'support/editorial.dart' show EditorialHost, grants;
import 'support/planning.dart' as planning;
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
      for (final coreKey in ['id', 'revision', 'command', 'next']) {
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
              contains('Repair: Fix the decoder.'),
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

  test('fragment-owned paths refuse set, append and remove unless targeting a declared patchable leaf', () async {
    final mod = WorkflowModule(
      id: 'frag-own',
      workflowFields: {'desk': (node) => node.value as String},
      fragments: [
        ModuleFragment(
          scope: ModuleScope.step,
          key: 'edition',
          decode: (node) => node.value,
        ),
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'editions',
          decode: (node) => node.value,
        ),
        ModuleFragment(
          scope: ModuleScope.kind,
          key: 'meta',
          fields: const {
            'copies': ModuleField(type: int, patchable: false),
            'note': ModuleField(type: String, patchable: true),
          },
          decode: (node) => node.value,
        ),
      ],
    );

    final baseYaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\ndesk: CITY\neditions:\n  - {id: e1, copies: 1}').replaceFirst('  - id: chapter\n', '  - id: chapter\n    meta: {copies: 1}\n').replaceFirst('status: draft}', 'status: draft, edition: {copies: 1, nested: {deep: 1}, rules: [{id: r1, label: one}]}}')}modules: [frag-own]\n';

    // workflowFields scalar set still succeeds.
    final okWf = await loadWorkflow(
      project: source(baseYaml),
      modules: [mod],
      patches: [layer('  - {op: set, path: desk, value: ARTS}')],
    ) as ConfiguredWorkflowRunner;
    expect(okWf.codec.workflow.extension('frag-own', 'desk'), 'ARTS');

    // Declared patchable leaf in a fragment still succeeds.
    final okLeaf = await loadWorkflow(
      project: source(baseYaml),
      modules: [mod],
      patches: [
        layer('  - {op: set, path: "kinds[id=chapter].meta.note", value: hi}'),
      ],
    ) as ConfiguredWorkflowRunner;
    expect(
      (okLeaf.codec.workflow.extension(
        'frag-own',
        'meta',
        path: 'kinds[id=chapter]',
      ) as Map)['note'],
      'hi',
    );

    // All unauthorized set, append, and remove paths entering fragment-owned keys
    // (both mapping and list shapes) must fail with layer and path.
    final refused = <(String, String)>[
      (
        '  - {op: set, path: "steps[id=writing].edition.copies", value: 9}',
        'steps[id=writing].edition.copies',
      ),
      (
        '  - {op: set, path: "steps[id=writing].edition.nested.deep", value: 9}',
        'steps[id=writing].edition.nested.deep',
      ),
      (
        '  - {op: set, path: "steps[id=writing].edition.rules[id=r1].label", value: two}',
        'steps[id=writing].edition.rules[id=r1].label',
      ),
      (
        '  - {op: append, path: "steps[id=writing].edition.rules", value: {id: r2, label: two}}',
        'steps[id=writing].edition.rules',
      ),
      (
        '  - {op: remove, path: "steps[id=writing].edition.rules[id=r1]"}',
        'steps[id=writing].edition.rules[id=r1]',
      ),
      (
        '  - {op: set, path: "editions[id=e1].copies", value: 9}',
        'editions[id=e1].copies',
      ),
      (
        '  - {op: append, path: "editions", value: {id: e2, copies: 2}}',
        'editions',
      ),
      ('  - {op: remove, path: "editions[id=e1]"}', 'editions[id=e1]'),
      (
        '  - {op: set, path: "kinds[id=chapter].meta.copies", value: 9}',
        'kinds[id=chapter].meta.copies',
      ),
      (
        '  - {op: append, path: "kinds[id=chapter].meta", value: {id: m1}}',
        'kinds[id=chapter].meta',
      ),
      (
        '  - {op: remove, path: "kinds[id=chapter].meta[id=m1]"}',
        'kinds[id=chapter].meta[id=m1]',
      ),
    ];
    for (final (opLine, expectedPath) in refused) {
      await expectLater(
        loadWorkflow(
          project: source(baseYaml),
          modules: [mod],
          patches: [layer(opLine)],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            expectedPath,
            allOf(
              contains('modules.immutable'),
              contains('team.yaml'),
              contains(expectedPath),
            ),
          ),
        ),
        reason: expectedPath,
      );
    }
  });

  test('fragment claiming a core schema key is refused at load', () async {
    final cases = <(ModuleScope, String)>[
      (ModuleScope.workflow, 'kinds'),
      (ModuleScope.kind, 'prefix'),
      (ModuleScope.format, 'initial'),
      (ModuleScope.section, 'name'),
      (ModuleScope.step, 'status'),
      (ModuleScope.transition, 'command'),
    ];
    for (final (scope, coreKey) in cases) {
      final badMod = WorkflowModule(
        id: 'clash',
        fragments: [
          ModuleFragment(
            scope: scope,
            key: coreKey,
            decode: (node) => node.value,
          ),
        ],
      );
      await expectLater(
        loadWorkflow(
          project: source('${chapter}modules: [clash]\n'),
          modules: [badMod],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            '${scope.name}.$coreKey',
            allOf(
              contains('modules.duplicate_owner'),
              contains(coreKey),
              contains('clash'),
            ),
          ),
        ),
        reason: '${scope.name}.$coreKey',
      );
    }
  });

  test('scoped fragment values survive skills and readCommands workflow copies', () async {
    final mod = WorkflowModule(
      id: 'scoped-copy',
      fragments: [
        for (final scope in ModuleScope.values)
          ModuleFragment(
            scope: scope,
            key: 'tag',
            fields: const {'label': ModuleField(type: String, required: true)},
            decode: (node) => (node.value as Map)['label'] as String,
          ),
      ],
    );
    final yaml = newsroom
        .replaceFirst('[press]', '[press, scoped-copy]')
        .replaceFirst('id: newsroom', 'id: newsroom\ntag: {label: wf-tag}')
        .replaceFirst(
          '  - id: edition\n',
          '  - id: edition\n    tag: {label: kind-tag}\n',
        )
        .replaceFirst(
          '      - id: edition-v1\n',
          '      - id: edition-v1\n        tag: {label: format-tag}\n',
        )
        .replaceFirst(
          '          - {id: desk, name: Desk, shape: deskCode}',
          '          - {id: desk, name: Desk, shape: deskCode, tag: {label: section-tag}}',
        )
        .replaceFirst(
          '  - {id: assembling, formatRef: edition-v1, status: assembling}',
          '  - {id: assembling, formatRef: edition-v1, status: assembling, skill: writing-skill, tag: {label: step-tag}}',
        )
        .replaceFirst(
          '  - id: publish\n',
          '  - id: publish\n    tag: {label: transition-tag}\n',
        );
    const skillBody =
        '---\nname: writing-skill\ndescription: Write clean copy.\n---\nWrite clean copy.\n';
    final skillBytes = utf8.encode(skillBody);
    final skillSha = sha256.convert(skillBytes).toString();
    final withSkill =
        '$yaml'
        'skills:\n'
        '  - {id: writing-skill, version: "1.0.0", directory: skills/writing-skill, sha256: $skillSha}\n';

    // Loading with a configured skill exercises skills.dart; calling
    // withReadCommands exercises lib/src/workflow.dart's copy path.
    final loaded = await loadWorkflow(
      project: source(withSkill),
      modules: [press(), mod],
      resources: [(name: 'skills/writing-skill/SKILL.md', bytes: skillBytes)],
    ) as ConfiguredWorkflowRunner;
    final wf = loaded.codec.workflow;
    final copied = withReadCommands(wf, wf.readCommands);
    for (final target in [wf, copied]) {
      expect(target.skillById('writing-skill'), isNotNull);
      expect(target.readCommands.containsKey('inspect'), isTrue);
      expect(target.extension('scoped-copy', 'tag'), 'wf-tag');
      expect(
        target.extension('scoped-copy', 'tag', path: 'kinds[id=edition]'),
        'kind-tag',
      );
      expect(
        target.extension(
          'scoped-copy',
          'tag',
          path: 'kinds[id=edition].formats[id=edition-v1]',
        ),
        'format-tag',
      );
      expect(
        target.extension(
          'scoped-copy',
          'tag',
          path: 'kinds[id=edition].formats[id=edition-v1].sections[id=desk]',
        ),
        'section-tag',
      );
      expect(
        target.extension('scoped-copy', 'tag', path: 'steps[id=assembling]'),
        'step-tag',
      );
      expect(
        target.extension('scoped-copy', 'tag', path: 'transitions[id=publish]'),
        'transition-tag',
      );
    }
  });

  group('snapshot routes', () {
    const begin = '{id: begin, from: queued, to: editing}';
    const printEdge = '{id: print, from: assembling, to: printed}';
    const fallback = '{id: fallback, from: queued, to: filed}';

    Future<({Project s, String edition, String article})> open({
      String? check,
      String? second,
      bool parent = false,
      String guard = 'reviewVerdict',
      bool park = false,
      String? editionStep,
      String desk = 'CITY',
    }) async {
      Diagnostic miss(String id, String rule) => Diagnostic(
        location: id,
        rule: rule,
        reason: rule,
        repair: 'routing.retry',
      );
      final routing = WorkflowModule(
        id: 'routing',
        checks: {
          'isOwner': ModuleCheck(
            snapshot: (ctx) => ctx.actor?.person == owner
                ? miss(ctx.id, 'routing.owner')
                : null,
          ),
          for (final (name, person) in [
            ('onlyOwner', owner),
            ('onlyZed', 'zed'),
          ])
            name: ModuleCheck(
              snapshot: (ctx) => ctx.actor?.person == person
                  ? null
                  : miss(ctx.id, 'routing.$person'),
            ),
          'requireOwner': ModuleCheck(
            snapshot: (ctx) => ctx.actor!.person == owner
                ? null
                : miss(ctx.id, 'routing.owner'),
          ),
          'explode': ModuleCheck(
            snapshot: (_) => throw StateError('routing.crash'),
          ),
          'allowed': ModuleCheck(snapshot: (_) => null),
          for (final name in ['first', 'second'])
            name: ModuleCheck(snapshot: (ctx) => miss(ctx.id, 'routing.$name')),
          'dependency': ModuleCheck(
            snapshot: (ctx) => miss(ctx.id, 'graph.dependency_incomplete'),
          ),
        },
      );
      var yaml = newsroom
          .replaceFirst('[press]', '[press, routing]')
          .replaceFirst('name: reviewVerdict', 'name: $guard');
      if (park) {
        yaml = yaml.replaceFirst(
          'transitions:',
          '''  - {id: parked, formatRef: article-v1, status: parked}
transitions:
  - id: park
    command: park
    actor: assignee
    edges: [{id: park, from: queued, to: parked}]''',
        );
      }
      if (parent) {
        yaml = yaml.replaceFirst('''        readSteps:
          - {id: inspect-edition, step: deskRead, steps: [assembling]}
''', '');
      }
      if (parent && second != null) {
        yaml = yaml.replaceFirst('transitions:', '''  - {id: archived, formatRef: edition-v1, status: archived, terminal: true}
transitions:''');
      }
      if (editionStep != null) {
        final held = editionStep == 'held';
        if (held) {
          yaml = yaml.replaceFirst(
            'canHaveChildrenIn: [assembling]',
            'canHaveChildrenIn: [assembling, held]',
          );
        }
        yaml = yaml.replaceFirst(
          'transitions:',
          '''  - {id: $editionStep, formatRef: edition-v1, status: $editionStep${held ? ', role: blocked' : ''}}
transitions:
  - id: move
    command: move
    actor: owner
    edges: [{id: move, from: assembling, to: $editionStep}]''',
        );
      }
      final first = parent ? printEdge : begin;
      String route(String edge, String? name, String gate) =>
          name == null || name.isEmpty
          ? edge
          : edge.replaceFirst('}', ', gates: [$gate]}');
      yaml = yaml.replaceFirst(
        first,
        [
          route(first, check, 'primary'),
          if (second != null)
            route(
              parent
                  ? '{id: archive, from: assembling, to: archived}'
                  : fallback,
              second,
              'alternate',
            ),
        ].join(', '),
      );
      if (check != null || (second != null && second.isNotEmpty)) {
        yaml += 'gates:\n';
        for (final (gate, name) in [
          ('primary', check),
          ('alternate', second),
        ]) {
          if (name != null && name.isNotEmpty) {
            yaml += '  - id: $gate\n    checks: [{id: test, name: "$name"}]\n';
          }
        }
      }
      final s = Project(
        await loadPress(yaml: yaml, catalog: [press(), routing]),
      );
      final edition = await create(s, 'CITY');
      final article = await create(s, desk, parent: edition);
      if (editionStep != null) await s.write('move', edition);
      return (s: s, edition: edition, article: article);
    }

    Future<Fields> hint(Project s, String id, String group) async {
      final prime = data(await s.run(['prime', '--person', owner]));
      final matches = rows(prime, group).where((row) => row['id'] == id);
      expect(matches, hasLength(1), reason: '$group: $id');
      return matches.single['next'] as Fields;
    }

    test('actor-dependent negation keeps take conditional', () async {
      final (:s, :article, edition: _) = await open(check: '!isOwner');
      final show = data(await s.run(['show', article]));
      final prime = data(await s.run(['prime', '--person', owner]));
      expect(
        data(await s.write('take', article, agent: author))['status'],
        'editing',
      );
      expect(show['next'], isNot(contains('isOwner')));
      final row = rows(prime, 'agent').singleWhere((r) => r['id'] == article);
      expect(row['next'], containsPair('command', 'take'));
      expect(row['next'], containsPair('mode', 'conditional_delegated'));
    });

    test('actor-dependent negation keeps publish conditional', () async {
      final (:s, :article, :edition) = await open(
        check: '!isOwner',
        parent: true,
      );
      await s.write('take', article, agent: author);
      final filed = data(await s.write('file', article, agent: author));
      final next = data(await s.run(['next']));
      final show = data(await s.run(['show', edition]));
      final prime = data(await s.run(['prime', '--person', owner]));
      expect(data(await s.write('publish', edition))['status'], 'printed');
      expect((filed['parent'] as Fields)['prerequisite'], isNull);
      expect(rows(next, 'parents').single['prerequisite'], isNull);
      expect(show['next'], isNot(contains('isOwner')));
      final row = rows(
        prime,
        'personOnly',
      ).singleWhere((r) => r['id'] == edition);
      expect(row['next'], containsPair('command', 'publish'));
      expect(row['next'], containsPair('mode', 'conditional_handoff'));
    });

    for (final check in ['onlyOwner', 'requireOwner']) {
      test('publish keeps two actor routes available with $check', () async {
        final (:s, :article, :edition) = await open(
          check: check,
          second: 'onlyZed',
          parent: true,
        );
        await s.write('take', article, agent: author);
        final filed = data(await s.write('file', article, agent: author));
        final next = data(await s.run(['next']));
        expect(data(await s.write('publish', edition))['status'], 'printed');
        for (final parent in [
          filed['parent'] as Fields,
          rows(next, 'parents').single,
        ]) {
          expect(parent['id'], edition);
          expect(parent['prerequisite'], isNull);
        }
      });
    }

    test('take stays conditional across positive actor routes', () async {
      final (:s, :article, edition: _) = await open(
        check: 'onlyOwner',
        second: 'onlyZed',
      );
      final prime = data(await s.run(['prime', '--person', owner]));
      final show = data(await s.run(['show', article]));
      expect(
        data(await s.write('take', article, agent: author))['status'],
        'editing',
      );
      expect(show['next'], isNot(contains('routing.$owner')));
      final row = rows(prime, 'agent').singleWhere((r) => r['id'] == article);
      expect(row['next'], containsPair('mode', 'conditional_delegated'));
      expect(row['next'], containsPair('command', 'take'));
    });

    test('a single positive actor route retains its refusal', () async {
      final (:s, :article, edition: _) = await open(check: 'onlyOwner');
      final waiting = await hint(s, article, 'waiting');
      expect(waiting['diagnosticCodes'], ['routing.$owner']);
      expect(
        data(await s.run(['show', article]))['next'],
        contains('routing.$owner'),
      );
    });

    test(
      'a blocked edition takes priority over its ancestor guard refusal',
      () async {
        final (:s, :article, edition: _) = await open(
          editionStep: 'held',
          guard: 'noBlockedAncestor',
        );
        refused(
          await s.write('take', article, agent: author, code: 1),
          'states.blocked_ancestor',
        );
        final scan = data(await s.run(['next']));
        final filtered = data(await s.run(['next', '--person', 'zed']));
        for (final result in [scan, filtered]) {
          expect(result['item'], isNull);
          expect(result['reason'], 'Remaining live work is blocked.');
        }
      },
    );

    test(
      'a blocked edition can still have work ready for another person',
      () async {
        final (:s, :article, edition: _) = await open(editionStep: 'held');
        final filtered = data(await s.run(['next', '--person', 'zed']));
        expect(
          data(await s.write('take', article, agent: author))['status'],
          'editing',
        );
        expect(filtered['item'], isNull);
        expect(filtered['reason'], contains('zed'));
      },
    );

    for (final gate in ['explode', 'first']) {
      test('a blocked edition does not hide the $gate gate result', () async {
        final (:s, :article, edition: _) = await open(
          check: gate,
          editionStep: 'held',
        );
        final scan = data(await s.run(['next']));
        final filtered = data(await s.run(['next', '--person', 'zed']));
        final take = await s.write('take', article, agent: author, code: 1);
        refused(
          take,
          gate == 'explode' ? 'modules.check_failed' : 'workflow.gate_unmet',
        );
        final diagnostic = rows(
          jsonDecode(take.out) as Fields,
          'errors',
        ).single;
        for (final result in [scan, filtered]) {
          expect(result['reason'], contains(article));
          expect(result['reason'], contains(diagnostic['reason'] as String));
        }
      });
    }

    test('a root closed to children preserves the desk guard reason', () async {
      final (:s, :article, edition: _) = await open(
        editionStep: 'sealed',
        desk: 'SPORT',
      );
      final take = await s.write('take', article, agent: author, code: 1);
      refused(take, 'desk.mismatch');
      final diagnostic = rows(jsonDecode(take.out) as Fields, 'errors').single;
      for (final args in [
        ['next'],
        ['next', '--person', 'zed'],
      ]) {
        expect(data(await s.run(args))['reason'], diagnostic['reason']);
      }
    });

    test('actor-independent false negation still refuses take', () async {
      final (:s, :article, edition: _) = await open(check: '!allowed');
      refused(
        await s.write('take', article, agent: author, code: 1),
        'workflow.gate_unmet',
      );
      final waiting = await hint(s, article, 'waiting');
      expect(waiting['diagnosticCodes'], contains('workflow.gate_unmet'));
      expect(data(await s.run(['show', article]))['next'], contains('allowed'));
    });

    for (final filtered in [false, true]) {
      test(
        'dependency reason survives the ${filtered ? 'person filter' : 'scan'}',
        () async {
          final (:s, :article, edition: _) = await open(guard: 'dependency');
          final waiting = await hint(s, article, 'waiting');
          expect(
            waiting['diagnosticCodes'],
            contains('graph.dependency_incomplete'),
          );
          final next = data(
            await s.run([
              'next',
              if (filtered) ...['--person', 'other'],
            ]),
          );
          expect(next['item'], isNull);
          expect(next['reason'], isA<String>());
          expect(next['reason'], isNot(contains(article)));
          expect(next['reason'], isNot(contains('other')));
        },
      );
    }

    test(
      'an open item outside activation sources gets a fallback ID',
      () async {
        final (:s, :article, edition: _) = await open(park: true);
        await s.write('park', article, agent: author);
        final next = data(await s.run(['next']));
        expect(next['item'], isNull);
        expect(next['reason'], contains(article));
      },
    );

    test('a filtered non-active destination is not ready elsewhere', () async {
      final (:s, :article, edition: _) = await open(check: 'first', second: '');
      final next = data(await s.run(['next', '--person', 'other']));
      expect(
        data(await s.write('take', article, agent: author))['status'],
        'filed',
      );
      expect(next['reason'], contains(article));
      expect(next['reason'], isNot(contains('routing.first')));
    });

    test(
      'an unfiltered scan keeps the first gate refusal in tree order',
      () async {
        final (:s, :article, :edition) = await open(check: 'first');
        final ids = [article, await create(s, 'CITY', parent: edition)]..sort();
        final next = data(await s.run(['next']));
        expect(next['reason'], contains(ids.first));
        expect(next['reason'], isNot(contains(ids.last)));
      },
    );

    test('guidance and preview keep only the first ordinary miss', () async {
      final (:s, :article, edition: _) = await open(
        check: 'first',
        second: 'second',
      );
      final waiting = await hint(s, article, 'waiting');
      final show = data(await s.run(['show', article]));
      final next = data(await s.run(['next']));
      expect(waiting['diagnosticCodes'], ['routing.first']);
      for (final reason in [show['next'], next['reason']]) {
        expect(reason, contains('routing.first'));
        expect(reason, isNot(contains('routing.second')));
      }
    });

    for (final single in [true, false]) {
      test(
        'take stays conditional with ${single ? 'one negated gate' : 'two plain routes'}',
        () async {
          final (:s, :article, edition: _) = single
              ? await open(check: '!first')
              : await open(check: 'allowed', second: '');
          final action = await hint(s, article, 'agent');
          expect(action['command'], 'take');
          expect(action['mode'], 'conditional_delegated');
        },
      );
    }
  });

  group('next reason selection', () {
    String gated(String check) =>
        '${newsroom.replaceFirst('to: editing}', 'to: editing, gates: [ready]}')}gates:\n'
        '  - id: ready\n    checks: [{id: permit, name: $check}]\n';

    test(
      'a person filter never previews a handler for another assignee',
      () async {
        var calls = 0;
        final s = Project(
          await loadPress(
            yaml: gated('local.permit'),
            handlers: [
              (
                name: 'local.permit',
                kind: 'check',
                params: {},
                outputs: {},
                invoke: (_, _) {
                  calls++;
                  return {'value': true};
                },
              ),
            ],
          ),
        );
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        final filtered = data(
          await s.run(['next', '--person', 'another-editor']),
        );
        expect(filtered['item'], isNull);
        expect(filtered['reason'], contains('another-editor'));
        expect(calls, 0);
        expect(data(await s.run(['next', '--person', owner]))['id'], a);
        expect(calls, 1);
      },
    );

    Future<Project> withRefusals({
      bool Function(String)? allow,
      bool canHold = false,
    }) async {
      final checks = WorkflowModule(
        id: 'routing',
        checks: {
          'permit': ModuleCheck(
            snapshot: (ctx) {
              if (allow?.call(ctx.id) == true) return null;
              throw StateError('routing.refused');
            },
          ),
        },
      );
      var yaml = gated('permit').replaceFirst('[press]', '[press, routing]');
      if (canHold) {
        yaml = yaml.replaceFirst(
          'transitions:',
          '''  - {id: held, formatRef: article-v1, status: held, role: blocked}
transitions:
  - id: hold
    command: hold
    actor: assignee
    edges: [{id: pause, from: queued, to: held}]''',
        );
      }
      return Project(await loadPress(yaml: yaml, catalog: [press(), checks]));
    }

    test('active work takes priority over a gate refusal', () async {
      String? active;
      final s = await withRefusals(allow: (id) => id == active);
      final e = await create(s, 'CITY');
      active = await create(s, 'CITY', parent: e);
      await s.write('take', active, agent: author);
      final alone = data(await s.run(['next']));
      final refusedId = await create(s, 'CITY', parent: e);
      refused(
        await s.write('take', refusedId, agent: author, code: 1),
        'modules.check_failed',
      );
      final both = data(await s.run(['next']));
      expect(both['item'], isNull);
      expect(both['reason'], isA<String>());
      expect(both['reason'], alone['reason']);
    });

    const editor = 'another-editor';
    Future<String> createForEditor(Project s, String edition) async {
      final result = await s.run([
        'create',
        '--kind',
        'article',
        '--summary',
        'Copy',
        '--person',
        owner,
        '--agent',
        author,
        '--text-file',
        '-',
        '--parent',
        edition,
        '--assignee',
        editor,
      ], text: '# Copy\n\n## Desk\n\nCITY\n');
      return data(result)['id'] as String;
    }

    test(
      'ready work for another person takes priority over active work',
      () async {
        final s = Project(await loadPress());
        final e = await create(s, 'CITY');
        final ready = await createForEditor(s, e);
        expect(data(await s.run(['next', '--person', editor]))['id'], ready);
        final alone = data(await s.run(['next', '--person', owner]));
        expect(alone['reason'], contains(owner));
        final active = await create(s, 'CITY', parent: e);
        await s.write('take', active, agent: author);
        final both = data(await s.run(['next', '--person', owner]));
        expect(both['item'], isNull);
        expect(both['reason'], alone['reason']);
      },
    );

    test('blocked work takes priority over a gate refusal', () async {
      final s = await withRefusals(canHold: true);
      final e = await create(s, 'CITY');
      final blocked = await create(s, 'CITY', parent: e);
      final held = data(await s.write('hold', blocked, agent: author));
      expect(held['status'], 'held');
      final alone = data(await s.run(['next']));
      final refusedId = await create(s, 'CITY', parent: e);
      refused(
        await s.write('take', refusedId, agent: author, code: 1),
        'modules.check_failed',
      );
      final both = data(await s.run(['next']));
      expect(both['item'], isNull);
      expect(both['reason'], isA<String>());
      expect(both['reason'], alone['reason']);
    });

    test(
      'the first refusal in tree order wins across a person filter',
      () async {
        final s = await withRefusals();
        final e = await create(s, 'CITY');
        final own = await create(s, 'CITY', parent: e);
        final otherId = await createForEditor(s, e);
        // Siblings without a release order sort by full ID, not creation time.
        final ids = [own, otherId]..sort();
        final person = ids.last == own ? owner : editor;
        final next = data(await s.run(['next', '--person', person]));
        expect(next['item'], isNull);
        expect(next['reason'], contains(ids.first));
        expect(next['reason'], isNot(contains(ids.last)));
      },
    );
  });

  test('next does not add an article ID to a desk mismatch', () async {
    final s = Project(await loadPress());
    final e = await create(s, 'CITY');
    final a = await create(s, 'SPORT', parent: e);
    final mismatch = matchDesk(s.item(a), 'CITY')!;
    final next = data(await s.run(['next', '--person', owner]));
    expect(next['item'], isNull);
    expect(next['reason'], mismatch.reason);
    expect(next['reason'], isNot(contains(a)));
  });

  test('crashing guard is handled in isTaskReady, evaluateTaskReadiness, parent guidance and no-ready text', () async {
    final guardCrashMod = WorkflowModule(
      id: 'guard-crash',
      checks: {
        'badGuard': ModuleCheck(
          snapshot: (_) => throw StateError('guard crashed'),
        ),
      },
    );
    // 1. Crashing guard on task activation (take): isTaskReady, evaluateTaskReadiness, and next no-ready text.
    final taskGuardYaml = newsroom
        .replaceFirst('[press]', '[press, guard-crash]')
        .replaceFirst(
          'guards: [{id: matching, name: reviewVerdict}]',
          'guards: [{id: matching, name: reviewVerdict}, {id: bg, name: badGuard}]',
        );
    final loadedTask = await loadPress(
      yaml: taskGuardYaml,
      catalog: [press(), guardCrashMod],
    ) as ConfiguredWorkflowRunner;
    final s1 = Project(loadedTask);
    final e1 = await create(s1, 'CITY');
    final a1 = await create(s1, 'CITY', parent: e1);

    final graph = analyzeGraph(
      s1.store.rows,
      loadedTask.codec,
      registry: loadedTask.registry,
    );
    expect(isTaskReady(graph, a1), isFalse);
    final readiness = await evaluateTaskReadiness(graph, a1);
    expect(readiness.ready, isFalse);
    expect(readiness.error, isNull);

    final nextRes = await s1.run(['next', '--person', owner]);
    final nextData = (jsonDecode(nextRes.out) as Fields)['data'] as Fields;
    expect(nextData['id'], isNull);
    final failure = runSnapshotForRead(
      loadedTask.registry.lookup('badGuard'),
      SnapshotCheckContext(graph: graph, id: a1, action: 'take'),
    )!;
    expect(failure.rule, 'modules.check_failed');
    expect(nextData['reason'], failure.reason);

    // 2. Crashing guard on parent completion (publish): closing last child stays exit 0 and reports prerequisite.
    final parentGuardYaml = newsroom
        .replaceFirst('[press]', '[press, guard-crash]')
        .replaceFirst(
          '  - id: publish\n    command: publish\n    actor: owner',
          '  - id: publish\n    command: publish\n    actor: owner\n    guards: [{id: pg, name: badGuard}]',
        );
    final s2 = Project(
      await loadPress(yaml: parentGuardYaml, catalog: [press(), guardCrashMod]),
    );
    final e2 = await create(s2, 'CITY');
    final a2 = await create(s2, 'CITY', parent: e2);
    await s2.write('take', a2, agent: author);
    final fileRes = await s2.write('file', a2, agent: author);
    final fileData = (jsonDecode(fileRes.out) as Fields)['data'] as Fields;
    expect(fileData['status'], 'filed');
    expect(
      (fileData['parent'] as Fields)['prerequisite'],
      allOf(
        contains('guard-crash'),
        contains('badGuard'),
        contains('guard crashed'),
      ),
    );
  });

  test('crashing stateInvariant invalidates the store for next, prime and writes to other items', () async {
    String? badId;
    final invCrashMod = WorkflowModule(
      id: 'inv-crash',
      checks: {
        'badInv': ModuleCheck(
          stateInvariant: true,
          snapshot: (ctx) {
            if (ctx.id == badId) {
              throw StateError('invariant boom');
            }
            return null;
          },
        ),
      },
    );
    final yaml = newsroom
        .replaceFirst('[press]', '[press, inv-crash]')
        .replaceFirst(
          'guards: [{id: matching, name: reviewVerdict}]',
          'guards: [{id: matching, name: reviewVerdict}, {id: inv, name: badInv}]',
        );
    final loaded = await loadPress(
      yaml: yaml,
      catalog: [press(), invCrashMod],
    ) as ConfiguredWorkflowRunner;
    final s = Project(loaded);
    final e = await create(s, 'CITY');
    final first = await create(s, 'CITY', parent: e);
    final second = await create(s, 'CITY', parent: e);
    // Move `first` into `editing` (the target status of `take`, which owns `badInv`).
    await s.write('take', first, agent: author);

    // Arm the crashing stateInvariant on `first` once both items are saved.
    badId = first;

    // analyzeGraph must catch ModuleCheckFailure and record it in diagnostics
    // rather than rethrowing.
    final graph = analyzeGraph(
      s.store.rows,
      loaded.codec,
      registry: loaded.registry,
    );
    expect(
      graph.diagnostics,
      contains(
        isA<Diagnostic>()
            .having((d) => d.rule, 'rule', 'modules.check_failed')
            .having((d) => d.location, 'location', first)
            .having((d) => d.reason, 'reason', contains('invariant boom')),
      ),
    );

    final nextRes = await s.run(['next', '--person', owner], code: 1);
    expect(
      (jsonDecode(nextRes.out) as Fields)['errors'],
      contains(
        allOf(
          containsPair('rule', 'modules.check_failed'),
          containsPair('location', first),
          containsPair(
            'reason',
            allOf(
              contains('inv-crash'),
              contains('badInv'),
              contains('invariant boom'),
            ),
          ),
        ),
      ),
    );

    final primeRes = await s.run(['prime', '--person', owner], code: 1);
    expect(
      (jsonDecode(primeRes.out) as Fields)['errors'],
      contains(containsPair('rule', 'modules.check_failed')),
    );

    final writesBefore = s.store.writes;
    final writeRes = await s.write('take', second, agent: author, code: 1);
    expect(
      (jsonDecode(writeRes.out) as Fields)['errors'],
      contains(containsPair('rule', 'modules.check_failed')),
    );
    expect(s.store.writes, writesBefore);
  });

  test('entryFields open-map fragments compile and patch declared entry leaves while refusing undeclared ones', () async {
    // Neutral open-map declaration shaped like reviewCycles.<id>.<field>.
    final passMod = WorkflowModule(
      id: 'passes-mod',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'passes',
          entryFields: const {
            'rounds': ModuleField(type: int, required: true, patchable: true),
            'limit': ModuleField(type: int, required: false, patchable: true),
            'owner': ModuleField(
              type: String,
              required: true,
              patchable: false,
            ),
          },
          decode: (node) {
            final raw = node.value as Map;
            return {
              for (final e in raw.entries)
                e.key as String: {
                  'rounds': (e.value as Map)['rounds'] as int,
                  if ((e.value as Map).containsKey('limit'))
                    'limit': (e.value as Map)['limit'] as int,
                  'owner': (e.value as Map)['owner'] as String,
                },
            };
          },
        ),
      ],
    );

    final baseYaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\npasses:\n  draft:\n    rounds: 2\n    owner: editor\n  final:\n    rounds: 1\n    owner: publisher')}modules: [passes-mod]\n';

    // Patching an existing declared patchable entry leaf and an omitted optional
    // patchable entry leaf both succeed and recompile to typed values.
    final patched = await loadWorkflow(
      project: source(baseYaml),
      modules: [passMod],
      patches: [
        layer(
          '  - {op: set, path: passes.draft.rounds, value: 4}\n'
          '  - {op: set, path: passes.draft.limit, value: 7}',
        ),
      ],
    ) as ConfiguredWorkflowRunner;
    final compiled =
        patched.codec.workflow.extension('passes-mod', 'passes') as Map;
    expect((compiled['draft'] as Map)['rounds'], 4);
    expect((compiled['draft'] as Map)['limit'], 7);
    expect((compiled['draft'] as Map)['owner'], 'editor');
    expect((compiled['final'] as Map)['rounds'], 1);

    // Compile-time checks: unknown entry key, missing required key, wrong type.
    await expectLater(
      loadWorkflow(
        project: source(
          baseYaml.replaceFirst('owner: editor', 'owner: editor\n    extra: 1'),
        ),
        modules: [passMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unknown entry key',
          allOf(contains('modules.unknown_field'), contains('passes.draft')),
        ),
      ),
    );
    await expectLater(
      loadWorkflow(
        project: source(baseYaml.replaceFirst('    rounds: 2\n', '')),
        modules: [passMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'missing required entry key',
          allOf(contains('modules.missing_field'), contains('passes.draft')),
        ),
      ),
    );
    await expectLater(
      loadWorkflow(
        project: source(baseYaml.replaceFirst('rounds: 2', 'rounds: two')),
        modules: [passMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'wrong entry field type',
          allOf(contains('modules.type'), contains('passes.draft')),
        ),
      ),
    );

    // Patch-time refusals with layer and path: undeclared sibling, non-patchable
    // field, wrong type, missing entry, replacing entry, append, remove.
    final refusedPatches = <(String, String)>[
      (
        '  - {op: set, path: passes.draft.extra, value: 1}',
        'passes.draft.extra',
      ),
      (
        '  - {op: set, path: passes.draft.owner, value: copy}',
        'passes.draft.owner',
      ),
      (
        '  - {op: set, path: passes.draft.rounds, value: three}',
        'passes.draft.rounds',
      ),
      (
        '  - {op: set, path: passes.missing.rounds, value: 3}',
        'passes.missing.rounds',
      ),
      ('  - {op: set, path: passes.draft, value: replaced}', 'passes.draft'),
      (
        '  - {op: append, path: passes.draft.rules, value: {id: r1}}',
        'passes.draft.rules',
      ),
      ('  - {op: remove, path: "passes[id=draft]"}', 'passes[id=draft]'),
    ];
    for (final (opLine, expectedPath) in refusedPatches) {
      await expectLater(
        loadWorkflow(
          project: source(baseYaml),
          modules: [passMod],
          patches: [layer(opLine)],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            expectedPath,
            allOf(contains('team.yaml'), contains(expectedPath)),
          ),
        ),
        reason: expectedPath,
      );
    }
  });

  test('workflowFields mapping and list patches keep set, append and remove behavior', () async {
    final legacyMod = WorkflowModule(
      id: 'legacy-wf',
      workflowFields: {'settings': (node) => node.value},
    );
    final baseYaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\nsettings:\n  copies: 1\n  checks:\n    - {id: c1, label: one}')}modules: [legacy-wf]\n';
    final loaded = await loadWorkflow(
      project: source(baseYaml),
      modules: [legacyMod],
      patches: [
        layer(
          '  - {op: set, path: settings.copies, value: 3}\n'
          '  - {op: append, path: settings.checks, value: {id: c2, label: two}}\n'
          '  - {op: remove, path: "settings.checks[id=c1]"}',
        ),
      ],
    ) as ConfiguredWorkflowRunner;
    final settings =
        loaded.codec.workflow.extension('legacy-wf', 'settings') as Map;
    expect(settings['copies'], 3);
    final checks = (settings['checks'] as List).cast<Map>();
    expect(checks.map((c) => c['id']), ['c2']);
  });

  test('entryFields rejects dual fields+entryFields, non-mapping entries, and append/remove on real ID lists', () async {
    // 1. Declaring both fields and entryFields is refused at load.
    final dualMod = WorkflowModule(
      id: 'dual-frag',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'passes',
          fields: const {'rounds': ModuleField(type: int)},
          entryFields: const {'rounds': ModuleField(type: int)},
          decode: (node) => node.value,
        ),
      ],
    );
    await expectLater(
      loadWorkflow(
        project: source('${chapter}modules: [dual-frag]\n'),
        modules: [dualMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'dual fields and entryFields',
          allOf(contains('modules.invalid_fragment'), contains('dual-frag')),
        ),
      ),
    );

    // 2. A non-mapping entry inside an entryFields map is refused at compile.
    final entryMod = WorkflowModule(
      id: 'entry-only',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'passes',
          entryFields: const {'rounds': ModuleField(type: int, required: true)},
          decode: (node) => node.value,
        ),
      ],
    );
    final nonMapYaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\npasses:\n  draft: 42')}modules: [entry-only]\n';
    await expectLater(
      loadWorkflow(project: source(nonMapYaml), modules: [entryMod]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'non-mapping entry',
          allOf(contains('modules.type'), contains('passes.draft')),
        ),
      ),
    );

    // 3. Append and remove on a real ID-list key (`checks`) inside an
    // entryFields entry must fail with modules.immutable (not fall through).
    final opaqueEntryYaml =
        '${chapter.replaceFirst('id: publishing', 'id: publishing\npasses:\n  draft:\n    rounds: 2\n    checks:\n      - {id: c1}')}modules: [entry-only]\n';
    for (final (opLine, path) in [
      (
        '  - {op: append, path: passes.draft.checks, value: {id: c2}}',
        'passes.draft.checks',
      ),
      (
        '  - {op: remove, path: "passes.draft.checks[id=c1]"}',
        'passes.draft.checks[id=c1]',
      ),
    ]) {
      await expectLater(
        loadWorkflow(
          project: source(opaqueEntryYaml),
          modules: [entryMod],
          patches: [layer(opLine)],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            path,
            allOf(
              contains('modules.immutable'),
              contains('team.yaml'),
              contains(path),
            ),
          ),
        ),
        reason: path,
      );
    }
  });

  test('throwing section validator fails create with located diagnostic and writes no record', () async {
    final boomMod = WorkflowModule(
      id: 'boom-shape',
      sectionValidators: {
        'boomCode': (_) => throw StateError('validator exploded'),
      },
    );
    final s = Project(
      await loadPress(
        yaml: newsroom
            .replaceFirst('[press]', '[press, boom-shape]')
            .replaceFirst('shape: deskCode', 'shape: boomCode'),
        catalog: [press(), boomMod],
      ),
    );
    final res = await s.run(
      [
        'create',
        '--kind',
        'edition',
        '--summary',
        'Copy',
        '--person',
        owner,
        '--agent',
        author,
        '--text-file',
        '-',
      ],
      text: '# Copy\n\n## Desk\n\nCITY\n',
      code: 1,
    );
    expect(s.store.writes, 0);
    final errs = (jsonDecode(res.out) as Fields)['errors'] as List;
    expect(
      errs,
      contains(
        allOf(
          containsPair('rule', 'modules.section_validator_failed'),
          containsPair('field', 'Desk'),
          containsPair('location', isNotEmpty),
          containsPair('reason', contains('validator exploded')),
          containsPair('repair', isNotEmpty),
        ),
      ),
    );
  });

  test('async section validator returning Future fails with modules.section_validator_failed and writes nothing', () async {
    final asyncMod = WorkflowModule(
      id: 'async-shape',
      sectionValidators: {
        'asyncCode': (ctx) async => Diagnostic(
          location: ctx.location,
          field: ctx.sectionName,
          rule: 'async.bad',
          reason: 'Should never be ignored',
          repair: 'Make synchronous.',
        ),
      },
    );
    final s = Project(
      await loadPress(
        yaml: newsroom
            .replaceFirst('[press]', '[press, async-shape]')
            .replaceFirst('shape: deskCode', 'shape: asyncCode'),
        catalog: [press(), asyncMod],
      ),
    );
    final res = await s.run(
      [
        'create',
        '--kind',
        'edition',
        '--summary',
        'Copy',
        '--person',
        owner,
        '--agent',
        author,
        '--text-file',
        '-',
      ],
      text: '# Copy\n\n## Desk\n\nCITY\n',
      code: 1,
    );
    expect(s.store.writes, 0);
    final errs = (jsonDecode(res.out) as Fields)['errors'] as List;
    expect(
      errs,
      contains(
        allOf(
          containsPair('rule', 'modules.section_validator_failed'),
          containsPair('field', 'Desk'),
          containsPair('reason', contains('Future')),
        ),
      ),
    );
  });

  test('malformed custom section on disk carries validator diagnostic through check, import, show, list, next, prime and writes', () async {
    final yaml =
        newsroom.replaceFirst(
          '        initial: queued',
          '''        initial: queued
        import:
          steps: [queued]
          actor: directPerson
          requiredFields: [sections]''',
        ) +
        'evidenceFields:\n  - {id: sections, kind: orderedSectionList}\n';
    final loaded = await loadPress(yaml: yaml) as ConfiguredWorkflowRunner;
    final dir = Directory.systemTemp.createTempSync('dandori-section-disk-');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    final store = MarkdownStore(dir.path, codec: loaded.codec);
    final clock = () => DateTime.utc(2026, 6, 1, 12, 0, 0);
    Future<Result> runDisk(List<String> args, {String? text}) => loaded.run(
      [...args, '--json'],
      store: store,
      now: clock,
      terminal: Session(),
      readText: (_) async => utf8.encode(text ?? ''),
    );

    final eRes = await runDisk([
      'create',
      '--kind',
      'edition',
      '--summary',
      'Copy',
      '--person',
      owner,
      '--agent',
      author,
      '--text-file',
      '-',
    ], text: '# Copy\n\n## Desk\n\nCITY\n');
    expect(eRes.code, 0);
    final editionId =
        ((jsonDecode(eRes.out) as Fields)['data'] as Fields)['id'] as String;

    final aRes = await runDisk([
      'create',
      '--kind',
      'article',
      '--summary',
      'Copy',
      '--person',
      owner,
      '--agent',
      author,
      '--parent',
      editionId,
      '--assignee',
      owner,
      '--text-file',
      '-',
    ], text: '# Copy\n\n## Desk\n\nCITY\n');
    expect(aRes.code, 0);
    final articleId =
        ((jsonDecode(aRes.out) as Fields)['data'] as Fields)['id'] as String;
    final articleRev =
        ((jsonDecode(aRes.out) as Fields)['data'] as Fields)['revision']
            as String;

    // Corrupt the article's Desk section directly on disk.
    final articleFile = dir
        .listSync(recursive: true)
        .whereType<File>()
        .singleWhere((f) => f.path.contains(articleId.substring(2, 10)));
    final raw = articleFile.readAsStringSync();
    articleFile.writeAsStringSync(raw.replaceFirst('\nCITY\n', '\narts\n'));

    final expectedDiag = allOf(
      containsPair('rule', 'desk.code'),
      containsPair('location', articleId),
      containsPair('field', 'Desk'),
      containsPair('reason', isNotEmpty),
      containsPair('repair', isNotEmpty),
    );

    final commands = <(String, List<String>, String?)>[
      ('check', ['check'], null),
      ('import', ['import', articleId, '--person', owner], null),
      ('show', ['show', articleId], null),
      ('list', ['list'], null),
      ('next', ['next', '--person', owner], null),
      ('prime', ['prime', '--person', owner], null),
      (
        'replace',
        [
          'replace',
          articleId,
          '--section',
          'Desk',
          '--text-file',
          '-',
          '--person',
          owner,
          '--agent',
          author,
          '--revision',
          articleRev,
        ],
        'ARTS',
      ),
      (
        'take',
        [
          'take',
          articleId,
          '--person',
          owner,
          '--agent',
          author,
          '--revision',
          articleRev,
        ],
        null,
      ),
    ];
    for (final (label, argv, text) in commands) {
      final res = await runDisk(argv, text: text);
      expect(res.code, 1, reason: label);
      final errs = (jsonDecode(res.out) as Fields)['errors'] as List;
      expect(errs, contains(expectedDiag), reason: label);
    }

    // Invalid prefix syntax must stay exit 2 (discovery.prefix_syntax).
    final badSyntax = await runDisk(['show', 'a']);
    expect(badSyntax.code, 2);
    expect(
      (jsonDecode(badSyntax.out) as Fields)['errors'],
      contains(containsPair('rule', 'discovery.prefix_syntax')),
    );

    // Valid prefixes (with marker, 8-hex bare, and 32-hex bare) matching the
    // damaged record surface its diagnostic.
    for (final idForm in [
      articleId.substring(0, 10),
      articleId.substring(2, 10),
      articleId.substring(2),
    ]) {
      final hitDamaged = await runDisk(['show', idForm]);
      expect(hitDamaged.code, 1, reason: idForm);
      expect(
        (jsonDecode(hitDamaged.out) as Fields)['errors'],
        contains(expectedDiag),
        reason: idForm,
      );
    }

    // Valid prefix matching nothing stays discovery.not_found.
    final missPrefix = await runDisk(['show', 'a-00000000']);
    expect(missPrefix.code, 1);
    expect(
      (jsonDecode(missPrefix.out) as Fields)['errors'],
      contains(containsPair('rule', 'discovery.not_found')),
    );
  });

  test('replace surfaces section validator diagnostic and unregistered shape ID fails', () async {
    final s = Project(await loadPress());
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    final beforeRev = s.store.get(a)!.revision;

    final rep = await s.write(
      'replace',
      a,
      agent: author,
      args: ['--section', 'Desk'],
      text: 'city',
      code: 1,
    );
    final repErrs = (jsonDecode(rep.out) as Fields)['errors'] as List;
    expect(
      repErrs,
      contains(
        allOf(
          containsPair('rule', 'desk.code'),
          containsPair('location', a),
          containsPair('field', 'Desk'),
          containsPair('reason', isNotEmpty),
          containsPair('repair', isNotEmpty),
        ),
      ),
    );
    expect(s.store.get(a)!.revision, beforeRev);

    // Unregistered shape ID in validateSectionBody must fail with modules.unknown_shape.
    final coreCodec = CoreMarkdownCodec(workflow: defaultWorkflow);
    expect(
      () => validateSectionBody(
        const SectionSpec('Desk', SectionShape.prose, shapeId: 'unregistered'),
        'CITY',
        coreCodec,
        location: a,
      ),
      throwsA(
        isA<SectionDiagnosticException>().having(
          (ex) => ex.diagnostic.rule,
          'rule',
          'modules.unknown_shape',
        ),
      ),
    );
  });

  test('extendWithHandlers preserves lockedRecordChecks so digests.blocking_questions still fires', () async {
    final loaded = await loadWorkflow(
      handlers: [
        (
          name: 'noopHandler',
          kind: 'action',
          params: const {},
          outputs: const {},
          invoke: (_, _) => const {},
        ),
      ],
    ) as ConfiguredWorkflowRunner;
    expect(loaded.registry.lockedRecordChecks, isNotEmpty);

    // Verify a locked plan with a blocking open question still fails with
    // digests.blocking_questions through the handler-extended registry.
    final s = Project(loaded, [proposal()]);
    await resubmit(s);
    await verdict(s);
    final locked = s.item(planId);
    final corrupted = change(
      locked,
      text: {'Open questions': '- [blocking] Unresolved issue'},
    );
    final res = replayRecordHistory(
      corrupted,
      loaded.codec,
      planOwner: owner,
      registry: loaded.registry,
    );
    expect(
      res.diagnostics.map((d) => d.rule),
      contains('digests.blocking_questions'),
    );
  });

  test('cycle target-step check, review-step cycle check, and roundLimit-without-cycle are enforced', () async {
    // 1. reviewCycleSubmit targeting a step with no cycle fails with cycles.missing_step_cycle.
    final missingTargetCycle =
        '${chapter.replaceFirst('    command: submit', '    command: submit\n    guards: [{id: cs, name: reviewCycleSubmit}]')}modules: [cycles]\n';
    await expectLater(
      loadWorkflow(project: source(missingTargetCycle)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'reviewCycleSubmit target step missing cycle',
          allOf(
            contains('cycles.missing_step_cycle'),
            contains('Module "cycles" owns this field.'),
          ),
        ),
      ),
    );

    // 2. A review step with attached reviewer + release + selection but no cycle
    // (and no reviewVerdict/reviewCycleVerdict guard) fails via validateReviewStepCycles
    // with file and line preserved.
    const skillBody =
        '---\nname: rev-skill\ndescription: Review.\n---\nReview.\n';
    final skillBytes = utf8.encode(skillBody);
    final skillSha = sha256.convert(skillBytes).toString();
    final missingReviewStepCycle =
        '${chapter.replaceFirst('status: checking}', 'status: checking, selection: default, release: writing}')}'
        'modules: [cycles, default]\n'
        'skills:\n'
        '  - {id: rev-skill, version: "1.0.0", directory: skills/rev-skill, sha256: $skillSha}\n'
        'reviewers:\n'
        '  - id: rev\n'
        '    skill: rev-skill\n'
        '    attachments: [{id: a1, step: checking, when: always}]\n';
    await expectLater(
      loadWorkflow(
        project: source(missingReviewStepCycle),
        resources: [(name: 'skills/rev-skill/SKILL.md', bytes: skillBytes)],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'validateReviewStepCycles',
          allOf(
            contains('fiction.yaml:'),
            contains('cycles.missing_step_cycle'),
            contains('checking'),
            contains('Module "cycles" owns this field.'),
          ),
        ),
      ),
    );

    // 3. A step roundLimit override without a cycle binding is rejected.
    final roundLimitWithoutCycle =
        '${chapter.replaceFirst('status: checking}', 'status: checking, roundLimit: 2}')}modules: [cycles]\n';
    await expectLater(
      loadWorkflow(project: source(roundLimitWithoutCycle)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'roundLimit without cycle',
          contains('cycles.round_limit_without_cycle'),
        ),
      ),
    );
  });

  test('scalar ModuleFragment enforces patchability, type checks, and mutual exclusion', () async {
    // 1. Declaring scalar alongside fields or entryFields is refused at load.
    for (final badFrag in [
      ModuleFragment(
        scope: ModuleScope.step,
        key: 'weight',
        scalar: const ModuleField(type: int),
        fields: const {'a': ModuleField(type: int)},
        decode: (n) => n.value,
      ),
      ModuleFragment(
        scope: ModuleScope.workflow,
        key: 'weights',
        scalar: const ModuleField(type: int),
        entryFields: const {'a': ModuleField(type: int)},
        decode: (n) => n.value,
      ),
    ]) {
      final mod = WorkflowModule(id: 'bad-scalar', fragments: [badFrag]);
      await expectLater(
        loadWorkflow(
          project: source('${chapter}modules: [bad-scalar]\n'),
          modules: [mod],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'dual scalar',
            contains('modules.invalid_fragment'),
          ),
        ),
      );
    }

    // 2. Wrong YAML type on a scalar fragment fails at compile time.
    final scalarMod = WorkflowModule(
      id: 'scalar-mod',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.step,
          key: 'weight',
          scalar: const ModuleField(type: int, patchable: true),
          decode: (n) => n.value as int,
        ),
        ModuleFragment(
          scope: ModuleScope.step,
          key: 'fixedTag',
          scalar: const ModuleField(type: String, patchable: false),
          decode: (n) => n.value as String,
        ),
      ],
    );
    final badCompileYaml =
        '${chapter.replaceFirst('status: draft}', 'status: draft, weight: nope}')}modules: [scalar-mod]\n';
    await expectLater(
      loadWorkflow(project: source(badCompileYaml), modules: [scalarMod]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'scalar compile type mismatch',
          allOf(contains('modules.type'), contains('weight')),
        ),
      ),
    );

    // 3. Patch refusals on scalar fragments: non-patchable, wrong type, non-scalar value.
    final baseYaml =
        '${chapter.replaceFirst('status: draft}', 'status: draft, weight: 2, fixedTag: a}')}modules: [scalar-mod]\n';
    await expectLater(
      loadWorkflow(
        project: source(baseYaml),
        modules: [scalarMod],
        patches: [
          layer('  - {op: set, path: "steps[id=writing].fixedTag", value: b}'),
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'non-patchable scalar',
          allOf(contains('modules.immutable'), contains('fixedTag')),
        ),
      ),
    );
    await expectLater(
      loadWorkflow(
        project: source(baseYaml),
        modules: [scalarMod],
        patches: [
          layer('  - {op: set, path: "steps[id=writing].weight", value: two}'),
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'scalar patch type mismatch',
          allOf(contains('modules.type'), contains('weight')),
        ),
      ),
    );
    await expectLater(
      loadWorkflow(
        project: source(baseYaml),
        modules: [scalarMod],
        patches: [
          layer(
            '  - {op: set, path: "steps[id=writing].weight", value: {a: 1}}',
          ),
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'non-scalar value on scalar fragment',
          contains('requires a scalar value'),
        ),
      ),
    );
  });

  test('shipped default module registers packet reviewer options, reviewers and verdictRole in extension slots', () async {
    final loaded = (await loadWorkflow()) as ConfiguredWorkflowRunner;
    final registry = loaded.registry;
    expect(registry.readStep('reviewPacket')?.choiceOption, 'reviewer');
    expect(registry.readStep('codeReviewPacket')?.choiceOption, 'reviewer');
    expect(registry.readStep('codeReviewPacket')?.choiceLabel, 'reviewers');
    expect(registry.readStep('codeReviewPacket')?.choicePlaceholder, '<role>');

    final rawReviewers = loaded.codec.workflow.extension(
      'default',
      'reviewers',
    );
    expect(rawReviewers, isA<List>());
    expect((rawReviewers as List), isNotEmpty);

    final planKind = loaded.codec.workflow.resolveKind('plan', 2)!;
    final passTransition = planKind.effectiveTransitions.firstWhere(
      (t) => t.action == 'pass',
    );
    expect(
      loaded.codec.workflow.extension(
        'default',
        'verdictRole',
        path: 'transitions[id=${passTransition.id}]',
      ),
      'pass',
    );
    final requestTransition = planKind.effectiveTransitions.firstWhere(
      (t) => t.action == 'request',
    );
    expect(
      loaded.codec.workflow.extension(
        'default',
        'verdictRole',
        path: 'transitions[id=${requestTransition.id}]',
      ),
      'request',
    );
  });

  test('core-only workflow selection excludes shipped review, proposal, code-review and test-lock handlers', () async {
    final coreOnlyYaml = '${chapter}modules: []\n';
    final loaded = (await loadWorkflow(
      project: source(coreOnlyYaml),
    )) as ConfiguredWorkflowRunner;
    final registry = loaded.registry;
    for (final name in const ['reviewPacket', 'codeReviewPacket']) {
      expect(registry.readStep(name), isNull, reason: name);
    }
    for (final name in const [
      'reviewVerdict',
      'reviewAdvice',
      'distinctReviewer',
      'noBlockingQuestions',
      'reviewCycleSubmit',
      'reviewCycleVerdict',
      'proposalPolicy',
      'belowAcceptanceMinimum',
      'proposalAcceptancePolicy',
      'codeReviewSubmit',
      'codeReviewVerdict',
      'codeReviewFinish',
      'testLockManifest',
      'testLocked',
    ]) {
      expect(() => registry.lookup(name), throwsFormatException, reason: name);
    }
  });

  test('Dart-built workflow refuses duplicate verdictRole through shipped validator', () async {
    // Mirrors test/review_renamed_field_test.dart with both checking
    // transitions set to VerdictRole.pass.
    const dupDartWorkflow = Workflow(
      formatVersion: 2,
      summaryMaxScalarLength: 240,
      summaryFieldName: 'summary',
      fieldOrder: [
        'format',
        'id',
        'kind',
        'status',
        'summary',
        'owner',
        'parent',
        'depends',
        'design',
        'history',
        'locks',
      ],
      cliChannel: 'cli',
      bootstrapChannel: 'bootstrap',
      createAction: 'open',
      editAction: 'patch',
      editSectionField: 'target',
      importAction: 'sync',
      lockExtraFields: ['title', 'summary', 'identity'],
      identityLockFields: ['format', 'id', 'kind', 'owner'],
      readCommands: {'inspect': 'reviewPacket'},
      evidenceFields: {
        'target': EvidenceFieldSpec(kind: EvidenceKind.editSectionTarget),
        'note': EvidenceFieldSpec(
          kind: EvidenceKind.nonblankText,
          cliOption: 'note',
          placeholder: 'NOTE',
        ),
        'verdict': EvidenceFieldSpec(
          kind: EvidenceKind.nonblankText,
          cliOption: 'verdict',
          placeholder: 'VERDICT',
        ),
        'audit_payload': EvidenceFieldSpec(
          kind: EvidenceKind.structuredJson,
          cliOption: 'text-file',
          placeholder: 'FILE',
        ),
        'digests': EvidenceFieldSpec(kind: EvidenceKind.locksMap),
        'approved_at': EvidenceFieldSpec(kind: EvidenceKind.passPosition),
        'trust': EvidenceFieldSpec(
          kind: EvidenceKind.constantString,
          constantValue: 'local',
        ),
      },
      kinds: {
        'proposal': KindSpec(
          name: 'proposal',
          prefix: 'r',
          isRoot: true,
          allowedChildren: {},
          directoryName: null,
          initialStatus: 'draft',
          bootstrapInitialStatuses: {'draft'},
          liveStatuses: {'draft', 'checking', 'verified', 'live'},
          closedStatuses: {'closed', 'void'},
          doneStatus: 'closed',
          droppedStatus: 'void',
          canHaveChildrenIn: {'live'},
          hasOwner: true,
          sections: [
            SectionSpec('Goal', SectionShape.prose),
            SectionSpec('Scratch', SectionShape.prose),
            SectionSpec('Log', SectionShape.prose),
          ],
          lockedSections: {'Goal'},
          readStepStatuses: {
            'reviewPacket': {'checking'},
          },
          editRules: [
            EditRule(
              statuses: {'draft'},
              actor: ActorRole.author,
              allowAnySection: true,
            ),
          ],
          transitions: {
            'propose': TransitionSpec(
              action: 'propose',
              from: {'draft'},
              to: 'checking',
              recordsAuthorship: true,
              actor: ActorRole.author,
              checks: ['structuralValid'],
            ),
            'return': TransitionSpec(
              action: 'return',
              from: {'checking'},
              to: 'draft',
              actor: ActorRole.reviewer,
              requiredFields: {'note', 'audit_payload'},
              verdictRole: VerdictRole.pass,
              writesSections: {'Scratch', 'Log'},
              adviceSection: 'Log',
              checks: ['distinctReviewer', 'reviewVerdict'],
            ),
            'approve': TransitionSpec(
              action: 'approve',
              from: {'checking'},
              to: 'verified',
              actor: ActorRole.reviewer,
              requiredFields: {'verdict', 'digests', 'audit_payload'},
              lockEffect: LockEffect.computeAndSet,
              verdictRole: VerdictRole.pass,
              writesSections: {'Scratch', 'Log'},
              adviceSection: 'Log',
              checks: ['distinctReviewer', 'reviewVerdict'],
            ),
          },
        ),
      },
    );

    final engine = DandoriEngine(
      codec: CoreMarkdownCodec(
        workflow: dupDartWorkflow,
        sectionValidators: defaultCheckRegistry.sectionValidators,
      ),
      registry: defaultCheckRegistry,
    );
    final result = await engine.run(
      ['check', '--json'],
      store: Memory(const []),
      now: () => DateTime.utc(2026, 4, 1),
      terminal: Session(const []),
      readText: (_) async => const [],
    );
    expect(result.code, 1);
    expect(result.out, contains('review.duplicate_verdict_role'));
  });

  test('verdictRole is patchable via set and still validates unknown and duplicate values', () async {
    // Valid swap of existing verdictRoles on plan-v2 transitions succeeds.
    final swapped = (await loadWorkflow(
      patches: [
        layer(
          '  - {op: set, path: "transitions[id=plan-v2-pass].verdictRole", value: request}\n'
          '  - {op: set, path: "transitions[id=plan-v2-request].verdictRole", value: pass}',
        ),
      ],
    )) as ConfiguredWorkflowRunner;
    expect(
      swapped.codec.workflow.extension(
        'default',
        'verdictRole',
        path: 'transitions[id=plan-v2-pass]',
      ),
      'request',
    );
    expect(
      swapped.codec.workflow.extension(
        'default',
        'verdictRole',
        path: 'transitions[id=plan-v2-request]',
      ),
      'pass',
    );

    // Patching to an unknown verdictRole refuses with review.invalid_verdict_role.
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "transitions[id=plan-v2-pass].verdictRole", value: bogus}',
          ),
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unknown verdictRole',
          contains('review.invalid_verdict_role'),
        ),
      ),
    );

    // Patching to a duplicate verdictRole refuses with review.duplicate_verdict_role
    // and preserves file/line location.
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "transitions[id=plan-v2-pass].verdictRole", value: request}',
          ),
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'duplicate verdictRole',
          allOf(
            contains('review.duplicate_verdict_role'),
            matches(RegExp(r'default\.yaml:\d+:')),
          ),
        ),
      ),
    );
  });

  test('shipped review_config refuses unknown verdictRole, duplicate reviewer ID, unattached choice, duplicate verdictRole and unknown skill with source locations', () async {
    // 1. Unknown verdictRole on YAML compile.
    final badRoleYaml = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst('verdictRole: pass', 'verdictRole: bogus');
    await expectLater(
      loadWorkflow(project: source(badRoleYaml, 'custom.yaml')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unknown verdictRole',
          allOf(
            contains('review.invalid_verdict_role'),
            contains('custom.yaml'),
          ),
        ),
      ),
    );

    // 2. Duplicate reviewer ID in YAML (exercises review_config decoder directly).
    final dupReviewerYaml = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst('  - id: simplicity\n', '  - id: security\n');
    await expectLater(
      loadWorkflow(project: source(dupReviewerYaml, 'custom.yaml')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'duplicate reviewer ID',
          allOf(contains('review.duplicate_reviewer'), contains('custom.yaml')),
        ),
      ),
    );

    // 3. Unattached choice on a review step (with file/line).
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - op: append\n'
            '    path: reviewers\n'
            '    value:\n'
            '      id: unattached-rev\n'
            '      skill: dandori-security\n'
            '      attachments:\n'
            '        - {id: other-step, step: change-v1-code-review, when: always}\n'
            '  - {op: append, path: "steps[id=story-review].choices", value: {id: unattached-rev}}',
          ),
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unattached choice',
          allOf(
            contains('review.unattached_choice'),
            contains('unattached-rev'),
            matches(RegExp(r'default\.yaml:\d+:')),
          ),
        ),
      ),
    );

    // 4. Unknown skill on reviewer preserves file/line location.
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - op: set\n'
            '    path: "reviewers[id=security].skill"\n'
            '    value: missing-skill',
          ),
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unknown reviewer skill',
          allOf(
            contains('review.unknown_skill'),
            contains('missing-skill'),
            matches(RegExp(r'default\.yaml:\d+:')),
          ),
        ),
      ),
    );
  });

  test('plan verdict live and offline replay match across submit, request, revise, resubmit, pass, advice, changed evidence and merged cap', () async {
    final runner = (await loadWorkflow()) as ConfiguredWorkflowRunner;
    final s = Project(runner, [planning.proposal()]);

    void verifyReplayParity(
      Project proj,
      ConfiguredWorkflowRunner activeRunner, {
      required String expectedStatus,
      required int expectedEventCount,
      required Set<String> expectedLastEventKeys,
      required int expectedCurrentStatusPosition,
      required int expectedVerdicts,
      required int expectedRounds,
      required int? expectedPinnedLimit,
      int? expectedPassPosition,
      Map<String, String> expectedDispositions = const {},
      bool expectPassLocks = false,
    }) {
      final item = proj.item(planning.planId);
      final raw = activeRunner.codec.encode(item);
      final decoded = activeRunner.codec.decode(raw);
      // Hashes: encoded bytes SHA-256 matches decoded revision and round-trips identically.
      expect(decoded.revision, activeRunner.codec.sha256Hex(raw));
      expect(activeRunner.codec.encode(decoded.item), raw);

      // Exact event keys and event count.
      final events = (item.fields['history'] as List)
          .cast<Map<String, Object?>>();
      expect(events, hasLength(expectedEventCount));
      expect(events.last.keys.toSet(), equals(expectedLastEventKeys));
      expect(decoded.item.fields['history'], equals(item.fields['history']));

      final replay = replayRecordHistory(
        decoded.item,
        activeRunner.codec,
        planOwner: planning.owner,
        registry: activeRunner.registry,
      );
      expect(replay.diagnostics, isEmpty);
      expect(replay.status, expectedStatus);
      expect(replay.status, item.fields['status']);

      // Positions.
      expect(replay.currentStatusPosition, expectedCurrentStatusPosition);
      expect(replay.latestPassPosition, expectedPassPosition);

      // Lock effects and lock hashes.
      expect(replay.activeLocks, equals(item.fields['locks']));
      if (expectPassLocks) {
        expect(item.fields['locks'], isA<Map>());
        expect(replay.latestPassLocks, equals(item.fields['locks']));
        expect(replay.latestPassLocks, isNotNull);
        expect(
          (replay.latestPassLocks as Map).values,
          everyElement(matches(RegExp(r'^[0-9a-f]{64}$'))),
        );
      } else {
        expect(item.fields['locks'], isNull);
        expect(replay.latestPassLocks, isNull);
      }

      // Pins (cycle budget pinned on first submit and verdict count).
      final cycleState =
          replay.state[reviewCycleStateKey] as ReviewCycleReplayState?;
      expect(cycleState, isNotNull);
      final planEntry = cycleState!.byCycle['plan'];
      expect(planEntry, isNotNull);
      expect(planEntry!.pinnedRoundLimit, expectedPinnedLimit);
      expect(planEntry.completedVerdicts, expectedVerdicts);

      // Verdict state (completed rounds, stored snapshot, finding dispositions).
      final reviewState = replay.state[reviewStateKey] as ReviewHistoryState?;
      expect(reviewState?.completedRounds ?? 0, expectedRounds);
      if (expectedRounds > 0) {
        expect(reviewState!.lastSnapshot, isNotEmpty);
      }
      expect({
        for (final e in (reviewState?.findingsById ?? const {}).entries)
          e.key: e.value.disposition,
      }, equals(expectedDispositions));
    }

    // 1. Submit (round 1): pins roundLimit = 3.
    await planning.resubmit(s);
    verifyReplayParity(
      s,
      runner,
      expectedStatus: 'review',
      expectedEventCount: 2,
      expectedLastEventKeys: const {
        'at',
        'action',
        'person',
        'agent',
        'channel',
        'to',
        'cyclePolicy',
      },
      expectedCurrentStatusPosition: 2,
      expectedVerdicts: 0,
      expectedRounds: 0,
      expectedPinnedLimit: 3,
    );

    // 2. Self-review refuses without writing or spending a round.
    final revBeforeRefusal = s.revision(planning.planId);
    planning.refused(
      await planning.verdict(s, agent: planning.author, code: 1),
      'evidence.self_review',
    );
    expect(s.revision(planning.planId), revBeforeRefusal);

    // 3. Invalid citation (out-of-bounds line) refuses without writing or spending a round.
    planning.refused(
      await planning.verdict(
        s,
        request: true,
        findings: [
          {
            ...planning.finding(),
            'at': {'side': 'new', 'unit': 'What', 'line': 999},
          },
        ],
        code: 1,
      ),
      'review.citation_bounds',
    );
    expect(s.revision(planning.planId), revBeforeRefusal);

    // 4. Request with 2 blocking findings (1.1 to resolve, 1.2 to mark advice).
    await planning.verdict(
      s,
      request: true,
      findings: [
        planning.finding(),
        {
          'severity': 'major',
          'class': 'behavior',
          'likelihood': 'low',
          'trigger': 'Long scope text',
          'effect': 'Consider splitting into two paragraphs.',
          'at': {'side': 'new', 'unit': 'What', 'line': 1},
        },
      ],
    );
    verifyReplayParity(
      s,
      runner,
      expectedStatus: 'draft',
      expectedEventCount: 3,
      expectedLastEventKeys: const {
        'at',
        'action',
        'person',
        'agent',
        'channel',
        'to',
        'reason',
        'report',
      },
      expectedCurrentStatusPosition: 3,
      expectedVerdicts: 1,
      expectedRounds: 1,
      expectedPinnedLimit: 3,
      expectedDispositions: const {'1.1': 'open', '1.2': 'open'},
    );

    // 5. Revise (edit section before resubmit) and verify parity.
    await s.write(
      'replace',
      planning.planId,
      agent: planning.author,
      args: ['--section', 'What'],
      text: 'Keep each parcel receipt sealed.',
    );
    verifyReplayParity(
      s,
      runner,
      expectedStatus: 'draft',
      expectedEventCount: 4,
      expectedLastEventKeys: const {
        'at',
        'action',
        'to',
        'person',
        'agent',
        'channel',
        'section',
      },
      expectedCurrentStatusPosition: 3,
      expectedVerdicts: 1,
      expectedRounds: 1,
      expectedPinnedLimit: 3,
      expectedDispositions: const {'1.1': 'open', '1.2': 'open'},
    );

    // 6. Resubmit (round 2) and verify changed evidence in packet + parity.
    await s.write('submit', planning.planId, agent: planning.author);
    final packet2Run = await s.run(['review', planning.planId, '--json']);
    final packet2 =
        (jsonDecode(packet2Run.out) as Map<String, Object?>)['data']
            as Map<String, Object?>;
    expect(packet2['round'], 2);
    expect(packet2['submit'], 5);
    expect(packet2['diff'], isNotEmpty);
    expect((packet2['findings'] as List), hasLength(2));
    verifyReplayParity(
      s,
      runner,
      expectedStatus: 'review',
      expectedEventCount: 5,
      expectedLastEventKeys: const {
        'at',
        'action',
        'person',
        'agent',
        'channel',
        'to',
      },
      expectedCurrentStatusPosition: 5,
      expectedVerdicts: 1,
      expectedRounds: 1,
      expectedPinnedLimit: 3,
      expectedDispositions: const {'1.1': 'open', '1.2': 'open'},
    );

    // 7. Pass with unresolved blocker refuses without writing or spending a round.
    final revBeforePassRefusal = s.revision(planning.planId);
    planning.refused(
      await planning.verdict(s, code: 1),
      'review.decision_missing',
    );
    expect(s.revision(planning.planId), revBeforePassRefusal);

    // 8. Pass resolving blocker (1.1) and marking 1.2 as advice; verify locks,
    // advice section, approval prompt preview, and replay parity.
    await planning.verdict(
      s,
      decisions: [
        planning.decision('1.1', 'resolved'),
        planning.decision('1.2', 'advice'),
      ],
    );
    verifyReplayParity(
      s,
      runner,
      expectedStatus: 'passed',
      expectedEventCount: 6,
      expectedLastEventKeys: const {
        'at',
        'action',
        'person',
        'agent',
        'channel',
        'to',
        'review',
        'locks',
        'report',
      },
      expectedCurrentStatusPosition: 6,
      expectedPassPosition: 6,
      expectedVerdicts: 2,
      expectedRounds: 2,
      expectedPinnedLimit: 3,
      expectedDispositions: const {'1.1': 'resolved', '1.2': 'advice'},
      expectPassLocks: true,
    );
    final passedItem = s.item(planning.planId);
    expect(passedItem.sections['Notes'], contains('1.2'));
    final acceptPreview = await s.run([
      'accept',
      planning.planId,
      '--person',
      planning.owner,
      '--revision',
      s.revision(planning.planId),
      '--dry-run',
      '--json',
    ]);
    final acceptData =
        (jsonDecode(acceptPreview.out) as Map<String, Object?>)['data']
            as Map<String, Object?>;
    expect(
      (acceptData['advice'] as List).map(
        (e) => (e as Map<String, Object?>)['id'],
      ),
      equals(['1.2']),
    );

    // 9. Fresh per-record replay state: replaying a fresh proposal with the
    // same registry never inherits review state from the passed proposal.
    final freshReplay = replayRecordHistory(
      planning.proposal(),
      runner.codec,
      planOwner: planning.owner,
      registry: runner.registry,
    );
    expect(freshReplay.diagnostics, isEmpty);
    expect(freshReplay.state[reviewStateKey], isNull);
    expect(freshReplay.state[reviewCycleStateKey], isNull);

    // 10. Merged cap: patch reviewCycles.plan.rounds to 2, exhaust 2 verdicts,
    // verify parity at cap and that a 3rd submit refuses without writing.
    final cappedRunner = (await loadWorkflow(
      patches: [
        layer('  - {op: set, path: "reviewCycles.plan.rounds", value: 2}'),
      ],
    )) as ConfiguredWorkflowRunner;
    final capped = Project(cappedRunner, [planning.proposal()]);
    await planning.resubmit(capped);
    verifyReplayParity(
      capped,
      cappedRunner,
      expectedStatus: 'review',
      expectedEventCount: 2,
      expectedLastEventKeys: const {
        'at',
        'action',
        'person',
        'agent',
        'channel',
        'to',
        'cyclePolicy',
      },
      expectedCurrentStatusPosition: 2,
      expectedVerdicts: 0,
      expectedRounds: 0,
      expectedPinnedLimit: 2,
    );
    await planning.verdict(
      capped,
      request: true,
      findings: [planning.finding()],
    );
    await planning.resubmit(capped, {'What': 'Second draft.'});
    await planning.verdict(
      capped,
      request: true,
      decisions: [planning.decision('1.1', 'open')],
    );
    final revAtCap = capped.revision(planning.planId);
    planning.refused(
      await capped.write(
        'submit',
        planning.planId,
        agent: planning.author,
        code: 1,
      ),
      'review.round_limit',
    );
    expect(capped.revision(planning.planId), revAtCap);
    verifyReplayParity(
      capped,
      cappedRunner,
      expectedStatus: 'draft',
      expectedEventCount: 6,
      expectedLastEventKeys: const {
        'at',
        'action',
        'person',
        'agent',
        'channel',
        'to',
        'reason',
        'report',
      },
      expectedCurrentStatusPosition: 6,
      expectedVerdicts: 2,
      expectedRounds: 2,
      expectedPinnedLimit: 2,
      expectedDispositions: const {'1.1': 'open'},
    );
  });

  test('pass replay refuses modified snapshot title with review.snapshot_locks_mismatch', () async {
    final runner = (await loadWorkflow()) as ConfiguredWorkflowRunner;
    final s = Project(runner, [planning.proposal()]);
    await planning.resubmit(s);
    await planning.verdict(s);

    final passed = s.item(planning.planId);
    final encoded = runner.codec.encode(passed);
    final decoded = runner.codec.decode(encoded).item;
    final events = (decoded.fields['history'] as List)
        .cast<Map<String, Object?>>();
    final passEvent = events.last;
    final report = passEvent['report'] as Map<String, Object?>;
    final snapshot = (report['snapshot'] as List).cast<Map<String, Object?>>();
    final titleEntry = snapshot.firstWhere((e) => e['name'] == 'title');
    titleEntry['text'] = 'Tampered title';

    final replay = replayRecordHistory(
      decoded,
      runner.codec,
      planOwner: planning.owner,
      registry: runner.registry,
    );
    expect(
      replay.diagnostics.map((d) => d.rule).toList(),
      equals(['review.snapshot_locks_mismatch']),
    );
  });

  test('compare_workflow_replay refuses empty store, duplicate ID, workflow.yaml, count mismatch, and unmapped keys with non-zero exits', () async {
    final tmp = await Directory.systemTemp.createTemp('dandori-compare-unit-');
    addTearDown(() async {
      if (tmp.existsSync()) {
        await tmp.delete(recursive: true);
      }
    });

    // 1. Empty store root refuses via inventoryFrozenStore and CLI exit code 1.
    final emptyDir = await Directory('${tmp.path}/empty').create();
    await Directory('${emptyDir.path}/plans').create();
    expect(
      () => inventoryFrozenStore(emptyDir),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'empty store',
          contains('zero records'),
        ),
      ),
    );
    final emptyCli = await Process.run(Platform.resolvedExecutable, [
      'run',
      'tool/compare_workflow_replay.dart',
      'HEAD',
      'HEAD',
      emptyDir.path,
    ], workingDirectory: Directory.current.path);
    expect(emptyCli.exitCode, 1);
    expect(emptyCli.stderr as String, contains('zero records'));

    // 2. Duplicate ID across two synthetic records names ID and both paths.
    final dupDir = await Directory('${tmp.path}/dup/plans/p-a')
        .create(recursive: true);
    const syntheticRecord = '''---
format: 1
id: p-11111111111111111111111111111111
kind: plan
status: draft
summary: Synthetic test record
owner: alex
history:
  - {action: create, to: draft, person: alex, channel: cli, at: "2026-01-01T00:00:00Z"}
---
# Synthetic
''';
    await File('${dupDir.path}/first.md').writeAsString(syntheticRecord);
    await File('${dupDir.path}/second.md').writeAsString(syntheticRecord);
    expect(
      () => inventoryFrozenStore(Directory('${tmp.path}/dup')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'duplicate ID',
          allOf(
            contains('p-11111111111111111111111111111111'),
            contains('first.md'),
            contains('second.md'),
          ),
        ),
      ),
    );
    final dupCli = await Process.run(Platform.resolvedExecutable, [
      'run',
      'tool/compare_workflow_replay.dart',
      'HEAD',
      'HEAD',
      '${tmp.path}/dup',
    ], workingDirectory: Directory.current.path);
    expect(dupCli.exitCode, 1);
    expect(
      dupCli.stderr as String,
      allOf(
        contains('p-11111111111111111111111111111111'),
        contains('first.md'),
        contains('second.md'),
      ),
    );

    // 3. Non-store-root path (e.g. passing .../plans) is refused, and a
    // store root containing custom workflow.yaml is refused.
    expect(
      () => inventoryFrozenStore(Directory('${tmp.path}/dup/plans')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'non-store-root',
          contains('not a store root'),
        ),
      ),
    );
    final customWfDir = await Directory('${tmp.path}/custom_wf').create();
    await Directory('${customWfDir.path}/plans').create();
    await File('${customWfDir.path}/workflow.yaml').writeAsString('id: x\n');
    expect(
      () => inventoryFrozenStore(customWfDir),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'custom workflow',
          contains('workflow.yaml'),
        ),
      ),
    );

    // 4. Independent record and prefix count mismatches refuse.
    expect(
      () => verifyInventoryCounts(
        expectedRecords: 2,
        expectedPrefixes: 3,
        baselineInv: const [
          {'id': 'a'},
        ],
        candidateInv: const [
          {'id': 'a'},
          {'id': 'b'},
        ],
        baselineRows: const [
          {'id': 'a', 'position': 1},
          {'id': 'a', 'position': 2},
          {'id': 'b', 'position': 1},
        ],
        candidateRows: const [
          {'id': 'a', 'position': 1},
          {'id': 'a', 'position': 2},
          {'id': 'b', 'position': 1},
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'record count mismatch',
          contains('Record count mismatch'),
        ),
      ),
    );
    expect(
      () => verifyInventoryCounts(
        expectedRecords: 1,
        expectedPrefixes: 2,
        baselineInv: const [
          {'id': 'a'},
        ],
        candidateInv: const [
          {'id': 'a'},
        ],
        baselineRows: const [
          {'id': 'a', 'position': 1},
        ],
        candidateRows: const [
          {'id': 'a', 'position': 1},
          {'id': 'a', 'position': 2},
        ],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'prefix count mismatch',
          contains('Prefix count mismatch'),
        ),
      ),
    );

    // 5. Unmapped state key refuses and runReplayComparison returns 0 / 1.
    final okRow = <Map<String, Object?>>[
      {
        'id': 'p-11111111111111111111111111111111',
        'position': 1,
        'status': 'draft',
        'state': <String, Object?>{},
      },
    ];
    final diffRow = <Map<String, Object?>>[
      {
        'id': 'p-11111111111111111111111111111111',
        'position': 1,
        'status': 'review',
        'state': <String, Object?>{},
      },
    ];
    final unmappedRow = <Map<String, Object?>>[
      {
        'id': 'p-11111111111111111111111111111111',
        'position': 1,
        'status': 'draft',
        'state': <String, Object?>{'mystery': 1},
      },
    ];
    expect(
      await runReplayComparison(okRow, okRow, defaultReplayStateMapping),
      0,
    );
    expect(
      await runReplayComparison(okRow, diffRow, defaultReplayStateMapping),
      1,
    );
    expect(
      () => compareReplayPrefixes(
        unmappedRow,
        unmappedRow,
        defaultReplayStateMapping,
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unmapped key',
          allOf(
            contains('mystery'),
            contains('p-11111111111111111111111111111111'),
            contains('1'),
          ),
        ),
      ),
    );

    // 6. evaluateReplayComparison enforces inventory counts AND drives exitCode (0 vs 1).
    const invSummary = (
      files: [
        {
          'id': 'p-11111111111111111111111111111111',
          'path': 'plans/p/p.md',
          'sha256': 'aaa',
        },
      ],
      recordCount: 1,
      expectedPrefixes: 1,
      digest: 'digest123',
    );
    Map<String, Object?> probeOut(List<Map<String, Object?>> rows) => {
      'policySources': [
        {'name': 'default.yaml', 'sha256': 'p1'},
      ],
      'inventory': [
        {
          'id': 'p-11111111111111111111111111111111',
          'path': 'plans/p/p.md',
          'blobSha256': 'aaa',
        },
      ],
      'rows': rows,
    };
    final evalMatch = evaluateReplayComparison(
      baselineSha: 'base',
      candidateSha: 'cand',
      frozenStorePath: '/store',
      inventory: invSummary,
      baselineResult: probeOut(okRow),
      candidateResult: probeOut(okRow),
    );
    expect(evalMatch.exitCode, 0);
    expect(evalMatch.differences, isEmpty);

    final evalDiff = evaluateReplayComparison(
      baselineSha: 'base',
      candidateSha: 'cand',
      frozenStorePath: '/store',
      inventory: invSummary,
      baselineResult: probeOut(okRow),
      candidateResult: probeOut(diffRow),
    );
    expect(evalDiff.exitCode, 1);
    expect(evalDiff.differences, isNotEmpty);

    expect(
      () => evaluateReplayComparison(
        baselineSha: 'base',
        candidateSha: 'cand',
        frozenStorePath: '/store',
        inventory: (
          files: invSummary.files,
          recordCount: 1,
          expectedPrefixes: 2,
          digest: invSummary.digest,
        ),
        baselineResult: probeOut(okRow),
        candidateResult: probeOut(okRow),
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'evaluateReplayComparison count check',
          contains('Prefix count mismatch'),
        ),
      ),
    );
  });

  test('reviewers: null is refused at workflow load', () async {
    final nullReviewersYaml = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst(
          RegExp(r'^reviewers:\r?\n(?:  .*\r?\n)+', multiLine: true),
          'reviewers: null\n',
        );
    await expectLater(
      loadWorkflow(project: source(nullReviewersYaml, 'null_reviewers.yaml')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'null reviewers',
          allOf(
            contains('modules.type'),
            contains('reviewers'),
            contains('null_reviewers.yaml'),
          ),
        ),
      ),
    );
  });

  test('replay refuses one verdict beyond pinned roundLimit with review.round_limit', () async {
    // Use a minimal cycles-only workflow with a self-loop verdict transition so
    // replay reaches replayReviewCycleVerdict with completedVerdicts > pinnedRoundLimit
    // without replayReviewCycleSubmit refusing first.
    final custom =
        '${chapter.replaceFirst('id: publishing\n', 'id: publishing\nevidenceFields:\n  - {id: cyclePolicy, kind: structuredJson}\n').replaceFirst('status: checking}', 'status: checking, cycle: copy}').replaceFirst('  - id: submit-chapter\n    command: submit\n    actor: author\n', '  - id: submit-chapter\n    command: submit\n    actor: author\n    optionalFields: [cyclePolicy]\n    guards:\n      - {id: cycle-submit, name: reviewCycleSubmit}\n').replaceFirst('  - id: return-chapter\n', '  - id: verdict-chapter\n    command: verdict\n    actor: author\n    guards:\n      - {id: cycle-verdict, name: reviewCycleVerdict}\n    edges:\n      - {id: stay, from: checking, to: checking, loop: revisions}\n  - id: return-chapter\n')}modules: [cycles]\nreviewCycles:\n  copy: {rounds: 1, legacyRounds: 1}\n';
    final runner =
        (await compileBook(yaml: custom)) as ConfiguredWorkflowRunner;
    final b = Book(runner);
    await b.run(createChapter());
    await b.move('submit', agent: planning.author);
    await b.move('verdict', agent: planning.author);

    final encoded = runner.codec.encode(b.item);
    final decoded = runner.codec.decode(encoded).item;
    final events = (decoded.fields['history'] as List)
        .cast<Map<String, Object?>>();
    // Append one extra verdict event beyond the pinned roundLimit of 1.
    events.add(Map<String, Object?>.from(events.last));

    final replay = replayRecordHistory(
      decoded,
      runner.codec,
      registry: runner.registry,
    );
    expect(
      replay.diagnostics.map((d) => d.rule),
      contains('review.round_limit'),
    );
  });

  test(
    'replay refuses a stored self-reviewed pass with evidence.self_review',
    () async {
      final runner = (await loadWorkflow()) as ConfiguredWorkflowRunner;
      final s = Project(runner, [planning.proposal()]);
      await planning.resubmit(s);
      await planning.verdict(s);

      final encoded = runner.codec.encode(s.item(planning.planId));
      final decoded = runner.codec.decode(encoded).item;
      final events = (decoded.fields['history'] as List)
          .cast<Map<String, Object?>>();
      // Rewrite the stored pass event's reviewer agent to match the latest author.
      events.last['agent'] = planning.author;

      final replay = replayRecordHistory(
        decoded,
        runner.codec,
        planOwner: planning.owner,
        registry: runner.registry,
      );
      expect(
        replay.diagnostics.map((d) => d.rule),
        contains('evidence.self_review'),
      );
    },
  );

  test('compare_workflow_replay CLI compiles and runs the generated probe on a synthetic store (exit 0 on parity, exit 1 on real diff)', () async {
    final tmp = await Directory.systemTemp.createTemp('dandori-compare-e2e-');
    addTearDown(() async {
      if (tmp.existsSync()) {
        await tmp.delete(recursive: true);
      }
    });

    // Build a synthetic store with one passed plan that carries a resolved
    // blocker and an advice finding (exercising position and adviceReason).
    final runner = (await loadWorkflow()) as ConfiguredWorkflowRunner;
    final s = Project(runner, [planning.proposal()]);
    await planning.resubmit(s);
    await planning.verdict(
      s,
      request: true,
      findings: [
        planning.finding(),
        {
          'severity': 'major',
          'class': 'behavior',
          'likelihood': 'low',
          'trigger': 'Long scope text',
          'effect': 'Consider splitting into two paragraphs.',
          'at': {'side': 'new', 'unit': 'What', 'line': 1},
        },
      ],
    );
    await planning.resubmit(s, {'What': 'Keep each parcel receipt sealed.'});
    await planning.verdict(
      s,
      decisions: [
        planning.decision('1.1', 'resolved'),
        planning.decision('1.2', 'advice'),
      ],
    );
    final encoded = runner.codec.encode(s.item(planning.planId));
    final storeDir = Directory('${tmp.path}/store');
    final planDir = await Directory('${storeDir.path}/plans/${planning.planId}')
        .create(recursive: true);
    await File('${planDir.path}/plan.md').writeAsString(encoded);

    // Export HEAD into an isolated temp Git repo so the test works in
    // shallow CI clones without mutating the workspace.
    final repoDir = await Directory('${tmp.path}/repo').create();
    final archive = await Process.start('git', [
      'archive',
      '--format=tar',
      'HEAD',
    ], workingDirectory: Directory.current.path);
    final extract = await Process.start('tar', [
      '-xf',
      '-',
      '-C',
      repoDir.path,
    ], workingDirectory: Directory.current.path);
    await archive.stdout.pipe(extract.stdin);
    expect(await archive.exitCode, 0);
    expect(await extract.exitCode, 0);

    Future<void> gitInRepo(List<String> args) async {
      final r = await Process.run('git', args, workingDirectory: repoDir.path);
      expect(r.exitCode, 0, reason: '${args.join(' ')}: ${r.stderr}');
    }

    await gitInRepo(['init']);
    await gitInRepo(['config', 'user.name', 'Test']);
    await gitInRepo(['config', 'user.email', 'test@example.com']);
    await gitInRepo(['add', '.']);
    await gitInRepo(['commit', '-m', 'base']);
    final baseSha =
        ((await Process.run('git', [
                  'rev-parse',
                  'HEAD',
                ], workingDirectory: repoDir.path)).stdout
                as String)
            .trim();

    // 1. Exact parity exits 0 with 1 record, 6 prefixes, 0 diffs.
    final parity = await Process.run(Platform.resolvedExecutable, [
      'run',
      'tool/compare_workflow_replay.dart',
      baseSha,
      baseSha,
      storeDir.path,
      '--repo',
      repoDir.path,
      '--json',
    ], workingDirectory: Directory.current.path);
    expect(parity.exitCode, 0, reason: '${parity.stdout}\n${parity.stderr}');
    final parityJson =
        jsonDecode(parity.stdout as String) as Map<String, Object?>;
    expect(parityJson['ok'], isTrue);
    expect(parityJson['records'], 1);
    expect(parityJson['prefixes'], 6);
    expect(parityJson['differences'], isEmpty);

    // 2. Introduce a real replay difference in the candidate snapshot and
    // confirm exit code 1 with the divergent field reported.
    final verdictFile = File(
      '${repoDir.path}/lib/src/modules/default/plan_review_verdict.dart',
    );
    final origVerdict = await verdictFile.readAsString();
    expect(origVerdict, contains('existing.adviceReason = decision.reason;'));
    await verdictFile.writeAsString(
      origVerdict.replaceFirst(
        'existing.adviceReason = decision.reason;',
        "existing.adviceReason = '\${decision.reason} (changed)';",
      ),
    );
    await gitInRepo([
      'add',
      'lib/src/modules/default/plan_review_verdict.dart',
    ]);
    await gitInRepo(['commit', '-m', 'diverge']);
    final candSha =
        ((await Process.run('git', [
                  'rev-parse',
                  'HEAD',
                ], workingDirectory: repoDir.path)).stdout
                as String)
            .trim();

    final divergent = await Process.run(Platform.resolvedExecutable, [
      'run',
      'tool/compare_workflow_replay.dart',
      baseSha,
      candSha,
      storeDir.path,
      '--repo',
      repoDir.path,
      '--json',
    ], workingDirectory: Directory.current.path);
    expect(
      divergent.exitCode,
      1,
      reason: '${divergent.stdout}\n${divergent.stderr}',
    );
    final diffJson =
        jsonDecode(divergent.stdout as String) as Map<String, Object?>;
    expect(diffJson['ok'], isFalse);
    final diffs = (diffJson['differences'] as List)
        .cast<Map<String, Object?>>();
    expect(
      diffs,
      contains(
        allOf(
          containsPair('id', planning.planId),
          containsPair('field', contains('adviceReason')),
        ),
      ),
    );
  });

  test('output slot validation names both conflicting declarations, keeps target namespaces independent, validates field anchors, and isolates runtime projection errors', () async {
    // 1. Duplicate top-level slot names both modules and slot.
    final modA = WorkflowModule(
      id: 'mod-a',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: ['customTag'],
          describe: (_) => (
            topLevel: {'customTag': 'a'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final modB = WorkflowModule(
      id: 'mod-b',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: ['customTag'],
          describe: (_) => (
            topLevel: {'customTag': 'b'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final twoModYaml = newsroom.replaceFirst('[press]', '[mod-a, mod-b]');
    await expectLater(
      loadPress(yaml: twoModYaml, catalog: [modA, modB]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'duplicate top-level slot names both modules',
          allOf(
            contains('modules.duplicate_slot'),
            contains('customTag'),
            contains('mod-a'),
            contains('mod-b'),
          ),
        ),
      ),
    );

    // 2. Duplicate namespaced slot within a module reports extensions.<mod>.<slot>.
    final dupNsMod = WorkflowModule(
      id: 'dup-ns',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          namespaced: ['flag', 'flag'],
          describe: (_) =>
              (topLevel: const <String, Object?>{}, namespaced: {'flag': true}),
        ),
      ],
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('[press]', '[dup-ns]'),
        catalog: [dupNsMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'duplicate namespaced slot',
          allOf(
            contains('modules.duplicate_slot'),
            contains('extensions.dup-ns.flag'),
          ),
        ),
      ),
    );

    // 3. Unknown field anchor on ModuleDescription fails at load without live items.
    final badAnchorMod = WorkflowModule(
      id: 'bad-anchor',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: ['customTag'],
          after: 'nonexistent_core_field',
          describe: (_) => (
            topLevel: {'customTag': 'x'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('[press]', '[bad-anchor]'),
        catalog: [badAnchorMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unknown field anchor',
          allOf(
            contains('modules.unknown_anchor'),
            contains('nonexistent_core_field'),
          ),
        ),
      ),
    );

    // 4. Unsafe primeRule ID fails at load.
    final badRuleMod = WorkflowModule(
      id: 'bad-rule',
      primeRules: [
        ModuleRule(
          id: 'bad\nrule',
          after: 'follow_skill_and_checks',
          text: 'Nope.',
          applies: (_) => true,
        ),
      ],
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('[press]', '[bad-rule]'),
        catalog: [badRuleMod],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'invalid rule ID',
          contains('modules.invalid_rule'),
        ),
      ),
    );

    // 5. Independent target namespaces + anchor ordering when anchor key is
    // absent + tie-breaking in registration order + empty extensions omitted.
    final orderedA = WorkflowModule(
      id: 'ord-a',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: ['alpha'],
          after: 'fields',
          describe: (_) => (
            topLevel: {'alpha': 'first'},
            namespaced: const <String, Object?>{},
          ),
        ),
        ModuleDescription(
          target: ModuleTarget.waiting,
          topLevel: ['alpha'],
          describe: (_) => (
            topLevel: {'alpha': 'waiting-ok'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final orderedB = WorkflowModule(
      id: 'ord-b',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: ['beta'],
          after: 'fields',
          describe: (_) => (
            topLevel: {'beta': 'second'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final orderedYaml = newsroom.replaceFirst(
      '[press]',
      '[press, ord-a, ord-b]',
    );
    final sOrdered = Project(
      await loadPress(
        yaml: orderedYaml,
        catalog: [press(), orderedA, orderedB],
      ),
    );
    final eid = await create(sOrdered, 'CITY');
    final showPayload = data(await sOrdered.run(['show', eid]));
    final keys = showPayload.keys.toList();
    expect(keys.indexOf('alpha'), greaterThan(keys.indexOf('revision')));
    expect(keys.indexOf('beta'), keys.indexOf('alpha') + 1);
    expect(keys.indexOf('beta'), lessThan(keys.indexOf('text')));
    // ord-a and ord-b had empty namespaced maps, so only press appears in extensions.
    expect((showPayload['extensions'] as Map).keys, equals(['press']));

    // 6. Undeclared runtime slot and non-JSON runtime value fail cleanly with data: null.
    final undeclaredMod = WorkflowModule(
      id: 'undecl',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: ['declaredOnly'],
          describe: (_) => (
            topLevel: {'sneaky': 'x'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final sUndecl = Project(
      await loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, undecl]'),
        catalog: [press(), undeclaredMod],
      ),
    );
    final uId = await create(sUndecl, 'CITY');
    final uResp =
        jsonDecode((await sUndecl.run(['show', uId], code: 1)).out) as Fields;
    expect(uResp['data'], isNull);
    expect(
      (uResp['errors'] as List).map((e) => (e as Map)['rule']),
      contains('modules.undeclared_slot'),
    );

    final nanMod = WorkflowModule(
      id: 'nan-mod',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: ['badNum'],
          describe: (_) => (
            topLevel: {'badNum': double.nan},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final sNan = Project(
      await loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, nan-mod]'),
        catalog: [press(), nanMod],
      ),
    );
    final nId = await create(sNan, 'CITY');
    final nResp =
        jsonDecode((await sNan.run(['show', nId], code: 1)).out) as Fields;
    expect(nResp['data'], isNull);
    expect(
      (nResp['errors'] as List).map((e) => (e as Map)['rule']),
      contains('modules.invalid_projection'),
    );
  });

  test(
    'triage fields are owned by default module, not core reserved slots',
    () async {
      final tierClaimer = WorkflowModule(
        id: 'custom-tier',
        descriptions: [
          ModuleDescription(
            target: ModuleTarget.show,
            topLevel: const ['tier', 'risk', 'triage'],
            describe: (_) => (
              topLevel: const {
                'tier': 'custom\\value\nline\u001b[31m',
                'risk': 'low',
                'triage': [],
              },
              namespaced: const <String, Object?>{},
            ),
          ),
        ],
      );
      // Succeeds when default module is not selected.
      final sCustom = Project(
        await loadPress(
          yaml: newsroom.replaceFirst('[press]', '[press, custom-tier]'),
          catalog: [press(), tierClaimer],
        ),
      );
      final id = await create(sCustom, 'CITY');
      final shown = data(await sCustom.run(['show', id]));
      expect(shown['tier'], 'custom\\value\nline\u001b[31m');
      expect(shown['risk'], 'low');
      expect(shown['triage'], isEmpty);
      final plain = (await sCustom.run(['show', id], json: false)).out;
      expect(plain, contains(r'tier: custom\\value\nline\u001b[31m'));
      expect(plain, contains('risk: low'));

      // Collides with default module when both are selected.
      await expectLater(
        loadWorkflow(
          project: source(
            '${chapter}modules: [cycles, default, custom-tier]\n',
          ),
          modules: [tierClaimer],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'duplicate slot',
            allOf(
              contains('modules.duplicate_slot'),
              contains('tier'),
              contains('default'),
              contains('custom-tier'),
            ),
          ),
        ),
      );

      // Broken prime description fails prime cleanly without publishing data.
      final brokenPrime = WorkflowModule(
        id: 'broken-prime',
        descriptions: [
          ModuleDescription(
            target: ModuleTarget.prime,
            topLevel: const ['flag'],
            describe: (_) => throw StateError('boom in prime'),
          ),
        ],
      );
      final sBroken = Project(
        await loadPress(
          yaml: newsroom.replaceFirst('[press]', '[press, broken-prime]'),
          catalog: [press(), brokenPrime],
        ),
      );
      await create(sBroken, 'CITY');
      final pResp = jsonDecode(
        (await sBroken.run(['prime', '--person', owner], code: 1)).out,
      ) as Fields;
      expect(pResp['data'], isNull);
      expect(
        (pResp['errors'] as List).map((e) => (e as Map)['rule']),
        contains('modules.projection_failed'),
      );
    },
  );

  test('reserved slots and anchors match each target payload, plain show/next print namespaced JSON values, and default plainLabels/next target are enforced', () async {
    // 1. Full reserved-slot and order-list table check across all four targets.
    final fullReservedTable = <ModuleTarget, Set<String>>{
      ModuleTarget.show: {
        'extensions',
        'id',
        'revision',
        'fields',
        'skill',
        'text',
        'context',
        'next',
        'command',
        'releasePending',
      },
      ModuleTarget.next: {
        'extensions',
        'id',
        'revision',
        'fields',
        'skill',
        'text',
        'context',
        'next',
        'command',
        'releasePending',
      },
      ModuleTarget.waiting: {
        'extensions',
        'id',
        'title',
        'kind',
        'revision',
        'person',
        'role',
        'command',
        'prerequisite',
        'skill',
      },
      ModuleTarget.prime: {
        'extensions',
        'mode',
        'command',
        'argv',
        'actorRole',
        'requiredPerson',
        'requiredAgent',
        'terminal',
        'missingInputs',
        'diagnosticCodes',
        'alternatives',
        'inspect',
        'allowedChildren',
        'reason',
      },
    };
    final fullOrderTable = <ModuleTarget, List<String>>{
      ModuleTarget.show: [
        'id',
        'revision',
        'fields',
        'skill',
        'text',
        'context',
        'next',
        'command',
      ],
      ModuleTarget.next: [
        'id',
        'revision',
        'fields',
        'skill',
        'text',
        'context',
        'next',
        'command',
      ],
      ModuleTarget.waiting: [
        'id',
        'title',
        'kind',
        'revision',
        'person',
        'role',
        'command',
        'prerequisite',
        'skill',
      ],
      ModuleTarget.prime: [
        'mode',
        'command',
        'argv',
        'actorRole',
        'requiredPerson',
        'requiredAgent',
        'terminal',
        'missingInputs',
        'diagnosticCodes',
        'alternatives',
        'inspect',
        'allowedChildren',
        'reason',
      ],
    };
    for (final target in ModuleTarget.values) {
      expect(
        reservedSlotsForTarget(target),
        fullReservedTable[target],
        reason: 'reservedSlotsForTarget(${target.name})',
      );
      expect(
        orderedCoreKeysForTarget(target),
        fullOrderTable[target],
        reason: 'orderedCoreKeysForTarget(${target.name})',
      );
    }

    // releasePending is reserved on show/next but refused as an anchor.
    for (final target in [ModuleTarget.show, ModuleTarget.next]) {
      final badAnchor = WorkflowModule(
        id: 'rp-anchor',
        descriptions: [
          ModuleDescription(
            target: target,
            topLevel: const ['badge'],
            after: 'releasePending',
            describe: (_) => (
              topLevel: const {'badge': 'x'},
              namespaced: const <String, Object?>{},
            ),
          ),
        ],
      );
      await expectLater(
        loadPress(
          yaml: newsroom.replaceFirst('[press]', '[press, rp-anchor]'),
          catalog: [press(), badAnchor],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'unknown releasePending anchor on ${target.name}',
            allOf(
              contains('modules.unknown_anchor'),
              contains('releasePending'),
            ),
          ),
        ),
      );
    }

    // Always-present and conditional core keys are refused at load for each
    // target (even with no store).
    final targetReservedChecks = <ModuleTarget, List<String>>{
      ModuleTarget.show: ['id', 'releasePending'],
      ModuleTarget.next: ['id', 'releasePending'],
      ModuleTarget.waiting: ['person', 'prerequisite'],
      ModuleTarget.prime: [
        'mode',
        'missingInputs',
        'reason',
        'alternatives',
        'inspect',
        'allowedChildren',
      ],
    };
    for (final entry in targetReservedChecks.entries) {
      for (final key in entry.value) {
        final bad = WorkflowModule(
          id: 'bad-slot',
          descriptions: [
            ModuleDescription(
              target: entry.key,
              topLevel: [key],
              describe: (_) =>
                  (topLevel: {key: 'x'}, namespaced: const <String, Object?>{}),
            ),
          ],
        );
        await expectLater(
          loadPress(
            yaml: newsroom.replaceFirst('[press]', '[press, bad-slot]'),
            catalog: [press(), bad],
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'reserved slot ${entry.key.name}.$key',
              allOf(contains('modules.reserved_slot'), contains(key)),
            ),
          ),
        );
      }
    }

    // 2. On ModuleTarget.prime, outer-row key `title` is rejected as an
    //    anchor, while `mode` is accepted and preserves core key order.
    final badPrimeAnchor = WorkflowModule(
      id: 'bad-anchor',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.prime,
          topLevel: const ['badge'],
          after: 'title',
          describe: (_) => (
            topLevel: const {'badge': 'x'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, bad-anchor]'),
        catalog: [press(), badPrimeAnchor],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unknown prime anchor',
          allOf(contains('modules.unknown_anchor'), contains('title')),
        ),
      ),
    );

    final goodPrimeAnchor = WorkflowModule(
      id: 'good-anchor',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.prime,
          topLevel: const ['badge'],
          after: 'mode',
          describe: (_) => (
            topLevel: const {'badge': 'ok'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final sPrime = Project(
      await loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, good-anchor]'),
        catalog: [press(), goodPrimeAnchor],
      ),
    );
    final pe = await create(sPrime, 'CITY');
    final brief = data(await sPrime.run(['prime', '--person', owner]));
    final nextObj =
        rows(brief, 'agent').singleWhere((r) => r['id'] == pe)['next']
            as Fields;
    final nextKeys = nextObj.keys.toList();
    expect(nextKeys[0], 'mode');
    expect(nextKeys[1], 'badge');
    expect(nextKeys[2], 'command');

    // 3. Plain show and next render namespaced fields with JSON encoding for
    //    lists/maps (escaped), and distinguish ModuleTarget.show vs
    //    ModuleTarget.next (fails if engine.dart drops target: ModuleTarget.next).
    final splitMod = WorkflowModule(
      id: 'split-mod',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          topLevel: const ['showOnly'],
          namespaced: const ['tags', 'meta'],
          describe: (_) => (
            topLevel: const {'showOnly': 'SHOW_VAL'},
            namespaced: const {
              'tags': ['alpha', 'beta', 'c1\u0080'],
              'meta': {'k': 'v\n\u001b[31m\u007f\u0085\u009f'},
            },
          ),
        ),
        ModuleDescription(
          target: ModuleTarget.next,
          topLevel: const ['nextOnly'],
          namespaced: const ['tags'],
          describe: (_) => (
            topLevel: const {'nextOnly': 'NEXT_VAL'},
            namespaced: const {
              'tags': ['ready'],
            },
          ),
        ),
      ],
    );
    final sSplit = Project(
      await loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, split-mod]'),
        catalog: [press(), splitMod],
      ),
    );
    final se = await create(sSplit, 'CITY');
    final sa = await create(sSplit, 'CITY', parent: se);
    final showPlain = (await sSplit.run(['show', sa], json: false)).out;
    expect(showPlain, contains('showOnly: SHOW_VAL'));
    expect(showPlain, isNot(contains('nextOnly:')));
    expect(showPlain, contains('press.matches: true'));
    expect(showPlain, contains(r'split-mod.tags: ["alpha","beta","c1\u0080"]'));
    expect(
      showPlain,
      contains(r'split-mod.meta: {"k":"v\n\u001b[31m\u007f\u0085\u009f"}'),
    );
    expect(showPlain, isNot(contains('\u001b')));
    expect(showPlain, isNot(contains('\u007f')));
    expect(showPlain, isNot(contains('\u0080')));
    expect(showPlain, isNot(contains('\u0085')));
    expect(showPlain, isNot(contains('\u009f')));

    final nextPlain = (await sSplit.run(['next'], json: false)).out;
    expect(nextPlain, contains('nextOnly: NEXT_VAL'));
    expect(nextPlain, isNot(contains('showOnly:')));
    expect(nextPlain, contains('press.matches: true'));
    expect(nextPlain, contains('split-mod.tags: ["ready"]'));

    // 4. Default workflow plain show uses plainLabels ('Tier:', 'Risk:') and
    //    omits raw 'tier:', 'risk:', and 'triage:' lines (fails if
    //    plainLabels is removed from shipped_modules.dart).
    final defaultCfg = await loadWorkflow();
    final samplePlan = proposal();
    final sDef = Project(defaultCfg, [samplePlan]);
    final defPlain = (await sDef.run([
      'show',
      idOf(samplePlan),
    ], json: false)).out;
    expect(defPlain, contains('Tier: '));
    expect(defPlain, contains('Risk: '));
    expect(defPlain, isNot(contains('\ntier: ')));
    expect(defPlain, isNot(contains('\nrisk: ')));
    expect(defPlain, isNot(contains('\ntriage: ')));
  });

  test('waiting parent and prime read projections own review fields and keep editorial parents clean', () async {
    // Waiting editorial parent carries press fields and no review keys.
    final sPress = Project(await loadPress());
    final e = await create(sPress, 'CITY');
    final a = await create(sPress, 'CITY', parent: e);
    await sPress.write('take', a, agent: author);
    await sPress.write('file', a, agent: author);
    final waitingJson = data(await sPress.run(['next']));
    final waitingParent = rows(waitingJson, 'parents').single;
    expect(waitingParent['id'], e);
    expect(waitingParent['deskCode'], 'CITY');
    expect(waitingParent['extensions'], {
      'press': {'matches': true},
    });
    for (final key in [
      'review',
      'reviewers',
      'ci',
      'openBlockers',
      'round',
      'roundLimit',
    ]) {
      expect(waitingParent.containsKey(key), isFalse, reason: key);
    }
    final waitingPlain = (await sPress.run(['next'], json: false)).out;
    expect(waitingPlain, contains('deskCode: CITY'));
    expect(waitingPlain, contains('press.matches: true'));
    expect(waitingPlain, isNot(contains('Review:')));

    // Custom module without default can claim waiting review slot; with
    // default it collides with modules.duplicate_slot.
    final waitingClaimer = WorkflowModule(
      id: 'wait-claim',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.waiting,
          topLevel: const ['review'],
          describe: (_) => (
            topLevel: const {'review': 'custom-wait'},
            namespaced: const <String, Object?>{},
          ),
        ),
      ],
    );
    final sCustom = Project(
      await loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, wait-claim]'),
        catalog: [press(), waitingClaimer],
      ),
    );
    final ce = await create(sCustom, 'CITY');
    final ca = await create(sCustom, 'CITY', parent: ce);
    await sCustom.write('take', ca, agent: author);
    await sCustom.write('file', ca, agent: author);
    final customParent = rows(
      data(await sCustom.run(['next'])),
      'parents',
    ).single;
    expect(customParent['review'], 'custom-wait');

    await expectLater(
      loadWorkflow(
        project: source('${chapter}modules: [cycles, default, wait-claim]\n'),
        modules: [waitingClaimer],
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'duplicate waiting slot',
          allOf(
            contains('modules.duplicate_slot'),
            contains('review'),
            contains('default'),
            contains('wait-claim'),
          ),
        ),
      ),
    );

    // Broken waiting description fails next cleanly without publishing data.
    final brokenWait = WorkflowModule(
      id: 'broken-wait',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.waiting,
          topLevel: const ['flag'],
          describe: (_) => throw StateError('boom in waiting'),
        ),
      ],
    );
    final sBroken = Project(
      await loadPress(
        yaml: newsroom.replaceFirst('[press]', '[press, broken-wait]'),
        catalog: [press(), brokenWait],
      ),
    );
    final be = await create(sBroken, 'CITY');
    final ba = await create(sBroken, 'CITY', parent: be);
    await sBroken.write('take', ba, agent: author);
    await sBroken.write('file', ba, agent: author);
    final wResp =
        jsonDecode((await sBroken.run(['next'], code: 1)).out) as Fields;
    expect(wResp['data'], isNull);
    expect(
      (wResp['errors'] as List).map((e) => (e as Map)['rule']),
      contains('modules.projection_failed'),
    );
  });

  test('plain post-commit parent hint passes registry and active read hint uses reviewerOption rather than options.first', () async {
    // 1. Plain write output closing the last child renders waiting parent
    //    module fields (fails if registry: registry is dropped in engine.dart).
    final sPress = Project(await loadPress());
    final e = await create(sPress, 'CITY');
    final a = await create(sPress, 'CITY', parent: e);
    await sPress.write('take', a, agent: author);
    final revA = data(await sPress.run(['show', a]))['revision'] as String;
    final closePlain = (await sPress.run([
      'file',
      a,
      '--person',
      owner,
      '--agent',
      author,
      '--revision',
      revA,
    ], json: false)).out;
    expect(closePlain, contains('Parent awaiting completion:'));
    expect(
      const LineSplitter().convert(closePlain),
      containsAll(['  deskCode: CITY', '  press.matches: true']),
    );

    // 2. When readCommands lists another option before the registered
    //    reviewerOption, show next guidance uses reviewerOption (fails if
    //    formatActiveReadStepHint uses options.first).
    final defaultYaml = await File('lib/workflows/default.yaml').readAsString();
    final reorderedYaml = defaultYaml.replaceFirst(
      'options: [reviewer]',
      'options: [extra, reviewer]',
    );
    expect(reorderedYaml, isNot(defaultYaml));
    final cfg = await loadWorkflow(
      project: source(reorderedYaml, 'default.yaml'),
    );
    final scene = await planning.Scene.open(empty: true);
    final child = await scene.s.task(scene.id);
    await scene.s.write('start', child, agent: 'maker');
    await scene.s.write('finish', child, agent: 'maker', reason: 'Printed');
    await scene.submit();
    final sDef = Project(cfg, [for (final row in scene.s.store.rows) row.item]);
    final shown = data(await sDef.run(['show', scene.id]));
    final nextText = shown['next'] as String;
    expect(
      nextText,
      contains('dandori code-review ${scene.id} --reviewer <role> (reviewers:'),
    );
    expect(nextText, isNot(contains('--extra')));
  });

  test('new module reads require a nonblank declared actorRole and seek_independent_review requires a compiled independent-review check binding', () async {
    // 1. Omitted actorRole on a new module read is refused at load.
    await expectLater(
      loadPress(yaml: newsroom.replaceFirst(', actorRole: editor', '')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'missing actorRole',
          allOf(
            contains('modules.missing_actor_role'),
            contains('readCommands'),
          ),
        ),
      ),
    );

    // 2. Blank actorRole on a new module read is refused at load.
    await expectLater(
      loadPress(
        yaml: newsroom.replaceFirst('actorRole: editor', 'actorRole: "   "'),
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'blank actorRole',
          allOf(contains('actorRole'), contains('nonblank')),
        ),
      ),
    );

    // 3. Selecting default module with a command named "review" does NOT
    //    activate seek_independent_review unless an independent-review check
    //    is compiled into a transition.
    final namedReviewYaml = chapter.replaceFirst(
      'command: approve',
      'command: review',
    );
    final namedReviewCfg = await loadWorkflow(
      project: source(namedReviewYaml),
    ) as ConfiguredWorkflowRunner;
    final namedBrief = await runPrime(
      codec: namedReviewCfg.codec,
      registry: namedReviewCfg.registry,
      store: null,
      person: null,
      personSource: 'ask',
      json: true,
    );
    expect(
      (data(namedBrief)['rules'] as List).cast<String>(),
      isNot(contains('seek_independent_review')),
    );

    // 4. Default workflow (which compiles distinctReviewer / codeReview*)
    //    activates seek_independent_review once after follow_skill_and_checks
    //    even with an absent store.
    final defaultCfg = await loadWorkflow() as ConfiguredWorkflowRunner;
    final defBrief = await runPrime(
      codec: defaultCfg.codec,
      registry: defaultCfg.registry,
      store: null,
      person: null,
      personSource: 'ask',
      json: true,
    );
    final defRules = (data(defBrief)['rules'] as List).cast<String>();
    expect(defRules.where((r) => r == 'seek_independent_review'), hasLength(1));
    expect(
      defRules.indexOf('seek_independent_review'),
      defRules.indexOf('follow_skill_and_checks') + 1,
    );

    // 5. Each of the four independent-review bindings activates
    //    seek_independent_review on its own in a minimal workflow.
    for (final checkName in const [
      'distinctReviewer',
      'codeReviewSubmit',
      'codeReviewVerdict',
      'codeReviewAcceptance',
    ]) {
      final minimalYaml =
          '''
schema: 1
type: workflow
id: single-${checkName.toLowerCase()}
modules: [cycles, default]
roles: [author, reviewer, owner]
${checkName == 'codeReviewVerdict' ? 'reviewCycles:\n  code: {rounds: 3, legacyRounds: 3}\n' : ''}evidenceFields:
  - {id: note, kind: nonblankText, cliOption: reason, placeholder: NOTE}
  - {id: payload, kind: structuredJson, cliOption: text-file, placeholder: FILE}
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
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: note-v1, status: open${checkName == 'codeReviewVerdict' ? ', cycle: code' : ''}}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: act
    command: act
    actor: reviewer
    requiredFields: [payload]
    guards: [{id: g1, name: $checkName}]
    edges: [{id: e1, from: open, to: closed}]
''';
      final singleCfg = await loadWorkflow(
        project: source(minimalYaml),
      ) as ConfiguredWorkflowRunner;
      final singleBrief = await runPrime(
        codec: singleCfg.codec,
        registry: singleCfg.registry,
        store: null,
        person: null,
        personSource: 'ask',
        json: true,
      );
      final singleRules = (data(singleBrief)['rules'] as List).cast<String>();
      expect(
        singleRules,
        contains('seek_independent_review'),
        reason: 'binding $checkName should activate seek_independent_review',
      );
      expect(
        singleRules.indexOf('seek_independent_review'),
        singleRules.indexOf('follow_skill_and_checks') + 1,
        reason: 'binding $checkName anchor order',
      );
    }
  });

  test('core engine, graph and replay never fall back to defaultCheckRegistry, reject mismatched boundRegistry, and support structuralValid with custom modules', () async {
    // 1. Workflow combining structuralValid with a custom module check passes.
    final combinedYaml = newsroom.replaceFirst(
      'guards: [{id: match, name: reviewVerdict}]',
      'guards: [{id: valid, name: structuralValid}, {id: match, name: reviewVerdict}]',
    );
    final combinedRunner = await loadPress(yaml: combinedYaml);
    final sCombined = Project(combinedRunner);
    final eid = await create(sCombined, 'CITY');
    final aid = await create(sCombined, 'CITY', parent: eid);
    await sCombined.write('take', aid, agent: author);
    await sCombined.write('file', aid, agent: author);
    await sCombined.write('publish', eid);
    expect(data(await sCombined.run(['show', eid]))['id'], eid);

    // 2. CoreMarkdownCodec without an explicit registry uses coreCheckRegistry,
    //    never defaultCheckRegistry, so a default-only check is absent/rejected.
    final coreCodec = CoreMarkdownCodec(workflow: defaultWorkflow);
    final coreEngine = DandoriEngine(codec: coreCodec);
    expect(coreEngine.registry.contains('distinctReviewer'), isFalse);
    expect(
      () => analyzeGraph(const [], coreCodec),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => replayRecordHistory(proposal(), coreCodec),
      throwsA(isA<FormatException>()),
    );

    // 3. Configured runner pins boundRegistry on its codec and rejects a
    //    mismatched explicit registry.
    final cfgRunner = combinedRunner as ConfiguredWorkflowRunner;
    expect(
      () =>
          DandoriEngine(codec: cfgRunner.codec, registry: defaultCheckRegistry),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      () => analyzeGraph(
        const [],
        cfgRunner.codec,
        registry: defaultCheckRegistry,
      ),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      () => replayRecordHistory(
        sCombined.store.rows.first.item,
        cfgRunner.codec,
        registry: defaultCheckRegistry,
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('external DocumentCodec implementing only main members decodes, replays, enforces module section validators, and prime uses choicePlaceholder', () async {
    // 1. A plain external DocumentCodec (only origin/main's 11 members)
    //    compiles, decodes, replays, and never skips module section validators.
    final pressRunner = await loadPress() as ConfiguredWorkflowRunner;
    final externalCodec = _MainOnlyExternalCodec(pressRunner.codec);
    final sPress = Project(pressRunner);
    final eid = await create(sPress, 'CITY');
    final encoded = externalCodec.encode(sPress.store.rows.first.item);
    final decoded = externalCodec.decode(encoded);
    expect(decoded.item.fields['id'], eid);

    final okReplay = inspectRecordIntegrity(
      decoded.item,
      externalCodec,
      registry: pressRunner.registry,
    );
    expect(okReplay.diagnostics, isEmpty);

    // Bad Desk section fails module validator when registry is supplied.
    final badItem = (
      fields: decoded.item.fields,
      title: decoded.item.title,
      sections: {...decoded.item.sections, 'Desk': 'not-a-code'},
    );
    final badWithRegistry = inspectRecordIntegrity(
      badItem,
      externalCodec,
      registry: pressRunner.registry,
    );
    expect(badWithRegistry.diagnostics, isNotEmpty);

    // Without the module registry, the external codec has no hidden default
    // registry and refuses the unregistered module section shape instead of
    // skipping it.
    final withoutRegistry = inspectRecordIntegrity(decoded.item, externalCodec);
    expect(withoutRegistry.diagnostics, isNotEmpty);

    // 1b. assertRecordIntegrity forwards registry sectionValidators (fails
    //     if integrity.dart:105 drops sectionValidators).
    expect(
      () => assertRecordIntegrity(
        decoded.item,
        externalCodec,
        registry: pressRunner.registry,
      ),
      returnsNormally,
    );

    // 1c. engine.dart replace forwards registry sectionValidators for a
    //     plain external codec (fails if engine.dart:2361 drops it).
    final replaceYaml = newsroom.replaceFirst(
      '        sections:\n          - {id: desk, name: Desk, shape: deskCode}\n',
      '        sections:\n          - {id: desk, name: Desk, shape: deskCode}\n        editRules:\n          - {id: edit-desk, steps: [assembling], actor: author, sections: [desk]}\n',
    );
    final replaceRunner =
        await loadPress(yaml: replaceYaml) as ConfiguredWorkflowRunner;
    final replaceExternal = _MainOnlyExternalCodec(replaceRunner.codec);
    final sReplace = Project(replaceRunner);
    final repEid = await create(sReplace, 'CITY');
    final repRev =
        data(await sReplace.run(['show', repEid]))['revision'] as String;
    final extReplaceEngine = DandoriEngine(
      codec: replaceExternal,
      registry: replaceRunner.registry,
    );
    final repRes = await extReplaceEngine.run(
      [
        'replace',
        repEid,
        '--section',
        'Desk',
        '--text-file',
        'desk.txt',
        '--person',
        owner,
        '--agent',
        author,
        '--revision',
        repRev,
        '--json',
      ],
      store: sReplace.store,
      now: () => sReplace.now,
      terminal: sReplace,
      readText: (_) async => utf8.encode('CITY\n'),
    );
    expect(repRes.code, 0, reason: repRes.out + repRes.err);

    // 1d. graph_eval.dart trigger action forwards registry sectionValidators
    //     for a plain external codec (fails if graph_eval.dart:700 drops it).
    final triggerYaml = newsroom.replaceFirst(
      '  - id: publish\n    command: publish\n',
      '  - id: publish\n    command: publish\n    writesSections: [desk]\n    triggers:\n      - id: set-desk\n        on: transition\n        actions:\n          - {id: a1, name: writeDesk, outputs: {sections: [desk]}}\n',
    );
    final triggerRunner = await loadWorkflow(
      project: source(triggerYaml),
      modules: [press()],
      handlers: [
        (
          name: 'writeDesk',
          kind: 'action',
          params: const <String, Object?>{},
          outputs: const <String, Object?>{
            'sections': ['desk'],
          },
          invoke: (_, _) => const <String, Object?>{
            'sections': {'desk': 'CITY'},
          },
        ),
      ],
    ) as ConfiguredWorkflowRunner;
    final sTrig = Project(triggerRunner);
    final tEid = await create(sTrig, 'CITY');
    final tAid = await create(sTrig, 'CITY', parent: tEid);
    await sTrig.write('take', tAid, agent: author);
    await sTrig.write('file', tAid, agent: author);
    final tRev = data(await sTrig.run(['show', tEid]))['revision'] as String;
    final extTrigEngine = DandoriEngine(
      codec: _MainOnlyExternalCodec(triggerRunner.codec),
      registry: triggerRunner.registry,
    );
    final trigRes = await extTrigEngine.run(
      ['publish', tEid, '--person', owner, '--revision', tRev, '--json'],
      store: sTrig.store,
      now: () => sTrig.now,
      terminal: sTrig,
      readText: (_) async => const <int>[],
    );
    expect(trigRes.code, 0, reason: trigRes.out + trigRes.err);

    // 1e. plan_review_verdict.dart snapshot validation forwards registry
    //     sectionValidators for a plain external codec on Open questions
    //     (fails if plan_review_verdict.dart:1450 drops sectionValidators).
    final defaultRunner = await loadWorkflow() as ConfiguredWorkflowRunner;
    final defaultExternal = _MainOnlyExternalCodec(defaultRunner.codec);
    final sPlan = Project(defaultRunner, [proposal()]);
    final pid = idOf(proposal());
    await sPlan.write('submit', pid, agent: author);
    final passReport = report(sPlan, id: pid);
    final pRev = data(await sPlan.run(['show', pid]))['revision'] as String;
    await sPlan.run([
      'pass',
      pid,
      '--person',
      owner,
      '--agent',
      'reviewer-bot',
      '--revision',
      pRev,
      '--review',
      'Approved',
      '--text-file',
      '-',
    ], text: jsonEncode(passReport));
    final passedItem = sPlan.store.rows.single.item;
    final extPlanReplay = inspectRecordIntegrity(
      passedItem,
      defaultExternal,
      registry: defaultRunner.registry,
    );
    expect(
      extPlanReplay.diagnostics,
      isEmpty,
      reason: extPlanReplay.diagnostics.map((d) => d.reason).join('; '),
    );

    // 2. prime.dart uses RegisteredReadStep.choicePlaceholder in both argv
    //    and missingInputs when multiple choices are projected (fails if
    //    prime.dart ignores choicePlaceholder).
    final customPlaceholderModule = InternalWorkflowModule(
      id: 'desk-ph',
      internalReadSteps: {
        'deskInspect': RegisteredReadStep(
          run: (ctx) => (
            data: const <String, Object?>{},
            plain: null,
            diagnostics: const <Diagnostic>[],
          ),
          choiceOption: 'desk',
          choiceLabel: 'desks',
          choicePlaceholder: '<desk-slot>',
          actorRole: 'editor',
          optionChoices: (graph, id) => const ['CITY', 'ARTS'],
        ),
      },
    );
    final phYaml = '''
schema: 1
type: workflow
id: desk-ph-flow
modules: [desk-ph]
roles: [editor]
readCommands:
  - {id: inspect, command: inspect, step: deskInspect, options: [desk], actorRole: editor}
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
          - {id: r1, step: deskInspect, steps: [open]}
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    edges: [{id: e1, from: open, to: closed}]
''';
    final phRunner = await loadWorkflow(
      project: source(phYaml),
      modules: [customPlaceholderModule],
    ) as ConfiguredWorkflowRunner;
    final sPh = Project(phRunner);
    final nid =
        data(
              await sPh.run([
                'create',
                '--kind',
                'note',
                '--summary',
                'Note',
                '--person',
                owner,
                '--agent',
                author,
                '--text-file',
                '-',
              ], text: '# Note\n\n## Body\n\nBody.\n'),
            )['id']
            as String;
    final brief = data(
      await runPrime(
        codec: phRunner.codec,
        registry: phRunner.registry,
        store: sPh.store,
        person: owner,
        personSource: 'explicit',
        json: true,
      ),
    );
    final nextObj =
        rows(brief, 'agent').singleWhere((r) => r['id'] == nid)['next']
            as Fields;
    expect(nextObj['argv'], contains('<desk-slot>'));
    final missing = (nextObj['missingInputs'] as List).cast<Fields>();
    expect(
      missing.singleWhere((m) => m['field'] == 'desk')['placeholder'],
      '<desk-slot>',
    );
  });

  test('host-injected schemaV1Bytes and bundledSkills preserve digests without core bundle imports', () async {
    // Bundled default workflow loaded through host retains all skill digests.
    final loaded = await loadWorkflow() as ConfiguredWorkflowRunner;
    expect(loaded.codec.workflow.skills, isNotEmpty);
    for (final skill in loaded.codec.workflow.skills) {
      expect(skill.sha256.length, 64, reason: skill.id);
    }
    // Replacement workflow with no bundled skills compiles with injected
    // schemaV1Bytes and preserves its own skill digest when provided.
    final customSkillBytes = utf8.encode(
      '---\nname: desk-guide\ndescription: Desk guide\n---\nCheck desk.\n',
    );
    final customSkillDigest = sha256.convert(customSkillBytes).toString();
    final withSkillYaml = newsroom.replaceFirst(
      'roles: [editor, publisher]',
      'roles: [editor, publisher]\nskills:\n  - {id: desk-guide, version: 1.0.0, directory: skills/desk-guide, sha256: $customSkillDigest}\n',
    );
    final customLoaded = await loadWorkflow(
      project: source(withSkillYaml),
      modules: [press()],
      resources: [
        (name: 'skills/desk-guide/SKILL.md', bytes: customSkillBytes),
      ],
    ) as ConfiguredWorkflowRunner;
    final deskSkill = customLoaded.codec.workflow.skills.single;
    expect(deskSkill.id, 'desk-guide');
    expect(deskSkill.sha256, sha256.convert(customSkillBytes).toString());

    // Core schema-v1 fallback defaults must match shipped schema-v1.yaml
    // exactly so the two never drift.
    final minNode = composeEffectiveWorkflow(
      project: source('''
schema: 1
type: workflow
id: defaults-check
modules: []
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
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    edges: [{id: e1, from: open, to: closed}]
'''),
    ).document;
    final withNull = compileWorkflowNode(minNode).workflow;
    final withBundled = compileWorkflowNode(
      minNode,
      schemaV1Bytes: bundledSchemaV1Bytes,
    ).workflow;
    final schemaDoc = parseWorkflowYamlNode((
      name: 'schema-v1.yaml',
      bytes: bundledSchemaV1Bytes,
    )).toPlain();
    final schemaDefaults = schemaDoc['defaults'] as Fields;
    expect(
      schemaDefaults.keys,
      unorderedEquals([
        'formatVersion',
        'summaryMaxScalarLength',
        'summaryFieldName',
        'fieldOrder',
        'cliChannel',
        'bootstrapChannel',
        'terminalApprovalProvider',
        'createAction',
        'editAction',
        'editSectionField',
        'importAction',
        'lockExtraFields',
        'titleLockKey',
        'identityLockKey',
        'identityLockFields',
      ]),
    );
    expect(withNull.formatVersion, withBundled.formatVersion);
    expect(withNull.summaryMaxScalarLength, withBundled.summaryMaxScalarLength);
    expect(withNull.summaryFieldName, withBundled.summaryFieldName);
    expect(withNull.fieldOrder, withBundled.fieldOrder);
    expect(withNull.cliChannel, withBundled.cliChannel);
    expect(withNull.bootstrapChannel, withBundled.bootstrapChannel);
    expect(
      withNull.terminalApprovalProvider,
      withBundled.terminalApprovalProvider,
    );
    expect(withNull.createAction, withBundled.createAction);
    expect(withNull.editAction, withBundled.editAction);
    expect(withNull.editSectionField, withBundled.editSectionField);
    expect(withNull.importAction, withBundled.importAction);
    expect(withNull.lockExtraFields, withBundled.lockExtraFields);
    expect(withNull.titleLockKey, withBundled.titleLockKey);
    expect(withNull.identityLockKey, withBundled.identityLockKey);
    expect(withNull.identityLockFields, withBundled.identityLockFields);

    // Public docs example (deskModule + complete minimal YAML) loads and runs.
    final deskModule = WorkflowModule(
      id: 'desk',
      workflowFields: {'desk': (node) => node.value as String},
      sectionValidators: {
        'deskCode': (ctx) => ctx.body.trim().isEmpty
            ? Diagnostic(
                location: ctx.location,
                field: ctx.sectionName,
                rule: 'desk.empty',
                reason: 'Desk section must not be empty.',
                repair: 'Add a desk code.',
              )
            : null,
      },
      readSteps: {
        'deskRead': ModuleReadStep(
          run: (ctx) => (
            data: {'desk': ctx.graph.workflow.extension('desk', 'desk')},
            plain: null,
            diagnostics: const [],
          ),
        ),
      },
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.show,
          namespaced: ['desk'],
          describe: (ctx) => (
            topLevel: const {},
            namespaced: {'desk': ctx.workflow.extension('desk', 'desk')},
          ),
        ),
      ],
    );
    const docsExampleYaml = '''
schema: 1
type: workflow
id: newsroom
modules: [desk]
desk: CITY
roles: [editor]
readCommands:
  - {id: inspect, command: inspect, step: deskRead, actorRole: editor}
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
          - {id: inspect-open, step: deskRead, steps: [open]}
        sections:
          - {id: desk, name: Desk, shape: deskCode}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    edges: [{id: finish, from: open, to: closed}]
''';
    final docsRunner = await loadWorkflow(
      project: source(docsExampleYaml),
      modules: [deskModule],
    );
    final sDocs = Project(docsRunner);
    final docNoteId =
        data(
              await sDocs.run([
                'create',
                '--kind',
                'note',
                '--summary',
                'Doc note',
                '--person',
                owner,
                '--agent',
                author,
                '--text-file',
                '-',
              ], text: '# Doc note\n\n## Desk\n\nCITY\n'),
            )['id']
            as String;
    expect(data(await sDocs.run(['inspect', docNoteId]))['desk'], 'CITY');
    expect(
      (data(await sDocs.run(['show', docNoteId]))['extensions']
          as Fields)['desk'],
      {'desk': 'CITY'},
    );
  });

  test('ModuleFragment.scalar required: true fails with modules.missing_field at all six scopes and succeeds when a patch supplies the key', () async {
    const baseYaml = '''
schema: 1
type: workflow
id: newsroom
modules: [desk]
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
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    edges: [{id: finish, from: open, to: closed}]
''';

    final expectedPaths = <ModuleScope, String>{
      ModuleScope.workflow: 'deskCode',
      ModuleScope.kind: 'kinds[id=note].deskCode',
      ModuleScope.format: 'kinds[id=note].formats[id=note-v1].deskCode',
      ModuleScope.section:
          'kinds[id=note].formats[id=note-v1].sections[id=body].deskCode',
      ModuleScope.step: 'steps[id=open].deskCode',
      ModuleScope.transition: 'transitions[id=close].deskCode',
    };

    for (final scope in ModuleScope.values) {
      final mod = WorkflowModule(
        id: 'desk',
        fragments: [
          ModuleFragment(
            scope: scope,
            key: 'deskCode',
            scalar: const ModuleField(
              type: String,
              required: true,
              patchable: true,
            ),
            decode: (node) => node.value as String,
          ),
        ],
      );
      await expectLater(
        () => loadWorkflow(
          project: source(baseYaml, 'workflow.yaml'),
          modules: [mod],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('workflow.yaml'),
              contains('modules.missing_field'),
              contains('desk'),
              contains(expectedPaths[scope]!),
            ),
          ),
        ),
        reason: 'scope=${scope.name}',
      );
    }

    // A patch applied before compilation can supply a required patchable scalar.
    final patchableMod = WorkflowModule(
      id: 'desk',
      fragments: [
        ModuleFragment(
          scope: ModuleScope.step,
          key: 'deskCode',
          scalar: const ModuleField(
            type: String,
            required: true,
            patchable: true,
          ),
          decode: (node) => node.value as String,
        ),
      ],
    );
    const supplyPatch = '''
schema: 1
type: patch
operations:
  - {op: set, path: "steps[id=open].deskCode", value: CITY}
  - {op: set, path: "steps[id=closed].deskCode", value: ARCHIVE}
''';
    final patchedRunner = await loadWorkflow(
      project: source(baseYaml, 'workflow.yaml'),
      patches: [source(supplyPatch, 'supply.yaml')],
      modules: [patchableMod],
    );
    expect(
      patchedRunner.codec.workflow.extension(
        'desk',
        'deskCode',
        path: 'steps[id=open]',
      ),
      'CITY',
    );
    expect(
      patchedRunner.codec.workflow.extension(
        'desk',
        'deskCode',
        path: 'steps[id=closed]',
      ),
      'ARCHIVE',
    );
  });

  test('plain prime prints ModuleTarget.prime topLevel and namespaced fields escaped without altering default plain prime or session output', () async {
    final mod = WorkflowModule(
      id: 'desk',
      descriptions: [
        ModuleDescription(
          target: ModuleTarget.prime,
          topLevel: ['deskBadge'],
          namespaced: ['deskNote'],
          describe: (_) => (
            topLevel: {'deskBadge': 'CITY\nFAKE'},
            namespaced: {'deskNote': 'urgent\tcopy'},
          ),
        ),
      ],
    );
    const yaml = '''
schema: 1
type: workflow
id: newsroom
modules: [desk]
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
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    edges: [{id: finish, from: open, to: closed}]
''';
    final runner = await loadWorkflow(project: source(yaml), modules: [mod]);
    final s = Project(runner);
    await s.run([
      'create',
      '--kind',
      'note',
      '--summary',
      'Plain prime check',
      '--person',
      owner,
      '--agent',
      author,
      '--text-file',
      '-',
    ], text: '# Plain prime check\n\n## Body\n\nHello.\n');

    final plain = await s.run(['prime', '--person', owner], json: false);
    expect(plain.code, 0);
    expect(plain.out, contains(r'  deskBadge: CITY\nFAKE'));
    expect(plain.out, contains(r'  desk.deskNote: urgent\tcopy'));
    expect(RegExp(r'deskBadge:').allMatches(plain.out).length, 1);
    expect(RegExp(r'desk\.deskNote:').allMatches(plain.out).length, 1);

    final jsonRes = await s.run(['prime', '--person', owner], json: true);
    expect(jsonRes.code, 0);
    final personOnly = (data(jsonRes)['personOnly'] as List).cast<Fields>();
    final nextObj = personOnly.single['next'] as Fields;
    expect(nextObj['deskBadge'], 'CITY\nFAKE');
    expect((nextObj['extensions'] as Fields)['desk'], {
      'deskNote': 'urgent\tcopy',
    });

    final sessionRes = await s.run([
      'prime',
      '--person',
      owner,
      '--session',
    ], json: false);
    expect(sessionRes.code, 0);
    expect(sessionRes.out, isNot(contains('deskBadge')));
    expect(sessionRes.out, isNot(contains('deskNote')));

    // Default workflow story in review: JSON prime emits top-level reviewers,
    // while plain prime prints no extra "reviewers:" line (fails if
    // plainLabels: const {} is removed from shipped_modules.dart).
    final scene = await planning.Scene.open(empty: true);
    final defChild = await scene.s.task(scene.id);
    await scene.s.write('start', defChild, agent: 'maker');
    await scene.s.write('finish', defChild, agent: 'maker', reason: 'Done');
    await scene.submit();
    final defJson = await runPrime(
      codec: scene.s.runner.codec,
      registry: (scene.s.runner as ConfiguredWorkflowRunner).registry,
      store: scene.s.store,
      person: planning.owner,
      personSource: 'flag',
      json: true,
      session: false,
    );
    expect(defJson.code, 0);
    final defAgent = (data(defJson)['agent'] as List).cast<Fields>();
    final defStoryNext =
        defAgent.singleWhere((r) => r['id'] == scene.id)['next'] as Fields;
    expect(defStoryNext['reviewers'], isA<List>());
    expect((defStoryNext['reviewers'] as List), isNotEmpty);

    final defPlain = await runPrime(
      codec: scene.s.runner.codec,
      registry: (scene.s.runner as ConfiguredWorkflowRunner).registry,
      store: scene.s.store,
      person: planning.owner,
      personSource: 'flag',
      json: false,
      session: false,
    );
    expect(defPlain.code, 0);
    expect(defPlain.out, contains(scene.id));
    expect(defPlain.out, isNot(contains('  reviewers:')));
  });

  test('throwing ModuleRule.applies returns modules.projection_failed with no partial output in prime and prime --session for live and absent stores', () async {
    final mod = WorkflowModule(
      id: 'boom-rules',
      primeRules: [
        ModuleRule(
          id: 'broken_rule',
          after: 'stop_on_refusal',
          text: 'Never reached.',
          applies: (_) => throw StateError('applies exploded'),
        ),
      ],
    );
    const yaml = '''
schema: 1
type: workflow
id: newsroom
modules: [boom-rules]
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
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    edges: [{id: finish, from: open, to: closed}]
''';
    final runner = await loadWorkflow(project: source(yaml), modules: [mod]);

    // 1. Live store (with an item)
    final s = Project(runner);
    final created = await s.run([
      'create',
      '--kind',
      'note',
      '--summary',
      'Live item',
      '--person',
      owner,
      '--agent',
      author,
      '--text-file',
      '-',
    ], text: '# Live item\n\n## Body\n\nText.\n');
    expect(created.code, 0);

    for (final args in [
      ['prime', '--person', owner],
      ['prime', '--person', owner, '--session'],
    ]) {
      final res = await s.run(args, json: false, code: 1);
      expect(res.code, 1, reason: 'live args=$args');
      expect(res.out, isEmpty, reason: 'live args=$args');
      expect(
        res.err,
        allOf(
          contains('modules.projection_failed'),
          contains('boom-rules'),
          contains('broken_rule'),
          contains('prime'),
        ),
        reason: 'live args=$args',
      );
    }

    final liveJson = await s.run(
      ['prime', '--person', owner],
      json: true,
      code: 1,
    );
    expect(liveJson.code, 1);
    final liveErrs = ((jsonDecode(liveJson.out) as Fields)['errors'] as List)
        .cast<Fields>();
    expect(liveErrs.single['rule'], 'modules.projection_failed');
    expect(liveErrs.single['location'], 'prime');
    expect(liveErrs.single['field'], 'broken_rule');
    expect(liveErrs.single['reason'], contains('boom-rules'));

    // 2. Absent store (store == null)
    for (final sessionFlag in [false, true]) {
      final res = await runPrime(
        codec: runner.codec,
        registry: (runner as ConfiguredWorkflowRunner).registry,
        store: null,
        person: owner,
        personSource: 'flag',
        json: false,
        session: sessionFlag,
      );
      expect(res.code, 1, reason: 'absent session=$sessionFlag');
      expect(res.out, isEmpty, reason: 'absent session=$sessionFlag');
      expect(
        res.err,
        allOf(
          contains('modules.projection_failed'),
          contains('boom-rules'),
          contains('broken_rule'),
          contains('prime'),
        ),
        reason: 'absent session=$sessionFlag',
      );
    }
  });

  test('ModuleRule.text rejects blank text, newlines and control characters at load with modules.invalid_rule', () async {
    const yaml = '''
schema: 1
type: workflow
id: newsroom
modules: [bad-text]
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
        sections:
          - {id: body, name: Body, shape: prose}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    edges: [{id: finish, from: open, to: closed}]
''';
    for (final badText in [
      '',
      '   ',
      'Line one\n- [forged] fake rule',
      'Carriage\rreturn',
      'Escape\x1Bsequence',
      'Delete\x7Fchar',
      'C1\u0085control',
    ]) {
      final mod = WorkflowModule(
        id: 'bad-text',
        primeRules: [
          ModuleRule(
            id: 'bad_rule',
            after: 'stop_on_refusal',
            text: badText,
            applies: (_) => true,
          ),
        ],
      );
      await expectLater(
        () => loadWorkflow(project: source(yaml), modules: [mod]),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('modules.invalid_rule'),
              contains('bad-text'),
              contains('bad_rule'),
            ),
          ),
        ),
        reason: 'badText=${jsonEncode(badText)}',
      );
    }
  });
}

class _MainOnlyExternalCodec implements DocumentCodec {
  _MainOnlyExternalCodec(this._delegate);

  final DocumentCodec _delegate;

  @override
  Workflow get workflow => _delegate.workflow;

  @override
  Stored decode(String text, {bool allowDraftEdits = false}) =>
      _delegate.decode(text, allowDraftEdits: allowDraftEdits);

  @override
  String encode(Item item) => _delegate.encode(item);

  @override
  Map<String, String> computeLocks(Item item) => _delegate.computeLocks(item);

  @override
  Map<String, String> rawSections(Item item) => _delegate.rawSections(item);

  @override
  ParsedBody parseBody(String kind, String text, {int? format}) =>
      _delegate.parseBody(kind, text, format: format);

  @override
  List<DesignBlock> parseDesignBlocks(String designBody) =>
      _delegate.parseDesignBlocks(designBody);

  @override
  DesignSectionLines splitDesignSectionLines(String rawSectionText) =>
      _delegate.splitDesignSectionLines(rawSectionText);

  @override
  String renderDesignBlocks(List<DesignBlock> blocks) =>
      _delegate.renderDesignBlocks(blocks);

  @override
  String renderBody(Item item) => _delegate.renderBody(item);

  @override
  String sha256Hex(String value) => _delegate.sha256Hex(value);
}
