@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:dandori/src/core/checks.dart'
    show SnapshotCheckContext, TransitionPrepareContext;
import 'package:dandori/src/core/workflow.dart' show TransitionSpec;
import 'package:dandori/src/graph.dart' show analyzeGraph;
import 'package:dandori/src/modules/default/shipped_modules.dart';

import 'support/planning.dart';
import 'support/seam_proposal_boundary.dart';
import 'support/seam_proposal_output.dart';
import 'support/seam_proposal_recovery.dart';
import 'support/seam_proposal_counts.dart';

WorkflowSource _threshold(String level, [String name = 'team.yaml']) => layer(
  '  - {op: set, path: "kinds[id=change].formats[id=change-v1].acceptanceMinimum", value: $level}',
  name,
);
Fields _policy(Scene c) =>
    c.events.lastWhere((e) => e['action'] == 'submit')['policy'] as Fields;
Future<void> _reject(
  Scene c,
  void Function(List<Fields>) corrupt,
  String rule, {
  String? status,
}) async {
  final copy = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
  corrupt(copy);
  final s = Project(c.s.runner, [
    for (final r in c.s.store.rows)
      if (idOf(r.item) == c.id)
        change(
          r.item,
          fields: {'history': copy, if (status != null) 'status': status},
        )
      else
        r.item,
  ]);
  final before = c.git.calls;
  final result = await s.run(['check'], code: 1);
  final errors = rows(jsonDecode(result.out) as Fields, 'errors');
  expect(errors.first['rule'], rule, reason: result.out);
  expect(errors.first['location'], c.id);
  expect(s.store.writes, 0);
  expect(c.git.calls, before);
}

String? _gate(Scene c, String name, {Fields evidence = const {}}) {
  final g = analyzeGraph(c.s.store.rows, c.s.runner.codec);
  expect(g.diagnostics, isEmpty);
  return shippedDefaultModule
      .internalChecks[name]!
      .snapshot!(
        SnapshotCheckContext(
          graph: g,
          id: c.id,
          action: name == 'needsCodeAcceptance' ? 'submit-code' : 'pass',
          inputEvidence: evidence,
        ),
      )
      ?.rule;
}

Future<Scene> _custom({
  required bool guard,
  bool block = false,
  bool rename = false,
  bool highRisk = false,
}) async {
  var yaml = utf8.decode(bundledWorkflowBytes);
  if (!guard)
    yaml = yaml.replaceFirst(
      '      - {id: proposal-acceptance-policy, name: proposalAcceptancePolicy}\n',
      '',
    );
  if (block)
    yaml = yaml.replaceFirst(
      'from: change-v1-open, to: change-v1-blocked}',
      'from: change-v1-open, to: change-v1-blocked, gates: [needs-code-acceptance]}',
    );
  if (rename)
    yaml = yaml.replaceFirst(
      'id: change-v1-accept\n    command: accept',
      'id: change-v1-accept\n    command: authorize',
    );
  final git = Trees();
  final s = Project(
    await loadWorkflow(project: source(yaml, 'default.yaml'), comparison: git),
  );
  git.locked = () => s.store.held;
  final id = await s.create(brief(hit: highRisk ? 'state' : 'components'));
  final c = Scene(s, git, id);
  await s.write('submit', id, agent: author);
  await releaseWork(c);
  expect(c.status, 'passed');
  final action = rename ? 'authorize' : 'accept';
  s.answer = '$action $id';
  await s.run([action, id, '--person', owner, '--revision', s.revision(id)]);
  expect(children(c), hasLength(1));
  s.runner = await loadWorkflow(
    project: source(yaml, 'default.yaml'),
    comparison: git,
  );
  await s.run(['check']);
  return c;
}

Future<void> _lock(Scene c) async {
  checkout(c, other, {spec: assertion});
  await lockFiles(c);
  await completeGenerated(c);
  checkout(c, candidate, {spec: assertion});
}

void main() {
  proposalBoundary(threshold: false);
  recoveryCases();
  countCases();
  for (final raised in [false, true]) {
    test(
      '9ae7354 ordered command and output matrix, owner release=$raised',
      () async {
        final fixture = jsonDecode(
          await File('test/support/seam_proposal_9ae7354.json').readAsString(),
        ) as Fields;
        final expected = fixture[raised ? 'owner' : 'direct'] as Fields;
        final actual = await capture(raised);
        expect(actual.keys, expected.keys);
        for (final e in actual.entries) {
          expect(
            digest(jsonEncode(e.value)),
            expected[e.key],
            reason: '${e.key}: ${jsonEncode(e.value)}',
          );
        }
      },
    );
  }
  test('absence is not permission; preparation distinguishes missing triage and missing evidence', () async {
    final c = await proposalScene(submit: false);
    expect(_gate(c, 'belowAcceptanceMinimum'), 'proposal.policy_missing');
    expect(_gate(c, 'needsCodeAcceptance'), 'code_review.no_proposal_policy');
    final g = analyzeGraph(c.s.store.rows, c.s.runner.codec);
    final submit = g.kindOf(c.id).transitionFor('submit', 'draft')!;
    String failure(String id, TransitionSpec t) => shippedDefaultModule
        .internalChecks['proposalPolicy']!
        .prepare!(
          TransitionPrepareContext(
            graph: g,
            id: id,
            transition: t,
            actor: const ActorPair(owner, author),
            cliOptions: {},
            rawInput: null,
          ),
        )
        .diagnostics
        .single
        .rule;
    expect(failure(planId, submit), 'proposal.triage_missing');
    expect(
      failure(
        c.id,
        TransitionSpec(
          action: submit.action,
          from: submit.from,
          actor: submit.actor,
        ),
      ),
      'proposal.missing_policy_field',
    );
    final result = data(await c.s.write('submit', c.id, agent: author));
    expect(result['risk'], 'low');
    expect(_gate(c, 'belowAcceptanceMinimum'), isNull);
  });
  test('renamed action and first structured field are independent of cycle evidence', () async {
    final text = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst(
          'id: policy, kind: structuredJson',
          'id: appraisal, kind: structuredJson',
        )
        .replaceFirst('requiredFields: [policy]', 'requiredFields: [appraisal]')
        .replaceFirst(
          'id: change-v1-submit\n    command: submit',
          'id: change-v1-submit\n    command: propose',
        );
    final s = Project(
      await loadWorkflow(project: source(text, 'default.yaml')),
    );
    final id = await s.create(brief());
    await s.write('propose', id, agent: author);
    final event = history(s.item(id)).last;
    expect(event, isNot(contains('policy')));
    expect((event['appraisal'] as Fields)['rank'], 1);
    expect(event['cyclePolicy'], isA<Fields>());
    expect(event['cyclePolicy'], isNot(equals(event['appraisal'])));
    await s.run(['check']);
    final packet = data(await s.run(['review', id]));
    expect(packet['submit'], 2);
    expect(packet['risk'], 'low');
  });
  for (final hit in ['', 'components', 'state']) {
    test('pinned boundary $hit survives a changed policy on reload', () async {
      final c = await proposalScene(
        input: brief(hit: hit),
        patches: [_threshold('low'), _threshold('medium', 'local.yaml')],
      );
      final pin = _policy(c)['acceptance'] as Fields;
      final rank = ['', 'components', 'state'].indexOf(hit) + 1;
      expect(_policy(c)['rank'], rank);
      await reopen(c, patches: [_threshold(rank == 1 ? 'low' : 'high')]);
      final packet = data(await c.s.run(['review', c.id]));
      expect(packet['acceptancePolicy'], pin);
      expect(
        _gate(c, 'belowAcceptanceMinimum'),
        rank == 1 ? isNull : 'proposal.acceptance_required',
      );
      refused(
        await releaseWork(c, agent: author, code: 1),
        'evidence.self_review',
      );
      await releaseWork(c);
      expect(c.status, rank == 1 ? 'open' : 'passed');
      if (rank == 1) {
        expect(c.s.prompts, isEmpty);
        expect(
          _gate(
            c,
            'needsCodeAcceptance',
            evidence: {
              'report': {'rank': 2},
            },
          ),
          isNull,
        );
        return;
      }
      final revision = c.s.revision(c.id);
      final show = data(await c.s.run(['show', c.id]));
      expect(
        tokens(show['next'] as String),
        containsAllInOrder([
          'dandori accept ${c.id}',
          '--person $owner',
          '--revision $revision',
        ]),
      );
      expect(show['next'], isNot(contains('--agent AGENT')));
      refused(
        await c.s.write('accept', c.id, agent: author, code: 1),
        'states.actor',
      );
      refused(
        await c.s.write('accept', c.id, rev: '0' * 64, code: 1),
        'store.stale_revision',
      );
      final preview = data(await releaseWork(c, accept: true, preview: true));
      expect(preview['acceptancePolicy'], pin);
      expect(c.s.prompts, isEmpty);
      c.s.answer = 'accept $planId';
      refused(
        await releaseWork(c, accept: true, code: 1),
        'commands.confirm_mismatch',
      );
      expect(children(c), isEmpty);
      expect(c.s.revision(c.id), revision);
      c.s.answer = 'accept ${c.id}';
      final accepted = data(await releaseWork(c, accept: true));
      expect(accepted['acceptancePolicy'], pin);
      final prompt = c.s.prompts.last;
      var cursor = -1;
      for (final token in [
        rank == 2 ? 'medium' : 'high',
        'medium',
        for (final p in rows(pin, 'sources')) ...[
          p['name'] as String,
          p['sha256'] as String,
        ],
      ]) {
        cursor = prompt.indexOf(token, cursor + 1);
        expect(cursor, greaterThanOrEqualTo(0), reason: token);
      }
      expect(c.status, 'open');
      await reopen(c);
      expect(_gate(c, 'needsCodeAcceptance'), 'code_review.already_accepted');
      await _reject(c, (events) {
        final approval = events.last['approval'] as Fields;
        (approval['subject'] as Fields)['lockDigest'] = '0' * 64;
      }, 'history.approval_subject');
    });
  }
  test(
    'configuration changes during confirmation never release children',
    () async {
      final c = await proposalScene(input: brief(hit: 'components'));
      await releaseWork(c);
      var changed = false;
      c.s.runner = await loadWorkflow(
        rereadSources: () async => [if (changed) _threshold('low')],
      );
      c.s.answer = 'accept ${c.id}';
      c.s.duringPrompt = () {
        changed = true;
      };
      refused(
        await releaseWork(c, accept: true, code: 1),
        'workflow.configuration_changed',
      );
      expect(changed, isTrue);
      expect(children(c), isEmpty);
      expect(c.status, 'passed');
    },
  );
  for (final action in ['withdraw', 'revise', 'request']) {
    test(
      '$action and edit preserve floor and original pin, not current minimum',
      () async {
        final c = await proposalScene(
          input: brief(bullets: ['involved | Print.']),
        );
        final s = c.s;
        final pin = jsonEncode(_policy(c)['acceptance']);
        if (action == 'revise') await releaseWork(c);
        if (action == 'request') {
          await s.write(
            action,
            c.id,
            agent: reviewer,
            reason: 'Wrong criterion',
            text: jsonEncode(
              report(
                s,
                id: c.id,
                findings: [finding(at: citation(unit: 'Acceptance', line: 1))],
              ),
            ),
          );
        } else {
          await s.write(action, c.id, agent: author);
        }
        await s.write(
          'replace',
          c.id,
          agent: author,
          args: ['--section', 'Work'],
          text: '- simple | Print.',
        );
        await reopen(c, patches: [_threshold('high')]);
        expect(data(await s.run(['show', c.id]))['risk'], 'medium');
        refused(
          await s.write('submit', c.id, agent: author, code: 1),
          'proposal.policy_drift',
        );
        await reopen(c, patches: [_threshold('low')]);
        await s.write('submit', c.id, agent: author);
        expect(jsonEncode(_policy(c)['acceptance']), pin);
        expect(_policy(c)['sources'], ['work:simple(low)', 'floor:medium']);
        await reopen(c);
        final packet = data(await s.run(['review', c.id]));
        expect(packet['submit'], c.events.length);
        expect(packet['levelSources'], _policy(c)['sources']);
        if (action == 'request') {
          expect(packet['round'], 2);
          expect(packet['diff'], isNotEmpty);
          expect(rows(packet, 'findings').single['id'], '1.1');
          refused(await releaseWork(c, code: 1), 'review.decision_missing');
        }
      },
    );
  }
  test('replay rejects each malformed field, a lower floor and even a reordered pin', () async {
    final c = await proposalScene(input: brief(hit: 'components'));
    await c.s.write('withdraw', c.id, agent: author);
    await c.s.write('submit', c.id, agent: author);
    await reopen(c);
    expect(_policy(c)['sources'], [
      'trigger:components=yes(medium)',
      'work:simple(low)',
    ]);
    for (final mutation in <void Function(Fields, Fields)>[
      (p, a) => p['level'] = 'absent',
      (p, a) => p['rank'] = 3,
      (p, a) => p['sources'] = true,
      (p, a) => p['acceptance'] = false,
      (p, a) => a['acceptanceMinimum'] = 'absent',
      (p, a) => a['acceptanceMinimumRank'] = 1,
      (p, a) => a['sources'] = false,
      (p, a) {
        p['level'] = 'low';
        p['rank'] = 1;
      },
      (p, a) {
        a['sources'] = [];
      },
      (p, a) {
        a['acceptanceMinimum'] = a.remove('acceptanceMinimum');
      },
    ]) {
      await _reject(c, (events) {
        final p = events.last['policy'] as Fields;
        mutation(p, p['acceptance'] as Fields);
      }, 'proposal.policy_replay');
    }
  });
  for (final guard in [true, false]) {
    for (final highRisk in [false, true]) {
      test(
        'grant guard=$guard high=$highRisk through code approval and finish',
        () async {
          final c = await _custom(guard: guard, highRisk: highRisk);
          await _lock(c);
          final roles = highRisk ? high : medium;
          await c.submit();
          expect(c.status, guard ? 'code-review' : 'awaiting-code-acceptance');
          await c.s.run(['check']);
          if (!guard) {
            await _reject(
              c,
              (events) => events.last['to'] = 'code-review',
              'code_review.acceptance_required',
              status: 'code-review',
            );
            refused(
              await c.s.run(['code-review', c.id], code: 1),
              'code_review.unavailable',
            );
            refused(
              await c.s.write('accept', c.id, agent: author, code: 1),
              'states.actor',
            );
            c.s.answer = 'accept ${c.id}';
            await c.s.write('accept', c.id);
            await c.s.run(['check']);
            expect(
              _gate(c, 'needsCodeAcceptance'),
              'code_review.already_accepted',
            );
          }
          expect((await c.packet())['rank'], highRisk ? 3 : 2);
          await c.verdict(roles: roles);
          await c.finish();
          expect(c.status, 'done');
          await c.s.run(['check']);
        },
      );
    }
    test('renamed child grant and code gate on block, guard=$guard', () async {
      final c = await _custom(guard: guard, block: true, rename: true);
      final result = await c.s.write(
        'block',
        c.id,
        reason: 'Pause',
        code: guard ? 1 : 0,
      );
      if (guard) {
        refused(result, 'workflow.gate_unmet');
      } else {
        expect(c.status, 'blocked');
      }
      await c.s.run(['check']);
    });
  }
  test(
    'direct release uses the prepared rank and pin through denial and resubmit',
    () async {
      final c = await ready(extra: {'lib/sample.dart': 'call();\n' * 100});
      await reopen(c, patches: [_threshold('high')]);
      expect(
        _gate(c, 'needsCodeAcceptance'),
        'code_review.below_acceptance_minimum',
      );
      expect(
        _gate(
          c,
          'needsCodeAcceptance',
          evidence: {
            'report': {'rank': 2},
          },
        ),
        isNull,
      );
      checkout(c, fix, {spec: correction});
      final calls = c.git.calls;
      final next = await c.s.run(['next', '--person', owner], json: false);
      expect(
        tokens(next.out),
        containsAll([
          'dandori submit-code ${c.id}',
          '--person $owner',
          '--revision ${c.s.revision(c.id)}',
          '--agent AGENT',
        ]),
      );
      expect(c.git.calls, calls);
      refused(await c.submit(code: 1), 'test_lock.digest_mismatch');
      c.git.current = candidate;
      await c.submit();
      expect(c.status, 'awaiting-code-acceptance');
      await reopen(c, patches: [_threshold('high')]);
      expect(_gate(c, 'needsCodeAcceptance'), isNull);
      await _reject(
        c,
        (events) => events.last['to'] = 'code-review',
        'code_review.acceptance_required',
        status: 'code-review',
      );
      c.s.answer = 'accept $planId';
      refused(
        await c.s.write('accept', c.id, code: 1),
        'commands.confirm_mismatch',
      );
      c.s.answer = 'accept ${c.id}';
      await c.s.write('accept', c.id);
      await reopen(c);
      await _reject(
        c,
        (events) => (events.last['acceptance'] as Fields)['candidate'] = fix,
        'code_review.acceptance_mismatch',
      );
      await c.withdraw();
      await c.submit();
      expect(c.status, 'code-review');
      expect(c.s.prompts, hasLength(2));
      await reopen(c);
    },
  );
  test(
    'story without policy needs no proposal decision even on a large change',
    () async {
      final c = await story();
      checkout(c, other, {spec: assertion});
      await lockFiles(c);
      await c.complete();
      checkout(c, candidate, {
        spec: assertion,
        'lib/count.dart': 'line\n' * 400,
      });
      expect(_gate(c, 'needsCodeAcceptance'), 'code_review.no_proposal_policy');
      await c.submit(extra: {'supplement': supplement});
      expect(c.status, 'review');
      expect(c.s.prompts, isEmpty);
      await reopen(c);
    },
  );
}
