import 'dart:convert';
import 'dart:io';

/// Reproducible generator for `lib/src/default_workflow_bundle.dart` from the
/// shipped `lib/workflows/default.yaml` UTF-8 bytes.
///
/// Pass `--check` in CI to fail if the bundled Dart file drifts from
/// `lib/workflows/default.yaml`.
void main(List<String> args) {
  final checkOnly = args.contains('--check');
  final sourceFile = File('lib/workflows/default.yaml');
  final targetFile = File('lib/src/default_workflow_bundle.dart');

  if (!sourceFile.existsSync()) {
    stderr.writeln('Missing ${sourceFile.path}.');
    exitCode = 1;
    return;
  }

  final bytes = sourceFile.readAsBytesSync();
  final generated = _renderBundle(bytes);

  if (checkOnly) {
    if (!targetFile.existsSync()) {
      stderr.writeln('Missing generated bundle ${targetFile.path}.');
      exitCode = 1;
      return;
    }
    final existing = targetFile.readAsStringSync().replaceAll('\r\n', '\n');
    if (existing != generated) {
      stderr.writeln(
        '${targetFile.path} does not match ${sourceFile.path}. '
        'Run "dart run tool/bundle_default_workflow.dart".',
      );
      exitCode = 1;
      return;
    }
    stdout.writeln('OK (${bytes.length} bytes match).');
    return;
  }

  targetFile.writeAsStringSync(generated);
  stdout.writeln('Wrote ${targetFile.path} (${bytes.length} bytes).');
}

String _renderBundle(List<int> bytes) {
  final encoded = base64Encode(bytes);
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Source: lib/workflows/default.yaml')
    ..writeln('// Run: dart run tool/bundle_default_workflow.dart')
    ..writeln()
    ..writeln("import 'dart:convert';")
    ..writeln("import 'dart:typed_data';")
    ..writeln()
    ..writeln(
      '/// Exact UTF-8 bytes of the shipped `lib/workflows/default.yaml`.',
    )
    ..writeln('final Uint8List bundledDefaultWorkflowBytes = base64Decode(');

  const width = 72;
  for (var i = 0; i < encoded.length; i += width) {
    final end = (i + width < encoded.length) ? i + width : encoded.length;
    final suffix = end == encoded.length ? ',' : '';
    buffer.writeln("  '${encoded.substring(i, end)}'$suffix");
  }

  buffer.writeln(');');
  return buffer.toString();
}
