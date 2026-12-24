import 'planning.dart';
import 'seam_internal.dart';

// Fixed IDs make proof digests, revisions and the actual argv comparable.
Future<Scene> lockScene({
  List<WorkflowSource> patches = const [],
  Trees? git,
  bool child = true,
}) async {
  final source = git ?? Trees();
  final s = Project(await loadWorkflow(comparison: source, patches: patches), [
    plan(),
    work(epicId),
    change(work(storyId, parent: epicId), fields: {'format': 3}),
    if (child)
      change(taskBody(), fields: {'parent': storyId, 'complexity': 'simple'}),
  ]);
  source.locked = () => s.store.held;
  await s.run(['check']);
  return Scene(s, source, storyId);
}

// Keep option values, positional arguments and their order, even inside hints.
List<String> commandTokens(String text) => RegExp(
  r'dandori [a-z-]+ [a-z]-[0-9a-f]{32}(?: --[a-z-]+ [^\s)\]]+)*|--agent(?: AGENT)?',
).allMatches(text).map((m) => m[0]!).toList();

Object? _wire(Object? value, [String? key]) {
  if (value is List) return value.map((v) => _wire(v, key)).toList();
  if (value is Fields)
    return {for (final e in value.entries) e.key: _wire(e.value, e.key)};
  if (value is! String) return value;
  if (key == 'next' ||
      key == 'review' ||
      key == 'prerequisite' ||
      key == 'reason')
    return commandTokens(value);
  if (const {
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
    'plain',
    'subjectNotice',
    'instructions',
    'red',
    'diffText',
    'guidance',
  }.contains(key))
    return '<string>';
  return value;
}

Future<Fields> lockOutput() async {
  final c = await lockScene();
  final s = c.s;
  final result = <String, Object?>{};
  Future<void> read(String stage) async {
    final before = c.git.calls;
    final info = data(await s.run(['prime', '--person', owner]));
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
    final args = ['next', '--person', owner];
    final next = await s.run(args);
    final unfiltered = await s.run(['next']);
    expect(jsonEncode(data(unfiltered)), jsonEncode(data(next)));
    result[stage] = _wire({
      'show': data(await s.run(['show', storyId])),
      'next': jsonDecode(next.out),
      'plainTokens': commandTokens((await s.run(args, json: false)).out),
      'sessionRows': const LineSplitter()
          .convert(session.out)
          .where((line) => line.startsWith('- ['))
          .toList(),
      if (stage == 'open') 'restrictedActions': info['restrictedActions'],
      for (final group in ['agent', 'personOnly', 'waiting'])
        group: [
          for (final row in rows(info, group))
            if ([storyId, first].contains(row['id'])) row,
        ],
    });
    expect(c.git.calls, before);
  }

  await read('open');
  checkout(c, other, {spec: assertion});
  result['lock'] = _wire(data(await lockFiles(c)));
  await read('locked');
  await s.write('start', first, agent: 'maker');
  result['hint'] = _wire(
    data(await s.write('finish', first, agent: 'maker', reason: 'Printed')),
  );
  checkout(c, fix, {spec: correction});
  result['preview'] = _wire(
    data(await approve(c, assertion, fix, preview: true)),
  );
  s.answer = 'approve-test $storyId';
  await approve(c, assertion, fix);
  await read('granted');
  checkout(c, candidate, {spec: correction});
  result['submit'] = _wire(data(await c.submit()));
  result['proof'] = c.submission['testLock'];
  result['packet'] = _wire(await c.packet('correctness'));
  await read('review');
  result['pass'] = _wire(data(await c.verdict()));
  await read('reviewed');
  result['finish'] = _wire(data(await c.finish()));
  await reopen(c);
  return result;
}
