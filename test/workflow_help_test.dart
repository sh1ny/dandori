import 'package:dandori/src/engine.dart';
import 'package:dandori/src/workflow.dart';

import 'support/native.dart';

const _publishing = Workflow(
  formatVersion: 1,
  summaryMaxScalarLength: 180,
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
  cliChannel: 'desk',
  bootstrapChannel: 'seed',
  createAction: 'compose',
  editAction: 'amend',
  editSectionField: 'part',
  importAction: 'sync',
  lockExtraFields: ['title', 'summary', 'identity'],
  identityLockFields: ['format', 'id', 'kind', 'owner'],
  evidenceFields: {
    'part': EvidenceFieldSpec(kind: EvidenceKind.editSectionTarget),
    'ticket': EvidenceFieldSpec(
      kind: EvidenceKind.nonblankText,
      cliOption: 'citation',
      placeholder: 'SOURCE',
    ),
    'comment': EvidenceFieldSpec(
      kind: EvidenceKind.nonblankText,
      cliOption: 'explanation',
      placeholder: 'TEXT',
    ),
  },
  kinds: {
    'article': KindSpec(
      name: 'article',
      prefix: 'a',
      isRoot: true,
      allowedChildren: {},
      directoryName: null,
      initialStatus: 'writing',
      bootstrapInitialStatuses: {'writing'},
      liveStatuses: {'writing'},
      closedStatuses: {'published', 'discarded'},
      doneStatus: 'published',
      droppedStatus: 'discarded',
      canHaveChildrenIn: {},
      hasOwner: true,
      sections: [SectionSpec('Copy', SectionShape.prose)],
      editRules: [],
      transitions: {
        'publish': TransitionSpec(
          action: 'publish',
          from: {'writing'},
          to: 'published',
          actor: ActorRole.reviewer,
          requiredFields: {'ticket'},
        ),
        'discard': TransitionSpec(
          action: 'discard',
          from: {'writing'},
          to: 'discarded',
          actor: ActorRole.owner,
          requiredFields: {'comment'},
        ),
      },
    ),
  },
);

void main() {
  test('installed help works before the first project exists', () async {
    final root = await sandbox();
    final result = await cli(root, ['--help']);
    expect(result.err, isEmpty);
    expect(await root.list().toList(), isEmpty);
    for (final name in [
      'plan',
      'epic',
      'story',
      'task',
      'create',
      'submit',
      'review',
      'request',
      'pass',
      'accept',
      'finish',
      'start',
      'block',
      'resume',
      '--reason',
      '--review',
      '--text-file',
    ]) {
      expect(result.out, contains(name));
    }
  });

  test('help follows renamed actions, actors and CLI option names without a review step', () async {
    final s = Session();
    final engine = DandoriEngine(
      codec: const MarkdownCodec(workflow: _publishing),
    );
    Future<Result> run(String command) => engine.run(
      [command],
      store: s.store,
      now: () => s.now,
      terminal: s,
      readText: (_) => fail('Unexpected input'),
    );
    final help = await run('--help');
    expect(help.code, 0, reason: help.err);
    expect(help.err, isEmpty);
    expect(help.out, contains('article'));
    expect(help.out, contains('compose'));
    final lines = const LineSplitter().convert(help.out.toLowerCase());
    for (final (action, role, option) in [
      ('publish', 'reviewer', '--citation'),
      ('discard', 'owner', '--explanation'),
    ]) {
      expect(
        lines,
        contains(allOf(contains(action), contains(role), contains(option))),
      );
    }
    expect(help.out, contains('--plan'));
    expect(
      help.out.replaceAll(RegExp(r'--plan\b'), ''),
      isNot(
        matches(
          RegExp(
            r'\b(plan|epic|story|task|pass|request|review|accept)\b|--reason\b',
          ),
        ),
      ),
    );
    expect((await run('review')).code, 2);
    expect(s.store.writes, 0);
    expect(s.prompts, isEmpty);
  });
}
