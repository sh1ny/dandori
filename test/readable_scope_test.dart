@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';

void main() {
  const index = '.dandori/INDEX.md';
  for (final pr in [false, true]) {
    test(
      'record and index commits preserve verdict and finish, pr=$pr',
      () async {
        final c = await Scene.open();
        final g = c.git;
        g.add(candidate, {file: changed, index: 'draft'}, [base]);
        await c.submit();
        final packet = await c.packet('correctness');
        expect(jsonEncode(packet), isNot(contains(index)));
        g.add(
          head,
          {
            file: changed,
            index: 'review',
            '.dandori/plans/root/record.md': 'receipt',
          },
          [candidate],
        );
        g.current = head;
        await c.verdict(input: c.envelope(sha: candidate));
        g.add(
          fix,
          {
            file: changed,
            index: 'reviewed',
            '.dandori/plans/root/record.md': 'pass',
          },
          [head],
        );
        g.current = fix;
        g.add(other, {file: original}, [base]);
        g.add(merge, {file: changed, index: 'merged'}, [other, fix]);
        await c.finish(
          input: {
            ...c.evidence(),
            'tested': pr ? merge : fix,
            if (pr) ...{'checkout': 'pr-merge', 'pr': 17, 'head': fix},
          },
        );
        expect(c.status, 'done');
        g.trees.clear();
        await c.restart();
      },
    );
  }
  for (final path in ['$index.bak', '.dandori/workflow.yaml', 'other/$index']) {
    test('comparison still includes $path', () async {
      final c = await Scene.open();
      await c.submit();
      c.git.add(head, {file: changed, path: 'different'}, [candidate]);
      c.git.current = head;
      final fail = await c.verdict(input: c.envelope(sha: candidate), code: 1);
      refused(fail, 'code_review.tree_changed');
    });
  }
}
