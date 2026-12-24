@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:dandori/src/discovery.dart' show waitingTargetTransitionOf;
import 'package:dandori/src/modules/default/shipped_modules.dart';

import 'support/editorial.dart' show EditorialHost, grants;
import 'support/seam_lock_counts.dart';
import 'support/seam_lock_output.dart';
import 'support/seam_press.dart';

String _command(
  Project s,
  String action,
  String id, {
  String person = owner,
  String tail = '',
}) => 'dandori $action $id --person $person --revision ${s.revision(id)}$tail';
Future<Fields> _parent(
  Scene c, {
  String action = 'lock-tests',
  String role = 'author',
  bool blocked = false,
}) async {
  final s = c.s;
  final command = _command(
    s,
    action,
    c.id,
    tail: action == 'finish'
        ? ' --reason EVIDENCE --text-file FILE'
        : ' --text-file FILE',
  );
  final before = c.git.calls;
  for (final who in [null, owner, 'other']) {
    final args = [
      'next',
      if (who != null) ...['--person', who],
    ];
    final result = await s.run(args);
    expect(jsonDecode(result.out), isNot(contains('warnings')));
    final row = rows(
      data(result),
      'parents',
    ).singleWhere((p) => p['id'] == c.id);
    expect(row['person'], owner);
    expect(row['role'], role);
    expect(row['revision'], s.revision(c.id));
    expect(row['command'], command);
    expect(row['prerequisite'], blocked ? isNotEmpty : isNull);
    final plain = (await s.run(args, json: false)).out;
    expect(commandTokens(plain), contains(command));
    expect(plain, contains('[--agent AGENT]'));
  }
  expect(c.git.calls, before);
  return data(await s.run(['show', c.id]));
}

String? _target(Project s, String id) => waitingTargetTransitionOf(
  analyzeGraph(s.store.rows, s.runner.codec),
  id,
)?.action;
Future<void> _seal(Scene c) async {
  checkout(c, other, {spec: assertion});
  await lockFiles(c);
}

Future<Fields> _prime(Project s, String id, String group) async =>
    rows(
          data(await s.run(['prime', '--person', owner])),
          group,
        ).singleWhere((row) => row['id'] == id)['next']
        as Fields;

const _request = '''  - id: request
    command: request
    actor: author
    guards: [{id: seal, name: testLockManifest}]
    edges: [{id: repeat, from: assembling, to: assembling, loop: copies}]
''';
String _edition({String guards = '', bool eligible = true}) =>
    '${newsroom.replaceFirst('[press]', '[press, extra]').replaceFirst('transitions:', 'transitions:\n$_request').replaceFirst('canHaveChildrenIn: [assembling]', eligible ? 'canHaveChildrenIn: [assembling]' : 'canHaveChildrenIn: []').replaceFirst('    command: publish', '    command: publish$guards')}loops: [{id: copies, limit: 1}]\n';

void main() {
  test('only the shipped manifest registration owns waitingPriority', () {
    final entries = shippedDefaultModule.internalChecks.entries;
    expect(
      [
        for (final e in entries)
          if ((e.value as dynamic).waitingPriority != null) e.key,
      ],
      ['testLockManifest'],
    );
  });
  for (final child in [false, true]) {
    test(
      'open lock priority with ${child ? 'live' : 'no'} children never grants the wrong actor permission',
      () async {
        final c = await lockScene(child: child);
        final s = c.s;
        final show = await _parent(c);
        final command = _command(
          s,
          'lock-tests',
          storyId,
          tail: ' --text-file FILE',
        );
        expect(show['command'], command);
        expect(commandTokens(show['next'] as String), [
          command,
          '--agent AGENT',
        ]);
        final next = await _prime(s, storyId, 'waiting');
        expect(next['command'], 'show');
        expect(next['requiredAgent'], author);
        expect(next['requiredPerson'], owner);
        expect(next['diagnosticCodes'], ['actor.creator_required']);
        if (child) {
          final refusedStart = await _prime(s, first, 'waiting');
          expect(refusedStart['diagnosticCodes'], [
            'test_lock.ancestor_unlocked',
          ]);
          refused(
            await s.write('start', first, code: 1),
            'test_lock.ancestor_unlocked',
          );
        }
        checkout(c, other, {spec: assertion});
        refused(await lockFiles(c, agent: 'other', code: 1), 'states.actor');
        await lockFiles(c, preview: true);
        expect(_target(s, storyId), 'lock-tests');
        await lockFiles(c);
        await reopen(c);
        expect(_target(s, storyId), isNull);
        refused(await lockFiles(c, code: 1), 'test_lock.already_locked');
      },
    );
  }
  test('blocked priority reports an unavailable prerequisite, resumes unsealed and never replaces an ordinary blocked completion', () async {
    final c = await lockScene();
    final s = c.s;
    await s.write('block', storyId, reason: 'Input');
    await reopen(c);
    await _parent(c, blocked: true);
    refused(await lockFiles(c, code: 1), 'states.transition');
    await s.write('resume', storyId);
    await _parent(c);
    await _seal(c);
    await s.write('start', first);
    await s.write('finish', first, reason: 'Done');
    await s.write('block', storyId, reason: 'Input');
    await _parent(c, action: 'finish', role: 'assignee', blocked: true);
    refused(await c.finish(code: 1), 'states.transition');
    await s.write('resume', storyId);
    expect(_target(s, storyId), 'submit-code');
  });
  test('a renamed, unsuggested prerequisite wins only waiting, and resolves its evidence field on replay', () async {
    final text = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst(
          'evidenceFields:',
          'evidenceFields:\n  - {id: evidencePacket, kind: structuredJson, cliOption: text-file, placeholder: FILE}',
        )
        .replaceAll(
          RegExp(
            r'command: lock-tests\r?\n    actor: creator\r?\n    requiredFields: \[report\]',
          ),
          'command: seal-copy\n    suggest: false\n    actor: creator\n    requiredFields: [evidencePacket]',
        );
    final c = await lockScene();
    final s = c.s;
    s.runner = await loadWorkflow(
      project: source(text, 'default.yaml'),
      comparison: c.git,
    );
    final show = await _parent(c, action: 'seal-copy');
    expect(show['command'], isNot(contains('seal-copy')));
    final next = await _prime(s, storyId, 'waiting');
    expect(next['command'], isNot('seal-copy'));
    checkout(c, other, {spec: assertion});
    await s.write(
      'seal-copy',
      storyId,
      agent: author,
      text: jsonEncode(manifest(other)),
    );
    expect(c.events.last, contains('evidencePacket'));
    expect(c.events.last, isNot(contains('report')));
    await s.write('start', first, agent: 'maker');
    await s.write('finish', first, agent: 'maker', reason: 'Printed');
    checkout(c, candidate, {spec: assertion});
    await c.submit();
    expect(c.submission, contains('testLock'));
    final before = c.git.calls;
    await s.run(['check']);
    expect(c.git.calls, before);
  });
  test('change-v1 becomes eligible after release and sealing exposes only its generated child', () async {
    final c = await proposalScene();
    expect(_target(c.s, c.id), isNull);
    await releaseWork(c);
    await _parent(c);
    await _seal(c);
    final t = idOf(children(c).single);
    expect(data(await c.s.run(['next']))['id'], t);
    await completeGenerated(c);
    await _parent(c, action: 'submit-code', role: 'assignee');
    checkout(c, candidate, {spec: assertion});
    await c.submit();
    expect(c.status, 'code-review');
    await reopen(c);
  });
  test('ready next prints the direct command and the optional agent with exact values', () async {
    final c = await lockScene();
    await _seal(c);
    final s = c.s;
    final command = _command(s, 'start', first);
    for (final args in [
      ['next'],
      ['next', '--person', owner],
    ]) {
      final next = data(await s.run(args));
      expect(next['command'], command);
      expect(commandTokens(next['next'] as String), [command, '--agent AGENT']);
      final plain = (await s.run(args, json: false)).out;
      expect(plain, contains(command));
      expect(plain, contains('[--agent AGENT]'));
    }
    final prime = await _prime(s, first, 'agent');
    expect(prime['command'], 'start');
    expect(prime['argv'], [
      first,
      '--person',
      owner,
      '--agent',
      '<agent>',
      '--revision',
      s.revision(first),
    ]);
    await s.write('start', first, agent: 'maker');
    expect(s.item(first).fields['status'], 'active');
  });
  for (final json in [true, false]) {
    test(
      'last close uses the after-write snapshot for the ${json ? 'JSON' : 'plain'} hint',
      () async {
        final c = await lockScene();
        final s = c.s;
        await _seal(c);
        final second = await s.task(c.id);
        await s.write('start', first);
        final earlier = await s.write('finish', first, reason: 'Printed');
        expect(data(earlier), isNot(contains('parent')));
        await s.write('start', second);
        final closed = await s.write(
          'finish',
          second,
          reason: 'Printed',
          json: json,
        );
        final command = _command(
          s,
          'submit-code',
          storyId,
          tail: ' --text-file FILE',
        );
        if (json) {
          final parent = data(closed)['parent'] as Fields;
          expect(parent['command'], command);
          expect(parent['person'], owner);
          expect(parent['role'], 'assignee');
          expect(parent['prerequisite'], isNull);
        } else {
          expect(commandTokens(closed.out), contains(command));
          expect(closed.out, contains('[--agent AGENT]'));
        }
        await _parent(c, action: 'submit-code', role: 'assignee');
        checkout(c, candidate, {spec: assertion});
        await c.submit();
        expect(c.status, 'review');
      },
    );
  }
  for (final (files, rule) in [
    ({spec: correction}, 'test_lock.digest_mismatch'),
    (<String, String>{}, 'test_lock.file_missing'),
  ]) {
    test(
      'display defers $rule, keeps a grant sealed and drops closed parents',
      () async {
        final c = await lockScene();
        final s = c.s;
        await _seal(c);
        await s.write('start', first, agent: 'maker');
        await s.write('finish', first, agent: 'maker', reason: 'Done');
        checkout(c, fix, files);
        final before = c.git.calls;
        await _parent(c, action: 'submit-code', role: 'assignee');
        expect((await _prime(s, storyId, 'agent'))['command'], 'submit-code');
        expect(c.git.calls, before);
        refused(await c.submit(code: 1), rule);
        checkout(c, head, {spec: correction});
        s.answer = 'approve-test $storyId';
        await approve(c, assertion, head);
        await reopen(c);
        await _parent(c, action: 'submit-code', role: 'assignee');
        checkout(c, candidate, {spec: correction});
        await c.submit();
        await c.verdict();
        await c.finish();
        await reopen(c);
        expect(_target(s, storyId), isNull);
        expect(
          rows(data(await s.run(['next'])), 'parents').map((p) => p['id']),
          isNot(contains(storyId)),
        );
      },
    );
  }
  for (final blocked in [false, true]) {
    test(
      'two priority calls on one graph and ${blocked ? 0 : 1} target snapshots, blocked=$blocked',
      () async {
        final c = await lockScene();
        if (blocked) await c.s.write('block', storyId, reason: 'Missing');
        final counts = Counts()..bind(c);
        final before = c.git.calls;
        final info = data(await c.s.run(['next']));
        expect(
          rows(info, 'parents').single['command'],
          contains('dandori lock-tests '),
        );
        expect(counts.targets, hasLength(blocked ? 0 : 1));
        expect(counts.priorities, hasLength(2));
        expect(counts.priorities.first, same(counts.priorities.last));
        if (!blocked)
          expect(counts.targets.single, same(counts.priorities.first));
        expect(c.git.calls, before);
      },
    );
  }
  test('ready next evaluates activation twice on one folded graph', () async {
    final c = await lockScene();
    await _seal(c);
    final counts = Counts()..bind(c);
    final before = c.git.calls;
    expect(data(await c.s.run(['next']))['id'], first);
    expect(counts.activations, hasLength(2));
    expect(counts.activations.first, same(counts.activations.last));
    // Graph construction replays once without and once with the root owner.
    // Neither readiness nor the item projection should replay a third time.
    expect(counts.folds, 2);
    expect(c.git.calls, before);
  });
  test('neither show nor prime selects waiting priority', () async {
    final c = await lockScene();
    final calls = Counts()..bind(c);
    await c.s.run(['show', storyId]);
    expect(calls.targets, hasLength(1));
    await c.s.run(['prime', '--person', owner]);
    expect(calls.targets, hasLength(2));
    expect(calls.priorities, isEmpty);
  });
  test('an ineligible root with closed children has no completion advice, but retains read priority', () async {
    final doc = newsroom
        .replaceFirst('steps: [assembling]', 'steps: [assembling, proofing]')
        .replaceFirst(
          'steps:\n',
          'steps:\n  - {id: proofing, formatRef: edition-v1, status: proofing}\n',
        )
        .replaceFirst(
          'to: printed}]',
          '''to: printed}, {id: release, from: proofing, to: printed}]
  - id: proof
    command: proof
    actor: author
    edges: [{id: turn, from: assembling, to: proofing}]''',
        );
    final s = Project(await loadPress(yaml: doc));
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    await s.write('take', a, agent: author);
    await s.write('file', a, agent: author);
    expect(_target(s, e), 'publish');
    await s.write('proof', e, agent: author);
    expect(_target(s, e), isNull);
    final read = await _prime(s, e, 'agent');
    expect(read['command'], 'inspect');
    expect(read['argv'], [e, '--json']);
  });
  for (final reclaimed in [false, true]) {
    test(
      'ordinary names do not override eligibility or exhausted loops, reclaimed=$reclaimed',
      () async {
        final extra = WorkflowModule(
          id: 'extra',
          checks: {'testLockManifest': ModuleCheck(snapshot: (_) => null)},
        );
        final doc = reclaimed
            ? _edition()
            : _edition().replaceFirst(
                'name: testLockManifest',
                'name: reviewVerdict',
              );
        final s = Project(
          await loadPress(yaml: doc, catalog: [press(), extra]),
        );
        final e = await create(s, 'CITY');
        expect(_target(s, e), isNull);
        final a = await create(s, 'CITY', parent: e);
        expect(_target(s, e), isNull);
        expect(_target(s, a), isNull);
        await s.write('take', a, agent: author);
        await s.write('file', a, agent: author);
        expect(_target(s, e), 'request');
        await s.write('request', e, agent: author);
        expect(_target(s, e), 'publish');
        refused(
          await s.write('request', e, agent: author, code: 1),
          'workflow.loop_limit',
        );
        await s.write('publish', e);
        expect(_target(s, e), isNull);
      },
    );
  }
  test(
    'closed children fall back to completion if no action is suggested',
    () async {
      final doc = newsroom.replaceFirst(
        'command: publish',
        'command: publish\n    suggest: false',
      );
      final s = Project(await loadPress(yaml: doc));
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      await s.write('take', a, agent: author);
      await s.write('file', a, agent: author);
      expect(_target(s, e), 'publish');
      await s.write('publish', e);
      expect(_target(s, e), isNull);
    },
  );
  test('first suggested action may be unavailable, not authorization or a reason to run preparation', () async {
    final c = await lockScene();
    final s = c.s;
    await s.write('block', epicId, reason: 'Input');
    final calls = c.git.calls;
    await _parent(c, blocked: true);
    refused(await lockFiles(c, code: 1), 'states.blocked_ancestor');
    expect(c.git.calls, calls);
    await s.write('resume', epicId);
    await _seal(c);
  });
  test('actor-dependent gates route conditionally; a direct command retains assignee and agent tokens', () async {
    final extra = WorkflowModule(
      id: 'extra',
      checks: {
        'actorPresent': ModuleCheck(
          snapshot: (ctx) => ctx.actor == null
              ? matchDesk(ctx.graph.byId[ctx.id]!.item, 'OTHER')
              : null,
        ),
      },
    );
    final doc =
        '${newsroom.replaceFirst('[press]', '[press, extra]').replaceFirst('to: editing}', 'to: editing, gates: [ready]}, {id: alt, from: queued, to: filed, gates: [ready]}')}gates: [{id: ready, checks: [{id: proof, name: actorPresent}]}]\n';
    final s = Project(await loadPress(yaml: doc, catalog: [press(), extra]));
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    final next = await _prime(s, a, 'agent');
    expect(next['mode'], 'conditional_delegated');
    expect(next['command'], 'take');
    expect(next['argv'], [
      a,
      '--person',
      owner,
      '--agent',
      '<agent>',
      '--revision',
      s.revision(a),
    ]);
    expect(commandTokens(data(await s.run(['show', a]))['next'] as String), [
      _command(s, 'take', a),
      '--agent AGENT',
    ]);
    await s.write('take', a, agent: author);
    expect(s.item(a).fields['status'], 'editing');
  });
  for (final eligible in [false, true]) {
    test(
      'permission to have children precedes ordered, deduplicated nominations, eligible=$eligible',
      () async {
        final trace = <String>[];
        final extra = InternalWorkflowModule(
          id: 'extra',
          internalChecks: {
            for (final key in ['after', 'yes', 'no', 'first'])
              key: observe(
                priority: (g, id, t) {
                  trace.add('$key:${t.action}');
                  return key == 'yes';
                },
                snapshot: (_) {
                  fail('selection ran a check');
                },
              ),
          },
        );
        final doc = _edition(
          eligible: eligible,
          guards: '\n    guards: [{id: a, name: no}, {id: b, name: no}, {id: c, name: yes}, {id: d, name: after}]',
        ).replaceFirst('name: testLockManifest', 'name: first');
        final s = Project(
          await loadPress(yaml: doc, catalog: [press(), extra]),
        );
        final e = await create(s, 'CITY');
        trace.clear();
        expect(_target(s, e), eligible ? 'publish' : null);
        expect(
          trace,
          eligible ? ['first:request', 'no:publish', 'yes:publish'] : isEmpty,
        );
      },
    );
  }
  test('a refused activation is counted once per next with and without person, never during provider discovery', () async {
    var calls = 0;
    final extra = WorkflowModule(
      id: 'extra',
      checks: {
        'stock': ModuleCheck(
          snapshot: (ctx) {
            calls++;
            return matchDesk(ctx.graph.byId[ctx.id]!.item, 'SPORT');
          },
        ),
      },
    );
    final host = EditorialHost();
    final yaml =
        '${newsroom.replaceFirst('[press]', '[press, extra]').replaceFirst('to: editing}', 'to: editing, gates: [stock]}')}providers: [{id: editorial}]\ngates: [{id: stock, checks: [{id: stock, name: stock}]}]\n';
    final s = Project(
      await loadWorkflow(
        project: source(yaml),
        modules: [press(), extra],
        plugins: grants,
        host: host,
      ),
    );
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    for (final who in [null, owner, 'sam']) {
      calls = 0;
      final next = data(
        await s.run([
          'next',
          if (who != null) ...['--person', who],
        ]),
      );
      expect(next['item'], isNull);
      expect(calls, 1, reason: 'viewer=$who');
    }
    await s.run(['show', a]);
    await s.run(['prime', '--person', owner]);
    expect(host.calls.map((c) => c['method']), ['describe']);
    expect(host.launches, hasLength(1));
  });
  test('no import, export, part or conditional route from core to lock or comparison policy', () {
    final seen = <Uri>{};
    final bad = <String>[];
    void visit(Uri uri, List<String> via) {
      if (!seen.add(uri)) return;
      final file = uri.pathSegments.skip(1).join('/');
      if (file.startsWith('src/modules/default/') ||
          const {
            'src/test_lock.dart',
            'src/comparison_scope.dart',
            'src/code_review.dart',
            'src/review.dart',
            'src/default_workflow.dart',
            'src/configuration.dart',
            'src/checks.dart',
            'src/workflow.dart',
            'dandori.dart',
          }.contains(file)) {
        bad.add([...via, file].join(' -> '));
        return;
      }
      final parsed = parseString(
        content: File('lib/$file').readAsStringSync(),
        path: file,
      );
      expect(parsed.errors, isEmpty, reason: file);
      for (final d in parsed.unit.directives.whereType<UriBasedDirective>()) {
        for (final name in [
          d.uri,
          if (d is NamespaceDirective)
            for (final choice in d.configurations) choice.uri,
        ]) {
          final link = uri.resolve(name.stringValue!);
          if (link.scheme == 'dart' ||
              (link.scheme == 'package' &&
                  link.pathSegments.first != 'dandori'))
            continue;
          expect(link.toString(), startsWith('package:dandori/'));
          visit(link, [...via, file]);
        }
      }
    }

    for (final root in [
      'engine',
      'codec',
      'workflow_loader',
      'graph',
      'integrity',
      'discovery',
      'prime',
      'core/workflow',
      'core/checks',
      'core/modules',
      'core/configuration_types',
    ]) {
      visit(Uri.parse('package:dandori/src/$root.dart'), []);
    }
    expect(bad, isEmpty);
  });
}
