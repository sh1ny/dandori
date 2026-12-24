@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';

void main() {
  test('a grant with a purpose still needs the lock setting', () async {
    final text = '${chapter}modules: [default]\n'.replaceFirst(
      'command: submit',
      '''command: submit
    approvalPurpose: test-replacement
    approvals: [{id: terminal, provider: terminal}]
    guards: [{id: grant, name: testLockGrant}]''',
    );
    await expectLater(
      loadWorkflow(project: source(text)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'refusal',
          allOf(
            contains('[test_lock.invalid_binding]'),
            contains('transitions[id=submit-chapter]'),
            contains('kinds[id=chapter].formats[id=chapter-v1]'),
          ),
        ),
      ),
    );
  });
}
