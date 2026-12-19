import 'dart:convert';
import 'dart:io';

/// Reproducible generator for `lib/src/default_workflow_bundle.dart` from the
/// shipped `lib/workflows/default.yaml` and `lib/workflows/schema-v1.yaml`
/// UTF-8 bytes.
///
/// Pass `--check` in CI to fail if the bundled Dart file drifts from the
/// shipped YAML files.
void main(List<String> args) {
  final checkOnly = args.contains('--check');
  final defaultFile = File('lib/workflows/default.yaml');
  final schemaFile = File('lib/workflows/schema-v1.yaml');
  final targetFile = File('lib/src/default_workflow_bundle.dart');

  for (final file in [defaultFile, schemaFile]) {
    if (!file.existsSync()) {
      stderr.writeln('Missing ${file.path}.');
      exitCode = 1;
      return;
    }
  }

  final defaultBytes = defaultFile.readAsBytesSync();
  final schemaBytes = schemaFile.readAsBytesSync();
  final generated = _renderBundle(defaultBytes, schemaBytes);

  if (checkOnly) {
    if (!targetFile.existsSync()) {
      stderr.writeln('Missing generated bundle ${targetFile.path}.');
      exitCode = 1;
      return;
    }
    final existing = targetFile.readAsStringSync().replaceAll('\r\n', '\n');
    if (existing != generated) {
      stderr.writeln(
        '${targetFile.path} does not match shipped YAML files. '
        'Run "dart run tool/bundle_default_workflow.dart".',
      );
      exitCode = 1;
      return;
    }
    stdout.writeln(
      'OK (default: ${defaultBytes.length} bytes, schema-v1: ${schemaBytes.length} bytes).',
    );
    return;
  }

  targetFile.writeAsStringSync(generated);
  stdout.writeln(
    'Wrote ${targetFile.path} (default: ${defaultBytes.length} bytes, schema-v1: ${schemaBytes.length} bytes).',
  );
}

String _renderBundle(List<int> defaultBytes, List<int> schemaBytes) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln(
      '// Sources: lib/workflows/default.yaml, lib/workflows/schema-v1.yaml',
    )
    ..writeln('// Run: dart run tool/bundle_default_workflow.dart')
    ..writeln()
    ..writeln("import 'dart:convert';")
    ..writeln("import 'dart:typed_data';")
    ..writeln()
    ..writeln(
      '/// Exact UTF-8 bytes of the shipped `lib/workflows/default.yaml`.',
    )
    ..writeln('final Uint8List bundledDefaultWorkflowBytes = base64Decode(');

  _writeBase64Chunks(buffer, base64Encode(defaultBytes));

  buffer
    ..writeln(');')
    ..writeln()
    ..writeln(
      '/// Exact UTF-8 bytes of the shipped `lib/workflows/schema-v1.yaml`.',
    )
    ..writeln('final Uint8List bundledSchemaV1Bytes = base64Decode(');

  _writeBase64Chunks(buffer, base64Encode(schemaBytes));

  buffer.writeln(');');
  return buffer.toString();
}

void _writeBase64Chunks(StringBuffer buffer, String encoded) {
  const width = 72;
  for (var i = 0; i < encoded.length; i += width) {
    final end = (i + width < encoded.length) ? i + width : encoded.length;
    final suffix = end == encoded.length ? ',' : '';
    buffer.writeln("  '${encoded.substring(i, end)}'$suffix");
  }
}
