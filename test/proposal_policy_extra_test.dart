import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:dandori/src/modules/default/proposal_policy.dart';

import 'support/guard.dart';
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

const _hold = 'awaiting-code-acceptance';
const _needs = 'needs-code-acceptance';
const _restored = 'the status before the block';
const _negatedFirst = [
  ('open', 'code-review', 'no-need'),
  ('open', _hold, null),
];

/// A change with its tasks done and code at the pinned level. The owner
/// accepted the proposal without the policy guard if [accepted] is true, or
/// its review alone released it.
Future<Scene> _raised(
  List<(String, String, String?)> edges, {
  required bool accepted,
  WorkflowSource? project,
  List<String> extraOps = const [],
}) async {
  final submit = 'transitions[id=change-v1-submit-code].edges';
  final patches = [
    layer(
      [
        '  - {op: remove, path: "transitions[id=change-v1-accept].guards[id=proposal-acceptance-policy]"}',
        '  - {op: append, path: gates, value: {id: no-need, checks: [{id: none, name: "!needsCodeAcceptance"}]}}',
        ...extraOps,
        for (final (i, (from, to, gate)) in edges.indexed)
          '  - {op: append, path: "$submit", value: {id: new-$i, from: change-v1-$from, ${to == _restored ? 'restoreBeforeBlock: true, loop: work-blocks' : 'to: change-v1-$to'}${gate == null ? '' : ', gates: [$gate]'}}}',
        for (final id in ['open-accept', 'open', 'fixing-accept', 'fixing'])
          '  - {op: remove, path: "$submit[id=from-$id]"}',
      ].join('\n'),
    ),
  ];
  final Scene c;
  if (project == null) {
    c = await proposalScene(
      input: brief(hit: accepted ? 'components' : ''),
      patches: patches,
    );
  } else {
    final g = Trees();
    final s = Project(
      await loadWorkflow(comparison: g, project: project, patches: patches),
      [plan()],
    );
    g.locked = () => s.store.held;
    final id = await s.create(brief(hit: accepted ? 'components' : ''));
    await s.write('submit', id, agent: author);
    c = Scene(s, g, id);
  }
  await releaseWork(c);
  if (accepted) {
    c.s.answer = 'accept ${c.id}';
    await releaseWork(c, accept: true);
  }
  checkout(c, other, {spec: assertion});
  await lockFiles(c);
  await completeGenerated(c);
  checkout(c, candidate, {
    spec: assertion,
    'lib/count.dart': 'print();\n' * 100,
  });
  return c;
}

/// Checks the submitted record as if the submission had moved it to [status].
Future<Result> _checkMovedTo(Scene c, String status) => command(
  c.s.runner,
  Memory([
    for (final row in c.s.store.rows)
      if (idOf(row.item) != c.id)
        row.item
      else
        change(
          row.item,
          fields: {
            'status': status,
            'history': [
              ...c.events.take(c.events.length - 1),
              {...c.events.last, 'to': status},
            ],
          },
        ),
  ]),
  c.s,
  ['check'],
);

void main() {
  for (final accepted in [true, false]) {
    for (final (name, edges) in [
      ('a negated edge', _negatedFirst),
      (
        "another status's gate",
        [
          ('fixing', 'decision', 'needs-code-acceptance'),
          ('open', _hold, 'needs-code-acceptance'),
          ('open', 'code-review', null),
        ],
      ),
    ]) {
      test('$name listed first keeps the hold, accepted=$accepted', () async {
        final c = await _raised(edges, accepted: accepted);
        await c.submit();
        expect(c.status, _hold);
        await c.s.run(['check']);
      });
    }
  }

  test('a submission held behind negated edges fits only two steps', () async {
    final c = await _raised([
      _negatedFirst.first,
      ('open', 'decision', 'no-need'),
      _negatedFirst.last,
    ], accepted: true);
    await c.submit();
    expect(c.status, _hold);
    // Earlier versions sent such a record through the first negated edge.
    final old = await _checkMovedTo(c, 'code-review');
    expect(old.code, 0, reason: old.out);
    refused(
      await _checkMovedTo(c, 'decision'),
      'code_review.acceptance_required',
    );
  });

  test('a held record cannot take the old route later', () async {
    final c = await _raised([
      ..._negatedFirst,
      ('fixing', 'code-review', 'no-need'),
      ('fixing', _hold, null),
    ], accepted: true);
    await c.submit();
    await c.withdraw();
    await c.submit();
    expect(c.status, _hold);
    refused(
      await _checkMovedTo(c, 'code-review'),
      'code_review.acceptance_required',
    );
  });

  for (final (first, target, wrong) in [
    (_needs, 'code-review', _hold),
    ('$_needs, below-acceptance-minimum', _hold, 'decision'),
  ]) {
    test('of two gated edges, [$first] first leads to $target', () async {
      final c = await _raised([
        ('open', 'code-review', first),
        ('open', _hold, _needs),
        ('open', 'decision', null),
      ], accepted: true);
      await c.submit();
      expect(c.status, target);
      refused(await _checkMovedTo(c, wrong), 'code_review.acceptance_required');
    });
  }

  test('a submission can restore the status before a block', () async {
    final c = await _raised([
      ('blocked', 'code-review', 'no-need'),
      ('blocked', 'decision', 'no-need'),
      ('blocked', _restored, null),
      ('open', _hold, _needs),
      ('open', 'code-review', null),
    ], accepted: true);
    await c.s.write('block', c.id, agent: c.implementer, reason: 'Waiting');
    expect(c.status, 'blocked');
    await c.submit();
    expect(c.status, 'open');
    await c.s.run(['check']);
    refused(
      await _checkMovedTo(c, 'decision'),
      'code_review.acceptance_required',
    );
  });

  test('a submission restores the pre-block status when a closed fixed edge shadows it', () async {
    final workflow = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst(
          'canHaveChildrenIn: [change-v1-open, change-v1-blocked]',
          'canHaveChildrenIn: [change-v1-open, change-v1-blocked, change-v1-staging, change-v1-parked]',
        );
    final c = await _raised(
      [
        ('open', _hold, _needs),
        ('open', 'code-review', null),
        ('parked', 'code-review', 'no-need'),
        ('parked', 'staging', 'no-need'),
        ('parked', _restored, null),
      ],
      accepted: true,
      project: source(workflow, 'default.yaml'),
      extraOps: [
        '  - {op: append, path: steps, value: {id: change-v1-staging, formatRef: change-v1, status: staging}}',
        '  - {op: append, path: steps, value: {id: change-v1-parked, formatRef: change-v1, status: parked}}',
        '  - {op: append, path: transitions, value: {id: change-v1-stage, command: stage, actor: assignee, edges: [{id: from-open, from: change-v1-open, to: change-v1-staging}]}}',
        '  - {op: append, path: "transitions[id=change-v1-block].edges", value: {id: from-staging, from: change-v1-staging, to: change-v1-blocked}}',
        '  - {op: remove, path: "transitions[id=change-v1-resume].edges[id=restore]"}',
        '  - {op: append, path: "transitions[id=change-v1-resume].edges", value: {id: to-parked, from: change-v1-blocked, to: change-v1-parked, loop: work-blocks}}',
      ],
    );
    await c.s.write('stage', c.id, agent: c.implementer);
    expect(c.status, 'staging');
    await c.s.write('block', c.id, agent: c.implementer, reason: 'Waiting');
    expect(c.status, 'blocked');
    await c.s.write('resume', c.id, agent: c.implementer);
    expect(c.status, 'parked');
    await c.submit();
    expect(c.status, 'staging');
    await c.s.run(['check']);
    refused(
      await _checkMovedTo(c, 'code-review'),
      'code_review.acceptance_required',
    );
  });

  test('a gated fixed edge works before a restore edge', () async {
    final c = await _raised([
      ('blocked', _hold, 'no-need'),
      ('blocked', 'code-review', _needs),
      ('blocked', _restored, 'no-need'),
    ], accepted: true);
    await c.s.write('block', c.id, agent: c.implementer, reason: 'Waiting');
    await c.submit();
    expect(c.status, 'code-review');
    await c.s.run(['check']);
  });

  test('check ignores the other checks on an edge', () async {
    // The live gate never reaches the last edge. The record does not say so.
    const other = 'below-acceptance-minimum';
    final c = await _raised([
      ('open', _hold, 'no-need'),
      ('open', 'code-review', other),
      ('open', 'decision', other),
    ], accepted: false);
    await c.submit();
    expect(c.status, 'code-review');
    final edited = await _checkMovedTo(c, 'decision');
    expect(edited.code, 0, reason: edited.out);
  });

  test('a withdrawn record may take an ungated edge to the old step', () async {
    final c = await _raised([
      ..._negatedFirst,
      ('fixing', 'code-review', null),
    ], accepted: true);
    await c.submit();
    expect(c.status, _hold);
    await c.withdraw();
    await c.submit();
    expect(c.status, 'code-review');
    await c.s.run(['check']);
  });

  test('a review keeps the old route closed', () async {
    final c = await _raised([
      ('fixing', 'decision', 'no-need'),
      ('fixing', _hold, null),
      ('open', 'code-review', _needs),
    ], accepted: true);
    await c.submit();
    expect(c.status, 'code-review');
    await c.verdict(
      request: true,
      roles: [...core, 'simplicity', 'adversarial'],
      findings: [issue()],
    );
    expect(c.status, 'fixing');
    await c.submit();
    expect(c.status, _hold);
    refused(
      await _checkMovedTo(c, 'decision'),
      'code_review.acceptance_required',
    );
  });

  for (final (name, gate) in [
    ('no edge with the check', null),
    ('the check on its edge', _needs),
  ]) {
    test('a step with $name, while another step has one', () async {
      final c = await _raised([
        ('fixing', 'code-review', 'no-need'),
        ('fixing', _hold, null),
        ('open', _hold, gate),
        if (gate != null) ('open', 'code-review', null),
      ], accepted: false);
      if (gate == null) {
        refused(await c.submit(code: 1), 'code_review.acceptance_required');
        expect(c.status, 'open');
      } else {
        await c.submit();
        expect(c.status, _hold);
        await c.s.run(['check']);
      }
    });
  }

  test('pinned sources skip maps that were not read from a record', () {
    final state = ProposalPolicyReplayState()
      ..pinnedPolicy = {
        'sources': [
          <Object?, Object?>{'name': 'a.yaml', 'sha256': 'a'},
          null,
          {'name': 1, 'sha256': 'b'},
          {'name': 'c.yaml', 'sha256': 'c'},
        ],
      };
    expect(state.pinnedWorkflowSources, [(name: 'c.yaml', sha256: 'c')]);
  });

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
      if (!path.endsWith('.dart') ||
          path == 'lib/src/code_review.dart' ||
          path.startsWith('lib/src/modules/default/')) {
        continue;
      }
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
