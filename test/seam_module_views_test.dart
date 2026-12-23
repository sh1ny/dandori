import 'package:analyzer/dart/element/element.dart';

import 'support/seam_contract_types.dart';
import 'support/seam_press.dart';

// Exercise real analyzer elements, including members not reachable through
// instance getters and recursive record/generic types.
enum Secret { reviewer, preview }

abstract class Inherited {
  String get reviewCycle;
}

abstract class Probe extends Inherited {
  Probe({required String proposal});
  static const latestPass = 'x';
  static int get taskCount => 0;
  static List<({String verdictRole, Secret flag, Probe? nested})> preview() =>
      [];
}

final _catalog = WorkflowModule(
  id: 'catalog',
  fragments: [
    ModuleFragment(
      scope: ModuleScope.step,
      key: 'shelf',
      decode: (n) => [n.value],
    ),
  ],
);
const _path = 'steps[id=queued]';
String _document({String value = 'CITY', String extra = ''}) =>
    newsroom
        .replaceFirst('[press]', '[press, bridge, catalog]')
        .replaceFirst('status: queued}', 'status: queued, shelf: $value}')
        .replaceFirst('status: editing,', 'status: editing, shelf: ARTS,') +
    extra;
Object? _shelf(ModuleWorkflowView view) =>
    view.extension('catalog', 'shelf', path: _path);
Future<ConfiguredWorkflow> _load(WorkflowModule consumer, {String? yaml}) =>
    loadPress(
      yaml: yaml ?? _document(),
      catalog: [
        consumer,
        const WorkflowModule(id: 'bridge', depends: ['catalog']),
        _catalog,
      ],
    );
WorkflowModule _press({
  List<String> depends = const [],
  ModuleCheck? check,
  ModuleReadStep? read,
  List<ModuleFragment> fragments = const [],
  List<ModuleDescription> descriptions = const [],
  List<ModuleRule> rules = const [],
}) {
  final original = press();
  return WorkflowModule(
    id: 'press',
    depends: depends,
    workflowFields: original.workflowFields,
    sectionValidators: original.sectionValidators,
    checks: check == null ? original.checks : {'reviewVerdict': check},
    readSteps: read == null ? original.readSteps : {'deskRead': read},
    fragments: fragments,
    descriptions: descriptions,
    primeRules: rules,
  );
}

void main() {
  test('guard follows static, constructor, inherited, generic, record and enum surfaces', () async {
    final fixture = await contractLibrary('test/seam_module_views_test.dart');
    expect(policyLeaks([fixture.getClass('Probe')!]), {
      'proposal',
      'reviewCycle',
      'latestPass',
      'taskCount',
      'verdictRole',
      'reviewer',
    });
  });
  test(
    'public module exports and all callback inputs remain policy neutral',
    () async {
      final exports = (await contractLibrary('lib/dandori.dart'))
          .exportNamespace
          .definedNames2;
      final contracts = exports.entries
          .where((e) => e.key.startsWith('Module') || e.key == 'WorkflowModule')
          .map((e) => e.value)
          .whereType<InterfaceElement>()
          .toList();
      expect(
        contracts.map((e) => e.displayName),
        containsAll([
          'WorkflowModule',
          'ModuleCheck',
          'ModuleGraphView',
          'ModuleWorkflowView',
          'ModuleReadStep',
          'ModuleFragment',
        ]),
      );
      expect(policyLeaks(contracts), isEmpty);
      for (final name in [
        'ModuleDescription',
        'ModuleRule',
        'ModuleSectionContext',
      ]) {
        final type = exports[name]! as InterfaceElement;
        expect(
          type.constructors
              .expand((c) => c.formalParameters)
              .map((p) => p.displayName),
          isNot(contains('depends')),
          reason: name,
        );
      }
    },
  );
  for (final site in ['snapshot', 'replay', 'read', 'description', 'prime']) {
    for (final via in ['none', 'transitive', 'sibling']) {
      test('$site refuses undeclared access (other grant: $via)', () async {
        final sibling = via == 'sibling' ? ['catalog'] : <String>[];
        final module = _press(
          depends: via == 'transitive' ? ['bridge'] : [],
          check: ModuleCheck(
            depends: site == 'read' || site == 'description' || site == 'prime'
                ? sibling
                : [],
            snapshot: (c) {
              if (site == 'snapshot') _shelf(c.graph.workflow);
              return null;
            },
            replay: (c) {
              if (site == 'replay') _shelf(c.workflow);
              return null;
            },
          ),
          read: ModuleReadStep(
            depends: site == 'snapshot' || site == 'replay' ? sibling : [],
            run: (c) => (
              data: {'value': _shelf(c.graph.workflow)},
              plain: null,
              diagnostics: [],
            ),
          ),
          descriptions: [
            if (site == 'description')
              ModuleDescription(
                target: ModuleTarget.show,
                topLevel: ['shelfValue'],
                describe: (c) => (
                  topLevel: {'shelfValue': _shelf(c.workflow)},
                  namespaced: {},
                ),
              ),
          ],
          rules: [
            if (site == 'prime')
              ModuleRule(
                id: 'inspect_copy',
                after: 'follow_skill_and_checks',
                text: 'Inspect copy.',
                applies: (w) => _shelf(w) != null,
              ),
          ],
        );
        final s = Project(await _load(module));
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        final before = s.snapshot();
        final writes = s.store.writes;
        final result = switch (site) {
          'read' => await s.run(['inspect', e], code: 1),
          'description' => await s.run(['show', a], code: 1),
          'prime' => await s.run(['prime', '--person', owner], code: 1),
          _ => await s.write('take', a, agent: author, code: 1),
        };
        refused(result, switch (site) {
          'read' => 'modules.read_failed',
          'description' || 'prime' => 'modules.projection_failed',
          _ => 'modules.check_failed',
        });
        expect(jsonDecode(result.out)['data'], isNull);
        expect(s.snapshot(), before);
        expect(s.store.writes, writes);
      });
    }
  }
  for (final unconditional in [true, false])
    test(
      'own and ${unconditional ? 'module' : 'registration'} inputs stay frozen and scoped across loads',
      () async {
        final needs = unconditional ? <String>[] : ['catalog'];
        final observed = <ModuleWorkflowView>[];
        final module = _press(
          depends: unconditional ? ['catalog'] : [],
          check: ModuleCheck(
            depends: needs,
            snapshot: (c) {
              observed.add(c.graph.workflow);
              return null;
            },
            replay: (c) {
              observed.add(c.workflow);
              return null;
            },
          ),
          read: ModuleReadStep(
            depends: needs,
            run: (c) => (
              data: {'value': _shelf(c.graph.workflow)},
              plain: null,
              diagnostics: [],
            ),
          ),
        );
        final s = Project(await _load(module));
        final second = Project(
          await _load(module, yaml: _document(value: 'WEST')),
        );
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        final other = await create(second, 'CITY');
        expect(data(await second.run(['inspect', other]))['value'], ['WEST']);
        await s.write('take', a, agent: author);
        await s.run(['check']);
        expect(observed.length, greaterThanOrEqualTo(2));
        for (final w in observed) {
          expect(w.extension('press', 'desk'), 'CITY');
          expect(_shelf(w), ['CITY']);
          expect(w.extension('catalog', 'shelf', path: 'steps[id=editing]'), [
            'ARTS',
          ]);
          expect(
            w.extension('catalog', 'shelf', path: 'steps[id=filed]'),
            isNull,
          );
          expect(() => (_shelf(w) as List).clear(), throwsUnsupportedError);
        }
        expect(data(await s.run(['inspect', e]))['value'], ['CITY']);
      },
    );
  for (final (target, value, allowed) in [
    ('queued', 'CITY', true),
    ('queued', 'CITY', false),
    ('missing', 'CITY', true),
    ('queued', '17', true),
  ]) {
    test(
      'forward fragment reference $target/$value, direct access $allowed',
      () async {
        final calls = <Object?>[];
        final fragment = ModuleFragment(
          scope: ModuleScope.workflow,
          key: 'route',
          depends: allowed ? ['catalog'] : [],
          decode: (n) => n.value,
          validate: (w, p, v) {
            final ref = 'steps[id=$v]';
            final got = w.extension('catalog', 'shelf', path: ref);
            calls.add(got);
            if (got is List && got.single is String) return null;
            return Diagnostic(
              location: ref,
              field: 'shelf',
              rule: 'press.bad_shelf',
              reason: 'Expected desk code.',
              repair: 'Select a desk.',
            );
          },
        );
        final load = _load(
          _press(fragments: [fragment]),
          yaml: _document(value: value, extra: 'route: $target\n'),
        );
        if (!allowed) {
          await expectLater(
            load,
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'owner and path',
                allOf(
                  contains('press'),
                  contains('route'),
                  contains('catalog'),
                ),
              ),
            ),
          );
        } else if (target == 'missing' || value == '17') {
          await expectLater(
            load,
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'reference',
                allOf(
                  contains('press.bad_shelf'),
                  contains('fiction.yaml'),
                  contains('steps[id=$target]'),
                  contains('route'),
                  contains('shelf'),
                ),
              ),
            ),
          );
        } else {
          await load;
          expect(calls, [
            ['CITY'],
          ]);
        }
      },
    );
  }
}
