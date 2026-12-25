library;

import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;
import 'package:dandori/src/core/checks.dart'
    show HandlerSpec, InternalWorkflowModule, RegisteredCheck;
import 'package:dandori/src/default_workflow_bundle.dart'
    show bundledDefaultSkills, bundledSchemaV1Bytes;
import 'package:dandori/src/workflow_loader.dart' show compileWorkflowNodeAsync;

import 'support/seam_internal.dart'
    show ConfiguredWorkflowRunner, composeEffectiveWorkflow;
import 'support/seam_press.dart';

/// A newsroom whose publish approval is answered by a handler in this process.
Future<(Project, String)> _open(
  Fields Function(Fields subject) answer,
  void Function() rechecked,
) async {
  final modules = [
    press(),
    InternalWorkflowModule(
      id: 'copy',
      internalChecks: {
        'first': RegisteredCheck(
          prepareApprovalAsync: (ctx) async => (
            eventFields: const <String, Object?>{},
            sectionEdits: const <String, String>{},
            extraResultData: const <String, Object?>{},
            approvalSubject: <String, Object?>{
              'workflow': 'newsroom',
              'transition': 'publish',
              'purpose': 'edition-choice',
              'id': ctx.id,
              'owner': owner,
              'revision': ctx.graph.byId[ctx.id]!.revision,
              'candidate': 'morning',
              'pages': 12,
              'desks': ['CITY', 'SPORT'],
            },
            promptSection: null,
            diagnostics: const <Diagnostic>[],
            recheck: () async {
              rechecked();
              return null;
            },
          ),
        ),
      },
    ),
  ];
  final yaml = newsroom
      .replaceFirst('desk: CITY', 'desk: CITY\nproviders: [{id: editorial}]')
      .replaceFirst('[press]', '[press, copy]')
      .replaceFirst('    command: publish', '''
    command: publish
    approvalPurpose: edition-choice
    approvals: [{id: wire, provider: editorial.answer}]
    guards:
      - {id: first, name: first}''');
  final effective = composeEffectiveWorkflow(
    project: source(yaml),
    modules: modules,
  );
  final compiled = await compileWorkflowNodeAsync(
    effective.document,
    bundledSkills: bundledDefaultSkills,
    schemaV1Bytes: bundledSchemaV1Bytes,
    policySources: effective.policySources,
    modules: modules,
    resolveProviders: (_) async => [
      HandlerSpec(
        name: 'editorial.answer',
        kind: 'approval',
        isExternal: true,
        invoke: (request, _) async => {
          'subject': answer(request['subject'] as Fields),
          'channel': 'wire',
          'reference': 'item/1',
          'owner': owner,
          'approved': true,
          'decisionId': 'decision-1',
        },
      ),
    ],
  );
  final s = Project(
    ConfiguredWorkflowRunner(
      codec: CoreMarkdownCodec(
        workflow: compiled.workflow,
        sectionValidators: compiled.registry.sectionValidators,
        boundRegistry: compiled.registry,
      ),
      registry: compiled.registry,
    ),
  );
  return (s, await create(s, 'CITY'));
}

const _args = ['--approval-channel', 'wire', '--approval-ref', 'item/1'];

void main() {
  for (final (label, edit) in <(String, void Function(Fields))>[
    ('changes the candidate', (subject) => subject['candidate'] = 'evening'),
    ('changes another field', (subject) => subject['pages'] = 16),
    ('adds a field', (subject) => subject['note'] = 'late'),
    ('removes a field', (subject) => subject.remove('pages')),
  ]) {
    test('a provider that $label in place is refused', () async {
      var rechecks = 0;
      final (s, id) = await _open((subject) {
        edit(subject);
        return subject;
      }, () => rechecks++);
      final before = s.snapshot();
      final writes = s.store.writes;
      final result = await s.write('publish', id, args: _args, code: 1);
      final error = rows(jsonDecode(result.out) as Fields, 'errors').single;
      expect(error['rule'], 'approval.rejected');
      expect(error['field'], 'approval-channel');
      expect(rechecks, 0);
      expect(s.snapshot(), before);
      expect(s.store.writes, writes);
    });
  }

  test('a provider that returns its unedited subject is accepted', () async {
    var rechecks = 0;
    late Fields given;
    final (s, id) = await _open((subject) => given = subject, () => rechecks++);
    await s.write('publish', id, args: _args);
    expect(rechecks, 1);
    final receipt = history(s.item(id)).last['approval'] as Fields;
    expect(receipt['subject'], given);
    await s.run(['check']);
  });
}
