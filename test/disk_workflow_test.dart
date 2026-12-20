@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/cli.dart' show runCli;
import 'package:dandori/src/configuration.dart'
    show EffectiveWorkflow, composeEffectiveWorkflow;
import 'package:dandori/src/workflow_loader.dart'
    show ConfiguredWorkflowRunner, compileWorkflowNodeForSetup;

import '../tool/test_target.dart' show loadCiWorkflow;
import 'support/native.dart';
import 'support/skill_pack.dart';

const _setup = ['setup', '--agent', 'codex'];
const _companions = {'zeta.json': '42\n', 'alpha.json': '13\n'};
final _pinned = skillBook.replaceFirst(
  entry('crossing', '1.0.0', 'A'),
  jsonEncode({
    ...jsonDecode(entry('crossing', '1.0.0', 'A')) as Fields,
    'companions': [
      for (final file in _companions.entries)
        {'name': file.key, 'sha256': digest(file.value)},
    ],
  }),
);

class _Load {
  _Load(this.root);
  final Directory root;
  final session = Session();
  int compositions = 0;
  FormatException? refused;

  EffectiveWorkflow compose({
    WorkflowSource? project,
    String? projectDiskPath,
    List<WorkflowSource> patches = const [],
    List<String> patchDiskPaths = const [],
  }) {
    compositions++;
    try {
      return composeEffectiveWorkflow(
        project: project,
        projectDiskPath: projectDiskPath,
        patches: patches,
        patchDiskPaths: patchDiskPaths,
      );
    } on FormatException catch (error) {
      refused = error;
      rethrow;
    }
  }

  File file(String name) => File.fromUri(root.uri.resolve(name));
  File get project => file('.dandori/workflow.yaml');
  Future<void> put(String name, String content) async {
    final target = file(name);
    await target.parent.create(recursive: true);
    await target.writeAsString(content);
  }

  Future<void> book({bool moved = false, bool provider = false}) async {
    await put(
      '.dandori/workflow.yaml',
      provider ? '${_pinned}providers: [{id: never-launch}]\n' : _pinned,
    );
    await put('.dandori/proofing/SKILL.md', resource('proofing', 'B'));
    final directory = moved ? 'team/relocated' : '.dandori/crossing';
    await put('$directory/SKILL.md', resource('crossing', 'A'));
    for (final f in _companions.entries) {
      await put('$directory/${f.key}', f.value);
    }
    if (moved) {
      await put(
        'team/move.yaml',
        utf8.decode(
          layer(
            '  - {op: set, path: "skills[id=crossing].directory", value: relocated}',
          ).bytes,
        ),
      );
      await put(
        'later/version.yaml',
        utf8.decode(
          layer(
            '  - {op: set, path: "skills[id=crossing].version", value: "2.0.0"}',
          ).bytes,
        ),
      );
    }
  }

  Future<Fields> run(
    List<String> args, {
    String? rule,
    void Function()? afterLoad,
    String text = chapterBody,
  }) async {
    final out = StringBuffer();
    final code = await runCli(
      [...args, '--json'],
      workingDirectory: root,
      terminal: session,
      now: () => session.now,
      compose: compose,
      openStore: (_) {
        afterLoad?.call();
        return session.store;
      },
      readText: (_) async => utf8.encode(text),
      outSink: out,
      errSink: StringBuffer(),
    );
    final response = jsonDecode(out.toString()) as Fields;
    expect(code, rule == null ? 0 : 1, reason: out.toString());
    expect(response['ok'], rule == null);
    if (rule == null) return response['data'] as Fields;
    final errors = (response['errors'] as List).cast<Fields>();
    expect(
      errors.map((e) => e['rule']),
      contains(rule),
      reason: out.toString(),
    );
    expect(session.store.writes, 0);
    return errors.firstWhere((e) => e['rule'] == rule);
  }

  Future<ConfiguredWorkflow> preflight() =>
      loadCiWorkflow(root.path, gitComparison(root.path), compose: compose);
}

void main() {
  const patches = [
    '--patch',
    'team/move.yaml',
    '--patch',
    'later/version.yaml',
  ];
  test(
    'unchanged write with zeta declared before alpha commits once',
    () async {
      final load = _Load(await sandbox());
      await load.book();
      final created = await load.run(createChapter());
      expect(load.session.store.writes, 1);
      expect(load.session.item(created['id'] as String).title, 'Crossing');
      expect(load.compositions, 1);
    },
  );

  test(
    'write uses the patch that moved the directory, even on reread',
    () async {
      final load = _Load(await sandbox());
      await load.book(moved: true);
      await load.run([...createChapter(), ...patches]);
      expect(load.session.store.writes, 1);
      expect(load.compositions, 1);
    },
  );

  test(
    'CI preflight records both companion digests before the main file',
    () async {
      final load = _Load(await sandbox());
      await load.book();
      final runner = await load.preflight() as ConfiguredWorkflowRunner;
      final prefix = load.project.parent.path.replaceAll('\\', '/');
      expect(runner.initialSourceDigests, [
        (name: load.project.path, digest: digest(_pinned)),
        for (final name in ['alpha.json', 'zeta.json'])
          (name: '$prefix/crossing/$name', digest: digest(_companions[name]!)),
        (
          name: '$prefix/crossing/SKILL.md',
          digest: digest(resource('crossing', 'A')),
        ),
        (
          name: '$prefix/proofing/SKILL.md',
          digest: digest(resource('proofing', 'B')),
        ),
      ]);
      expect(load.compositions, 1);
    },
  );

  test(
    'setup compiles policy in layer order without a provider grant',
    () async {
      final input = source('${chapter}providers: [{id: never-launch}]\n');
      final patch = layer(
        '  - {op: set, path: "loops[id=revisions].limit", value: 4}',
      );
      final effective = composeEffectiveWorkflow(
        project: input,
        patches: [patch],
      );
      final setup = compileWorkflowNodeForSetup(
        effective.document,
        policySources: effective.policySources,
      );
      expect(setup.workflow.providers, ['never-launch']);
      expect(setup.workflow.policySources, [
        for (final s in [input, patch])
          (name: s.name, sha256: digest(utf8.decode(s.bytes))),
      ]);
    },
  );

  test(
    'setup installs the moved files without resolving live providers',
    () async {
      final load = _Load(await sandbox());
      await load.book(moved: true, provider: true);
      await load.run([..._setup, ...patches]);
      for (final f in {
        ..._companions,
        'SKILL.md': resource('crossing', 'A'),
      }.entries) {
        expect(
          await load.file('.agents/skills/crossing/${f.key}').readAsString(),
          f.value,
        );
      }
      expect(load.compositions, 1);
    },
  );

  for (final unsafe in [false, true]) {
    test(
      'setup refuses ${unsafe ? 'traversal' : 'bad companion pin'} before publication',
      () async {
        final load = _Load(await sandbox());
        await load.book();
        if (unsafe) {
          await load.project.writeAsString(
            _pinned.replaceFirst('zeta.json', '../zeta.json'),
          );
          await load.put('.dandori/zeta.json', _companions['zeta.json']!);
        } else {
          await load.put('.dandori/crossing/alpha.json', '99\n');
        }
        await load.run(_setup, rule: 'workflow.invalid');
        expect(await load.file('.agents/skills').parent.exists(), isFalse);
      },
    );
  }

  const unknown = 'schema: 1\n\ntype: mystery\n';
  for (final args in [
    _setup,
    ['check'],
  ]) {
    test(
      '${args.first} refuses the unknown document at discovery with its line',
      () async {
        final load = _Load(await sandbox());
        await load.put('.dandori/workflow.yaml', unknown);
        final error = await load.run(args, rule: 'workflow.invalid');
        expect(await load.file('.agents/skills').parent.exists(), isFalse);
        expect(error['reason'], contains('${load.project.path}:3:'));
        expect(load.refused, isA<FormatException>());
        expect(load.compositions, 1);
      },
    );
  }
  test(
    'CI preflight rejects an unknown project instead of selecting suites',
    () async {
      final load = _Load(await sandbox());
      await load.put('.dandori/workflow.yaml', unknown);
      await expectLater(
        load.preflight(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'source and line',
            contains('${load.project.path}:3:'),
          ),
        ),
      );
      expect(load.compositions, 1);
    },
  );

  test('a valid project without skills still commits', () async {
    final load = _Load(await sandbox());
    await load.put('.dandori/workflow.yaml', chapter);
    await load.run(createChapter());
    expect(load.session.store.writes, 1);
    expect(load.compositions, 1);
  });

  for (final name in ['alpha.json', 'zeta.json', 'SKILL.md']) {
    for (final remove in [false, true]) {
      test(
        '${remove ? 'removing' : 'changing'} $name after load prevents commit',
        () async {
          final load = _Load(await sandbox());
          await load.book(moved: true);
          final file = load.file('team/relocated/$name');
          await load.run(
            [...createChapter(), ...patches],
            rule: 'workflow.configuration_changed',
            afterLoad: () {
              if (remove) {
                file.deleteSync();
              } else {
                file.writeAsStringSync(
                  file.readAsStringSync().replaceAll('\n', '\r\n'),
                );
              }
            },
          );
          expect(load.session.store.rows, isEmpty);
          expect(load.compositions, 1);
        },
      );
    }
  }

  for (final change in ['remove project', 'change patch']) {
    test('$change after load prevents commit', () async {
      final load = _Load(await sandbox());
      await load.put('.dandori/workflow.yaml', chapter);
      await load.put(
        'limits.yaml',
        utf8.decode(
          layer('  - {op: set, path: "loops[id=revisions].limit", value: 2}')
              .bytes,
        ),
      );
      await load.run(
        [...createChapter(), '--patch', 'limits.yaml'],
        rule: 'workflow.configuration_changed',
        afterLoad: () {
          if (change == 'remove project') {
            load.project.deleteSync();
          } else {
            load
                .file('limits.yaml')
                .writeAsStringSync('\n', mode: FileMode.append);
          }
        },
      );
      expect(load.session.store.rows, isEmpty);
    });
  }

  test(
    'a project appearing after bundled load blocks a pending edit',
    () async {
      final load = _Load(await sandbox());
      await load.project.parent.create();
      load.session.store.rows.add(saved(plan()));
      final before = load.session.snapshot();
      await load.run(
        [
          'replace',
          planId,
          '--person',
          owner,
          '--revision',
          load.session.revision(planId),
          '--section',
          'Notes',
          '--text-file',
          '-',
        ],
        text: 'Updated.',
        rule: 'workflow.configuration_changed',
        afterLoad: () => load.project.writeAsStringSync(chapter),
      );
      expect(load.session.snapshot(), before);
    },
  );
}
