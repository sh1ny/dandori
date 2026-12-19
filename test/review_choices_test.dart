@Tags(['pending'])
library;

import 'support/code_review.dart';

void main() {
  test(
    'patch replaces a role, adds a new attachment and removes a conditional',
    () async {
      final patch = layer(
        '  - {op: remove, path: "reviewers[id=performance]"}\n  - {op: set, path: "reviewers[id=simplicity].skill", value: dandori-performance}\n  - {op: append, path: reviewers, value: {id: accounts, skill: dandori-simplicity, attachments: [{id: audit, step: story-review, when: always}]}}',
      );
      final c = await Scene.open(hit: 'state', patches: [patch]);
      await c.submit();
      final packet = c.submission;
      expect(rows(packet, 'reviewers').map((r) => r['id']), [
        ...high.take(4),
        'accounts',
      ]);
      expect(
        rows(
          c.submission,
          'reviewers',
        ).singleWhere((r) => r['id'] == 'simplicity')['skill'],
        containsPair('id', 'dandori-performance'),
      );
    },
  );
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
      final roster = rows(c.submission, 'reviewers');
      expect(roster.map((r) => r['id']), [...medium, 'performance']);
      expect(
        jsonEncode(roster),
        contains(mode == 'auto' ? 'cost' : 'explicit'),
      );
    });
  }
}
