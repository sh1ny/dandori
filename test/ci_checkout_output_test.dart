@Timeout(Duration(minutes: 5))
library;

import 'dart:isolate';

import 'support/native.dart';

void main() {
  test(
    'step output carries the actual checkout, never the event or PR head',
    () async {
      final root = await sandbox();
      final package = await Isolate.resolvePackageUri(
        Uri.parse('package:dandori/dandori.dart'),
      );
      final script = package!.resolve('../tool/ci_identity.dart').toFilePath();
      final summary = File.fromUri(root.uri.resolve('summary'));
      final output = File.fromUri(root.uri.resolve('outputs'));
      await output.writeAsString('earlier=yes\n');
      final env = {
        for (final key in [
          'SystemRoot',
          'TEMP',
          'TMP',
          'TMPDIR',
          'HOME',
          'USERPROFILE',
        ])
          if (Platform.environment[key] case final value?) key: value,
        'GITHUB_EVENT_NAME': 'pull_request',
        'GITHUB_RUN_ID': '41',
        'GITHUB_RUN_ATTEMPT': '3',
        'GITHUB_SHA': '1' * 40,
        'PR_HEAD_SHA': '2' * 40,
        'GITHUB_STEP_SUMMARY': summary.path,
        'GITHUB_OUTPUT': output.path,
      };
      Future<ProcessResult> publish(String sha) => Process.run(
        Platform.resolvedExecutable,
        [script, sha],
        workingDirectory: root.path,
        environment: env,
        includeParentEnvironment: false,
      );
      final tested = 'a' * 40;
      final success = await publish(tested);
      expect(success.exitCode, 0, reason: success.stderr.toString());
      expect(await output.readAsLines(), [
        'earlier=yes',
        'checkout_sha=$tested',
      ]);
      final body = await summary.readAsString();
      for (final value in [tested, '1' * 40, '2' * 40, '41', '3']) {
        expect(body, contains(value));
      }
      expect((await publish('bad')).exitCode, isNot(0));
      env.remove('GITHUB_RUN_ID');
      expect((await publish(tested)).exitCode, isNot(0));
      expect(await output.readAsLines(), [
        'earlier=yes',
        'checkout_sha=$tested',
      ]);
      expect(await summary.readAsString(), body);
    },
  );
}
