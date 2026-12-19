library;

import 'support/planning.dart';

class _SizedTrees extends Trees implements SizedComparisonSource {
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

void main() {
  test('loader requires exact testLock <-> testLockManifest pairing and required fields', () async {
    // 1. Format with testLock but no testLockManifest transition.
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: remove, path: "transitions[id=story-v3-lock-tests]"}',
          ),
        ],
      ),
      throwsA(isA<FormatException>()),
    );

    // 2. Transition carrying testLockManifest on a format without testLock.
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: remove, path: "kinds[id=story].formats[id=story-v3].testLock"}',
          ),
        ],
      ),
      throwsA(isA<FormatException>()),
    );

    // 3. Format with testLock missing directory or marker.
    for (final missing in ['directory', 'marker']) {
      await expectLater(
        loadWorkflow(
          patches: [
            layer(
              '  - {op: remove, path: "kinds[id=story].formats[id=story-v3].testLock.$missing"}',
            ),
          ],
        ),
        throwsA(isA<FormatException>()),
      );
    }
  });

  test('SizedComparisonSource enforces per-file and total limits before reading blobs', () async {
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
}
