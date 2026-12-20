@Timeout(Duration(minutes: 5))
library;

import 'support/guard.dart';
import 'support/editorial.dart' show EditorialHost;

Future<void> codeRoutes(bool split, Set<String> routes, bool changeKind) async {
  final c = changeKind
      ? await released(
          input: brief(bullets: ['simple | Read.', 'simple | Send.']),
        )
      : await story();
  c.s.runner = await probe(split, routes, git: c.git);
  final tasks = changeKind
      ? children(c).map(idOf).toList()
      : [await c.s.task(c.id), await c.s.task(c.id)];
  checkout(c, other, {spec: assertion});
  await lockFiles(c);
  final hash = (c.events.last['report'] as Fields)['manifestDigest'];
  await c.s.write(
    'upgrade-lock',
    c.id,
    agent: author,
    text: jsonEncode({
      'commit': other,
      'manifestDigest': hash,
      'files': [
        {'path': spec, 'task': tasks.first},
      ],
    }),
  );
  checkout(c, fix, {spec: correction}, parent: other);
  c.s.answer = 'approve-test ${c.id}';
  await approve(c, assertion, fix);
  for (final id in tasks) {
    await c.s.write('start', id, agent: 'maker');
    await c.s.write('finish', id, agent: 'maker', reason: 'Tested');
  }
  checkout(c, candidate, {spec: correction}, parent: fix);
  await c.submit();
  await c.withdraw();
  await c.submit();
  await c.verdict();
  await c.withdraw(passed: true);
  await c.submit();
  await c.verdict();
  await c.finish();
  expect(c.status, 'done');
  for (final decisionOnly in [false, true]) {
    final step = changeKind ? 'change-v1-code-review' : 'story-v3-review';
    final end = changeKind ? 'change-v1-decision' : 'story-v3-decision';
    final patch = layer(
      '  - {op: set, path: "steps[id=$step].roundLimit", value: 1}\n${decisionOnly ? '  - {op: set, path: "steps[id=$step].release", value: $end}' : ''}',
    );
    final p = changeKind ? await ready() : await story();
    if (!changeKind) {
      checkout(p, other, {spec: assertion});
      await lockFiles(p);
      await p.complete();
      checkout(p, candidate, {spec: assertion});
    }
    p.s.runner = await probe(split, routes, git: p.git, patches: [patch]);
    await p.submit();
    await p.verdict(request: true, findings: [issue()]);
    if (decisionOnly) {
      await p.s.write('authorize-code', p.id, reason: 'Another batch');
    } else {
      await p.release();
    }
    expect(p.status, 'fixing');
  }
}

Future<void> allRoutes(bool split) async {
  final routes = await immediate(split);
  final s = Project(await probe(split, routes), [plan(status: 'passed')]);
  s.answer = 'accept $planId';
  final output = await s.write('accept', planId);
  expect(data(output)['note'], contains('attested'));
  expect(s.prompts, hasLength(2));
  final c = await proposalScene(input: brief(hit: 'components'));
  await releaseWork(c);
  c.s.runner = await probe(split, routes, git: c.git);
  c.s.answer = 'accept ${c.id}';
  await releaseWork(c, accept: true);
  expect(children(c), hasLength(1));
  expect(c.s.prompts, hasLength(2));
  for (final kind in [false, true]) {
    await codeRoutes(split, routes, kind);
  }
  final expected = <String>{
    for (final kind in defaultWorkflow.allKindSpecs) ...[
      '${kind.name}:${defaultWorkflow.createAction}',
      for (final action in kind.transitions.keys) '${kind.name}:$action',
    ],
    'plan:replace',
    'plan:import',
  };
  expect(routes, unorderedEquals(expected));
}

void main() {
  for (final split in [false, true]) {
    test(
      'all shipped kind/action pairs publish once and reject drift, split=$split',
      () => allRoutes(split),
    );
  }
  for (final create in [true, false]) {
    for (final fault in [
      'add',
      'remove',
      'revision',
      'changed',
      'rows',
      'guarded',
      'both',
      'pending',
    ]) {
      test('staged ${create ? 'create' : 'transition'}: $fault', () async {
        final s = Session();
        final pending = await released();
        final yaml = chapter
            .replaceFirst(
              '  - {id: writing, formatRef: chapter-v1, status: draft}',
              '''  - id: writing
    formatRef: chapter-v1
    status: draft
    triggers:
      - {id: begin, on: enter, actions: [{id: record, name: local.mark}]}
      - {id: end, on: leave, actions: [{id: record-end, name: local.mark}]}''',
            )
            .replaceFirst('command: submit', 'command: propose');
        var calls = 0;
        var armed = false;
        final b = Book(
          await compileBook(
            yaml: yaml,
            handlers: [
              (
                name: 'local.mark',
                kind: 'action',
                params: {},
                outputs: {'sections': [], 'evidence': []},
                invoke: (params, ctx) {
                  expect(s.store.held, false);
                  if (armed) {
                    calls++;
                    final entries = s.store.rows;
                    final r = entries.last;
                    switch (fault) {
                      case 'add':
                      case 'both':
                        entries.add(saved(plan()));
                      case 'pending':
                        entries.add(saved(pending.s.item(pending.id)));
                      case 'remove':
                        entries.removeLast();
                      case 'revision':
                        entries.last = (
                          item: r.item,
                          revision: 'moved',
                          changed: r.changed,
                        );
                      case 'changed':
                        entries.last = (
                          item: r.item,
                          revision: r.revision,
                          changed: ['Notes'],
                        );
                      case 'rows':
                        final firstRow = entries.removeAt(0);
                        entries.add(firstRow);
                    }
                  }
                  return {'sections': {}, 'evidence': {}};
                },
              ),
            ],
            rereadSources: () async => [
              source(armed && fault == 'both' ? 'changed' : yaml),
            ],
          ),
          session: s,
        );
        await b.run(createChapter());
        await b.run(createChapter());
        final target = b.id;
        armed = true;
        final before = s.store.writes;
        final result = await command(
          b.runner,
          s.store,
          s,
          create
              ? createChapter()
              : [
                  'propose',
                  target,
                  '--person',
                  owner,
                  '--agent',
                  author,
                  '--revision',
                  s.revision(target),
                ],
          text: chapterBody,
          split: fault == 'guarded',
        );
        expect(calls, 1);
        if (fault == 'rows' || fault == 'guarded') {
          expect(result.code, 0);
          expect(s.store.writes, before + 1);
        } else {
          refused(
            result,
            fault == 'both'
                ? 'workflow.configuration_changed'
                : 'store.snapshot_changed',
          );
          expect(s.store.writes, before);
        }
      });
    }
  }
  for (final split in [false, true]) {
    test(
      'external check and action publish the staged edit once, split=$split',
      () async {
        final host = EditorialHost();
        final b = Book(await host.load());
        host.locked = () => b.s.store.held;
        await b.run(createChapter());
        final result = await command(b.runner, b.s.store, b.s, [
          'submit',
          b.id,
          '--person',
          owner,
          '--agent',
          author,
          '--revision',
          b.s.revision(b.id),
        ], split: split);
        expect(result.code, 0, reason: result.out);
        expect(b.item.sections['Notes'], 'Sent');
        expect(host.calls.map((c) => c['method']), [
          'describe',
          'check',
          'action',
        ]);
        expect(b.s.store.writes, 2);
      },
    );
  }
  test(
    'a competing create takes the exact staged ID during the unlocked gap',
    () async {
      final s = Session();
      final id = 'c-${'b' * 32}';
      final yaml = chapter.replaceFirst(
        '  - {id: writing, formatRef: chapter-v1, status: draft}',
        '''  - id: writing
    formatRef: chapter-v1
    status: draft
    triggers:
      - {id: begin, on: enter, actions: [{id: record, name: local.mark}]}''',
      );
      final plain = await compileBook();
      final winner = Book(plain);
      await winner.run(createChapter());
      final occupied = change(
        winner.item,
        fields: {'id': id},
        text: {'Notes': 'Won the race'},
      );
      var calls = 0;
      final runner = await compileBook(
        yaml: yaml,
        handlers: [
          (
            name: 'local.mark',
            kind: 'action',
            params: {},
            outputs: {'sections': [], 'evidence': []},
            invoke: (args, ctx) async {
              expect(s.store.held, false);
              calls++;
              await s.store.locked((snap) => snap.create(occupied));
              return {'sections': {}, 'evidence': {}};
            },
          ),
        ],
      );
      final result = await command(
        runner,
        s.store,
        s,
        createChapter(),
        text: chapterBody,
        split: true,
        nextId: (_) => id,
      );
      refused(result, 'store.snapshot_changed');
      expect(calls, 1);
      expect(s.store.writes, 1);
      expect(s.store.rows.single.item, occupied);
    },
  );
  test('lock-tests preparation alone revalidates the snapshot without a prompt or plugin', () async {
    final c = await story();
    checkout(c, other, {spec: assertion});
    final before = c.s.store.writes;
    c.git.duringRead = () {
      c.git.duringRead = null;
      expect(c.s.store.held, false);
      c.s.store.rows.add(saved(plan(id: otherPlan)));
    };
    final result = await command(c.s.runner, c.s.store, c.s, [
      'lock-tests',
      c.id,
      '--person',
      owner,
      '--agent',
      author,
      '--revision',
      c.s.revision(c.id),
      '--text-file',
      '-',
    ], text: jsonEncode(manifest(other)));
    refused(result, 'store.snapshot_changed');
    expect(c.s.prompts, isEmpty);
    expect(c.s.store.writes, before);
    expect(c.s.store.get(otherPlan), isNotNull);
    expect(c.events.map((e) => e['action']), ['create']);
  });
  test('provider approval is requested anew only on explicit rerun', () async {
    final host = GuardApproval();
    final s = await host.open();
    final args = host.args;
    host.onCall = (_) {
      host.changed = true;
    };
    refused(
      await s.write('accept', planId, args: args, code: 1),
      'workflow.configuration_changed',
    );
    expect(host.calls.where((c) => c['method'] == 'approve'), hasLength(1));
    host.onCall = null;
    host.changed = false;
    final out = await s.write('accept', planId, args: args);
    expect(data(out)['approval'], history(s.item(planId)).last['approval']);
    expect(host.calls.where((c) => c['method'] == 'approve'), hasLength(2));
  });
  test('intervening pending release invalidates approval, never repaired on return', () async {
    final pending = await released();
    final s = Session([plan(status: 'passed')])..answer = 'accept $planId';
    s.duringPrompt = () => s.store.rows.add(saved(pending.s.item(pending.id)));
    refused(await s.write('accept', planId, code: 1), 'store.snapshot_changed');
    expect(s.store.writes, 0);
    expect(s.prompts, hasLength(1));
    s.duringPrompt = null;
    final out = await s.run([
      'accept',
      planId,
      '--person',
      owner,
      '--revision',
      s.revision(planId),
    ]);
    expect(data(out)['status'], 'accepted');
    expect(s.prompts, hasLength(2));
    expect(s.store.get(idOf(children(pending).single)), isNotNull);
  });
}
