import 'package:dandori/src/comparison_scope.dart';

import 'support/planning.dart';

class Recording extends Trees {
  final reads = <String>[];
  int heads = 0;
  @override
  Future<String> head() {
    heads++;
    return super.head();
  }

  @override
  Future<Map<String, TreeEntry>> tree(String commit) {
    reads.add(commit);
    return super.tree(commit);
  }
}

void main() {
  test(
    'withdrawn attempt cannot become the review base, even after a rebase',
    () async {
      final g = Recording();
      final c = await Scene.open(source: g);
      await c.submit();
      expect(g.reads, [base, candidate]);
      expect(g.heads, 2);
      expect(c.submission['roundTreeDigest'], c.submission['treeDigest']);
      await c.verdict();
      await c.withdraw(passed: true);
      g.add(other, {file: 'discarded\n'}, [base]);
      g.current = other;
      await c.submit(sha: other);
      await c.withdraw();
      g.add(fix, {file: 'caller();\nfinalCall();\n'}, [base]);
      g.current = fix;
      refused(
        await c.submit(sha: fix, from: other, code: 1),
        'code_review.base_changed',
      );
      await c.submit(sha: fix);
      expect(c.submission['base'], base);
      expect(c.submission['roundBase'], candidate);
      expect(
        c.submission['treeDigest'],
        isNot(c.submission['roundTreeDigest']),
      );
      g.current = other;
      g.reads.clear();
      final calls = g.calls;
      final roster = await c.packet();
      expect(rows(roster, 'reviewers').map((r) => r['id']), core);
      expect(g.calls, calls);
      final packet = await c.packet('correctness');
      expect(g.reads, [candidate, fix]);
      expect(packet['comparison'], {
        'base': candidate,
        'candidate': fix,
        'cumulativeBase': base,
      });
      expect(rows(packet, 'diff').map((d) => d['text']), [
        'newCall();',
        'finalCall();',
      ]);
    },
  );

  test(
    'legacy packet falls back to cumulative objects and digest, not live HEAD',
    () async {
      final c = await Scene.open();
      await c.submit();
      final legacy = {...c.submission}
        ..remove('roundBase')
        ..remove('roundTreeDigest');
      final g = Recording()..current = other;
      final compare = (Fields pin) => comparePinnedRound(
        comparison: g,
        workflow: defaultWorkflow,
        id: c.id,
        submission: pin,
      );
      final result = await compare(legacy);
      expect(result.error, isNull);
      expect(result.result!.base, base);
      expect(result.result!.treeDigest, legacy['treeDigest']);
      expect(result.result!.candidateTreeDigest, legacy['candidateTreeDigest']);
      expect(g.heads, 0);
      expect(g.reads, [base, candidate]);
      expect(
        (await compare({...legacy, 'treeDigest': '0' * 64})).error?.rule,
        'code_review.digest_mismatch',
      );
      g.trees.remove(base);
      expect((await compare(legacy)).error?.rule, 'code_review.git_error');
    },
  );

  test('only locked size is excluded, not packet contents or the cumulative threshold', () async {
    final c = await ready(
      test: 'assert();\n' * 120,
      code: original,
      extra: {
        'src/new.dart': 'x\n' * 100,
        '.dandori/plans/p/x.md': 'receipt',
        '.dandori/.lock': 'lock',
      },
    );
    await c.submit();
    expect(c.submission['changedLines'], 100);
    expect(c.submission['rawChangedLines'], 220);
    expect(c.submission['rank'], 2);
    expect(c.submission['signals'], isNotEmpty);
    c.s.answer = 'accept ${c.id}';
    await c.s.write('accept', c.id);
    final packet = await c.packet('correctness');
    expect(rows(packet, 'diff').map((d) => d['path']).toSet(), {
      spec,
      'src/new.dart',
    });
    expect(rows(await c.packet(), 'reviewers').map((r) => r['id']), medium);
  });

  test('submission distinguishes stale, unrelated and moving HEAD', () async {
    final c = await Scene.open();
    refused(await c.submit(sha: fix, code: 1), 'code_review.stale_checkout');
    c.git.add(other, {file: original}, []);
    refused(await c.submit(from: other, code: 1), 'code_review.non_ancestor');
    var calls = 0;
    c.git.duringRead = () {
      if (++calls == 2) c.git.current = other;
    };
    refused(await c.submit(code: 1), 'code_review.head_moved');
    expect(c.events.map((e) => e['action']), isNot(contains('submit-code')));
  });
}
