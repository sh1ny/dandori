import 'dart:convert';

import 'package:dandori/src/checks.dart';
import 'package:dandori/src/discovery.dart';
import 'package:dandori/src/engine.dart';
import 'package:dandori/src/graph.dart';
import 'package:dandori/src/integrity.dart';
import 'package:dandori/src/workflow.dart';

import 'support/session.dart';

/// A second workflow with completely renamed kinds, statuses, actions,
/// channels, and evidence fields to verify nothing is hardwired in the engine,
/// integrity replay, graph validation, or discovery.
const Workflow _customWorkflow = Workflow(
  formatVersion: 1,
  summaryMaxScalarLength: 240,
  summaryFieldName: 'summary',
  fieldOrder: [
    'format',
    'id',
    'kind',
    'status',
    'summary',
    'owner',
    'assignee',
    'parent',
    'depends',
    'design',
    'history',
    'locks',
  ],
  cliChannel: 'tool',
  bootstrapChannel: 'seed',
  createAction: 'open',
  editAction: 'patch',
  editSectionField: 'target',
  importAction: 'sync',
  lockExtraFields: ['title', 'summary', 'identity'],
  identityLockFields: ['format', 'id', 'kind', 'owner'],
  evidenceFields: {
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
    'trust': EvidenceFieldSpec(
      kind: EvidenceKind.constantString,
      constantValue: 'local',
    ),
    'approved_at': EvidenceFieldSpec(kind: EvidenceKind.passPosition),
    'digests': EvidenceFieldSpec(kind: EvidenceKind.locksMap),
    'target': EvidenceFieldSpec(kind: EvidenceKind.editSectionTarget),
    'parts': EvidenceFieldSpec(kind: EvidenceKind.orderedSectionList),
  },
  kinds: {
    'proposal': KindSpec(
      name: 'proposal',
      prefix: 'r',
      isRoot: true,
      allowedChildren: {'unit'},
      directoryName: null,
      initialStatus: 'new',
      bootstrapInitialStatuses: {'new'},
      liveStatuses: {'new', 'queued', 'verified', 'live'},
      closedStatuses: {'closed', 'void'},
      doneStatus: 'closed',
      droppedStatus: 'void',
      canHaveChildrenIn: {'live'},
      sections: [
        SectionSpec('Goal', SectionShape.prose),
        SectionSpec('Blueprint', SectionShape.designBlocks),
        SectionSpec('Checks', SectionShape.bulletList),
        SectionSpec('Questions', SectionShape.openQuestions),
        SectionSpec('Log', SectionShape.prose),
      ],
      lockedSections: {'Goal', 'Blueprint', 'Checks', 'Questions'},
      hasOwner: true,
      allowsAssignee: false,
      allowsDepends: false,
      allowsDependencyTarget: false,
      allowsDesignRefs: false,
      importableStatuses: {'new'},
      importActor: ActorRole.directPerson,
      importRequiredFields: {'note', 'parts'},
      editRules: [
        EditRule(
          statuses: {'new'},
          actor: ActorRole.author,
          allowAnySection: true,
          allowDesignBlock: true,
          allowSummary: true,
        ),
        EditRule(
          statuses: {'live'},
          actor: ActorRole.author,
          sections: {'Log'},
        ),
      ],
      transitions: {
        'propose': TransitionSpec(
          action: 'propose',
          from: {'new'},
          to: 'queued',
          recordsAuthorship: true,
          actor: ActorRole.author,
          checks: ['structuralValid'],
        ),
        'approve': TransitionSpec(
          action: 'approve',
          from: {'queued'},
          to: 'verified',
          actor: ActorRole.reviewer,
          requiredFields: {'verdict', 'digests'},
          lockEffect: LockEffect.computeAndSet,
          checks: ['noBlockingQuestions', 'distinctReviewer'],
        ),
        'ratify': TransitionSpec(
          action: 'ratify',
          from: {'verified'},
          to: 'live',
          grantsChildren: true,
          successNote: 'Ratified locally.',
          actor: ActorRole.owner,
          requiredFields: {'approved_at', 'trust'},
          checks: [
            'locksMatchLatestPass',
            'immediatelyAfterPass',
            'terminalConfirm',
          ],
        ),
        'complete': TransitionSpec(
          action: 'complete',
          from: {'live'},
          to: 'closed',
          actor: ActorRole.owner,
          requiredFields: {'note'},
          checks: ['parentChildrenComplete'],
        ),
      },
    ),
    'unit': KindSpec(
      name: 'unit',
      prefix: 'u',
      isRoot: false,
      allowedChildren: {},
      directoryName: 'units',
      initialStatus: 'ready',
      bootstrapInitialStatuses: {'ready'},
      liveStatuses: {'ready', 'running', 'paused'},
      closedStatuses: {'closed', 'void'},
      doneStatus: 'closed',
      droppedStatus: 'void',
      activeStatus: 'running',
      blockedStatus: 'paused',
      canHaveChildrenIn: {},
      descriptionSection: 'Detail',
      sections: [
        SectionSpec('Detail', SectionShape.prose),
        SectionSpec('Checks', SectionShape.bulletList),
        SectionSpec('Log', SectionShape.prose),
      ],
      hasOwner: false,
      allowsAssignee: true,
      allowsDepends: true,
      allowsDependencyTarget: true,
      allowsDesignRefs: true,
      editRules: [
        EditRule(
          statuses: {'ready'},
          actor: ActorRole.authorOrOwner,
          sections: {'Detail', 'Checks'},
        ),
        EditRule(
          statuses: {'ready', 'running', 'paused'},
          actor: ActorRole.assignee,
          sections: {'Log'},
        ),
      ],
      transitions: {
        'begin': TransitionSpec(
          action: 'begin',
          from: {'ready'},
          to: 'running',
          actor: ActorRole.assignee,
          checks: ['noBlockedAncestor', 'allDependenciesDone'],
        ),
        'complete': TransitionSpec(
          action: 'complete',
          from: {'running'},
          to: 'closed',
          actor: ActorRole.assignee,
          requiredFields: {'note'},
          checks: ['noBlockedAncestor'],
        ),
      },
    ),
  },
);

class _CustomMemoryStore implements Store, Snapshot {
  _CustomMemoryStore(this.codec);

  final DocumentCodec codec;
  final List<Stored> rows = [];

  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) => use(this);

  @override
  Iterable<Stored> list() => rows;

  @override
  Stored? get(String id) =>
      rows.where((r) => r.item.fields['id'] == id).firstOrNull;

  @override
  Future<Stored> create(Item item) async {
    final encoded = codec.encode(item);
    final stored = (
      item: item,
      revision: codec.sha256Hex(encoded),
      changed: const <String>[],
    );
    rows.add(stored);
    return stored;
  }

  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async {
    final idx = rows.indexWhere((r) => r.item.fields['id'] == id);
    final encoded = codec.encode(item);
    final stored = (
      item: item,
      revision: codec.sha256Hex(encoded),
      changed: const <String>[],
    );
    return rows[idx] = stored;
  }
}

class _FakeTerminal implements Terminal {
  @override
  bool interactive = true;
  String? answer;

  @override
  Future<String?> confirm(String prompt) async => answer;
}

void main() {
  test('a completely renamed custom workflow runs end-to-end without hardwired names', () async {
    const codec = MarkdownCodec(
      workflow: _customWorkflow,
      validateRecord: assertRecordIntegrity,
    );
    final engine = DandoriEngine(codec: codec);
    final store = _CustomMemoryStore(codec);
    final terminal = _FakeTerminal();
    final clock = () => DateTime.utc(2028, 3, 1, 12, 0, 0);

    Future<Result> run(List<String> args, {String? text}) => engine.run(
      [...args, '--json'],
      store: store,
      now: clock,
      terminal: terminal,
      readText: (_) async => utf8.encode(text ?? ''),
    );

    const proposalBody = '''# Custom proposal

## Goal

Ship with custom names.

## Blueprint

### [core] Core

Use table rules.

## Checks

- Works end to end.

## Questions

None.

## Log

None.
''';

    final created = await run([
      'open',
      '--kind',
      'proposal',
      '--summary',
      'Renamed workflow',
      '--text-file',
      '-',
      '--person',
      'alex',
      '--agent',
      'writer',
    ], text: proposalBody);
    expect(created.code, 0, reason: created.out);
    final proposalId = (jsonDecode(created.out)['data'] as Map)['id'] as String;
    expect(proposalId, startsWith('r-'));

    // Next guidance on new proposal suggests author action 'propose' without hardwiring owner.
    final shownDraft = await run(['show', proposalId]);
    expect(shownDraft.code, 0);
    final draftNext =
        (jsonDecode(shownDraft.out)['data'] as Map)['next'] as String;
    expect(draftNext, contains('propose'));
    expect(draftNext, contains('<author>'));

    String rev(String id) => store.get(id)!.revision;

    // Exercise renamed import ('sync') with renamed evidence option ('--note').
    final currentDraft = store.get(proposalId)!;
    final editedDraft = (
      fields: currentDraft.item.fields,
      title: currentDraft.item.title,
      sections: {...currentDraft.item.sections, 'Goal': 'Ship with sync.'},
    );
    store.rows[0] = (
      item: editedDraft,
      revision: codec.sha256Hex(codec.encode(editedDraft)),
      changed: const ['Goal'],
    );
    final synced = await run([
      'sync',
      proposalId,
      '--person',
      'alex',
      '--note',
      'Imported hand edit',
    ]);
    expect(synced.code, 0, reason: synced.out);
    final syncEvent =
        (store.get(proposalId)!.item.fields['history'] as List).last
            as Map<String, Object?>;
    expect(syncEvent['action'], 'sync');
    expect(syncEvent['note'], 'Imported hand edit');
    expect(syncEvent['parts'], ['Goal']);

    // Exercise replace trimming leading and trailing blank lines.
    final patched = await run([
      'replace',
      proposalId,
      '--person',
      'alex',
      '--revision',
      rev(proposalId),
      '--section',
      'Log',
      '--text-file',
      '-',
    ], text: '\n\nTrimmed note.\n\n');
    expect(patched.code, 0, reason: patched.out);
    expect(store.get(proposalId)!.item.sections['Log'], 'Trimmed note.');

    // Propose, approve, ratify (interactive), create unit, begin, complete unit, complete proposal.
    expect(
      (await run([
        'propose',
        proposalId,
        '--person',
        'alex',
        '--agent',
        'writer',
        '--revision',
        rev(proposalId),
      ])).code,
      0,
    );
    expect(
      (await run([
        'approve',
        proposalId,
        '--person',
        'alex',
        '--agent',
        'checker',
        '--revision',
        rev(proposalId),
        '--verdict',
        'ok/1',
      ])).code,
      0,
    );
    terminal.answer = 'ratify $proposalId';
    final ratified = await run([
      'ratify',
      proposalId,
      '--person',
      'alex',
      '--revision',
      rev(proposalId),
    ]);
    expect(ratified.code, 0, reason: ratified.out);
    expect(ratified.out, contains('Ratified locally.'));

    const unitBody = '''# First unit

## Detail

Do the step.

## Checks

- Done.

## Log

None.
''';
    final createdUnit = await run([
      'open',
      '--kind',
      'unit',
      '--parent',
      proposalId,
      '--summary',
      'Unit summary',
      '--text-file',
      '-',
      '--person',
      'alex',
      '--design',
      '$proposalId#core',
    ], text: unitBody);
    expect(createdUnit.code, 0, reason: createdUnit.out);
    final unitId = (jsonDecode(createdUnit.out)['data'] as Map)['id'] as String;
    expect(unitId, startsWith('u-'));

    final graph = analyzeGraph(store.list(), codec);
    expect(graph.isValid, isTrue);
    expect(isTaskReady(graph, unitId), isTrue);

    final nextUnit = await run(['next']);
    expect(nextUnit.code, 0, reason: nextUnit.out);
    expect((jsonDecode(nextUnit.out)['data'] as Map)['id'], unitId);

    expect(
      (await run([
        'begin',
        unitId,
        '--person',
        'alex',
        '--revision',
        rev(unitId),
      ])).code,
      0,
    );
    expect(
      (await run([
        'complete',
        unitId,
        '--person',
        'alex',
        '--revision',
        rev(unitId),
        '--note',
        'Unit verified',
      ])).code,
      0,
    );

    final nextAfterUnit = await run(['next']);
    expect(nextAfterUnit.code, 0, reason: nextAfterUnit.out);
    final noReadyData = jsonDecode(nextAfterUnit.out)['data'] as Map;
    expect(noReadyData['item'], isNull);
    final waitingParent = (noReadyData['parents'] as List).single as Map;
    expect(waitingParent['id'], proposalId);
    expect(waitingParent['prerequisite'], isNull);
    expect(waitingParent['command'], contains('complete'));
    expect(waitingParent['command'], contains('--note'));

    expect(
      (await run([
        'complete',
        proposalId,
        '--person',
        'alex',
        '--revision',
        rev(proposalId),
        '--note',
        'Proposal verified',
      ])).code,
      0,
    );
    expect((await run(['check'])).code, 0);
  });

  test('workflow referencing an unknown check name is rejected', () {
    const brokenWorkflow = Workflow(
      formatVersion: 1,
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
      ],
      cliChannel: 'cli',
      bootstrapChannel: 'bootstrap',
      createAction: 'create',
      editAction: 'edit',
      editSectionField: 'section',
      importAction: 'import',
      lockExtraFields: ['title', 'summary', 'identity'],
      identityLockFields: ['format', 'id', 'kind', 'owner'],
      evidenceFields: {},
      kinds: {
        'plan': KindSpec(
          name: 'plan',
          prefix: 'p',
          isRoot: true,
          allowedChildren: {},
          directoryName: null,
          initialStatus: 'draft',
          bootstrapInitialStatuses: {'draft'},
          liveStatuses: {'draft'},
          closedStatuses: {'done', 'dropped'},
          doneStatus: 'done',
          droppedStatus: 'dropped',
          canHaveChildrenIn: {},
          sections: [SectionSpec('Why', SectionShape.prose)],
          hasOwner: true,
          editRules: [],
          transitions: {
            'submit': TransitionSpec(
              action: 'submit',
              from: {'draft'},
              to: 'done',
              actor: ActorRole.author,
              checks: ['misspelledCheckName'],
            ),
          },
        ),
      },
    );
    expect(
      () => defaultCheckRegistry.validateWorkflow(brokenWorkflow),
      throwsFormatException,
    );
  });

  test('workflow action colliding with a built-in command is rejected', () {
    const shadowedWorkflow = Workflow(
      formatVersion: 1,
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
      ],
      cliChannel: 'cli',
      bootstrapChannel: 'bootstrap',
      createAction: 'create',
      editAction: 'edit',
      editSectionField: 'section',
      importAction: 'import',
      lockExtraFields: ['title', 'summary', 'identity'],
      identityLockFields: ['format', 'id', 'kind', 'owner'],
      evidenceFields: {},
      kinds: {
        'plan': KindSpec(
          name: 'plan',
          prefix: 'p',
          isRoot: true,
          allowedChildren: {},
          directoryName: null,
          initialStatus: 'draft',
          bootstrapInitialStatuses: {'draft'},
          liveStatuses: {'draft'},
          closedStatuses: {'done', 'dropped'},
          doneStatus: 'done',
          droppedStatus: 'dropped',
          canHaveChildrenIn: {},
          sections: [SectionSpec('Why', SectionShape.prose)],
          hasOwner: true,
          editRules: [],
          transitions: {
            'list': TransitionSpec(
              action: 'list',
              from: {'draft'},
              to: 'done',
              actor: ActorRole.author,
            ),
          },
        ),
      },
    );
    expect(
      () => defaultCheckRegistry.validateWorkflow(shadowedWorkflow),
      throwsFormatException,
    );
  });

  test('workflow transition colliding with createAction is rejected', () {
    const collidingWorkflow = Workflow(
      formatVersion: 1,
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
      ],
      cliChannel: 'cli',
      bootstrapChannel: 'bootstrap',
      createAction: 'create',
      editAction: 'edit',
      editSectionField: 'section',
      importAction: 'import',
      lockExtraFields: ['title', 'summary', 'identity'],
      identityLockFields: ['format', 'id', 'kind', 'owner'],
      evidenceFields: {},
      kinds: {
        'plan': KindSpec(
          name: 'plan',
          prefix: 'p',
          isRoot: true,
          allowedChildren: {},
          directoryName: null,
          initialStatus: 'draft',
          bootstrapInitialStatuses: {'draft'},
          liveStatuses: {'draft'},
          closedStatuses: {'done', 'dropped'},
          doneStatus: 'done',
          droppedStatus: 'dropped',
          canHaveChildrenIn: {},
          sections: [SectionSpec('Why', SectionShape.prose)],
          hasOwner: true,
          editRules: [],
          transitions: {
            'create': TransitionSpec(
              action: 'create',
              from: {'draft'},
              to: 'done',
              actor: ActorRole.author,
            ),
          },
        ),
      },
    );
    expect(
      () => defaultCheckRegistry.validateWorkflow(collidingWorkflow),
      throwsFormatException,
    );
  });

  test('bootstrap event after a cli event is rejected during replay', () {
    final draft = plan(status: 'draft');
    history(draft).add({
      'action': 'submit',
      'to': 'review',
      'person': owner,
      'agent': author,
      'channel': 'bootstrap',
      'at': date,
    });
    final updated = change(draft, fields: {'status': 'review'});
    expect(() => decodeMarkdown(document(updated)), throwsFormatException);
  });

  test(
    'one invalid record does not hide valid items in show or list',
    () async {
      final s = Session([
        plan(),
        work(first),
        plan(
          id: otherPlan,
          status: 'done',
        ), // invalid: done plan with no done child
      ]);

      // Valid plan and its child can still be shown.
      final shown = await s.run(['show', first]);
      expect(data(shown)['id'], first);

      // The invalid plan itself is refused by show.
      await s.run(['show', otherPlan], code: 1);

      // list still returns every item, marking the invalid one with its diagnostics.
      final listed = await runDandori(
        ['list', '--json'],
        store: s.store,
        now: () => s.now,
        terminal: s,
        readText: (_) async => const [],
      );
      expect(listed.code, 1);
      final decoded = jsonDecode(listed.out) as Map<String, Object?>;
      expect(decoded['ok'], isFalse);
      final items = ((decoded['data'] as Map<String, Object?>)['items'] as List)
          .cast<Map<String, Object?>>();
      expect(items.map((r) => r['id']), [planId, first, otherPlan]);
      final badRow = items.singleWhere((r) => r['id'] == otherPlan);
      expect(badRow['errors'], isNotEmpty);
    },
  );
}
