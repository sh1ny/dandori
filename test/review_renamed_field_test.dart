import 'package:dandori/src/engine.dart';
import 'package:dandori/src/integrity.dart';
import 'package:dandori/src/workflow.dart';

import 'support/review_round.dart';

const Workflow _renamedReviewWorkflow = Workflow(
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
          verdictRole: VerdictRole.request,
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
        'ratify': TransitionSpec(
          action: 'ratify',
          from: {'verified'},
          to: 'live',
          grantsChildren: true,
          actor: ActorRole.owner,
          requiredFields: {'approved_at', 'trust'},
          checks: [
            'locksMatchLatestPass',
            'immediatelyAfterPass',
            'terminalConfirm',
            'reviewAdvice',
          ],
        ),
      },
    ),
  },
);

class _CodecMemoryStore implements Store, Snapshot {
  _CodecMemoryStore(this.codec);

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

void main() {
  test('reviewVerdict resolves renamed structuredJson field, verdict actions, and advice section', () async {
    const codec = MarkdownCodec(
      workflow: _renamedReviewWorkflow,
      validateRecord: assertRecordIntegrity,
    );
    final engine = DandoriEngine(codec: codec);
    final store = _CodecMemoryStore(codec);
    final terminal = Session();
    DateTime clock() => DateTime.utc(2028, 3, 1, 12, 0, 0);

    Future<Result> run(List<String> args, {String? text}) => engine.run(
      [...args, '--json'],
      store: store,
      now: clock,
      terminal: terminal,
      readText: (_) async => utf8.encode(text ?? ''),
    );

    final created = await run(
      [
        'open',
        '--kind',
        'proposal',
        '--summary',
        'Custom review names',
        '--text-file',
        '-',
        '--person',
        owner,
        '--agent',
        author,
      ],
      text: '# Custom proposal\n\n## Goal\n\nDeliver packets.\n\n## Scratch\n\nKeep scratch untouched.\n\n## Log\n\nNone.\n',
    );
    expect(created.code, 0, reason: created.out);
    final id = data(created)['id'] as String;

    final proposed = await run([
      'propose',
      id,
      '--person',
      owner,
      '--agent',
      author,
      '--revision',
      store.get(id)!.revision,
    ]);
    expect(proposed.code, 0, reason: proposed.out);

    final p1 = data(await run(['inspect', id]));
    final blocker = finding(at: citation(unit: 'Goal', line: 3));
    final advice = finding(
      severity: 'suggestion',
      kind: 'other',
      effect: 'Clarify packet wording.',
      at: citation(unit: 'Goal', line: 3),
    );
    final round1Payload = {
      'id': id,
      'revision': p1['revision'],
      'submit': p1['submit'],
      'round': 1,
      'findings': [blocker, advice],
      'decisions': <Fields>[],
    };

    // Opposite verdict error names the renamed request action ("return"), not "request".
    final wrongApprove = await run([
      'approve',
      id,
      '--person',
      owner,
      '--agent',
      reviewer,
      '--revision',
      p1['revision'] as String,
      '--verdict',
      'check/1',
      '--text-file',
      '-',
    ], text: jsonEncode(round1Payload));
    expect(wrongApprove.code, 1);
    final wrongApproveErr =
        ((jsonDecode(wrongApprove.out) as Fields)['errors'] as List).first
            as Fields;
    expect(wrongApproveErr['field'], 'audit_payload');
    expect(wrongApproveErr['reason'], contains('"return"'));

    final returned = await run([
      'return',
      id,
      '--person',
      owner,
      '--agent',
      reviewer,
      '--revision',
      p1['revision'] as String,
      '--note',
      'Address blocker',
      '--text-file',
      '-',
    ], text: jsonEncode(round1Payload));
    expect(returned.code, 0, reason: returned.out);
    final afterReturn = store.get(id)!.item;
    final returnEvent = history(afterReturn).last;
    expect(returnEvent.containsKey('audit_payload'), isTrue);
    expect(returnEvent.containsKey('report'), isFalse);
    expect(afterReturn.sections['Scratch'], 'Keep scratch untouched.');
    expect(afterReturn.sections['Log'], contains('1.2'));

    // Re-decode from Markdown to prove replay reads "audit_payload", not "report".
    final decoded = codec.decode(codec.encode(afterReturn)).item;
    expect(decoded.fields['history'], afterReturn.fields['history']);

    // Re-propose and approve cleanly.
    final reproposed = await run([
      'propose',
      id,
      '--person',
      owner,
      '--agent',
      author,
      '--revision',
      store.get(id)!.revision,
    ]);
    expect(reproposed.code, 0, reason: reproposed.out);

    final p2 = data(await run(['inspect', id]));
    final round2Payload = {
      'id': id,
      'revision': p2['revision'],
      'submit': p2['submit'],
      'round': 2,
      'findings': <Fields>[],
      'decisions': [decision('1.1', 'resolved')],
    };

    // Opposite verdict error names the renamed pass action ("approve"), not "pass".
    final wrongReturn = await run([
      'return',
      id,
      '--person',
      owner,
      '--agent',
      reviewer,
      '--revision',
      p2['revision'] as String,
      '--note',
      'Should approve',
      '--text-file',
      '-',
    ], text: jsonEncode(round2Payload));
    expect(wrongReturn.code, 1);
    final wrongReturnErr =
        ((jsonDecode(wrongReturn.out) as Fields)['errors'] as List).first
            as Fields;
    expect(wrongReturnErr['field'], 'audit_payload');
    expect(wrongReturnErr['reason'], contains('"approve"'));

    final approved = await run([
      'approve',
      id,
      '--person',
      owner,
      '--agent',
      reviewer,
      '--revision',
      p2['revision'] as String,
      '--verdict',
      'check/2',
      '--text-file',
      '-',
    ], text: jsonEncode(round2Payload));
    expect(approved.code, 0, reason: approved.out);
    final afterApprove = store.get(id)!.item;
    expect(history(afterApprove).last.containsKey('audit_payload'), isTrue);
    expect(history(afterApprove).last.containsKey('report'), isFalse);

    // Ratify presents advice from replayed "audit_payload" history.
    terminal.answer = 'ratify $id';
    final ratified = await run([
      'ratify',
      id,
      '--person',
      owner,
      '--revision',
      store.get(id)!.revision,
    ]);
    expect(ratified.code, 0, reason: ratified.out);
    expect(rows(data(ratified), 'advice').map((e) => e['id']), ['1.2']);
    expect((await run(['check'])).code, 0);
  });
}
