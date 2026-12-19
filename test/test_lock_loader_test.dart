library;

import 'support/planning.dart';

class _SizedTrees extends Trees {
  final Map<String, int> declaredSizes = <String, int>{};
  int blobReads = 0;

  @override
  Future<int> blobSize(String object) async {
    observe();
    final size = declaredSizes[object] ?? blobs[object]?.length;
    if (size == null) throw FormatException('Unknown blob $object');
    return size;
  }

  @override
  Future<List<int>> blob(String object) async {
    blobReads++;
    return super.blob(object);
  }
}

Matcher _loaderError(String messageFragment) => allOf(
  invalidDefinition,
  isA<FormatException>().having(
    (e) => e.message,
    'message',
    contains(messageFragment),
  ),
);

void main() {
  test('loader requires exact testLock <-> testLockManifest pairing, grant purpose and required fields', () async {
    final baseYaml = utf8.decode(bundledWorkflowBytes);

    // 1. Format with testLock but no testLockManifest transition.
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: remove, path: "transitions[id=story-v3-lock-tests]"}\n'
            '  - {op: remove, path: "loops[id=test-locks]"}',
          ),
        ],
      ),
      throwsA(_loaderError('without a transition carrying "testLockManifest"')),
    );

    // 2. Transition carrying testLockManifest on a format without testLock.
    final withoutTestLock = baseYaml.replaceFirst(
      RegExp(r'        testLock:\r?\n(?:          [^\r\n]+\r?\n)+'),
      '',
    );
    expect(withoutTestLock, isNot(baseYaml));
    await expectLater(
      loadWorkflow(project: source(withoutTestLock, 'no-test-lock.yaml')),
      throwsA(_loaderError('which does not declare testLock')),
    );

    // 3. Format with testLock missing directory or marker.
    for (final (key, linePattern) in [
      ('directory', RegExp(r'          directory: [^\r\n]+\r?\n')),
      ('marker', RegExp(r'          marker: [^\r\n]+\r?\n')),
    ]) {
      final broken = baseYaml.replaceFirst(linePattern, '');
      expect(broken, isNot(baseYaml));
      await expectLater(
        loadWorkflow(project: source(broken, 'missing-$key.yaml')),
        throwsA(_loaderError(key)),
      );
    }

    // 4. Transition carrying testLockGrant without approvalPurpose.
    final withoutPurpose = baseYaml.replaceFirst(
      RegExp(r'    approvalPurpose: test-replacement\r?\n'),
      '',
    );
    expect(withoutPurpose, isNot(baseYaml));
    await expectLater(
      loadWorkflow(project: source(withoutPurpose, 'no-purpose.yaml')),
      throwsA(_loaderError('without declaring approvalPurpose')),
    );
  });

  test('ComparisonSource.blobSize enforces per-file and total limits before reading blobs', () async {
    final git = _SizedTrees();
    final runner = await loadWorkflow(comparison: git);
    final s = Project(runner, [plan(), work(epicId)]);
    git.locked = () => s.store.held;
    final id = await s.create(work(storyId), parent: epicId);
    final c = Scene(s, git, id);

    // Per-file limit exceeded: blob() must never be called.
    final bigSha = fixtureCommit('oversized-single');
    checkout(c, bigSha, {spec: assertion});
    git.declaredSizes[git.trees[bigSha]![spec]!.object] = 2097153;
    git.blobReads = 0;
    problem(await lockFiles(c, code: 1), spec);
    expect(git.blobReads, 0);

    // Aggregate limit exceeded: blob() must never be called.
    final aggSha = fixtureCommit('oversized-total');
    final files = {for (var i = 0; i < 9; i++) 'test/$i.dart': 'f$i'};
    checkout(c, aggSha, files);
    for (final p in files.keys) {
      git.declaredSizes[git.trees[aggSha]![p]!.object] = 1900000;
    }
    git.blobReads = 0;
    problem(
      await lockFiles(
        c,
        input: manifest(
          aggSha,
          files: [
            for (final p in files.keys) {'path': p},
          ],
        ),
        code: 1,
      ),
      '16 MiB',
    );
    expect(git.blobReads, 0);
  });

  test('oversized replacement diff is refused instead of silently omitted, and dropped marker cannot return', () async {
    final c = await story();
    final bigOld = [for (var i = 0; i < 2100; i++) 'old_$i();'].join('\n');
    final bigNew = [for (var i = 0; i < 2100; i++) 'new_$i();'].join('\n');
    checkout(c, other, {spec: bigOld});
    await lockFiles(c);
    checkout(c, fix, {spec: bigNew});
    c.s.answer = 'approve-test ${c.id}';
    refused(
      await approve(c, bigOld, fix, code: 1),
      'test_lock.grant_diff_unavailable',
    );
    expect(c.s.prompts, isEmpty);

    // Dropped marker cannot be reintroduced by a later grant.
    final c2 = await story();
    const orig = '$marker\n$assertion';
    checkout(c2, other, {spec: orig});
    await lockFiles(c2, line: 1);
    checkout(c2, fix, {spec: correction});
    c2.s.answer = 'approve-test ${c2.id}';
    await approve(c2, orig, fix);
    checkout(c2, head, {spec: '$marker\n$correction'});
    refused(
      await approve(c2, correction, head, code: 1),
      'test_lock.grant_marker_forbidden',
    );
  });
}
