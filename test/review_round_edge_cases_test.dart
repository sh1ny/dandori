import 'dart:io';
import 'dart:typed_data';

import 'support/code_review.dart';

WorkflowSource _workflowBytes(String name, String yaml) =>
    (name: name, bytes: Uint8List.fromList(utf8.encode(yaml)));

List<WorkflowSource> _skillResources() {
  final result = <WorkflowSource>[];
  final skillsDir = Directory('lib/workflows/skills');
  for (final dir in skillsDir.listSync().whereType<Directory>()) {
    final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
    for (final file in dir.listSync().whereType<File>()) {
      final fileName = file.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final normalized = file.readAsStringSync().replaceAll('\r\n', '\n');
      result.add((
        name: 'skills/$name/$fileName',
        bytes: Uint8List.fromList(utf8.encode(normalized)),
      ));
    }
  }
  return result;
}

String _defaultYamlWithoutReviewCycles() {
  final baseText = File('lib/workflows/default.yaml').readAsStringSync();
  final stripped = baseText.replaceFirst(
    RegExp(
      r'reviewCycles:\r?\n  plan:\r?\n    rounds: 3\r?\n  code:\r?\n    rounds: 3\r?\n',
    ),
    '',
  );
  expect(stripped, isNot(equals(baseText)));
  return stripped;
}

Future<Scene> _openWithProject(WorkflowSource project) async {
  final git = Trees();
  final runner = await loadWorkflow(
    project: project,
    comparison: git,
    resources: _skillResources(),
    patches: [
      formats(['story', 'task']),
    ],
  );
  final s = Project(runner, [plan(), work(epicId)]);
  git.locked = () => s.store.held;
  final id = await s.create(work(storyId), parent: epicId);
  final scene = Scene(s, git, id);
  await scene.complete();
  return scene;
}

void main() {
  test('omitted or partial reviewCycles defaults independently to 3', () async {
    final withoutCycles = _defaultYamlWithoutReviewCycles();

    final cNone = await _openWithProject(
      _workflowBytes('none.yaml', withoutCycles),
    );
    await cNone.submit();
    expect((cNone.submission['policy'] as Fields)['roundLimit'], 3);

    final cPlanOnly = await _openWithProject(
      _workflowBytes(
        'plan-only.yaml',
        '$withoutCycles\nreviewCycles:\n  plan:\n    rounds: 2\n',
      ),
    );
    await cPlanOnly.submit();
    expect((cPlanOnly.submission['policy'] as Fields)['roundLimit'], 3);
  });

  test('reviewCycles rejects unknown keys and wrong shapes', () async {
    final withoutCycles = _defaultYamlWithoutReviewCycles();
    for (final snippet in [
      'reviewCycles: 3\n',
      'reviewCycles: null\n',
      'reviewCycles:\n  other:\n    rounds: 2\n',
      'reviewCycles:\n  plan: 2\n',
      'reviewCycles:\n  plan:\n    limit: 2\n',
      'reviewCycles:\n  code:\n    rounds: 0\n',
      'reviewCycles:\n  plan:\n    rounds: null\n',
    ]) {
      await expectLater(
        loadWorkflow(
          project: _workflowBytes('bad.yaml', '$withoutCycles\n$snippet'),
        ),
        throwsFormatException,
      );
    }
  });

  test('step roundLimit rejects non-review steps, bad values, and arbitrary missing leaves', () async {
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "steps[id=plan-v3-draft].roundLimit", value: 2}',
          ),
        ],
      ),
      throwsFormatException,
    );
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "steps[id=plan-v3-review].roundLimit", value: 0}',
          ),
        ],
      ),
      throwsFormatException,
    );
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "steps[id=plan-v3-review].roundLimit", value: "2"}',
          ),
        ],
      ),
      throwsFormatException,
    );
    await expectLater(
      loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "steps[id=plan-v3-review].unknownLeaf", value: 2}',
          ),
        ],
      ),
      throwsFormatException,
    );
  });

  test('later set on steps[id=...].roundLimit wins and legacy reviewPacket still loads', () async {
    final c = await Scene.open(
      patches: [
        layer('''
  - {op: set, path: "steps[id=story-review].roundLimit", value: 5}
  - {op: set, path: "steps[id=story-review].roundLimit", value: 2}'''),
      ],
    );
    await c.submit();
    expect((c.submission['policy'] as Fields)['roundLimit'], 2);

    final withoutStepCycle = File('lib/workflows/default.yaml')
        .readAsStringSync()
        .replaceAll(', reviewCycle: plan', '');
    await loadWorkflow(
      project: _workflowBytes('legacy-review-packet.yaml', withoutStepCycle),
      resources: _skillResources(),
      patches: [
        layer(
          '  - {op: set, path: "steps[id=plan-v3-review].roundLimit", value: 2}',
        ),
      ],
    );
  });
}
