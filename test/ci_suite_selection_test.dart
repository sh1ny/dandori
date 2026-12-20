import 'support/planning.dart';
import '../tool/ci_suites.dart';

const keep = 'test/nested/always_test.dart';
const passing = {keep: "@Tags(['pending'])\nvoid main() {}\n"};
Future<SuiteSelection> select(
  Scene c, {
  List<String> inventory = const [spec, keep],
}) => selectSuites(
  store: c.s.store,
  codec: c.s.runner.codec,
  source: c.git,
  checkout: c.git.current,
  discovered: inventory,
);

void main() {
  for (final renamed in [false, true]) {
    test(
      'every live state skips, terminal completion runs, custom=$renamed',
      () async {
        final c = await story();
        if (renamed)
          c.s.runner = await loadWorkflow(
            comparison: c.git,
            patches: [
              layer(
                '  - {op: set, path: "steps[id=task-v2-active].status", value: building}',
              ),
            ],
          );
        final t = await c.s.task(c.id);
        checkout(c, other, {spec: assertion, ...passing});
        await lockFiles(c);
        checkout(c, head, {spec: assertion, ...passing});
        c.git.links.clear();
        c.git.trees.remove(other);
        for (final action in ['open', 'start', 'block', 'resume', 'finish']) {
          if (action != 'open')
            await c.s.write(
              action,
              t,
              agent: 'maker',
              reason: ['block', 'finish'].contains(action)
                  ? 'Fixture evidence'
                  : null,
            );
          if (renamed && action == 'start')
            expect(c.s.item(t).fields['status'], 'building');
          final selection = await select(c);
          if (action == 'finish') {
            expect(selection.run, [keep, spec]);
            expect(selection.skipped, isEmpty);
          } else {
            expect(selection.run, [keep]);
            expect(selection.skipped.keys, [spec]);
            expect(selection.skipped[spec], containsAll([t, c.id]));
          }
        }
      },
    );
  }
  test(
    'an unlocked tagged file and any pre-existing claim still run',
    () async {
      final c = await story();
      await c.s.task(c.id);
      c.git.add(base, {spec: 'old'}, []);
      checkout(c, other, {spec: assertion, ...passing});
      await lockFiles(c);
      expect((await select(c)).run, [keep, spec]);
    },
  );
  test(
    'shared claim: terminal work wins, including a present dropped suite',
    () async {
      for (final drop in [false, true]) {
        final c = await story();
        final t = await c.s.task(c.id);
        checkout(c, other, {spec: assertion, ...passing});
        await lockFiles(c);
        final id = await c.s.create(work(storyId), parent: epicId);
        await c.s.task(id);
        await lockFiles(Scene(c.s, c.git, id));
        expect((await select(c)).run, [keep]);
        if (drop) {
          await c.s.write('drop', t, reason: 'Abandoned');
        } else {
          await c.s.write('start', t);
          await c.s.write('finish', t, reason: 'Done');
        }
        expect((await select(c)).run, [keep, spec]);
      }
    },
  );
  test('marker deletion and approved replacement are exact, never a blanket exemption', () async {
    final c = await story();
    await c.s.task(c.id);
    checkout(c, other, {spec: '$marker\n$assertion', ...passing});
    await lockFiles(c, line: 1);
    checkout(c, head, {spec: assertion, ...passing});
    expect((await select(c)).run, [keep]);
    checkout(c, fix, {spec: correction, ...passing});
    await expectLater(select(c), throwsFormatException);
    c.s.answer = 'approve-test ${c.id}';
    await approve(c, '$marker\n$assertion', fix);
    expect((await select(c)).run, [keep]);
    c.git.trees[fix]![spec] = (
      mode: '100755',
      object: c.git.trees[fix]![spec]!.object,
    );
    await expectLater(select(c), throwsFormatException);
  });
  test(
    'reject orphan claims, missing files, aliases and empty complements',
    () async {
      final c = await story();
      checkout(c, other, {spec: assertion, ...passing});
      await lockFiles(c);
      await c.s.task(c.id);
      await expectLater(select(c), throwsFormatException);
      final live = await story();
      await live.s.task(live.id);
      checkout(live, other, {spec: assertion, ...passing});
      await lockFiles(live);
      for (final names in [
        [keep],
        [spec],
      ]) {
        await expectLater(
          select(live, inventory: names),
          throwsFormatException,
        );
      }
      for (final unsafe in [
        'test/Parcel_test.dart',
        'test/../extra_test.dart',
      ]) {
        checkout(live, fixtureCommit(unsafe), {
          spec: assertion,
          ...passing,
          unsafe: correction,
        });
        await expectLater(
          select(live, inventory: [spec, keep, unsafe]),
          throwsFormatException,
        );
      }
      checkout(live, head, {spec: assertion});
      await expectLater(select(live, inventory: [spec]), throwsFormatException);
      checkout(live, fix, passing);
      await expectLater(select(live, inventory: [keep]), throwsFormatException);
    },
  );
  test('empty justified locks add no claims', () async {
    final c = await story();
    checkout(c, other, passing);
    await lockFiles(c, input: manifest(other, files: []));
    expect((await select(c, inventory: [keep])).run, [keep]);
  });
}
