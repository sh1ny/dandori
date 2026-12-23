import 'planning.dart';
import 'seam_internal.dart';

// Preserve object order as JSON bytes. Replace generated values and free text,
// never role names, argument tokens, diagnostic codes or optional keys.
Object? _wire(Object? value, [String? field]) {
  if (value is List) return value.map((v) => _wire(v, field)).toList();
  if (value is Fields)
    return {for (final e in value.entries) e.key: _wire(e.value, e.key)};
  if (value is! String) return value;
  if (const {
    'text',
    'reason',
    'hint',
    'title',
    'summary',
    'prerequisite',
    'description',
    'message',
    'note',
    'next',
  }.contains(field))
    return '<text>';
  if (field == 'review') return _wire(value.split(' (').first);
  return value
      .replaceAllMapped(
        RegExp(r'\b([a-z])-([0-9a-f]{32})\b'),
        (m) => '${m[1]}-ID',
      )
      .replaceAll(RegExp(r'\b[0-9a-f]{64}\b'), '<digest>');
}

Future<Fields> roleOutput() async {
  final scene = await Scene.open(empty: true);
  final s = scene.s;
  final child = await s.task(scene.id);
  final result = <String, Object?>{};
  Future<void> brief(Project? project, String key) async {
    final runner = (project ?? s).runner as ConfiguredWorkflowRunner;
    Future<Result> read(bool session) => runPrime(
      codec: runner.codec,
      registry: runner.registry,
      store: project?.store,
      person: owner,
      personSource: 'explicit',
      json: !session,
      session: session,
    );
    final info = data(await read(false));
    final session = (await read(true)).out;
    expect(utf8.encode(session).length, lessThanOrEqualTo(8192));
    result[key] = {
      'keys': info.keys.toList(),
      if (project == null) 'restrictedActions': info['restrictedActions'],
      'rules': info['rules'],
      for (final group in ['agent', 'personOnly', 'waiting'])
        group: [
          for (final row in rows(info, group))
            {
              'keys': row.keys.toList(),
              'kind': row['kind'],
              'next': row['next'],
            },
        ],
      'sessionRules': [
        for (final rule in (info['rules'] as List).cast<String>())
          if (session.contains(rule)) rule,
      ]..sort((a, b) => session.indexOf(a).compareTo(session.indexOf(b))),
    };
  }

  await brief(null, 'absent');
  await brief(
    Project(await loadWorkflow(), [plan(status: 'accepted')]),
    'breakdown',
  );
  Future<void> project(String key, Future<Result> action) async {
    final row = data(await action);
    result[key] = {
      'keys': row.keys.toList(),
      for (final k in [
        'command',
        'next',
        'parent',
        'parents',
        'role',
        'person',
        'actorRole',
        'skill',
      ])
        if (row.containsKey(k)) k: row[k],
    };
  }

  await project('show', s.run(['show', child]));
  await project('ready', s.run(['next']));
  await brief(s, 'live');
  await s.write('start', child, agent: 'maker');
  await project(
    'parent',
    s.write('finish', child, agent: 'maker', reason: 'Printed'),
  );
  await scene.submit();
  await project('waiting', s.run(['next']));
  await brief(s, 'read');
  final passed = Project(await loadWorkflow(), [plan(status: 'passed')]);
  await brief(passed, 'restricted');
  result['approval'] = data(
    await passed.run([
      'approval-request',
      planId,
      '--approval-channel',
      'terminal',
    ]),
  );
  result['preview'] = data(await passed.write('accept', planId, preview: true));
  final locked = await story();
  await project('lock', locked.s.run(['next']));
  return _wire(result) as Fields;
}
