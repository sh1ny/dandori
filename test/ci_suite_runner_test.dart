@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';
import 'support/native.dart';
import '../tool/ci_suites.dart';
import '../tool/test_target.dart' show testArguments;

const live = 'test/early_test.dart';
const pass = 'test/later_test.dart';
const key = 'DANDORI_CI_CHECKOUT_SHA';
const suites = [live, pass, spec];
const fixture = {
  live: 'void main() { throw StateError("red"); }',
  pass: 'void main() {}',
  spec: assertion,
};

class Unreadable implements Store {
  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) async =>
      throw const FileSystemException('cannot open store');
}

class Moving extends Trees {
  int heads = 0;
  @override
  Future<String> head() async => ++heads == 1 ? other : fix;
}

Future<Scene> setupScene() async {
  final c = await story();
  await c.s.task(c.id);
  checkout(c, other, fixture);
  await lockFiles(c);
  return c;
}

void main() {
  test(
    'preflight refuses bad store or checkout before launching a child',
    () async {
      final c = await setupScene();
      final moving = Moving()..add(other, fixture, [base]);
      final bad = Memory(c.s.store.rows.map((r) => r.item))
        ..rows.removeWhere((r) => idOf(r.item) == planId);
      Future<void> refuse({
        Store? store,
        ComparisonSource? git,
        Map<String, String>? env,
      }) async {
        final calls = <List<String>>[];
        final messages = <String>[];
        final result = await runCiSuites(
          store: store ?? c.s.store,
          codec: c.s.runner.codec,
          source: git ?? c.git,
          environment: env ?? {'CI': 'true', key: other},
          discovered: suites,
          launch: (p) async {
            calls.add(p);
            return 0;
          },
          report: messages.add,
        );
        expect(result, isNot(0));
        expect(calls, isEmpty);
        expect(messages.join(), isNotEmpty);
      }

      for (final store in [Memory([]), Unreadable(), bad]) {
        await refuse(store: store);
      }
      for (final env in [
        {'CI': 'true'},
        {'CI': 'true', key: 'not-a-sha'},
        {'CI': 'true', key: head},
        {key: other},
      ]) {
        await refuse(env: env);
      }
      await refuse(git: moving);
    },
  );
  test(
    'bounded batches run the exact complement, preserving an early failure',
    () async {
      final c = await setupScene();
      final t = idOf(children(c).single);
      final launched = <String>[];
      final log = <String>[];
      final status = await runCiSuites(
        store: c.s.store,
        codec: c.s.runner.codec,
        source: c.git,
        environment: {'CI': 'true', key: other},
        discovered: suites.reversed.toList(),
        maxArgumentUnits: 30,
        launch: (paths) async {
          expect(c.s.store.held, isFalse);
          expect(paths, hasLength(1));
          launched.addAll(paths);
          return paths.contains(live) ? 7 : 0;
        },
        report: log.add,
      );
      expect(launched, [live, pass]);
      expect(status, isNot(0));
      for (final value in [other, t, c.id, spec]) {
        expect(log.join(), contains(value));
      }
      expect(testArguments([spec], all: false, ci: null), [spec]);
    },
  );
  test(
    'completion alone exposes the previously omitted failing child',
    () async {
      final root = await sandbox();
      final c = await story();
      final t = await c.s.task(c.id);
      final sources = {pass: fixture[pass]!, spec: fixture[live]!};
      for (final e in sources.entries) {
        final f = File.fromUri(root.uri.resolve(e.key));
        await f.parent.create(recursive: true);
        await f.writeAsString(e.value);
      }
      checkout(c, other, sources);
      await lockFiles(c);
      final calls = <String>[];
      Future<int> run() => runCiSuites(
        store: c.s.store,
        codec: c.s.runner.codec,
        source: c.git,
        environment: {'CI': 'true', key: other},
        discovered: sources.keys.toList(),
        report: (_) {},
        launch: (paths) async {
          var failed = false;
          for (final path in paths) {
            calls.add(path);
            final child = await Process.run(
              Platform.resolvedExecutable,
              [root.uri.resolve(path).toFilePath()],
              workingDirectory: root.path,
              environment: {
                for (final k in [
                  'SystemRoot',
                  'TEMP',
                  'TMP',
                  'TMPDIR',
                  'HOME',
                  'USERPROFILE',
                ])
                  if (Platform.environment[k] case final value?) k: value,
              },
              includeParentEnvironment: false,
            );
            failed |= child.exitCode != 0;
          }
          return failed ? 1 : 0;
        },
      );
      await c.s.write('start', t);
      expect(await run(), 0);
      expect(calls, [pass]);
      calls.clear();
      await c.s.write('finish', t, reason: 'Committed');
      expect(await run(), isNot(0));
      expect(calls, unorderedEquals([pass, spec]));
    },
  );
}
