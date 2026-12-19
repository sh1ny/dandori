@Tags(['pending'])
library;

import 'support/code_review.dart';

void main() {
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
}
