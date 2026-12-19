@Timeout(Duration(minutes: 5))
@Tags(['pending'])
library;

import 'support/git_checkout.dart';
import 'support/code_review.dart';

void main() {
  test(
    'PR merge checkout closes a reviewed story through local Git',
    () => withCheckout(
      verify: (adapter, git, start, reviewed, h, m) async {
        await git(['update-ref', 'HEAD', reviewed]);
        final c = await Scene.open(source: adapter);
        await c.submit(from: start, sha: reviewed);
        await git(['update-ref', 'HEAD', h]);
        await c.verdict(input: c.envelope(sha: reviewed));
        await c.finish(
          input: {
            ...c.evidence(),
            'candidate': reviewed,
            'head': h,
            'tested': m,
            'checkout': 'pr-merge',
            'pr': 17,
          },
        );
        expect(c.status, 'done');
      },
    ),
  );
}
