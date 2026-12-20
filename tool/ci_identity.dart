import 'dart:io';

import 'package:dandori/dandori.dart';

final _shaPattern = RegExp(r'^[0-9a-fA-F]{40}([0-9a-fA-F]{24})?$');
final _digitsPattern = RegExp(r'^\d+$');

Future<void> main(List<String> args) async {
  if (args.length > 1) {
    stderr.writeln('Usage: dart run tool/ci_identity.dart [<checked-out-sha>]');
    exitCode = 1;
    return;
  }

  final String checkedOutSha;
  if (args.length == 1) {
    checkedOutSha = args.first.trim();
  } else {
    try {
      checkedOutSha = (await gitComparison(
        Directory.current.path,
      ).head()).trim();
    } catch (error) {
      stderr.writeln('Failed to read checked-out SHA: $error');
      exitCode = 1;
      return;
    }
  }
  if (!_shaPattern.hasMatch(checkedOutSha)) {
    stderr.writeln('Invalid checked-out SHA: "$checkedOutSha".');
    exitCode = 1;
    return;
  }

  final env = Platform.environment;
  final event = _requiredEnv(env, 'GITHUB_EVENT_NAME');
  final runId = _requiredEnv(env, 'GITHUB_RUN_ID', pattern: _digitsPattern);
  final attempt = _requiredEnv(
    env,
    'GITHUB_RUN_ATTEMPT',
    pattern: _digitsPattern,
  );
  final githubSha = _requiredEnv(env, 'GITHUB_SHA', pattern: _shaPattern);
  final summaryPath = _requiredEnv(env, 'GITHUB_STEP_SUMMARY');
  final requireOutput = args.isEmpty || env.containsKey('GITHUB_OUTPUT');
  final outputPath = requireOutput ? _requiredEnv(env, 'GITHUB_OUTPUT') : null;
  final prHeadSha = event == 'pull_request'
      ? _requiredEnv(env, 'PR_HEAD_SHA', pattern: _shaPattern)
      : null;

  if (event == null ||
      runId == null ||
      attempt == null ||
      githubSha == null ||
      summaryPath == null ||
      (requireOutput && outputPath == null) ||
      (event == 'pull_request' && prHeadSha == null)) {
    exitCode = 1;
    return;
  }

  final shaLabel = event == 'pull_request' ? 'Merge SHA' : 'Event SHA';
  final buffer = StringBuffer()
    ..writeln('### Checkout identity')
    ..writeln()
    ..writeln('- Event: `$event`')
    ..writeln('- Run ID: `$runId`')
    ..writeln('- Attempt: `$attempt`')
    ..writeln('- Checked-out SHA: `$checkedOutSha`')
    ..writeln('- $shaLabel: `$githubSha`');
  if (prHeadSha != null) {
    buffer.writeln('- PR head SHA: `$prHeadSha`');
  }

  final block = buffer.toString();
  _appendText(File(summaryPath), block);
  if (outputPath != null) {
    _appendText(File(outputPath), 'checkout_sha=$checkedOutSha\n');
  }
  stdout.write(block);
}

void _appendText(File file, String content) {
  var prefix = '';
  if (file.existsSync()) {
    final existing = file.readAsStringSync();
    if (existing.isNotEmpty && !existing.endsWith('\n')) {
      prefix = '\n';
    }
  }
  file.writeAsStringSync('$prefix$content', mode: FileMode.append);
}

String? _requiredEnv(Map<String, String> env, String name, {RegExp? pattern}) {
  final value = env[name]?.trim();
  if (value == null || value.isEmpty) {
    stderr.writeln('Missing required environment variable: $name.');
    return null;
  }
  if (pattern != null && !pattern.hasMatch(value)) {
    stderr.writeln('Invalid value for $name: "$value".');
    return null;
  }
  return value;
}
