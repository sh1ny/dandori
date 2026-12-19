@Tags(['pending'])
library;

import 'support/code_review.dart';

void main() {
  for (final mode in ['explicit', 'auto']) {
    test('$mode choices add to, never replace, the risk floor', () async {
      final patch = layer(
        '  - {op: set, path: "steps[id=story-review].selection", value: $mode}${mode == 'explicit' ? '\n  - {op: append, path: "steps[id=story-review].choices", value: {id: performance}}' : ''}',
      );
      final c = await Scene.open(complexity: 'involved', patches: [patch]);
      Fields choice(String id, String reason) => {
        'choices': [
          {'id': id, 'reason': reason},
        ],
      };
      await c.submit(extra: choice('performance', ''), code: 1);
      await c.submit(extra: choice('missing', 'cost'), code: 1);
      await c.submit(
        extra: mode == 'auto' ? choice('performance', 'cost') : {},
      );
      await c.verdict(roles: medium, code: 1);
      await c.verdict(roles: [...medium, 'performance']);
    });
  }
}
