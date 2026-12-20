@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/comparison_scope.dart';

import 'support/git_checkout.dart';
import 'support/planning.dart';

class Moving extends Trees {
  int samples = 0;
  @override
  Future<String> head() async => ++samples == 1 ? candidate : fix;
}

void main() {
  test(
    'real merge proof binds ordered parents and ignores only review store changes',
    () => withCheckout(
      verify: (source, git, start, pass, h, m) async {
        final proof = await finishEvidence(
          comparison: source,
          id: storyId,
          candidate: pass,
          tested: m,
          prHead: h,
        );
        expect(proof.error, isNull);
        expect(proof.ancestry, {
          'checkedHead': m,
          'headDescendsFromCandidate': true,
          'prHeadDescendsFromCandidate': true,
          'mergeSecondParentMatchesHead': true,
          'mergeParents': [start, h],
        });
        expect(proof.passTreeDigest, hasLength(64));
        expect(proof.testedTreeDigest, proof.passTreeDigest);
        final wrong = await finishEvidence(
          comparison: source,
          id: storyId,
          candidate: pass,
          tested: m,
          prHead: pass,
        );
        expect(wrong.error?.rule, 'code_review.merge_parent_mismatch');
      },
    ),
  );

  test('direct checkout and tested commit must independently match ancestry and mode', () async {
    final c = await Scene.open();
    await c.submit();
    await c.verdict();
    final g = c.git;
    g.add(
      head,
      {
        file: changed,
        '.dandori/.lock': 'busy',
        '.dandori/plans/p/x.md': 'receipt',
      },
      [candidate],
    );
    g.add(other, {file: changed}, []);
    g.add(fix, {file: changed}, [candidate]);
    g.trees[fix]![file] = (mode: '100755', object: g.trees[fix]![file]!.object);
    for (final bad in [other, fix]) {
      g.current = bad;
      refused(await c.finish(code: 1), 'code_review.checkout_mismatch');
      g.current = head;
      refused(
        await c.finish(input: {...c.evidence(), 'tested': bad}, code: 1),
        'code_review.tested_mismatch',
      );
    }
    await c.finish(input: {...c.evidence(), 'tested': head});
    expect(c.status, 'done');
    final calls = g.calls;
    g.trees.clear();
    await c.restart();
    expect(g.calls, calls);
  });

  test(
    'no proof on a moving checkout, missing object or different merge tree',
    () async {
      final g = Trees()..add(head, {file: changed}, [candidate]);
      final proof = (Trees source, String tested, {String? prHead}) =>
          finishEvidence(
            comparison: source,
            id: storyId,
            candidate: candidate,
            tested: tested,
            prHead: prHead,
          );
      expect(
        (await proof(Moving(), candidate)).error?.rule,
        'code_review.head_moved',
      );
      expect((await proof(g, other)).error?.rule, 'code_review.git_error');
      expect(
        (await proof(g, head, prHead: head)).error?.rule,
        'code_review.merge_not_distinct',
      );
      g.add(
        merge,
        {file: changed, '.dandori/workflow.yaml': 'different'},
        [base, head],
      );
      expect(
        (await proof(g, merge, prHead: head)).error?.rule,
        'code_review.merge_tree_mismatch',
      );
      g.add(other, {file: changed}, []);
      expect(
        (await proof(g, merge, prHead: other)).error?.rule,
        'code_review.head_mismatch',
      );
      final direct = await proof(g, head);
      expect(direct.ancestry, {
        'checkedHead': candidate,
        'headDescendsFromCandidate': true,
        'testedDescendsFromCandidate': true,
      });
    },
  );

  test('store-only descendant is not exact pending acceptance HEAD', () async {
    final c = await ready(extra: {'lib/new.dart': 'x\n' * 100});
    await c.submit();
    expect(c.status, 'awaiting-code-acceptance');
    c.git.add(
      head,
      {
        file: changed,
        spec: assertion,
        'lib/new.dart': 'x\n' * 100,
        '.dandori/plans/p/x.md': 'record',
      },
      [candidate],
    );
    c.git.current = head;
    refused(
      await c.s.write('accept', c.id, code: 1),
      'code_review.head_mismatch',
    );
    expect(c.s.prompts, isEmpty);
    c.git.current = candidate;
    c.s.answer = 'accept ${c.id}';
    await c.s.write('accept', c.id);
    c.git.current = head;
    await c.verdict(
      input: c.envelope(roles: medium, sha: candidate),
    );
    expect(c.status, 'reviewed');
  });
}
