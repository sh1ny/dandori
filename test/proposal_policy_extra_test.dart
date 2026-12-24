import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';

import 'support/planning.dart';
import 'support/seam_internal.dart';

const _threshold = 'kinds[id=change].formats[id=change-v1].acceptanceMinimum';

const _v1 = 'kinds[id=chapter].formats[id=chapter-v1]';
const _v2 = 'kinds[id=chapter].formats[id=chapter-v2]';

/// Validates a Dart host with a chapter-v2 base, a chapter-v1 override for the
/// global format number and the [supplied] thresholds by format path.
Future<void> _validateHost(Map<String, Object?> supplied) async {
  final text = chapter
      .replaceFirst('schema: 1', 'schema: 1\nformatVersion: 2')
      .replaceFirst('createFormat: 1', 'createFormat: 2')
      .replaceFirst('steps:\n', '''      - id: chapter-v2
        format: 2
        initial: composing
        sections: [{id: story, name: Story, shape: prose}]
levels: [{id: low, rank: 1}, {id: high, rank: 2}]
steps:
  - {id: composing, formatRef: chapter-v2, status: composing}
  - {id: issued, formatRef: chapter-v2, status: issued, terminal: true}
''')
      .replaceFirst('loops:\n', '''  - id: issue
    command: issue
    actor: author
    edges: [{id: issue, from: composing, to: issued}]
loops:
''');
  final runner =
      await loadWorkflow(project: source(text)) as ConfiguredWorkflowRunner;
  final w = runner.codec.workflow;
  final host = Workflow(
    formatVersion: 1,
    summaryMaxScalarLength: w.summaryMaxScalarLength,
    summaryFieldName: w.summaryFieldName,
    fieldOrder: w.fieldOrder,
    cliChannel: w.cliChannel,
    bootstrapChannel: w.bootstrapChannel,
    createAction: w.createAction,
    editAction: w.editAction,
    editSectionField: w.editSectionField,
    importAction: w.importAction,
    lockExtraFields: w.lockExtraFields,
    identityLockFields: w.identityLockFields,
    evidenceFields: w.evidenceFields,
    kinds: w.kinds,
    readCommands: w.readCommands,
    steps: w.steps,
    levels: w.levels,
    scopedExtensions: {
      'default': {'acceptanceMinimum': supplied},
    },
  );
  expect(host.kinds['chapter']!.formatId, 'chapter-v2');
  expect(host.resolveKind('chapter', 1)!.formatId, 'chapter-v1');
  runner.registry.validateWorkflow(host);
}

Matcher _refuses(String path) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'message',
    allOf(
      contains('[proposal.invalid_minimum]'),
      contains('$path.acceptanceMinimum'),
      contains('Repair: '),
    ),
  ),
);

void main() {
  test('a Dart host cannot supply a null threshold', () async {
    await expectLater(_validateHost({_v2: null}), _refuses(_v2));
  });

  test('a Dart override for the global format number is validated', () async {
    await expectLater(
      _validateHost({_v1: 'absent', _v2: 'high'}),
      _refuses(_v1),
    );
  });

  test('a valid threshold does not hide a later bad one', () async {
    await expectLater(
      _validateHost({_v1: 'low', _v2: 'absent'}),
      _refuses(_v2),
    );
  });

  test('a Dart threshold for an unknown format is still validated', () async {
    const gone = 'kinds[id=chapter].formats[id=gone]';
    await _validateHost({gone: 'low'});
    await expectLater(_validateHost({gone: 'absent'}), _refuses(gone));
  });

  test('a Dart host may leave any threshold out', () async {
    await _validateHost({});
    await _validateHost({_v2: 'high'});
    await _validateHost({_v1: 'low', _v2: 'high'});
  });

  for (final value in ['absent', '" "']) {
    test('a patched threshold $value names the patch and its line', () async {
      await expectLater(
        loadWorkflow(
          patches: [layer('  - {op: set, path: "$_threshold", value: $value}')],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('team.yaml:4: [proposal.invalid_minimum]'),
              isNot(contains('default.yaml')),
            ),
          ),
        ),
      );
    });
  }

  test('only the shipped policy reads proposal state', () {
    // Code review and the default module are the shipped policy. Every other
    // file under lib/src is engine code.
    const policy = ['lib/src/code_review.dart', 'lib/src/modules/default/'];
    final private = RegExp(
      r'proposalPolicy|proposalAcceptance|proposalAccepted|ownerAccepted|codeAccepted|pinnedPolicy|acceptanceMinimum|needsCodeAcceptance|acceptancePolicy|proposal\.',
      caseSensitive: false,
    );
    final scanned = <String>[];
    final reads = <String>[];
    for (final file in Directory(
      'lib/src',
    ).listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || policy.any(path.startsWith)) continue;
      scanned.add(path);
      final unit = parseString(
        content: file.readAsStringSync(),
        path: path,
      ).unit;
      for (var t = unit.beginToken; !t.isEof; t = t.next!) {
        if (private.hasMatch(t.lexeme)) reads.add('$path: ${t.lexeme}');
      }
    }
    expect(scanned, contains('lib/src/engine.dart'));
    expect(reads, isEmpty);
  });
}
