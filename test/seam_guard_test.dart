import 'support/planning.dart';

void main() {
  for (final changeSelection in [false, true]) {
    test(
      'a ${changeSelection ? 'selection' : 'patch'} change during approval prevents publication',
      () async {
        final base = source(
          '${utf8.decode(bundledWorkflowBytes).trimRight()}\nmodules: [cycles, default]\n',
          'default.yaml',
        );
        final patch = layer(
          '  - {op: set, path: reviewCycles.plan.rounds, value: 4}',
        );
        final current = [base, patch];
        final runner = await loadWorkflow(
          project: base,
          patches: [patch],
          rereadSources: () async => current,
        );
        final s = Project(runner, [plan(status: 'passed')]);
        final before = s.snapshot();
        s.answer = 'accept $planId';
        s.duringPrompt = () {
          if (changeSelection) {
            current[0] = source(
              utf8
                  .decode(base.bytes)
                  .replaceFirst('[cycles, default]', '[default, cycles]'),
              base.name,
            );
          } else {
            current[1] = layer(
              '  - {op: set, path: reviewCycles.plan.rounds, value: 5}',
            );
          }
        };
        refused(
          await s.write('accept', planId, code: 1),
          'workflow.configuration_changed',
        );
        expect(s.prompts, hasLength(1));
        expect(s.snapshot(), before);
        expect(s.store.writes, 0);
      },
    );
  }
}
