import 'code_review.dart';
export 'code_review.dart';

const spec = 'test/parcel_test.dart';
const helper = 'test/helper.dart';
const marker = "@Tags(['pending'])";
const red = 'parcel: expected a receipt, got null';
const assertion = 'expect(receipt, isNotNull);\n';
const correction = 'expect(receipt, isA<Receipt>());\n';
const reason = 'The public result is a Receipt, not a string.';
final v3 = layer(
  '  - {op: set, path: "kinds[id=story].createFormat", value: 3}',
  'story.yaml',
);

void refused(Result result, String rule) {
  final errors = rows(jsonDecode(result.out) as Fields, 'errors');
  expect(errors.map((e) => e['rule']), contains(rule), reason: result.out);
}

void problem(Result result, String detail) {
  final errors = rows(jsonDecode(result.out) as Fields, 'errors');
  expect(
    errors
        .expand((e) => [e['location'], e['field'], e['reason'], e['repair']])
        .whereType<String>(),
    anyElement(contains(detail)),
    reason: result.out,
  );
}

void invalidField(Result result, String field) {
  final errors = rows(jsonDecode(result.out) as Fields, 'errors');
  expect(errors.map((e) => e['field']), contains(field), reason: result.out);
}

Future<Result> rejectCreate(
  Project s,
  Item item, {
  String? parent,
  List<String> extra = const [],
}) async {
  final before = s.snapshot();
  final result = await s.run(
    [
      'create',
      '--kind',
      item.fields['kind'] as String,
      '--summary',
      item.fields['summary'] as String,
      '--person',
      owner,
      '--agent',
      author,
      '--text-file',
      '-',
      if (parent != null) ...['--parent', parent],
      if (item.fields['kind'] == 'task') ...['--field', 'complexity="simple"'],
      ...extra,
    ],
    text: body(item),
    code: 1,
  );
  expect(s.snapshot(), before);
  return result;
}

String fixtureCommit(Object value) =>
    digest(jsonEncode(value)).substring(0, 40);

Future<Scene> story({
  ComparisonSource? source,
  ConfiguredWorkflow? runner,
  bool patched = false,
}) async {
  final git = Trees();
  final s = Project(
    runner ??
        await loadWorkflow(
          comparison: source ?? git,
          patches: [if (patched) v3],
        ),
    [plan(), work(epicId)],
  );
  git.locked = () => s.store.held;
  final id = await s.create(work(storyId), parent: epicId);
  expect(s.item(id).fields['format'], 3);
  return Scene(s, git, id);
}

void checkout(
  Scene c,
  String sha,
  Map<String, String> tests, {
  String code = changed,
  String? parent,
}) {
  c.git.add(sha, {file: code, ...tests}, [parent ?? base]);
  c.git.current = sha;
}

Fields manifest(
  String sha, {
  List<Fields> files = const [
    {'path': spec},
  ],
}) => {
  'commit': sha,
  'files': files,
  if (files.isEmpty)
    'reason': 'Only renaming internal variables.'
  else
    'red': red,
};

Future<Result> lockFiles(
  Scene c, {
  Fields? input,
  int? line,
  String agent = author,
  int code = 0,
  bool preview = false,
}) => c.s.write(
  'lock-tests',
  c.id,
  agent: agent,
  code: code,
  preview: preview,
  text: jsonEncode(
    input ??
        manifest(
          c.git.current,
          files: [
            {'path': spec, if (line != null) 'pendingLine': line},
          ],
        ),
  ),
);

Future<Result> approve(
  Scene c,
  String old,
  String commit, {
  String path = spec,
  int code = 0,
  String person = owner,
  String? agent,
  bool preview = false,
  List<String> args = const [],
}) => c.s.write(
  'approve-test',
  c.id,
  person: person,
  agent: agent,
  code: code,
  preview: preview,
  reason: reason,
  args: args,
  text: jsonEncode({'path': path, 'oldDigest': digest(old), 'commit': commit}),
);

Item brief({
  String kind = 'change',
  List<String> bullets = const ['simple | Reject duplicate scans.'],
  String hit = '',
  String answer = 'yes',
  String questions = 'None.',
}) => (
  fields: {'kind': kind, 'summary': 'Keep one receipt per parcel'},
  title: 'Reject duplicates',
  sections: {
    'Scenario': 'A clerk repeats a scan.',
    'Risk': risk,
    'Work': bullets.map((b) => '- $b').join('\n'),
    'Design': design(hit, answer),
    'Acceptance': '- Keep the original receipt.',
    'Open questions': questions,
    'Notes': 'None.',
  },
);

Future<Scene> proposalScene({
  Item? input,
  List<WorkflowSource> patches = const [],
  bool submit = true,
}) async {
  final g = Trees();
  final s = Project(await loadWorkflow(comparison: g, patches: patches), [
    plan(),
  ]);
  g.locked = () => s.store.held;
  final id = await s.create(input ?? brief());
  if (submit) await s.write('submit', id, agent: author);
  return Scene(s, g, id);
}

// Release can publish several rows, unlike Session.write's single item contract.
Future<Result> releaseWork(
  Scene c, {
  bool accept = false,
  String agent = reviewer,
  int code = 0,
  bool preview = false,
  List<Fields> findings = const [],
}) async {
  final s = c.s;
  final before = s.snapshot();
  final result = await s.run(
    [
      accept ? 'accept' : 'pass',
      c.id,
      '--person',
      owner,
      '--revision',
      s.revision(c.id),
      if (!accept) ...[
        '--agent',
        agent,
        '--review',
        'scan/1',
        '--text-file',
        '-',
      ],
      if (preview) '--dry-run',
    ],
    text: accept ? null : jsonEncode(report(s, id: c.id, findings: findings)),
    code: code,
  );
  if (code != 0 || preview) expect(s.snapshot(), before);
  return result;
}

List<Item> children(Scene c) => [
  for (final row in c.s.store.rows)
    if (row.item.fields['parent'] == c.id) row.item,
];
Future<void> completeGenerated(Scene c) async {
  for (final task in children(c)) {
    await c.s.write('start', idOf(task), agent: 'maker');
    await c.s.write(
      'finish',
      idOf(task),
      agent: 'maker',
      reason: 'Verified deduplication',
    );
  }
}

Future<Scene> released({Item? input}) async {
  final c = await proposalScene(input: input);
  await releaseWork(c);
  expect(c.status, 'open');
  expect(children(c), isNotEmpty);
  return c;
}

Future<Scene> ready({
  String test = assertion,
  Map<String, String> extra = const {},
  String code = changed,
}) async {
  final c = await released();
  checkout(c, other, {spec: test});
  await lockFiles(c);
  await completeGenerated(c);
  checkout(c, candidate, {spec: test, ...extra}, code: code);
  return c;
}

Future<void> reopen(Scene c, {List<WorkflowSource> patches = const []}) async {
  final calls = c.git.calls;
  c.s.runner = await loadWorkflow(comparison: c.git, patches: patches);
  await c.s.run(['check']);
  expect(c.git.calls, calls);
}
