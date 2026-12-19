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
      final packet = await c.packet();
      expect(rows(packet, 'reviewers').map((r) => r['id']), [
        ...high.take(4),
        'accounts',
      ]);
      expect(
        (await c.packet('simplicity'))['skill'],
        containsPair('id', 'dandori-performance'),
      );
    },
  );
  for (final op in [
    'set, path: "reviewers[id=security].skill", value: absent',
    'set, path: "reviewers[id=simplicity].attachments[id=main].rank", value: 9',
    'remove, path: "reviewers[id=correctness]"',
    'set, path: "steps[id=story-review].roundLimit", value: 0',
    'append, path: "reviewers[id=correctness].attachments", value: {id: second, step: story-review, when: always}',
    'append, path: "reviewers[id=security].attachments", value: {id: dead, step: missing, when: always}',
  ]) {
    test('reject invalid policy: $op', () async {
      await loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "steps[id=story-review].roundLimit", value: 4}',
          ),
        ],
      );
      await expectLater(
        loadWorkflow(patches: [layer('  - {op: $op}')]),
        throwsA(invalidDefinition),
      );
    });
  }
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
      final roster = rows(await c.packet(), 'reviewers');
      expect(roster.map((r) => r['id']), [...medium, 'performance']);
      expect(
        jsonEncode(roster),
        contains(mode == 'auto' ? 'cost' : 'explicit'),
      );
      await c.verdict(roles: medium, code: 1);
      await c.verdict(roles: [...medium, 'performance']);
    });
  }
}
