import 'seam_internal.dart';

import 'planning.dart';

// Keep wire order, optional fields and structured choices, not generated IDs,
// arbitrary prose, revision hashes or rendered command strings.
Fields _projection(Fields row) => {
  'keys': row.keys.toList(),
  for (final k in const [
    'tier',
    'risk',
    'triage',
    'reviewers',
    'round',
    'roundLimit',
    'ci',
    'openBlockers',
    'actorRole',
    'missingInputs',
    'mode',
  ])
    if (row.containsKey(k)) k: row[k],
};

Future<Fields> beforeOutput() async {
  final scene = await Scene.open(empty: true);
  final s = scene.s;
  final child = await s.task(scene.id);
  Future<Fields> parents() async => _projection(
    rows(
      data(await s.run(['next'])),
      'parents',
    ).singleWhere((r) => r['id'] == scene.id),
  );
  Future<Result> brief({bool session = false}) => runPrime(
    codec: s.runner.codec,
    registry: (s.runner as ConfiguredWorkflowRunner).registry,
    store: s.store,
    person: owner,
    personSource: 'explicit',
    json: !session,
    session: session,
  );
  final out = <String, Object?>{
    'show': _projection(data(await s.run(['show', child]))),
    'next': _projection(data(await s.run(['next']))),
  };
  await s.write('start', child, agent: 'maker');
  await s.write('finish', child, agent: 'maker', reason: 'Printed');
  await scene.submit();
  out['review'] = await parents();
  final info = data(await brief());
  out['rules'] = info['rules'];
  out['prime'] = _projection(
    rows(info, 'agent').singleWhere((r) => r['id'] == scene.id)['next']
        as Fields,
  );
  final session = (await brief(session: true)).out;
  out['sessionRules'] = [
    for (final rule in (info['rules'] as List).cast<String>())
      if (session.contains(rule)) rule,
  ]..sort((a, b) => session.indexOf(a).compareTo(session.indexOf(b)));
  await scene.verdict(request: true, findings: [issue()]);
  out['fix'] = await parents();
  scene.git.add(fix, {file: 'newer();\n'}, [candidate]);
  scene.git.current = fix;
  await scene.submit();
  await scene.verdict(decisions: [decision('1.correctness.1', 'resolved')]);
  out['finish'] = await parents();
  return out;
}
