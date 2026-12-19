import 'dart:io';

final _shaPattern = RegExp(r'^[0-9a-fA-F]{40}([0-9a-fA-F]{24})?$');
final _digitsPattern = RegExp(r'^\d+$');

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('Usage: dart tool/ci_identity.dart <checked-out-sha>');
    exitCode = 1;
    return;
  }

  final checkedOutSha = args.first.trim();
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
  final prHeadSha = event == 'pull_request'
      ? _requiredEnv(env, 'PR_HEAD_SHA', pattern: _shaPattern)
      : null;

  if (event == null ||
      runId == null ||
      attempt == null ||
      githubSha == null ||
      summaryPath == null ||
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
  final summaryFile = File(summaryPath);
  var prefix = '';
  if (summaryFile.existsSync()) {
    final existing = summaryFile.readAsStringSync();
    if (existing.isNotEmpty && !existing.endsWith('\n')) {
      prefix = '\n';
    }
  }
  summaryFile.writeAsStringSync('$prefix$block', mode: FileMode.append);
  stdout.write(block);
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
