@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/comparison_scope.dart';

import '../tool/ci_suites.dart';
import '../tool/test_target.dart' show verifyCommittedStoreMatchesWorkingTree;
import 'support/native.dart';
import 'support/planning.dart';

class Inventory extends Trees {
  final reads = <String>[];
  final parentReads = <String>[];
  @override
  Future<Map<String, TreeEntry>> tree(String commit) {
    reads.add(commit);
    return super.tree(commit);
  }

  @override
  Future<List<String>> parents(String commit) {
    parentReads.add(commit);
    return super.parents(commit);
  }
}

void main() {
  test('one indexed union covers files, case aliases and both directory collisions', () async {
    final g = Inventory()
      ..add(head, {
        'test/Parcel_test.dart': assertion,
        'test/old_test.dart/child': 'x',
      }, [])
      ..add(other, {'test/FOLDER': 'file'}, [])
      ..add(merge, {}, [base, head, base, other]);
    final baseline = await lockBaseline(
      comparison: g,
      id: storyId,
      commit: merge,
    );
    expect(baseline.error, isNull);
    final existing = baseline.preExisting!;
    for (final path in [
      spec,
      'test/OLD_test.dart',
      'test/folder/new_test.dart',
    ]) {
      expect(existing(path), true, reason: path);
    }
    expect(existing('test/folders/new_test.dart'), false);
    expect(existing('test/old_test.dart.bak'), false);
    expect(g.parentReads, [merge]);
    expect(g.reads, [base, head, other]);
  });

  test('only a proven root has an empty baseline', () async {
    final g = Inventory()..add(merge, {}, [base, other]);
    final read = (String commit) =>
        lockBaseline(comparison: g, id: storyId, commit: commit);
    expect((await read(base)).preExisting!(spec), false);
    expect((await read(merge)).error?.rule, 'test_lock.parent_tree_unreadable');
    expect((await read(other)).error?.rule, 'test_lock.parents_unreadable');
  });

  test('empty manifest needs no parent; upgrade uses original merge even at a new HEAD', () async {
    final g = Inventory();
    final empty = await story(source: g);
    await lockFiles(empty, input: manifest(candidate, files: []));
    expect(g.parentReads, isEmpty);
    final c = await story(source: g);
    g.add(head, {'test/Parcel_test.dart': 'prior'}, [base]);
    const fresh = 'test/z_test.dart';
    const files = {spec: assertion, fresh: correction};
    g.add(merge, files, [base, head]);
    g.current = merge;
    await lockFiles(
      c,
      input: manifest(
        merge,
        files: [
          {'path': spec},
          {'path': fresh},
        ],
      ),
    );
    final lock = c.events.last['report'] as Fields;
    expect(rows(lock, 'files').map((f) => f['introduced']), [false, true]);
    final t = await c.s.task(c.id);
    g.add(other, files, [merge]);
    g.current = other;
    await c.s.write(
      'upgrade-lock',
      c.id,
      agent: author,
      text: jsonEncode({
        'commit': merge,
        'manifestDigest': lock['manifestDigest'],
        'files': [
          for (final path in files.keys) {'path': path, 'task': t},
        ],
      }),
    );
    expect(g.parentReads, [merge, merge]);
    expect(g.reads.where((id) => id == head), hasLength(2));
    g.links.clear();
    g.trees.remove(merge);
    final selection = await selectSuites(
      store: c.s.store,
      codec: c.s.runner.codec,
      source: g,
      checkout: other,
      discovered: files.keys.toList(),
    );
    expect(selection.run, [spec]);
    expect(selection.skipped.keys, [fresh]);
    expect(selection.skipped[fresh], contains(t));
    await c.s.write('drop', t, reason: 'Abandoned');
    g.add(fix, {spec: assertion}, []);
    final retired = await selectSuites(
      store: c.s.store,
      codec: c.s.runner.codec,
      source: g,
      checkout: fix,
      discovered: [spec],
    );
    expect(retired.run, [spec]);
    expect(retired.retired.keys, [fresh]);
    expect(g.parentReads, [merge, merge]);
  });

  test('store preflight includes records at explicit SHA and ignores the transient lock', () async {
    final root = await sandbox();
    final f = await seed(root, plan());
    final g = Inventory()
      ..add(merge, {
        '.dandori/plans/$planId/plan.md': await f.readAsString(),
      }, []);
    await File.fromUri(root.uri.resolve('.dandori/.lock'))
        .writeAsString('busy');
    Future<void> check() => verifyCommittedStoreMatchesWorkingTree(
      rootPath: root.absolute.path,
      source: g,
      checkout: merge,
    );
    await check();
    await f.writeAsString('dirty');
    await expectLater(check(), throwsFormatException);
    expect(g.reads, [merge, merge]);
    expect(g.parentReads, isEmpty);
  });

  test(
    'wrong checkout fails before launching even with a valid store',
    () async {
      final c = await story();
      final launched = <List<String>>[];
      final messages = <String>[];
      final exit = await runCiSuites(
        store: c.s.store,
        codec: c.s.runner.codec,
        source: c.git,
        environment: {'CI': 'true', 'DANDORI_CI_CHECKOUT_SHA': merge},
        discovered: [spec],
        launch: (files) async {
          launched.add(files);
          return 0;
        },
        report: messages.add,
      );
      expect(exit, isNot(0));
      expect(messages.join(), contains(merge));
      expect(launched, isEmpty);
    },
  );
}
