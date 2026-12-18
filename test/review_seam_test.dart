import 'package:dandori/src/checks.dart';
import 'package:dandori/src/engine.dart';
import 'package:dandori/src/workflow.dart';

import 'support/review_round.dart';

Workflow _seamWorkflow({
  Set<String> requiredFields = const {'review', 'payload'},
  Set<String> writesSections = const {},
  String? adviceSection,
  List<String> checks = const ['probe'],
  Map<String, EvidenceFieldSpec>? extraEvidence,
}) => Workflow(
  formatVersion: 2,
  summaryMaxScalarLength: 240,
  summaryFieldName: 'summary',
  fieldOrder: const [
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
  createAction: 'create',
  editAction: 'edit',
  editSectionField: 'section',
  importAction: 'import',
  lockExtraFields: const ['title', 'summary', 'identity'],
  identityLockFields: const ['format', 'id', 'kind', 'owner'],
  evidenceFields: {
    'section': const EvidenceFieldSpec(kind: EvidenceKind.editSectionTarget),
    'review': const EvidenceFieldSpec(
      kind: EvidenceKind.nonblankText,
      cliOption: 'review',
      placeholder: 'TEXT',
    ),
    'payload': const EvidenceFieldSpec(
      kind: EvidenceKind.structuredJson,
      cliOption: 'text-file',
      placeholder: 'FILE',
    ),
    ...?extraEvidence,
  },
  kinds: {
    'plan': KindSpec(
      name: 'plan',
      prefix: 'p',
      isRoot: true,
      allowedChildren: const {},
      directoryName: null,
      initialStatus: 'draft',
      bootstrapInitialStatuses: const {'draft'},
      liveStatuses: const {'draft', 'done'},
      closedStatuses: const {'done', 'dropped'},
      doneStatus: 'done',
      droppedStatus: 'dropped',
      canHaveChildrenIn: const {},
      hasOwner: true,
      sections: const [
        SectionSpec('Goal', SectionShape.prose),
        SectionSpec('Notes', SectionShape.prose),
      ],
      lockedSections: const {'Goal'},
      editRules: const [],
      transitions: {
        'complete': TransitionSpec(
          action: 'complete',
          from: const {'draft'},
          to: 'done',
          actor: ActorRole.author,
          requiredFields: requiredFields,
          writesSections: writesSections,
          adviceSection: adviceSection,
          checks: checks,
        ),
      },
    ),
  },
);

class _SimpleStore implements Store, Snapshot {
  _SimpleStore(this.codec);

  final DocumentCodec codec;
  final List<Stored> rows = [];
  int writes = 0;

  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) => use(this);

  @override
  Iterable<Stored> list() => rows;

  @override
  Stored? get(String id) =>
      rows.where((r) => r.item.fields['id'] == id).firstOrNull;

  @override
  Future<Stored> create(Item item) async {
    writes++;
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
    writes++;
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

Future<({Result result, _SimpleStore store, String id})> _runProbe(
  TransitionPrepareFn prepare, {
  Set<String> writesSections = const {},
}) async {
  final workflow = _seamWorkflow(writesSections: writesSections);
  final codec = MarkdownCodec(workflow: workflow);
  final registry = CheckRegistry({'probe': RegisteredCheck(prepare: prepare)});
  final engine = DandoriEngine(codec: codec, registry: registry);
  final store = _SimpleStore(codec);
  final terminal = Session();
  DateTime clock() => DateTime.utc(2028, 3, 1, 12, 0, 0);

  final created = await engine.run(
    [
      'create',
      '--kind',
      'plan',
      '--summary',
      'Seam guard test',
      '--text-file',
      '-',
      '--person',
      owner,
      '--json',
    ],
    store: store,
    now: clock,
    terminal: terminal,
    readText: (_) async => utf8.encode(
      '# Seam\n\n## Goal\n\nKeep seam narrow.\n\n## Notes\n\nNone.\n',
    ),
  );
  expect(created.code, 0, reason: created.out);
  final id = data(created)['id'] as String;
  final rev = store.get(id)!.revision;
  final writesBefore = store.writes;

  final result = await engine.run(
    [
      'complete',
      id,
      '--person',
      owner,
      '--revision',
      rev,
      '--review',
      'ok/1',
      '--text-file',
      '-',
      '--json',
    ],
    store: store,
    now: clock,
    terminal: terminal,
    readText: (_) async => utf8.encode('{}'),
  );
  expect(store.writes, writesBefore);
  return (result: result, store: store, id: id);
}

void main() {
  for (final key in ['action', 'to', 'person', 'agent', 'channel', 'at']) {
    test('prepare check cannot overwrite engine-owned key "$key"', () async {
      final run = await _runProbe(
        (_) => (
          eventFields: {key: 'forged', 'payload': <String, Object?>{}},
          sectionEdits: const {},
          extraResultData: const {},
          diagnostics: const [],
        ),
      );
      expect(run.result.code, 1);
      final errors = (jsonDecode(run.result.out) as Fields)['errors'] as List;
      expect((errors.first as Fields)['rule'], 'workflow.prepare_event_field');
    });
  }

  test(
    'prepare check cannot overwrite non-structured evidence field',
    () async {
      final run = await _runProbe(
        (_) => (
          eventFields: {'review': 'forged', 'payload': <String, Object?>{}},
          sectionEdits: const {},
          extraResultData: const {},
          diagnostics: const [],
        ),
      );
      expect(run.result.code, 1);
      final errors = (jsonDecode(run.result.out) as Fields)['errors'] as List;
      expect((errors.first as Fields)['rule'], 'workflow.prepare_event_field');
    },
  );

  test('prepare check cannot write an undeclared event key', () async {
    final run = await _runProbe(
      (_) => (
        eventFields: {'extra': 'forged', 'payload': <String, Object?>{}},
        sectionEdits: const {},
        extraResultData: const {},
        diagnostics: const [],
      ),
    );
    expect(run.result.code, 1);
    final errors = (jsonDecode(run.result.out) as Fields)['errors'] as List;
    expect((errors.first as Fields)['rule'], 'workflow.prepare_event_field');
  });

  test('prepare check cannot edit a section not in writesSections', () async {
    final run = await _runProbe(
      (_) => (
        eventFields: {'payload': <String, Object?>{}},
        sectionEdits: {'Notes': 'Unauthorized edit.'},
        extraResultData: const {},
        diagnostics: const [],
      ),
      writesSections: const {},
    );
    expect(run.result.code, 1);
    final errors = (jsonDecode(run.result.out) as Fields)['errors'] as List;
    expect((errors.first as Fields)['rule'], 'workflow.prepare_section_edit');
  });

  test('prepare check cannot edit a locked section', () async {
    final run = await _runProbe(
      (_) => (
        eventFields: {'payload': <String, Object?>{}},
        sectionEdits: {'Goal': 'Tampered goal.'},
        extraResultData: const {},
        diagnostics: const [],
      ),
      writesSections: const {'Notes'},
    );
    expect(run.result.code, 1);
    final errors = (jsonDecode(run.result.out) as Fields)['errors'] as List;
    expect((errors.first as Fields)['rule'], 'workflow.prepare_section_edit');
  });

  for (final key in ['id', 'status', 'revision', 'preview', 'note']) {
    test('prepare check cannot overwrite engine result key "$key"', () async {
      final run = await _runProbe(
        (_) => (
          eventFields: {'payload': <String, Object?>{}},
          sectionEdits: const {},
          extraResultData: {key: 'forged'},
          diagnostics: const [],
        ),
      );
      expect(run.result.code, 1);
      final errors = (jsonDecode(run.result.out) as Fields)['errors'] as List;
      expect((errors.first as Fields)['rule'], 'workflow.result_field');
    });

    test(
      'augmentPrompt hook cannot overwrite engine result key "$key"',
      () async {
        final workflow = _seamWorkflow(
          requiredFields: const {'review'},
          checks: const ['augment'],
        );
        final codec = MarkdownCodec(workflow: workflow);
        final registry = CheckRegistry({
          'augment': RegisteredCheck(
            augmentPrompt: (_) =>
                (promptSection: null, extraResultData: {key: 'forged'}),
          ),
        });
        final engine = DandoriEngine(codec: codec, registry: registry);
        final store = _SimpleStore(codec);
        final terminal = Session();
        DateTime clock() => DateTime.utc(2028, 3, 1, 12, 0, 0);

        final created = await engine.run(
          [
            'create',
            '--kind',
            'plan',
            '--summary',
            'Augment seam test',
            '--text-file',
            '-',
            '--person',
            owner,
            '--json',
          ],
          store: store,
          now: clock,
          terminal: terminal,
          readText: (_) async => utf8.encode(
            '# Seam\n\n## Goal\n\nKeep seam narrow.\n\n## Notes\n\nNone.\n',
          ),
        );
        expect(created.code, 0, reason: created.out);
        final id = data(created)['id'] as String;
        final rev = store.get(id)!.revision;
        final writesBefore = store.writes;

        final result = await engine.run(
          [
            'complete',
            id,
            '--person',
            owner,
            '--revision',
            rev,
            '--review',
            'ok/1',
            '--json',
          ],
          store: store,
          now: clock,
          terminal: terminal,
          readText: (_) async => const [],
        );
        expect(result.code, 1);
        expect(store.writes, writesBefore);
        final errors = (jsonDecode(result.out) as Fields)['errors'] as List;
        expect((errors.first as Fields)['rule'], 'workflow.result_field');
      },
    );
  }

  test(
    'validateWorkflow rejects multiple structuredJson fields on one transition',
    () {
      final workflow = _seamWorkflow(
        requiredFields: const {'payload', 'second_payload'},
        checks: const [],
        extraEvidence: const {
          'second_payload': EvidenceFieldSpec(
            kind: EvidenceKind.structuredJson,
            cliOption: 'text-file',
            placeholder: 'FILE',
          ),
        },
      );
      expect(
        () => defaultCheckRegistry.validateWorkflow(workflow),
        throwsFormatException,
      );
    },
  );

  test(
    'validateWorkflow rejects terminalConfirm combined with structured input',
    () {
      final workflow = _seamWorkflow(
        requiredFields: const {'payload'},
        checks: const ['terminalConfirm'],
      );
      expect(
        () => defaultCheckRegistry.validateWorkflow(workflow),
        throwsFormatException,
      );
    },
  );

  test('validateWorkflow rejects locked or unknown writesSections', () {
    final lockedWorkflow = _seamWorkflow(
      writesSections: const {'Goal'},
      checks: const [],
    );
    expect(
      () => defaultCheckRegistry.validateWorkflow(lockedWorkflow),
      throwsFormatException,
    );

    final unknownWorkflow = _seamWorkflow(
      writesSections: const {'Missing'},
      checks: const [],
    );
    expect(
      () => defaultCheckRegistry.validateWorkflow(unknownWorkflow),
      throwsFormatException,
    );
  });

  test(
    'validateWorkflow rejects adviceSection omitted from writesSections',
    () {
      final workflow = _seamWorkflow(
        writesSections: const {},
        adviceSection: 'Notes',
        checks: const [],
      );
      expect(
        () => defaultCheckRegistry.validateWorkflow(workflow),
        throwsFormatException,
      );
    },
  );
}
