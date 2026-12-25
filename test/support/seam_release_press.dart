import 'seam_release_settings.dart';
export 'seam_release_settings.dart';

const pair = '''        generatedChildKind: proof
        generatedChildFormat: 2
''';
String press({
  String settings = pair,
  String sourceSettings = '        designProfile: standard\n',
  String outline =
      '          - {id: design, name: Outline, shape: designBlocks}\n',
  String extra = '',
  String actions = '',
  int limit = 240,
}) =>
    '''schema: 1
type: workflow
id: printers
summaryMaxScalarLength: $limit
${profiles}kinds:
  - id: chapter
    prefix: c
    root: true
    children: [proof]
    createFormat: 1
    formats:
      - id: chapter-v1
        format: 1
        initial: draft
        canHaveChildrenIn: [ready, paused]
${sourceSettings}${settings}        sections:
          - {id: scenes, name: Scenes, shape: ratedBulletList, ratingScale: complexity}
${outline}${extra}          - {id: done, name: Checks, shape: bulletList, role: criteria}
  - id: proof
    prefix: f
    root: false
    directory: proofs
    children: []
    createFormat: 1
    formats:
      - id: proof-v1
        format: 1
        initial: loose
        sections: [{id: notes, name: Notes, shape: prose}]
      - id: proof-v2
        format: 2
        initial: bound
        allowsDesignRefs: true
        designProfile: standard
        descriptionSection: copy
        ratingField: weight
        fields: [{id: weight, type: string, required: true, ratingScale: complexity}]
        sections:
          - {id: list, name: List, shape: triageChecklist}
          - {id: plan, name: Plan, shape: designDetail}
          - {id: copy, name: Copy, shape: prose}
          - {id: qa, name: QA, shape: bulletList, role: criteria}
          - {id: status, name: Desk, shape: prose, defaultText: Unassigned}
steps:
  - {id: draft, formatRef: chapter-v1, status: draft}
  - {id: ready, formatRef: chapter-v1, status: ready}
  - {id: paused, formatRef: chapter-v1, status: paused, role: blocked}
  - {id: loose, formatRef: proof-v1, status: loose}
  - {id: bound, formatRef: proof-v2, status: bound}
  - {id: sent, formatRef: proof-v1, status: sent, terminal: true}
  - {id: delivered, formatRef: proof-v2, status: delivered, terminal: true}
  - {id: closed, formatRef: chapter-v1, status: closed, terminal: true}
transitions:
  - id: issue
    command: issue
    actor: author
${actions}    edges: [{id: issue, from: draft, to: ready}]
  - id: pause
    command: pause
    actor: author
    setsBlocked: true
    edges: [{id: pause, from: ready, to: paused}]
  - id: resume
    command: resume
    actor: author
    edges: [{id: resume, from: paused, restoreBeforeBlock: true, loop: breaks}]
  - id: close
    command: close
    actor: author
    edges: [{id: close, from: ready, to: closed}]
  - id: send
    command: send
    actor: author
    edges: [{id: send, from: loose, to: sent}]
  - id: deliver
    command: deliver
    actor: author
    edges: [{id: deliver, from: bound, to: delivered}]
loops: [{id: breaks, limit: 3}]
''';
Future<Book> manuscript({
  String? yaml,
  List<String> scenes = const ['First.', 'Last.'],
  bool outline = true,
  bool checklistFirst = false,
  List<WorkflowSource> patches = const [],
  List<WorkflowHandler> handlers = const [],
  ConfiguredWorkflow? runner,
}) async {
  final b = Book(
    runner ??
        await compileBook(
          yaml: yaml ?? press(),
          patches: patches,
          handlers: handlers,
        ),
  );
  final text = [
    '# Edition',
    '## Scenes',
    scenes.map((s) => '- simple | $s').join('\n'),
    if (outline) ...['## Outline', design()],
    if (checklistFirst) ...['## Survey', checklist()],
    '## Checks',
    '- Verify ink.',
  ].join('\n\n');
  await b.run([
    'create',
    '--kind',
    'chapter',
    '--person',
    owner,
    '--agent',
    author,
    '--summary',
    'Edition',
    '--text-file',
    '-',
  ], text: '$text\n');
  return b;
}
