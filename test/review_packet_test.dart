import 'package:dandori/src/engine.dart';
import 'package:dandori/src/workflow.dart';

import 'support/review_round.dart';

const _plain = Workflow(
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
  createAction: 'create',
  editAction: 'edit',
  editSectionField: 'section',
  importAction: 'import',
  lockExtraFields: ['title', 'summary', 'identity'],
  identityLockFields: ['format', 'id', 'kind', 'owner'],
  evidenceFields: {
    'section': EvidenceFieldSpec(kind: EvidenceKind.editSectionTarget),
    'review': EvidenceFieldSpec(
      kind: EvidenceKind.nonblankText,
      cliOption: 'review',
      placeholder: 'TEXT',
    ),
    'locks': EvidenceFieldSpec(kind: EvidenceKind.locksMap),
  },
  kinds: {
    'plan': KindSpec(
      name: 'plan',
      prefix: 'p',
      isRoot: true,
      allowedChildren: {},
      directoryName: null,
      initialStatus: 'draft',
      bootstrapInitialStatuses: {'draft'},
      liveStatuses: {'draft', 'review', 'passed'},
      closedStatuses: {'done', 'dropped'},
      doneStatus: 'done',
      droppedStatus: 'dropped',
      canHaveChildrenIn: {},
      hasOwner: true,
      sections: [SectionSpec('Goal', SectionShape.prose)],
      lockedSections: {'Goal'},
      editRules: [],
      transitions: {
        'submit': TransitionSpec(
          action: 'submit',
          from: {'draft'},
          to: 'review',
          actor: ActorRole.author,
          recordsAuthorship: true,
        ),
        'pass': TransitionSpec(
          action: 'pass',
          from: {'review'},
          to: 'passed',
          actor: ActorRole.reviewer,
          requiredFields: {'review', 'locks'},
          lockEffect: LockEffect.computeAndSet,
          checks: ['distinctReviewer'],
        ),
      },
    ),
  },
);

void main() {
  test('format 2 alone does not require Risk or a structured report', () async {
    final s = Session();
    final engine = DandoriEngine(codec: const MarkdownCodec(workflow: _plain));
    Future<Fields> run(List<String> args) async {
      final result = await engine.run(
        [
          ...args,
          '--person',
          owner,
          '--agent',
          args.first == 'pass' ? reviewer : author,
          '--json',
        ],
        store: s.store,
        now: () => s.now,
        terminal: s,
        readText: (path) async {
          expect(args.first, 'create');
          expect(path, '-');
          return utf8.encode('# Dispatch\n\n## Goal\n\nTrack parcels.\n');
        },
      );
      expect(result.code, 0, reason: result.out);
      return data(result);
    }

    final draft = await run([
      'create',
      '--kind',
      'plan',
      '--summary',
      'Track parcels',
      '--text-file',
      '-',
    ]);
    final id = draft['id'] as String;
    final submitted = await run([
      'submit',
      id,
      '--revision',
      draft['revision'] as String,
    ]);
    await run([
      'pass',
      id,
      '--revision',
      submitted['revision'] as String,
      '--review',
      'desk/42',
    ]);
    final item = s.item(id);
    expect(item.fields['format'], 2);
    expect(item.sections, {'Goal': 'Track parcels.'});
    expect(item.fields['status'], 'passed');
    final pass = history(item).last;
    expect(pass['action'], 'pass');
    expect(pass['review'], 'desk/42');
    expect(pass.containsKey('report'), isFalse);
    expect(item.fields['locks'], locks(item));
  });

  test(
    'round one addresses reviewed text and excludes Notes in both views',
    () async {
      final s = Session([
        change(reviewPlan(), text: {'Notes': 'Do not forward'}),
      ]);
      final p = await packet(s);
      final plain = (await s.run(['review', planId], json: false)).out;
      for (final entry in report(s).entries.take(4)) {
        expect(p[entry.key], entry.value);
        expect(plain, contains(entry.value.toString()));
      }
      final lines = rows(p, 'lines');
      for (final entry in {
        'title': 'Parcel tracking',
        'summary': 'Track shipments',
        'Why': 'Find delayed parcels.',
        'What': 'Read delivery events.',
        'Risk': 'Users: Parcel clerks',
        'Plan': 'Start locally.',
        'Design#db': 'Keep the receipt.',
        'Acceptance': '- A parcel has a receipt.',
        'Open questions': 'None.',
      }.entries) {
        final line = lines.singleWhere(
          (l) => l['unit'] == entry.key && l['text'] == entry.value,
        );
        expect(
          line['line'],
          const {'title', 'summary'}.contains(entry.key) ? 1 : 3,
        );
        expect(plain, contains(entry.value));
        expect(plain, contains(entry.key));
      }
      for (final view in [plain, jsonEncode(p)]) {
        expect(view, isNot(contains('Do not forward')));
      }
      expect(s.store.writes, 0);
    },
  );

  test(
    'default review refuses a legacy plan or a draft as data errors',
    () async {
      for (final item in [
        plan(status: 'review'),
        reviewPlan(status: 'draft'),
      ]) {
        final s = Session([item]);
        await s.run(['review', planId], code: 1);
        expect(s.store.writes, 0);
      }
    },
  );

  test('renaming or removing the read step leaves no built-in alias', () async {
    final s = Session([reviewPlan()]);
    Future<Result> run(Map<String, String> bindings, String command) {
      final workflow = withReadCommands(defaultWorkflow, bindings);
      return DandoriEngine(codec: MarkdownCodec(workflow: workflow)).run(
        [command, planId, '--json'],
        store: s.store,
        now: () => s.now,
        terminal: s,
        readText: (_) => fail('A read step must not request input'),
      );
    }

    const renamed = {'inspect': 'reviewPacket'};
    final result = await run(renamed, 'inspect');
    expect(result.code, 0, reason: result.out);
    expect(data(result), await packet(s));
    expect((await run(renamed, 'review')).code, 2);
    expect((await run({}, 'review')).code, 2);
    expect(s.store.writes, 0);
  });
}
