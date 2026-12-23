import 'support/seam_press.dart';

void main() {
  group('next-step evaluation', () {
    const begin = 'edges: [{id: begin, from: queued, to: editing}]';
    const printEdge = 'edges: [{id: print, from: assembling, to: printed}]';

    Future<Project> project(
      String first, {
      bool parent = false,
      bool laterCrash = false,
      String? routes,
      String? following,
      String extra = '',
      List<WorkflowHandler> handlers = const [],
      void Function()? onCrash,
    }) async {
      final checks = WorkflowModule(
        id: 'routing',
        checks: {
          'unmet': ModuleCheck(
            snapshot: (ctx) => Diagnostic(
              location: ctx.id,
              rule: 'routing.unmet',
              reason: 'routing.unmet',
              repair: 'routing.clear',
            ),
          ),
          'allowed': ModuleCheck(snapshot: (_) => null),
          'explode': ModuleCheck(
            snapshot: (_) {
              onCrash?.call();
              throw StateError('routing.crash');
            },
          ),
        },
      );
      final edges = parent
          ? '''edges:
      - {id: first, from: assembling, to: archived, gates: [initial]}
      - {id: fallback, from: assembling, to: printed}'''
          : '''edges:
      - {id: first, from: queued, to: editing, gates: [initial]}${laterCrash ? '\n      - {id: fallback, from: queued, to: filed, gates: [later]}' : ''}''';
      final base = parent && routes == null
          ? newsroom.replaceFirst('transitions:', '''  - {id: archived, formatRef: edition-v1, status: archived, terminal: true}
transitions:''')
          : newsroom;
      final yaml = base
          .replaceFirst('[press]', '[press, routing]')
          .replaceFirst(parent ? printEdge : begin, routes ?? edges);
      final tail = following == null
          ? ''
          : ', {id: follow, name: "$following"}';
      return Project(
        await loadPress(
          yaml:
              '''${yaml}gates:
  - id: initial
    checks: [{id: initial-check, name: "$first"}$tail]
${laterCrash ? '  - id: later\n    checks: [{id: later-check, name: explode}]\n' : ''}$extra''',
          catalog: [press(), checks],
          handlers: handlers,
        ),
      );
    }

    for (final first in ['!unmet', 'local.permit']) {
      test(
        '$first wins before a later crash in guidance and execution',
        () async {
          var crashes = 0;
          var calls = 0;
          final s = await project(
            first,
            laterCrash: true,
            onCrash: () => crashes++,
            handlers: [
              if (first == 'local.permit')
                (
                  name: first,
                  kind: 'check',
                  params: {},
                  outputs: {},
                  invoke: (_, _) {
                    calls++;
                    return {'value': true};
                  },
                ),
            ],
          );
          final e = await create(s, 'CITY');
          final a = await create(s, 'CITY', parent: e);
          final prime = data(await s.run(['prime', '--person', owner]));
          final show = data(await s.run(['show', a]));
          expect(calls, 0);
          final next = data(await s.run(['next', '--person', owner]));
          final taken = data(await s.write('take', a, agent: author));
          expect(taken['status'], 'editing');
          expect(next['id'], a);
          expect(rows(prime, 'agent').map((row) => row['id']), contains(a));
          final hint = rows(
            prime,
            'agent',
          ).singleWhere((row) => row['id'] == a);
          expect(hint['next'], containsPair('command', 'take'));
          expect(hint['next'], containsPair('mode', 'conditional_delegated'));
          for (final item in [show, next]) {
            expect(item['next'], isNot(contains('explode')));
            expect(item['command'], contains(a));
          }
          expect(crashes, 0);
        },
      );
    }

    WorkflowHandler permit(bool value, List<bool> previews) => (
      name: 'local.permit',
      kind: 'check',
      params: {},
      outputs: {},
      invoke: (_, context) {
        previews.add(context['preview'] as bool);
        return {'value': value, if (!value) 'reason': 'routing.denied'};
      },
    );

    for (final following in ['explode', 'unmet']) {
      final rule = following == 'explode'
          ? 'modules.check_failed'
          : 'workflow.gate_unmet';
      final marker = following == 'explode' ? 'explode' : 'routing.unmet';
      test(
        'a handler followed by $following cannot activate an item',
        () async {
          final calls = <bool>[];
          final s = await project(
            'local.permit',
            following: following,
            handlers: [permit(true, calls)],
          );
          final e = await create(s, 'CITY');
          final a = await create(s, 'CITY', parent: e);
          final prime = data(await s.run(['prime', '--person', owner]));
          final show = data(await s.run(['show', a]));
          expect(calls, isEmpty);
          final next = data(await s.run(['next']));
          expect(calls, [true]);
          refused(await s.write('take', a, agent: author, code: 1), rule);
          expect(rows(prime, 'waiting').map((row) => row['id']), contains(a));
          expect(show['next'], contains(marker));
          expect(next['reason'], allOf(contains(a), contains(marker)));
        },
      );

      test(
        'a handler followed by $following cannot publish a parent',
        () async {
          final calls = <bool>[];
          final s = await project(
            'local.permit',
            parent: true,
            routes: 'edges: [{id: print, from: assembling, to: printed, gates: [initial]}]',
            following: following,
            handlers: [permit(true, calls)],
          );
          final e = await create(s, 'CITY');
          final a = await create(s, 'CITY', parent: e);
          await s.write('take', a, agent: author);
          final filed = data(await s.write('file', a, agent: author));
          final next = data(await s.run(['next']));
          expect(calls, isEmpty);
          refused(await s.write('publish', e, code: 1), rule);
          for (final hint in [
            filed['parent'] as Fields,
            rows(next, 'parents').single,
          ]) {
            expect(hint['prerequisite'], contains(marker));
          }
        },
      );
    }

    test(
      'a refusing handler skips a same-edge crash and permits fallback',
      () async {
        final calls = <bool>[];
        final s = await project(
          'local.permit',
          following: 'explode',
          routes: '''edges:
      - {id: first, from: queued, to: filed, gates: [initial]}
      - {id: fallback, from: queued, to: editing}''',
          handlers: [permit(false, calls)],
        );
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        final prime = data(await s.run(['prime', '--person', owner]));
        final show = data(await s.run(['show', a]));
        expect(calls, isEmpty);
        final next = data(await s.run(['next']));
        expect(calls, [true]);
        expect(
          data(await s.write('take', a, agent: author))['status'],
          'editing',
        );
        expect(next['id'], a);
        expect(rows(prime, 'agent').map((row) => row['id']), contains(a));
        expect(show['next'], isNot(contains('explode')));
      },
    );

    for (final laterCrash in [false, true]) {
      test(
        'next retains the preview result after handler refusal, later crash: $laterCrash',
        () async {
          final calls = <bool>[];
          final s = await project(
            'local.permit',
            laterCrash: laterCrash,
            handlers: [permit(false, calls)],
          );
          final e = await create(s, 'CITY');
          final a = await create(s, 'CITY', parent: e);
          final next = data(await s.run(['next']));
          expect(calls, [true]);
          refused(
            await s.write('take', a, agent: author, code: 1),
            laterCrash ? 'modules.check_failed' : 'workflow.gate_unmet',
          );
          expect(next['item'], isNull);
          expect(
            next['reason'],
            allOf(
              contains(a),
              contains(laterCrash ? 'explode' : 'routing.denied'),
            ),
          );
        },
      );
    }

    test(
      'next identifies open work when the fallback does not activate it',
      () async {
        final s = await project(
          'unmet',
          routes: '''edges:
      - {id: first, from: queued, to: editing, gates: [initial]}
      - {id: fallback, from: queued, to: filed}''',
        );
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        final next = data(await s.run(['next']));
        expect(
          data(await s.write('take', a, agent: author))['status'],
          'filed',
        );
        expect(next['item'], isNull);
        expect(next['reason'], contains(a));
        expect(next['reason'], isNot(contains('routing.unmet')));
      },
    );

    test(
      'a spent loop on the winner prevents fallback in prime and take',
      () async {
        final s = await project(
          'allowed',
          routes: '''edges:
      - {id: first, from: queued, to: editing, gates: [initial], loop: attempts}
      - {id: fallback, from: queued, to: filed}
  - id: requeue
    command: requeue
    actor: assignee
    edges: [{id: back, from: editing, to: queued}]''',
          extra: 'loops:\n  - {id: attempts, limit: 1}\n',
        );
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        await s.write('take', a, agent: author);
        await s.write('requeue', a, agent: author);
        final prime = data(await s.run(['prime', '--person', owner]));
        final show = data(await s.run(['show', a]));
        final next = data(await s.run(['next']));
        refused(
          await s.write('take', a, agent: author, code: 1),
          'workflow.loop_limit',
        );
        expect(next['item'], isNull);
        final codes = [
          for (final row in rows(prime, 'waiting'))
            if (row['id'] == a)
              ...(row['next'] as Fields)['diagnosticCodes'] as List,
        ];
        expect(
          [codes, show['next'], next['reason']],
          [
            contains('workflow.loop_limit'),
            contains('attempts'),
            allOf(contains(a), contains('attempts')),
          ],
        );
      },
    );

    test(
      'a different person does not make gated work ready elsewhere',
      () async {
        final s = await project('unmet');
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        final next = data(await s.run(['next', '--person', 'another-editor']));
        refused(
          await s.write('take', a, agent: author, code: 1),
          'workflow.gate_unmet',
        );
        expect(next['item'], isNull);
        expect(next['reason'], allOf(contains(a), contains('routing.unmet')));
      },
    );

    test('a parent cannot skip its spent winning route to publish', () async {
      final s = await project(
        'allowed',
        parent: true,
        routes: '''edges:
      - {id: proof, from: assembling, to: assembling, gates: [initial], loop: proofs}
      - {id: print, from: assembling, to: printed}''',
        extra: 'loops:\n  - {id: proofs, limit: 1}\n',
      );
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      await s.write('publish', e);
      await s.write('take', a, agent: author);
      final filed = data(await s.write('file', a, agent: author));
      final next = data(await s.run(['next']));
      refused(await s.write('publish', e, code: 1), 'workflow.loop_limit');
      for (final parent in [
        filed['parent'] as Fields,
        rows(next, 'parents').single,
      ]) {
        expect(parent['id'], e);
        expect(parent['prerequisite'], contains('proofs'));
      }
    });

    test('a handler can refuse a spent route and allow activation', () async {
      var allow = true;
      final calls = <bool>[];
      final s = await project(
        'local.permit',
        routes: '''edges:
      - {id: retry, from: queued, to: queued, gates: [initial], loop: attempts}
      - {id: begin, from: queued, to: editing}''',
        extra: 'loops:\n  - {id: attempts, limit: 1}\n',
        handlers: [
          (
            name: 'local.permit',
            kind: 'check',
            params: {},
            outputs: {},
            invoke: (_, context) {
              calls.add(context['preview'] as bool);
              return {'value': allow};
            },
          ),
        ],
      );
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      expect(data(await s.write('take', a, agent: author))['status'], 'queued');
      refused(
        await s.write('take', a, agent: author, code: 1),
        'workflow.loop_limit',
      );
      calls.clear();
      final prime = data(await s.run(['prime', '--person', owner]));
      final hint = rows(prime, 'agent').singleWhere((row) => row['id'] == a);
      expect(hint['next'], containsPair('mode', 'conditional_delegated'));
      expect(calls, isEmpty);
      allow = false;
      expect(data(await s.run(['next']))['id'], a);
      expect(calls, [true]);
      expect(
        data(await s.write('take', a, agent: author))['status'],
        'editing',
      );
    });

    test(
      'show offers the review action that reaches the release step',
      () async {
        final scene = await Scene.open(
          patches: [
            layer(
              '''  - {op: set, path: "steps[id=story-review].roundLimit", value: 1}
  - {op: set, path: "transitions[id=story-v2-request-code].suggest", value: true}
  - {op: remove, path: "transitions[id=story-v2-request-code].edges[id=to-fixing]"}''',
            ),
          ],
        );
        await scene.submit();
        final show = data(await scene.s.run(['show', scene.id]));
        await scene.verdict(request: true, findings: [issue()]);
        expect(scene.status, 'handoff');
        expect(show['command'], contains('request-code'));
      },
    );

    for (final first in ['unmet', '!allowed']) {
      test('next explains the sole open item refused by $first', () async {
        final s = await project(first);
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        final next = data(await s.run(['next']));
        final prime = data(await s.run(['prime', '--person', owner]));
        refused(
          await s.write('take', a, agent: author, code: 1),
          'workflow.gate_unmet',
        );
        expect(next['item'], isNull);
        expect(next['reason'], contains(a));
        expect(
          next['reason'],
          contains(first == 'unmet' ? 'routing.unmet' : 'allowed'),
        );
        expect(rows(prime, 'waiting').map((row) => row['id']), contains(a));
      });
    }

    test('a crashing parent edge stops before the publish fallback', () async {
      final s = await project('explode', parent: true);
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      await s.write('take', a, agent: author);
      final filed = data(await s.write('file', a, agent: author));
      expect(filed['status'], 'filed');
      final next = data(await s.run(['next']));
      refused(await s.write('publish', e, code: 1), 'modules.check_failed');
      for (final hint in [
        filed['parent'] as Fields,
        rows(next, 'parents').single,
      ]) {
        expect(hint['id'], e);
        expect(hint['prerequisite'], contains('explode'));
      }
    });
  });
}
