import 'guard.dart';
import 'seam_internal.dart';

// Allocate IDs through the real guarded write path.
const root = 'c-11111111111111111111111111111111';
Future<Scene> fixedProposal({
  bool raised = false,
  List<WorkflowSource> patches = const [],
}) async {
  final git = Trees();
  final s = Project(await loadWorkflow(comparison: git, patches: patches));
  git.locked = () => s.store.held;
  final input = brief(hit: raised ? 'components' : '');
  final out = await command(
    s.runner,
    s.store,
    s,
    [
      'create',
      '--kind',
      'change',
      '--person',
      owner,
      '--agent',
      author,
      '--summary',
      input.fields['summary'] as String,
      '--text-file',
      '-',
    ],
    text: body(input),
    split: true,
    nextId: (_) => root,
  );
  expect(out.code, 0, reason: out.out);
  return Scene(s, git, root);
}

List<String> tokens(String text) => RegExp(
  r'dandori [a-z-]+(?: [a-z]-[0-9a-f]{32})?|--agent\b(?: (?:AGENT|<[^>]+>))?|--[a-z-]+(?: (?!-)[^\s)\],;]+)?',
).allMatches(text).map((m) => m[0]!).toList();

Object? _shape(Object? v, [String? key]) {
  if (v is List) return v.map((x) => _shape(x, key)).toList();
  if (v is Fields)
    return {for (final e in v.entries) e.key: _shape(e.value, e.key)};
  if (v is String &&
      const {
        'hint',
        'title',
        'summary',
        'text',
        'message',
        'description',
        'note',
        'notice',
        'repair',
        'prompt',
        'scenario',
        'acceptance',
        'riskBar',
        'subjectNotice',
        'instructions',
        'red',
        'diffText',
        'guidance',
        'next',
        'review',
        'prerequisite',
        'reason',
        'advice',
      }.contains(key))
    return {'tokens': tokens(v)};
  return v;
}

Future<Fields> capture(bool raised) async {
  final c = await fixedProposal(raised: raised);
  final s = c.s;
  final output = <String, Object?>{};
  // A bundled comment changes the source hash and every dependent revision.
  // Keep equality across stages, including revisions embedded in commands.
  final bundle = digest(utf8.decode(bundledWorkflowBytes));
  final revisions = <String, String>{};
  final argument = RegExp(r'--revision ([a-f0-9]{64})\b');
  final revision = RegExp(r'^[a-f0-9]{64}$');
  String label(String value) =>
      revisions.putIfAbsent(value, () => 'revision-${revisions.length + 1}');
  Object? normalize(Object? value, [String? field]) {
    if (value is Fields)
      return {for (final e in value.entries) e.key: normalize(e.value, e.key)};
    if (value is List)
      return [
        for (var i = 0; i < value.length; i++)
          normalize(
            value[i],
            field == 'argv' && i > 0 && value[i - 1] == '--revision'
                ? 'revision'
                : null,
          ),
      ];
    if (value is! String) return value;
    if (value == bundle) return '<default.yaml>';
    if (field == 'revision' && revision.hasMatch(value)) return label(value);
    return value.replaceAllMapped(
      argument,
      (m) => '--revision ${label(m[1]!)}',
    );
  }

  void put(String key, Object? v) => output[key] = normalize(_shape(v));
  Future<void> read(String phase) async {
    final before = c.git.calls;
    final writes = s.store.writes;
    final session = await runPrime(
      codec: s.runner.codec,
      registry: (s.runner as ConfiguredWorkflowRunner).registry,
      store: s.store,
      person: owner,
      personSource: 'explicit',
      json: false,
      session: true,
    );
    expect(utf8.encode(session.out).length, lessThanOrEqualTo(8192));
    put(phase, {
      'show': jsonDecode((await s.run(['show', root])).out),
      for (final who in [null, owner, 'pat']) ...{
        'next:$who': jsonDecode(
          (await s.run([
            'next',
            if (who != null) ...['--person', who],
          ])).out,
        ),
        'plain:$who': tokens(
          (await s.run([
            'next',
            if (who != null) ...['--person', who],
          ], json: false)).out,
        ),
      },
      'prime': jsonDecode((await s.run(['prime', '--person', owner])).out),
      'session': tokens(session.out),
    });
    expect(c.git.calls, before);
    expect(s.store.writes, writes);
  }

  await read('draft');
  put('submit', data(await s.write('submit', root, agent: author)));
  await read('review');
  put('packet', data(await s.run(['review', root])));
  Future<void> publishFixed(bool accept) async {
    final result = await command(
      s.runner,
      s.store,
      s,
      publish(c, accept: accept),
      text: accept ? '' : payload(c),
      split: true,
      nextId: (_) => first,
    );
    expect(result.code, 0, reason: result.out);
    put(accept ? 'accept' : 'pass', data(result));
  }

  await publishFixed(false);
  if (raised) {
    await read('passed');
    // Preview allocates fresh child IDs but never stores them.
    final preview = data(await releaseWork(c, accept: true, preview: true));
    expect(preview['revision'], matches(RegExp(r'^[a-f0-9]{64}$')));
    preview['revision'] = '<preview>';
    put('preview', preview);
    s.answer = 'accept $root';
    await publishFixed(true);
    put('approval', c.events.last);
  }
  await read('open');
  checkout(c, other, {spec: assertion});
  await lockFiles(c);
  await read('ready');
  await s.write('start', first, agent: 'maker');
  put(
    'parent',
    data(await s.write('finish', first, agent: 'maker', reason: 'Printed')),
  );
  await read('waiting');
  checkout(c, candidate, {
    spec: assertion,
    'lib/count.dart': 'print();\n' * 100,
  });
  put('code', data(await c.submit()));
  if (!raised) {
    await read('hold');
    put('codePreview', data(await s.write('accept', root, preview: true)));
    s.answer = 'accept $root';
    put('codeAccept', data(await s.write('accept', root)));
    put('codeReceipt', c.events.last);
  }
  await read('reviewing');
  put('choices', await c.packet());
  put('codePacket', await c.packet('correctness'));
  put('verdict', data(await c.verdict(roles: medium)));
  await read('reviewed');
  put('finish', data(await c.finish()));
  await reopen(c);
  put('history', [for (final r in s.store.rows) history(r.item)]);
  return output;
}
