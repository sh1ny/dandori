import 'support/planning.dart';
import '../tool/ci_suites.dart';

const keep = 'test/still_running_test.dart';
Future<(Scene, String)> abandoned({
  bool existing = false,
  String path = spec,
}) async {
  final c = await story();
  final t = await c.s.task(c.id);
  if (existing) c.git.add(base, {file: original, path: assertion}, []);
  checkout(c, other, {path: assertion, keep: correction});
  await lockFiles(
    c,
    input: manifest(
      other,
      files: [
        {'path': path, 'task': t},
      ],
    ),
  );
  await c.s.write('drop', t, reason: 'Removed parcel feature');
  await c.complete();
  checkout(c, candidate, {keep: correction}, parent: other);
  return (c, t);
}

void main() {
  for (final pr in [false, true]) {
    test(
      'owner drop retires only an introduced absent suite through finish, PR=$pr',
      () async {
        final (c, t) = await abandoned();
        final selected = await selectSuites(
          store: c.s.store,
          codec: c.s.runner.codec,
          source: c.git,
          checkout: candidate,
          discovered: [keep],
        );
        expect(selected.retired.keys, [spec]);
        expect(selected.retired[spec], contains(t));
        expect(selected.skipped, isEmpty);
        expect(selected.run, [keep]);
        await c.submit();
        final packet = await c.packet('correctness');
        for (final value in [spec, t, 'retired']) {
          expect(jsonEncode(packet['testLock']), contains(value));
        }
        await c.verdict();
        c.git.add(merge, {file: changed, keep: correction}, [base, candidate]);
        await c.finish(
          input: pr
              ? {
                  ...c.evidence(),
                  'checkout': 'pr-merge',
                  'pr': 7,
                  'head': candidate,
                  'tested': merge,
                }
              : c.evidence(),
        );
        expect(c.status, 'done');
        await reopen(c);
        await c.s.invalidHistory(c.id, (events) {
          final report = events.last['report'] as Fields;
          final proof = report['testLock'] as Fields;
          expect(proof, contains('retired'));
          proof['retired'] = [];
        });
      },
    );
  }
  test('pre-existing suites and helpers never retire', () async {
    for (final (existing, path) in [(true, spec), (false, helper)]) {
      final (c, _) = await abandoned(existing: existing, path: path);
      problem(await c.submit(code: 1), path);
    }
  });
  test('a surviving task in a second story still needs the file', () async {
    final (c, _) = await abandoned();
    final sibling = await c.s.create(work(storyId), parent: epicId);
    final live = await c.s.task(sibling);
    c.git.current = other;
    await lockFiles(
      Scene(c.s, c.git, sibling),
      input: manifest(
        other,
        files: [
          {'path': spec, 'task': live},
        ],
      ),
    );
    c.git.current = candidate;
    problem(await c.submit(code: 1), spec);
  });
}
