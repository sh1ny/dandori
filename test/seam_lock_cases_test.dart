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

  for (final (label, limit, patches) in [
    ('the workflow', '\n          maxFiles: 0', <WorkflowSource>[]),
    (
      'a patch',
      '',
      [
        layer(
          '  - {op: set, path: "kinds[id=chapter].formats[id=chapter-v1]'
          '.testLock.maxFiles", value: 0}',
        ),
      ],
    ),
  ]) {
    test('a bad limit is reported on its own line in $label', () async {
      final text = '${chapter}modules: [default]\n'
          .replaceFirst('initial: writing', '''initial: writing
        testLock:
          directory: test
          marker: PENDING$limit''')
          .replaceFirst('command: submit', '''command: submit
    guards: [{id: seal, name: testLockManifest}]''');
      final file = patches.isEmpty ? 'fiction.yaml' : 'team.yaml';
      final expected = patches.isEmpty
          ? text.split('\n').indexWhere((l) => l.contains('maxFiles')) + 1
          : 4;
      await expectLater(
        loadWorkflow(project: source(text), patches: patches),
        throwsA(
          isA<FormatException>().having(
            (e) =>
                RegExp(r'\w+\.yaml:\d+')
                    .allMatches(e.message)
                    .map((m) => m[0])
                    .toSet(),
            'locations',
            {'$file:$expected'},
          ),
        ),
      );
    });
  }

  test('an error that names no declared key keeps the setting line', () async {
    final text =
        '${chapter}modules: [cycles, default]\n'
        'reviewCycles:\n'
        '  plan: {rounds: 0}\n'
        '  "": {rounds: 2}\n';
    final line =
        text.split('\n').indexWhere((l) => l.contains('rounds: 0')) + 1;
    await expectLater(
      loadWorkflow(project: source(text)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'refusal',
          startsWith('[cycles.invalid_rounds] fiction.yaml:$line: '),
        ),
      ),
    );
  });
}
