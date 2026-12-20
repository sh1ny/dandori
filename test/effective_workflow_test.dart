@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dandori/src/configuration.dart' show composeEffectiveWorkflow;

import 'support/publishing.dart';

void main() {
  final bundled = (name: 'default.yaml', bytes: bundledWorkflowBytes);
  final custom = source(
    chapter.replaceFirst(
      'id: publishing',
      'id: publishing\nsummaryMaxScalarLength: 80',
    ),
    'book.yaml',
  );
  final projectPatch = layer(
    '  - {op: set, path: summaryMaxScalarLength, value: 81}',
    'project.yaml',
  );
  final first = layer(
    '''  - {op: append, path: loops, value: {id: temporary, limit: 3}}
  - {op: set, path: summaryMaxScalarLength, value: 82}''',
    'z.yaml',
  );
  final last = source(
    'schema: 1\r\ntype: patch\r\noperations:\r\n'
        '  - {op: remove, path: "loops[id=temporary]"}\r\n'
        '  - {op: set, path: summaryMaxScalarLength, value: 83}\r\n',
    'a.yaml',
  );

  for (final (project, bases) in <(WorkflowSource?, List<WorkflowSource>)>[
    (null, [bundled]),
    (custom, [custom]),
    (projectPatch, [bundled, projectPatch]),
  ]) {
    test(
      'ordered raw policy and effective limits: ${project?.name ?? 'bundled'}',
      () async {
        final expected = [
          for (final s in [...bases, first, last])
            (name: s.name, sha256: sha256.convert(s.bytes).toString()),
        ];
        final loaded = await loadWorkflow(
          project: project,
          patches: [first, last],
        );
        final workflow = loaded.codec.workflow;
        expect(workflow.policySources, expected);
        expect(workflow.summaryMaxScalarLength, 83);
        expect(
          workflow.id,
          project == custom ? 'publishing' : 'dandori-default',
        );
        final effective = composeEffectiveWorkflow(
          project: project,
          patches: [first, last],
        );
        expect(effective.policySources, expected);
        expect(effective.layerBaseDirs, isEmpty);
        final limit = effective.document['summaryMaxScalarLength']!;
        expect(limit.toPlain(), 83);
        expect((limit.sourceName, limit.line), ('a.yaml', 5));
        expect(effective.patchSummary!.lastOperationIndex, 1);
        expect(effective.patchSummary!.lastOperationLine, 5);
        expect(effective.patchSummary!.lastLayerName, 'a.yaml');
      },
    );
  }

  test('disk origins use supplied parents, not display names or cwd', () {
    final separator = Platform.pathSeparator;
    final patch = layer(
      '  - {op: set, path: summaryMaxScalarLength, value: 94}',
      r'.\team\limits.yaml',
    );
    final result = composeEffectiveWorkflow(
      project: custom,
      projectDiskPath: 'local${separator}workflow.yaml',
      patches: [patch],
      patchDiskPaths: ['other${separator}policy.yaml'],
    );
    expect(result.layerBaseDirs, {
      'book.yaml': 'local',
      'team/limits.yaml': 'other',
    });
    expect(result.document['summaryMaxScalarLength']!.sourceName, patch.name);
    expect(result.policySources.last.name, patch.name);
    expect(() => result.layerBaseDirs.clear(), throwsUnsupportedError);
    expect(() => result.policySources.clear(), throwsUnsupportedError);
  });

  test('project patch is applied even without explicit patches', () async {
    final loaded = await loadWorkflow(project: projectPatch);
    expect(loaded.codec.workflow.summaryMaxScalarLength, 81);
    final result = composeEffectiveWorkflow(project: projectPatch);
    expect(result.document['summaryMaxScalarLength']!.toPlain(), 81);
    expect(result.policySources, loaded.codec.workflow.policySources);
  });

  for (final (text, line) in [
    ('schema: 1\n', 1),
    ('schema: 1\ntype: [patch]\n', 2),
    ('schema: 1\n\ntype: mystery\n', 3),
  ]) {
    test(
      'bad project type at line $line refuses composition before patches',
      () async {
        final project = source(text, 'input.yaml');
        final patches = [source('broken', 'later.yaml')];
        final located = isA<FormatException>().having(
          (e) => e.message.split(':').take(2),
          'source and line',
          ['input.yaml', '$line'],
        );
        await expectLater(
          loadWorkflow(project: project, patches: patches),
          throwsA(located),
        );
        expect(
          () => composeEffectiveWorkflow(project: project, patches: patches),
          throwsA(located),
        );
      },
    );
  }

  test(
    'schema failure carries the last operation location and index',
    () async {
      final invalid = layer('''  - {op: remove, path: "loops[id=temporary]"}
  - {op: set, path: summaryMaxScalarLength, value: 0}''', 'final.yaml');
      await expectLater(
        loadWorkflow(project: custom, patches: [first, invalid]),
        throwsA(
          isA<FormatException>().having(
            (e) =>
                RegExp(r'^final\.yaml:(\d+)[^:]*\[(\d+)\]')
                    .firstMatch(e.message)
                    ?.groups([1, 2]),
            'layer line and operation index',
            ['5', '1'],
          ),
        ),
      );
    },
  );
}
