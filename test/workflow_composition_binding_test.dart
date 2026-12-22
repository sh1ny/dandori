@Timeout(Duration(minutes: 5))
library;

import 'dart:async';

import 'package:dandori/src/cli.dart' show runCli;
import 'package:dandori/src/configuration.dart'
    show composeEffectiveWorkflow, loadComposedWorkflow;
import 'package:dandori/src/modules/default/cycles.dart'
    show stepEffectiveRoundLimitOf;
import 'package:dandori/src/setup.dart'
    show
        DiskSkillResourceLocation,
        bindDiskSkillResources,
        loadDiskWorkflow,
        runSetupCommand;

import 'support/compiled.dart' show configure;
import 'support/native.dart';
import 'support/skill_pack.dart';

void main() {
  const preview = ['setup', '--agent', 'codex', '--dry-run'];
  for (final command in const [
    ['check'],
    preview,
  ]) {
    for (final (modules, exit, rule) in const [
      ('[nope]', 1, 'workflow.invalid'),
      ('[cycles, default]', 3, 'store.io'),
    ]) {
      test(
        '${command.first} without patches: $modules and an unreadable skill',
        () async {
          final root = await sandbox();
          final config = await configure(
            root,
            '${skillBook}modules: $modules\n',
          );
          for (final source in bookFiles()) {
            final target = File.fromUri(config.uri.resolve(source.name));
            await target.parent.create();
            await target.writeAsBytes(source.bytes);
          }
          final skill = config.uri.resolve('crossing/SKILL.md');
          final outer = Zone.current;
          final output = StringBuffer();
          final code = await IOOverrides.runZoned(
            () => runCli(
              [...command, '--json'],
              workingDirectory: root,
              outSink: output,
              errSink: StringBuffer(),
            ),
            createFile: (path) {
              final file = outer.run(() => File(path));
              if (file.uri == skill) throw FileSystemException('Denied', path);
              return file;
            },
          );
          final result = jsonDecode(output.toString()) as Fields;
          expect(code, exit, reason: jsonEncode(result));
          final error = (result['errors'] as List).single as Fields;
          expect(error['rule'], rule);
          if (rule == 'store.io') {
            expect(File(error['location'] as String).uri, skill);
          } else {
            expect(error['reason'], contains('[modules.unknown]'));
          }
        },
      );
    }
  }

  ({WorkflowSource source, String fullPath}) limitPatch(Directory root) => (
    source: layer(
      '  - {op: set, path: "steps[id=plan-v3-review].roundLimit", value: 2}',
      'patch.yaml',
    ),
    fullPath: File.fromUri(root.uri.resolve('patch.yaml')).path,
  );

  test('loadDiskWorkflow defaults bind absent roundLimit', () async {
    final root = await sandbox();
    final loaded = await loadDiskWorkflow(patches: [limitPatch(root)]);
    expect(
      stepEffectiveRoundLimitOf(loaded.codec.workflow, 'plan-v3-review'),
      2,
    );
  });

  test('runSetupCommand defaults bind absent roundLimit', () async {
    final root = await sandbox();
    final result = await runSetupCommand(
      arguments: [...preview, '--json'],
      projectRoot: root.path,
      patches: [limitPatch(root)],
    );
    expect(result.code, 0, reason: result.out);
    expect(jsonDecode(result.out)['ok'], true);
  });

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
