@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/configuration.dart'
    show composeEffectiveWorkflow, loadComposedWorkflow;
import 'package:dandori/src/setup.dart'
    show DiskSkillResourceLocation, bindDiskSkillResources;

import 'support/skill_pack.dart';

void main() {
  test('bindDiskSkillResources normalizes lookup keys and preserves order', () {
    const alphaLocation = (
      baseDir: '/proj/.dandori',
      segments: ['crossing', 'alpha.json'],
      label: 'Skill "crossing" companion "alpha.json" source',
    );
    const mainLocation = (
      baseDir: '/proj/.dandori',
      segments: ['crossing', 'SKILL.md'],
      label: 'Skill "crossing" source',
    );
    final bound = bindDiskSkillResources(
      const [r'.\crossing\alpha.json', 'crossing/SKILL.md'],
      const <String, DiskSkillResourceLocation>{
        'crossing/alpha.json': alphaLocation,
        'crossing/SKILL.md': mainLocation,
      },
    );
    expect(
      [for (final entry in bound) (entry.resourcePath, entry.location)],
      [
        (r'.\crossing\alpha.json', alphaLocation),
        ('crossing/SKILL.md', mainLocation),
      ],
    );
    expect(() => bound.clear(), throwsUnsupportedError);
  });

  test('bindDiskSkillResources throws StateError naming unmatched path', () {
    expect(
      () => bindDiskSkillResources(
        const ['crossing/alpha.json', 'crossing/missing.json'],
        const <String, DiskSkillResourceLocation>{
          'crossing/alpha.json': (
            baseDir: '/proj/.dandori',
            segments: ['crossing', 'alpha.json'],
            label: 'Skill "crossing" companion "alpha.json" source',
          ),
        },
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('Internal workflow resource mismatch'),
            contains('crossing/missing.json'),
          ),
        ),
      ),
    );
  });

  test('loadComposedWorkflow builds reread callback once at load time in reference order', () async {
    final project = source(skillBook, 'workflow.yaml');
    final effective = composeEffectiveWorkflow(project: project);
    final crossingMain = resource('crossing', 'A');
    final proofingMain = resource('proofing', 'B');
    final observedBuilds = <List<String>>[];
    var rereadCalls = 0;

    final runner = await loadComposedWorkflow(
      effective,
      resources: [
        (name: 'proofing/SKILL.md', bytes: utf8.encode(proofingMain)),
        (name: 'crossing/SKILL.md', bytes: utf8.encode(crossingMain)),
      ],
      buildRereadSources: (referencedPaths) {
        observedBuilds.add(referencedPaths);
        return () async {
          rereadCalls++;
          return const [];
        };
      },
    );

    expect(observedBuilds, [
      ['crossing/SKILL.md', 'proofing/SKILL.md'],
    ]);
    expect(rereadCalls, 0);
    await runner.rereadSources!.call();
    expect(rereadCalls, 1);
  });

  test('loadComposedWorkflow fails at load time when binding detects an internal mismatch', () async {
    final project = source(skillBook, 'workflow.yaml');
    final effective = composeEffectiveWorkflow(project: project);
    final crossingMain = resource('crossing', 'A');
    final proofingMain = resource('proofing', 'B');

    await expectLater(
      loadComposedWorkflow(
        effective,
        resources: [
          (name: 'crossing/SKILL.md', bytes: utf8.encode(crossingMain)),
          (name: 'proofing/SKILL.md', bytes: utf8.encode(proofingMain)),
        ],
        buildRereadSources: (referencedPaths) {
          final bound = bindDiskSkillResources(referencedPaths, const {});
          return () async => [
            for (final entry in bound)
              (name: entry.resourcePath, bytes: const <int>[]),
          ];
        },
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('Internal workflow resource mismatch'),
            contains('crossing/SKILL.md'),
          ),
        ),
      ),
    );
  });
}
