@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/modules/default/cycles.dart';
import 'package:dandori/src/modules/default/review_config.dart';
import 'package:dandori/src/workflow.dart'
    show ActorRole, KindSpec, StepSpec, TransitionSpec, VerdictRole;

import 'support/seam_review_host.dart';

const _path = 'steps[id=story-review]';
const _auto = {
  'choices': [
    {'id': 'security', 'reason': 'input boundary'},
  ],
};
List<String> _ids(Scene c) =>
    rows(c.submission, 'reviewers').map((r) => r['id'] as String).toList();
const _pass = TransitionSpec(
  id: 'edge',
  action: 'mark',
  from: {'open'},
  to: 'next',
  actor: ActorRole.author,
  verdictRole: VerdictRole.pass,
);
const _request = TransitionSpec(
  action: 'redo',
  from: {'open'},
  to: 'next',
  actor: ActorRole.author,
  verdictRole: VerdictRole.request,
);
KindSpec _kind(
  KindSpec k, {
  Map<int, KindSpec> versions = const {},
  bool duplicate = false,
}) => KindSpec(
  name: k.name,
  prefix: k.prefix,
  isRoot: k.isRoot,
  allowedChildren: k.allowedChildren,
  directoryName: k.directoryName,
  initialStatus: k.initialStatus,
  bootstrapInitialStatuses: k.bootstrapInitialStatuses,
  liveStatuses: k.liveStatuses,
  closedStatuses: k.closedStatuses,
  canHaveChildrenIn: k.canHaveChildrenIn,
  sections: k.sections,
  stepsByStatus: k.stepsByStatus,
  formatId: k.formatId,
  formatNumber: k.formatNumber,
  editRules: k.editRules,
  transitions: duplicate
      ? const {'mark': _pass, 'again': _pass}
      : k.transitions,
  allTransitions: duplicate ? const [_pass, _pass] : k.allTransitions,
  versions: versions,
);
void main() {
  late ConfiguredWorkflowRunner runner;
  late Workflow w;
  setUpAll(() async {
    runner = await loadWorkflow() as ConfiguredWorkflowRunner;
    w = runner.codec.workflow;
  });
  for (final yaml in [false, true])
    test('validate every supplied Dart slot before use fromYaml=$yaml', () {
      final validate = runner.registry.validateWorkflow;
      validate(host(w, yaml: yaml));
      for (final (key, value, code) in <(String, Object?, String)>[
        ('selection', null, 'modules.type'),
        ('selection', 3, 'modules.type'),
        ('selection', ' auto', 'review.invalid_selection'),
        ('choices', null, 'modules.type'),
        ('choices', false, 'modules.type'),
        ('choices', ['security'], 'modules.type'),
        ('choices', [{}], 'modules.missing_field'),
        (
          'choices',
          [
            {'id': 'BAD'},
          ],
          'review.invalid_choice',
        ),
        (
          'choices',
          [
            {'id': 'security', 'x': true},
          ],
          'modules.unknown_field',
        ),
        (
          'choices',
          [
            {'id': 'security'},
            {'id': 'security'},
          ],
          'review.duplicate_choice',
        ),
        (
          'choices',
          [
            {'id': 'gone'},
          ],
          'review.unknown_choice',
        ),
        ('release', null, 'modules.type'),
        ('release', false, 'modules.type'),
        ('release', ' ', 'review.invalid_release'),
        ('release', 'story-v3-handoff', 'review.invalid_release'),
        ('release', 'absent', 'review.invalid_release'),
      ]) {
        final copy = host(
          w,
          yaml: yaml,
          slots: slot(w, key, value, path: _path),
        );
        expect(
          () => validate(copy),
          diagnostic(code, ['story-review']),
          reason: '$key=$value',
        );
      }
    });
  for (final key in ['selection', 'choices', 'release'])
    test('a Dart typo cannot drop $key', () {
      final copy = host(
        w,
        slots: slot(w, key, switch (key) {
          'choices' => [],
          'selection' => 'auto',
          _ => 'story-v2-handoff',
        }, path: 'steps[id=story-typo]'),
      );
      expect(
        () => runner.registry.validateWorkflow(copy),
        diagnostic('review.unknown_step', ['story-typo']),
      );
    });
  test('an override keyed by global version is resolved even though allKindSpecs omits it', () {
    final source = w.resolveKind('story', 2)!;
    const special = StepSpec(
      id: 'alternate-review',
      formatRef: 'story-v2',
      status: 'review',
    );
    final raw = _kind(source, duplicate: true);
    final override = KindSpec(
      name: raw.name,
      prefix: raw.prefix,
      isRoot: false,
      allowedChildren: raw.allowedChildren,
      directoryName: raw.directoryName,
      initialStatus: raw.initialStatus,
      bootstrapInitialStatuses: raw.bootstrapInitialStatuses,
      liveStatuses: raw.liveStatuses,
      closedStatuses: raw.closedStatuses,
      canHaveChildrenIn: raw.canHaveChildrenIn,
      sections: raw.sections,
      stepsByStatus: {...raw.stepsByStatus, 'review': special},
      formatId: raw.formatId,
      formatNumber: w.formatVersion,
      editRules: raw.editRules,
      transitions: raw.transitions,
      allTransitions: raw.allTransitions,
    );
    final base = _kind(
      w.resolveKind('story', 3)!,
      versions: {w.formatVersion: override, 2: source},
    );
    final copy = host(
      w,
      kinds: {...w.kinds, 'story': base},
      steps: {...w.steps, special.id: special},
    );
    expect(copy.resolveKind('story', w.formatVersion), same(override));
    expect(copy.allKindSpecs, isNot(contains(same(override))));
    runner.registry.validateWorkflow(copy);
    final invalid = host(
      copy,
      slots: slot(
        copy,
        'selection',
        'not-a-mode',
        path: 'steps[id=alternate-review]',
      ),
    );
    expect(
      () => runner.registry.validateWorkflow(invalid),
      diagnostic('review.invalid_selection', ['alternate-review']),
    );
  });
  test(
    'const host verdict fallback and scoped precedence are per transition',
    () {
      for (final value in [null, 5, 'bogus', 'pass', 'request']) {
        final copy = host(
          w,
          slots: slot(w, 'verdictRole', value, path: 'transitions[id=edge]'),
        );
        expect(
          transitionVerdictRoleOf(copy, _pass),
          value == 'request' ? VerdictRole.request : VerdictRole.pass,
        );
        expect(transitionVerdictRoleOf(copy, _request), VerdictRole.request);
      }
      expect(transitionVerdictRoleOf(w, _pass), VerdictRole.pass);
      expect(
        transitionVerdictRoleOf(
          w,
          const TransitionSpec(
            action: 'silent',
            from: {'a'},
            actor: ActorRole.author,
          ),
        ),
        isNull,
      );
    },
  );
  test(
    'old Dart reader omissions, casts and scope precedence do not change',
    () {
      for (final bad in [null, 3, 'bad']) {
        final copy = host(
          w,
          slots: slot(w, 'reviewCycles', bad, owner: 'cycles'),
        );
        expect(cycleConfigOf(copy, 'code'), isNull);
        final reviewers = host(w, slots: slot(w, 'reviewers', bad));
        expect(reviewersOf(reviewers), isEmpty);
      }
      for (final bad in [null, 3]) {
        expect(
          stepCycleOf(
            host(
              w,
              slots: slot(w, 'cycle', bad, owner: 'cycles', path: _path),
            ),
            'story-review',
          ),
          isNull,
        );
      }
      final limits = host(
        w,
        slots: slot(w, 'reviewCycles', {
          'code': {'rounds': 6, 'legacyRounds': 2},
        }, owner: 'cycles'),
      );
      for (final value in [null, '9', 4]) {
        final copy = host(
          limits,
          slots: slot(
            limits,
            'roundLimit',
            value,
            path: _path,
            owner: 'cycles',
          ),
        );
        expect(
          stepEffectiveRoundLimitOf(copy, 'story-review'),
          value == 4 ? 4 : 6,
        );
        expect(stepLegacyRoundsOf(copy, 'story-review'), 2);
      }
      for (final key in ['rounds', 'legacyRounds']) {
        final wrong = host(
          w,
          slots: slot(w, 'reviewCycles', {
            'code': {key: 'two'},
          }, owner: 'cycles'),
        );
        expect(() => cycleConfigOf(wrong, 'code'), throwsA(isA<TypeError>()));
      }
      expect(
        reviewersOf(host(w, slots: slot(w, 'reviewers', [null, false]))),
        isEmpty,
      );
      expect(
        () => reviewersOf(
          host(
            w,
            slots: slot(w, 'reviewers', [
              {'id': 2},
            ]),
          ),
        ),
        throwsA(isA<TypeError>()),
      );
    },
  );
  test('omitted selection pins the default mode', () async {
    final c = await Scene.open();
    final text = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst(
          'selection: default, cycle: code, release: story-v2-handoff',
          'cycle: code, release: story-v2-handoff',
        );
    expect(text, isNot(utf8.decode(bundledWorkflowBytes)));
    c.s.runner = await loadWorkflow(
      project: source(text, 'default.yaml'),
      comparison: c.git,
      patches: [
        formats(['story', 'task']),
      ],
    );
    await c.submit();
    expect((c.submission['policy'] as Fields)['selection'], 'default');
  });
  test('explicit additions retain the floor, order and instructions after the patch disappears', () async {
    final c = await Scene.open(
      complexity: 'involved',
      patches: [
        layer('''  - {op: set, path: "$_path.selection", value: explicit}
  - {op: append, path: "$_path.choices", value: {id: security}}
  - {op: append, path: "$_path.choices", value: {id: performance}}'''),
      ],
    );
    await c.submit();
    expect(_ids(c), high);
    final policy = c.submission['policy'] as Fields;
    expect(policy['selection'], 'explicit');
    expect(policy['choices'], ['security', 'performance']);
    expect(policy['release'], 'story-v2-handoff');
    expect(policy['step'], 'story-review');
    expect(policy['levels'], {'low': 1, 'medium': 2, 'high': 3});
    final before = await c.packet('security');
    expect(before['instructions'], isNotEmpty);
    await c.restart(
      patches: [
        editSetting('reviewers[id=security].skill', 'dandori-simplicity'),
      ],
    );
    final after = await c.packet('security');
    expect(after['instructions'], before['instructions']);
    await c.verdict(roles: high, request: true, findings: [issue()]);
    await c.submit();
    expect(_ids(c), high);
    expect(c.submission, isNot(contains('policy')));
    expect(rows(c.submission, 'reviewers')[3]['reasons'], ['explicit']);
    expect(
      (rows(c.submission, 'reviewers')[3]['skill'] as Map)['id'],
      'dandori-security',
    );
    await c.restart();
  });
  test(
    'current auto authorization and attachments precede pinned carry-over',
    () async {
      final auto = editSetting('$_path.selection', 'auto');
      final c = await Scene.open(patches: [auto]);
      await c.submit(extra: _auto);
      expect(_ids(c), [...core, 'security']);
      await c.verdict(
        request: true,
        roles: [...core, 'security'],
        findings: [issue()],
      );
      await c.restart();
      refused(
        await c.submit(extra: _auto, code: 1),
        'code_review.choices_disallowed',
      );
      await c.restart(
        patches: [
          auto,
          layer(
            '  - {op: remove, path: "reviewers[id=security].attachments[id=main]"}',
          ),
        ],
      );
      refused(
        await c.submit(extra: _auto, code: 1),
        'code_review.invalid_choices',
      );
      await c.submit();
      expect(_ids(c), [...core, 'security']);
      expect(rows(c.submission, 'reviewers').last['reasons'], [
        'carry-over',
        'input boundary',
      ]);
      await c.restart();
    },
  );
  for (final legacy in [true, false])
    test(
      'two releases preserve first-release fallback only for unpinned records: legacy=$legacy',
      () async {
        final c = await Scene.open(
          patches: [editSetting('$_path.roundLimit', '1')],
        );
        await c.submit();
        final events = (jsonDecode(jsonEncode(c.events)) as List)
            .cast<Fields>();
        if (legacy) (events.last['report'] as Map).remove('policy');
        final text = utf8
            .decode(bundledWorkflowBytes)
            .replaceFirst(
              'id: story-v2-open, formatRef: story-v2, status: open, skill: dandori-code-submit}',
              'id: story-v2-open, formatRef: story-v2, status: open, skill: dandori-code-submit, cycle: code, release: owner-decision}',
            );
        final runner = await loadWorkflow(
          project: source(text, 'default.yaml'),
          comparison: c.git,
          patches: [
            layer('''  - {op: append, path: "reviewers[id=correctness].attachments", value: {id: extra, step: story-v2-open, when: always}}
  - {op: set, path: reviewCycles.code.legacyRounds, value: 1}'''),
          ],
        );
        final restored = Scene(
          Project(runner, [
            for (final row in c.s.store.rows)
              if (idOf(row.item) == c.id)
                change(row.item, fields: {'history': events})
              else
                row.item,
          ]),
          c.git,
          c.id,
        );
        await restored.s.run(['check']);
        await restored.verdict(request: true, findings: [issue()]);
        expect(restored.status, legacy ? 'decision' : 'handoff');
        await restored.s.run(['check']);
      },
    );
  for (final legacy in [true, false])
    test(
      'release follows ${legacy ? 'current legacy' : 'pinned'} target and budget',
      () async {
        final c = await Scene.open(
          patches: [editSetting('$_path.roundLimit', '1')],
        );
        await c.submit();
        final events = (jsonDecode(jsonEncode(c.events)) as List)
            .cast<Fields>();
        if (legacy) (events.last['report'] as Map).remove('policy');
        final restored = Scene(
          Project(c.s.runner, [
            for (final row in c.s.store.rows)
              if (idOf(row.item) == c.id)
                change(row.item, fields: {'history': events})
              else
                row.item,
          ]),
          c.git,
          c.id,
        );
        final patches = [
          editSetting('$_path.release', 'owner-decision'),
          editSetting('reviewCycles.code.legacyRounds', '2', 'legacy.yaml'),
        ];
        await restored.restart(patches: patches);
        await restored.verdict(request: true, findings: [issue()]);
        expect(restored.status, legacy ? 'fixing' : 'handoff');
        if (legacy) {
          await restored.submit();
          expect(restored.submission, isNot(contains('policy')));
          await restored.verdict(
            request: true,
            decisions: [decision('1.correctness.1', 'open')],
          );
          expect(restored.status, 'decision');
        }
        await restored.restart(patches: patches);
      },
    );
}
