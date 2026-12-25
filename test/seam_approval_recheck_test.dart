@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/core/checks.dart'
    show
        ApprovalPrepareResult,
        InternalWorkflowModule,
        RegisteredCheck,
        HandlerSpec;
import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;
import 'package:dandori/src/default_workflow_bundle.dart'
    show bundledDefaultSkills, bundledSchemaV1Bytes;
import 'package:dandori/src/modules/default/shipped_modules.dart'
    show shippedModuleCatalog, v1DefaultModuleIds;
import 'package:dandori/src/workflow_loader.dart' show compileWorkflowNodeAsync;

import 'support/seam_press.dart';
import 'support/seam_internal.dart'
    show ConfiguredWorkflowRunner, composeEffectiveWorkflow;

// Exercise the real writer on both sides of the internal record change.
// On main we can still supply the subject and observe the missing operation.
T _shape<T>(Object current, Object original) =>
    (current is T ? current : original) as T;

ApprovalPrepareResult _prepared(
  Fields? subject,
  Future<Diagnostic?> Function()? operation,
) {
  const fields = <String, Object?>{};
  const edits = <String, String>{};
  const errors = <Diagnostic>[];
  return _shape<ApprovalPrepareResult>(
    (
      eventFields: fields,
      sectionEdits: edits,
      extraResultData: fields,
      approvalSubject: subject,
      promptSection: null,
      diagnostics: errors,
      recheck: operation,
    ),
    (
      eventFields: fields,
      sectionEdits: edits,
      extraResultData: fields,
      approvalSubject: subject,
      promptSection: null,
      diagnostics: errors,
    ),
  );
}

void _custom() {
  for (final (label, expected) in [
    ('unrelated candidate', <String>[]),
    ('replace with operation', ['second']),
    ('replace without operation', <String>[]),
    ('null subject', ['first']),
    ('no prompt', ['first']),
    ('own refusal', ['first']),
  ]) {
    test('red: $label', () async {
      final git = Trees();
      final trace = <String>[];
      final prompt = label != 'no prompt';
      final refusal = label == 'own refusal';
      final unrelated = label == 'unrelated candidate';
      final purpose = unrelated ? 'code-acceptance' : 'edition-choice';
      final two = prompt && !unrelated && !refusal;
      late final Project s;
      RegisteredCheck prepare(String name) => RegisteredCheck(
        prepareApprovalAsync: (ctx) async {
          final subject = <String, Object?>{
            'workflow': 'newsroom',
            'transition': 'publish',
            'purpose': purpose,
            'id': ctx.id,
            'owner': owner,
            'revision': ctx.graph.byId[ctx.id]!.revision,
            if (prompt && !refusal) 'candidate': 'copy-$name',
          };
          Future<Diagnostic?> check() async {
            expect(s.store.held, isFalse);
            trace.add(name);
            if (refusal) {
              return Diagnostic(
                location: ctx.id,
                field: 'edition',
                rule: 'press.withdrawn',
                reason: 'Edition withdrawn',
                repair: 'Choose another edition',
              );
            }
            return null;
          }

          return _prepared(
            name == 'second' && label == 'null subject' ? null : subject,
            unrelated ||
                    (name == 'second' && label == 'replace without operation')
                ? null
                : check,
          );
        },
      );
      final extra = InternalWorkflowModule(
        id: 'copy',
        internalChecks: {
          'first': prepare('first'),
          if (two) 'second': prepare('second'),
        },
      );
      final yaml = newsroom
          .replaceFirst('[press]', '[press, copy]')
          .replaceFirst(
            '    command: publish',
            [
              '    command: publish',
              if (prompt) ...[
                '    approvalPurpose: $purpose',
                '    approvals: [{id: tty, provider: terminal}]',
              ],
              '    guards:',
              '      - {id: first, name: first}',
              if (two) '      - {id: second, name: second}',
            ].join('\n'),
          );
      s = Project(
        await loadWorkflow(
          project: source(yaml),
          modules: [press(), extra],
          comparison: prompt ? git : null,
        ),
      );
      final id = await create(s, 'CITY');
      s.answer = 'publish $id';
      s.duringPrompt = () => trace.add('confirm');
      if (refusal) {
        final before = s.snapshot();
        final writes = s.store.writes;
        final result = await s.write('publish', id, code: 1);
        final error = rows(jsonDecode(result.out) as Fields, 'errors').single;
        expect(error['rule'], 'press.withdrawn');
        expect(error['field'], 'edition');
        expect(error['location'], id);
        expect(s.snapshot(), before);
        expect(s.store.writes, writes);
      } else {
        await s.write('publish', id);
        expect(s.item(id).fields['status'], 'printed');
      }
      if (prompt && !refusal) {
        final receipt = history(s.item(id)).last['approval'] as Fields;
        expect(
          (receipt['subject'] as Fields)['candidate'],
          two && label != 'null subject' ? 'copy-second' : 'copy-first',
        );
      }
      await s.run(['check']);
      expect(trace, [if (prompt) 'confirm', ...expected]);
      expect(git.calls, 0);
    });
  }
}

class _Checkout extends Trees {
  final trace = <String>[];
  bool unreadable = false;
  @override
  Future<String> head() async {
    trace.add('head');
    final value = await super.head();
    if (unreadable) throw const FormatException('unreadable');
    return value;
  }
}

Future<Scene> _pending(_Checkout git, Fields Function(Fields) answer) async {
  final patch = layer(
    '''  - {op: append, path: providers, value: {id: editorial}}
  - {op: append, path: "transitions[id=change-v1-accept-code].approvals", value: {id: wire, provider: editorial.answer}}''',
  );
  late final Project s;
  final effective = composeEffectiveWorkflow(patches: [patch]);
  // Exercise the provider contract in process. On 9961cea the JSON transport
  // round trip loses list identity, so even an unchanged raised subject fails
  // validation before the writer can reach the recheck.
  final compiled = await compileWorkflowNodeAsync(
    effective.document,
    bundledSkills: bundledDefaultSkills,
    schemaV1Bytes: bundledSchemaV1Bytes,
    policySources: effective.policySources,
    modules: shippedModuleCatalog,
    defaultSelection: v1DefaultModuleIds,
    resolveProviders: (_) async => [
      HandlerSpec(
        name: 'editorial.answer',
        kind: 'approval',
        isExternal: true,
        invoke: (request, _) {
          expect(s.store.held, isFalse);
          return answer(request);
        },
      ),
    ],
  );
  s = Project(
    ConfiguredWorkflowRunner(
      codec: CoreMarkdownCodec(
        workflow: compiled.workflow,
        sectionValidators: compiled.registry.sectionValidators,
        boundRegistry: compiled.registry,
      ),
      registry: compiled.registry,
      comparison: git,
    ),
  );
  git.locked = () => s.store.held;
  final c = Scene(s, git, await s.create(brief()));
  await s.write('submit', c.id, agent: author);
  await releaseWork(c);
  checkout(c, other, {spec: assertion});
  await lockFiles(c);
  await completeGenerated(c);
  checkout(c, candidate, {spec: assertion, 'lib/extra.dart': 'line\n' * 100});
  await c.submit();
  expect(c.status, 'awaiting-code-acceptance');
  git.add(
    head,
    {file: changed, spec: assertion, 'lib/extra.dart': 'line\n' * 100},
    [candidate],
  );
  git.trace.clear();
  return c;
}

void main() {
  _custom();
  for (final wire in [false, true]) {
    for (final (mode, rule, field) in <(String, String?, String?)>[
      ('accepted', null, null),
      ('dry run', null, null),
      ('moved', 'code_review.head_mismatch', 'candidate'),
      ('unreadable', 'code_review.git_error', 'candidate'),
      ('initial mismatch', 'code_review.head_mismatch', 'report'),
      ('initial error', 'code_review.git_error', 'report'),
      if (wire) ...[
        ('denial', 'approval.rejected', 'approval-channel'),
        for (final key in ['subject', 'channel', 'reference', 'owner'])
          ('invalid $key', 'approval.rejected', 'approval-channel'),
        ('provider failure', 'approval.provider_error', 'approval-channel'),
      ] else ...[
        ('EOF', 'commands.confirm_eof', null),
        ('bad prefix', 'commands.confirm_text', null),
        ('wrong id', 'commands.confirm_mismatch', null),
        ('moved, wrong id', 'code_review.head_mismatch', 'candidate'),
      ],
    ]) {
      test('compatibility: ${wire ? 'provider' : 'terminal'} $mode', () async {
        final git = _Checkout();
        var approvals = 0;
        void confirm() {
          git.trace.add('confirm');
          if (mode == 'moved' || mode == 'moved, wrong id') git.current = head;
          if (mode == 'unreadable') git.unreadable = true;
        }

        final c = await _pending(git, (request) {
          approvals++;
          confirm();
          if (mode == 'provider failure') throw StateError('unavailable');
          final subject = request['subject'] as Fields;
          expect(subject['candidate'], candidate);
          return {
            'subject': mode == 'invalid subject'
                ? {...subject, 'candidate': head}
                : subject,
            'channel': mode == 'invalid channel' ? 'other' : 'wire',
            'reference': mode == 'invalid reference' ? 'item/2' : 'item/1',
            'owner': mode == 'invalid owner' ? 'someone' : owner,
            'approved': mode != 'denial',
            'decisionId': 'decision-1',
          };
        });
        final s = c.s;
        s.interactive = !wire;
        s.duringPrompt = confirm;
        s.answer = switch (mode) {
          'EOF' => null,
          'bad prefix' => 'other ${c.id}',
          'wrong id' ||
          'moved, wrong id' => 'accept ${idOf(children(c).first)}',
          _ => 'accept ${c.id}',
        };
        if (mode == 'initial mismatch') git.current = head;
        if (mode == 'initial error') git.unreadable = true;
        final bytes = s.snapshot();
        final writes = s.store.writes;
        final reads = git.calls;
        final preview = mode == 'dry run';
        final result = await s.write(
          'accept',
          c.id,
          preview: preview,
          code: rule == null ? 0 : 1,
          args: wire
              ? ['--approval-channel', 'wire', '--approval-ref', 'item/1']
              : [],
        );
        final confirms = !preview && !mode.startsWith('initial');
        final rechecks = [
          'accepted',
          'moved',
          'unreadable',
          'wrong id',
          'moved, wrong id',
        ].contains(mode);
        if (rule != null) {
          final error = rows(jsonDecode(result.out) as Fields, 'errors').single;
          expect(error['rule'], rule);
          expect(error['location'], c.id);
          expect(error.containsKey('field'), field != null);
          expect(error['field'], field);
        }
        if (rule != null || preview) {
          expect(s.snapshot(), bytes);
          expect(s.store.writes, writes);
        } else {
          expect(c.status, 'code-review');
          expect(s.store.writes, writes + 1);
          final receipt = c.events.last['approval'] as Fields;
          expect((receipt['subject'] as Fields)['candidate'], candidate);
          expect(data(result)['approval'], receipt);
        }
        await s.run(['check']);
        expect(git.trace, [
          'head',
          if (confirms) 'confirm',
          if (rechecks) 'head',
        ]);
        expect(git.calls - reads, rechecks ? 2 : 1);
        expect(s.prompts, hasLength(!wire && confirms ? 1 : 0));
        expect(approvals, wire && confirms ? 1 : 0);
      });
    }
  }
}
