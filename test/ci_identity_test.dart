@Timeout(Duration(minutes: 5))
@Tags(['pending'])
library;

import 'dart:isolate';

import 'support/native.dart';

void main() {
  test('job summary reports the checkout, not just the PR head', () async {
    final root = await sandbox();
    final package = await Isolate.resolvePackageUri(
      Uri.parse('package:dandori/dandori.dart'),
    );
    final script = package!.resolve('../tool/ci_identity.dart').toFilePath();
    final tested = 'a' * 40;
    final head = 'b' * 40;
    for (final event in ['pull_request', 'push', 'workflow_dispatch']) {
      final summary = File.fromUri(root.uri.resolve('$event.md'));
      await summary.writeAsString('Earlier job output\n');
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
        'GITHUB_EVENT_NAME': event,
        'GITHUB_RUN_ID': '87392',
        'GITHUB_RUN_ATTEMPT': '17',
        'GITHUB_STEP_SUMMARY': summary.path,
        'GITHUB_SHA': tested,
        if (event == 'pull_request') 'PR_HEAD_SHA': head,
      };
      Future<ProcessResult> publish() => Process.run(
        Platform.resolvedExecutable,
        [script, tested],
        workingDirectory: root.path,
        environment: env,
        includeParentEnvironment: false,
      );
      final result = await publish();
      expect(result.exitCode, 0, reason: result.stderr.toString());
      final text = await summary.readAsString();
      expect(text, startsWith('Earlier job output'));
      for (final fact in [
        tested,
        '87392',
        '17',
        if (event == 'pull_request') head,
      ]) {
        expect(text, contains(fact));
      }
      if (event != 'pull_request') expect(text, isNot(contains(head)));
      env.remove(event == 'pull_request' ? 'PR_HEAD_SHA' : 'GITHUB_RUN_ID');
      expect((await publish()).exitCode, isNot(0));
      expect(await summary.readAsString(), text);
    }
  });
}
