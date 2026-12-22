@Timeout(Duration(minutes: 5))
library;

import 'dart:async';
import 'dart:isolate';

import 'package:dandori/src/cli.dart' show runCli;
import 'package:dandori/src/modules/default/cycles.dart'
    show cycleConfigOf, shippedCycleFragments, stepEffectiveRoundLimitOf;
import 'package:dandori/src/modules/default/review_config.dart'
    show shippedDefaultFragments;

import '../tool/test_target.dart' show loadCiWorkflow;
import 'support/compiled.dart' show configure;
import 'support/native.dart';
import 'support/skill_pack.dart';

const _step = 'steps[id=plan-v3-review].roundLimit';
const _role = 'transitions[id=print-chapter].verdictRole';
const _rounds = 'reviewCycles.editorial.rounds';
const _kind = 'kinds[id=chapter]';
const _format = '$_kind.formats[id=chapter-v1]';
const _book = '${chapter}reviewCycles:\n  editorial: {legacyRounds: 3}\n';

WorkflowSource _set(String path, Object value) => layer('''  - op: set
    path: "$path"
    value: ${jsonEncode(value)}''', 'patch.yaml');

ModuleFragment _copies(ModuleScope scope) => ModuleFragment(
  scope: scope,
  key: 'copies',
  scalar: const ModuleField(type: int, patchable: true),
  decode: (node) => node.value,
);

// Observe the real decoder in this isolate, not a substitute disk composer.
void _observe(List<ModuleFragment> fragments, String key, Fields values) {
  final index = fragments.indexWhere((f) => f.key == key);
  final original = fragments[index];
  fragments[index] = ModuleFragment(
    scope: original.scope,
    key: key,
    fields: original.fields,
    entryFields: original.entryFields,
    scalar: original.scalar,
    validate: original.validate,
    decode: (node) {
      final result = original.decode(node);
      if (key == 'reviewCycles' && result is Map) {
        for (final entry in result.entries) {
          values['${node.path}.${entry.key}.rounds'] = entry.value['rounds'];
        }
      } else if (result is int || result is String) {
        values[node.path] = result;
      }
      return result;
    },
  );
}

Future<(int, Fields, Fields)> _disk(
  Directory root,
  List<String> args,
  ModuleScope? fixture,
) async {
  final decoded = <String, Object?>{};
  if (fixture != null) {
    shippedCycleFragments.add(_copies(fixture));
    _observe(shippedCycleFragments, 'copies', decoded);
  } else {
    _observe(shippedCycleFragments, 'reviewCycles', decoded);
    _observe(shippedCycleFragments, 'roundLimit', decoded);
    _observe(shippedDefaultFragments, 'verdictRole', decoded);
  }
  final output = StringBuffer();
  final code = await runCli(
    [...args, '--json'],
    workingDirectory: root,
    outSink: output,
    errSink: StringBuffer(),
  );
  return (code, jsonDecode(output.toString()) as Fields, decoded);
}

Future<(int, Fields, Fields)> _host(
  Directory root,
  List<String> args, [
  ModuleScope? fixture,
]) => Isolate.run(() => _disk(root, args, fixture));

void main() {
  const cases = [
    (_rounds, 2, null),
    ('$_kind.copies', 2, ModuleScope.kind),
    ('$_format.copies', 2, ModuleScope.format),
    ('$_format.sections[id=story].copies', 2, ModuleScope.section),
    (_step, 2, null),
    (_role, 'pass', null),
  ];

  for (final (path, value, fixture) in cases) {
    test('Dart accepts optional $path', () async {
      final loaded = await loadWorkflow(
        project: path == _step
            ? null
            : source(
                fixture == null
                    ? _book
                    : '${_book}modules: [cycles, default, press]\n',
              ),
        patches: [_set(path, value)],
        modules: [
          if (fixture != null)
            WorkflowModule(id: 'press', fragments: [_copies(fixture)]),
        ],
      );
      final workflow = loaded.codec.workflow;
      if (fixture != null) {
        expect(
          workflow.extension(
            'press',
            'copies',
            path: path.substring(0, path.lastIndexOf('.')),
          ),
          value,
        );
      } else if (path == _step) {
        expect(stepEffectiveRoundLimitOf(workflow, 'plan-v3-review'), value);
      } else if (path.startsWith('reviewCycles.')) {
        expect(cycleConfigOf(workflow, 'editorial')?.rounds, value);
      } else {
        expect(
          workflow.extension(
            'default',
            'verdictRole',
            path: 'transitions[id=print-chapter]',
          ),
          value,
        );
      }
    });
  }

  for (final command in const [
    ['check'],
    ['setup', '--agent', 'codex', '--dry-run'],
  ]) {
    Future<(int, Fields, Fields)> patch(
      String path,
      Object value, {
      ModuleScope? fixture,
      String? project,
    }) async {
      final root = await sandbox();
      final file = File.fromUri(root.uri.resolve('patch.yaml'));
      await file.writeAsBytes(_set(path, value).bytes);
      if (project != null) {
        await configure(root, project);
      } else if (path == _step) {
        await Directory.fromUri(root.uri.resolve('.dandori/')).create();
      } else {
        await configure(root, _book);
      }
      return _host(root, ['--patch', file.path, ...command], fixture);
    }

    for (final (path, value, fixture) in cases) {
      test('${command.first} sets absent $path', () async {
        final (code, result, decoded) = await patch(
          path,
          value,
          fixture: fixture,
        );
        expect(code, 0, reason: jsonEncode(result));
        expect(result['ok'], true);
        expect(decoded[path], value);
      });
    }

    test(
      '${command.first} does not install defaults for modules: []',
      () async {
        final (code, result, decoded) = await patch(
          _role,
          'pass',
          project: '${chapter}modules: []\n',
        );
        expect(code, 1);
        final error = (result['errors'] as List).single as Fields;
        expect(error['rule'], 'workflow.invalid');
        expect(
          error['reason'],
          allOf(contains(_role), isNot(contains('[modules.'))),
        );
        expect(decoded, isNot(contains(_role)));
      },
    );

    test('${command.first} replaces existing module values', () async {
      final root = await sandbox();
      final book = _book
          .replaceFirst('legacyRounds: 3', 'legacyRounds: 3, rounds: 3')
          .replaceFirst(
            'status: checking}',
            'status: checking, cycle: editorial, roundLimit: 3}',
          )
          .replaceFirst(
            'command: publish',
            'command: publish\n    verdictRole: request',
          );
      await configure(root, book);
      const limit = 'steps[id=checking].roundLimit';
      final file = File.fromUri(root.uri.resolve('patch.yaml'));
      await file.writeAsBytes(
        layer('''  - {op: set, path: "$_rounds", value: 4}
  - {op: set, path: "$limit", value: 2}
  - {op: set, path: "$_role", value: pass}''').bytes,
      );
      final (code, result, decoded) = await _host(root, [
        '--patch',
        file.path,
        ...command,
      ]);
      expect(code, 0, reason: jsonEncode(result));
      expect(decoded[_rounds], 4);
      expect(decoded[limit], 2);
      expect(decoded[_role], 'pass');
    });

    test('${command.first} applies project before explicit patch', () async {
      const other = 'steps[id=story-review].roundLimit';
      final project = layer('''  - {op: set, path: "$other", value: 1}
  - {op: set, path: "$_step", value: 3}''');
      final (code, result, decoded) = await patch(
        _step,
        2,
        project: utf8.decode(project.bytes),
      );
      expect(code, 0, reason: jsonEncode(result));
      expect(decoded[other], 1);
      expect(decoded[_step], 2);
    });

    for (final (path, value, diagnostic) in const [
      ('reviewCycles.editorial.typo', 2, 'modules.unknown_field'),
      (_step, 'two', 'modules.type'),
      (_step, 0, 'cycles.invalid_round_limit'),
    ]) {
      test('${command.first} refuses $path with $diagnostic', () async {
        final (code, result, _) = await patch(path, value);
        expect(code, 1);
        expect(result['ok'], false);
        final error = (result['errors'] as List).single as Fields;
        expect(error['rule'], 'workflow.invalid');
        expect(
          error['reason'],
          allOf(contains(path), contains('[$diagnostic]')),
        );
      });
    }
  }

  for (final existing in [false, true]) {
    test(
      'an unreadable skill returns store.io after patching rounds, existing=$existing',
      () async {
        final root = await sandbox();
        final settings = existing
            ? 'rounds: 3, legacyRounds: 3'
            : 'legacyRounds: 3';
        final config = await configure(
          root,
          '${skillBook}reviewCycles:\n  editorial: {$settings}\n',
        );
        for (final source in bookFiles()) {
          final target = File.fromUri(config.uri.resolve(source.name));
          await target.parent.create();
          await target.writeAsBytes(source.bytes);
        }
        final skill = File.fromUri(config.uri.resolve('crossing/SKILL.md'));
        final file = File.fromUri(root.uri.resolve('patch.yaml'));
        await file.writeAsBytes(_set(_rounds, 2).bytes);

        final outer = Zone.current;
        final output = StringBuffer();
        final code = await IOOverrides.runZoned(
          () => runCli(
            ['--patch', file.path, 'check', '--json'],
            workingDirectory: root,
            outSink: output,
            errSink: StringBuffer(),
          ),
          createFile: (path) {
            final target = outer.run(() => File(path));
            if (target.uri == skill.uri)
              throw FileSystemException('Denied', path);
            return target;
          },
        );
        final result = jsonDecode(output.toString()) as Fields;
        expect(code, 3, reason: jsonEncode(result));
        final error = (result['errors'] as List).single as Fields;
        expect(error['rule'], 'store.io');
        expect(File(error['location'] as String).uri, skill.uri);
      },
    );
  }

  test('prime loads a project patch without explicit layers', () async {
    final root = await sandbox();
    await configure(root, utf8.decode(_set(_step, 2).bytes));
    final (code, result, decoded) = await _host(root, [
      'prime',
      '--person',
      'editor',
    ]);
    expect(code, 0, reason: jsonEncode(result));
    expect(result['ok'], true);
    expect(decoded[_step], 2);
  });

  test('CI preflight applies a project patch to the selected step', () async {
    final root = await sandbox();
    await configure(root, utf8.decode(_set(_step, 2).bytes));
    final loaded = await loadCiWorkflow(root.path, gitComparison(root.path));
    expect(
      stepEffectiveRoundLimitOf(loaded.codec.workflow, 'plan-v3-review'),
      2,
    );
  });
}
