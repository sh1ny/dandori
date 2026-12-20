import 'dart:convert';
import 'dart:io';

/// Reproducible generator for `lib/src/default_workflow_bundle.dart` from the
/// shipped `lib/workflows/default.yaml`, `lib/workflows/schema-v1.yaml`, and
/// `lib/workflows/skills/<id>/SKILL.md` UTF-8 bytes.
///
/// Pass `--check` in CI to fail if the bundled Dart file drifts from the
/// shipped YAML or skill files.
void main(List<String> args) {
  final checkOnly = args.contains('--check');
  final defaultFile = File('lib/workflows/default.yaml');
  final schemaFile = File('lib/workflows/schema-v1.yaml');
  final skillsDir = Directory('lib/workflows/skills');
  final targetFile = File('lib/src/default_workflow_bundle.dart');

  for (final file in [defaultFile, schemaFile]) {
    if (!file.existsSync()) {
      stderr.writeln('Missing ${file.path}.');
      exitCode = 1;
      return;
    }
  }

  final skillEntries = <String, List<int>>{};
  if (skillsDir.existsSync()) {
    final dirs = skillsDir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final dir in dirs) {
      final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final skillFile = File('${dir.path}/SKILL.md');
      if (!skillFile.existsSync()) {
        stderr.writeln('Missing ${skillFile.path}.');
        exitCode = 1;
        return;
      }
      final files = dir.listSync(recursive: false).whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final file in files) {
        final fileName = file.uri.pathSegments.where((s) => s.isNotEmpty).last;
        final raw = file.readAsStringSync().replaceAll('\r\n', '\n');
        skillEntries['skills/$name/$fileName'] = utf8.encode(raw);
      }
    }
  }

  final defaultBytes = defaultFile.readAsBytesSync();
  final schemaBytes = schemaFile.readAsBytesSync();
  final generated = _renderBundle(defaultBytes, schemaBytes, skillEntries);

  if (checkOnly) {
    if (!targetFile.existsSync()) {
      stderr.writeln('Missing generated bundle ${targetFile.path}.');
      exitCode = 1;
      return;
    }
    final existing = targetFile.readAsStringSync().replaceAll('\r\n', '\n');
    if (existing != generated) {
      stderr.writeln(
        '${targetFile.path} does not match shipped YAML/skill files. '
        'Run "dart run tool/bundle_default_workflow.dart".',
      );
      exitCode = 1;
      return;
    }
    stdout.writeln(
      'OK (default: ${defaultBytes.length} bytes, schema-v1: ${schemaBytes.length} bytes, skills: ${skillEntries.length}).',
    );
    return;
  }

  targetFile.writeAsStringSync(generated);
  stdout.writeln(
    'Wrote ${targetFile.path} (default: ${defaultBytes.length} bytes, schema-v1: ${schemaBytes.length} bytes, skills: ${skillEntries.length}).',
  );
}

String _renderBundle(
  List<int> defaultBytes,
  List<int> schemaBytes,
  Map<String, List<int>> skillEntries,
) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln(
      '// Sources: lib/workflows/default.yaml, lib/workflows/schema-v1.yaml, lib/workflows/skills/*/SKILL.md',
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

  buffer
    ..writeln(');')
    ..writeln()
    ..writeln(
      '/// Exact LF-normalized UTF-8 bytes of shipped default workflow skills.',
    )
    ..writeln(
      'final Map<String, Uint8List> bundledDefaultSkills = Map.unmodifiable({',
    );

  final keys = skillEntries.keys.toList()..sort();
  for (final key in keys) {
    buffer.writeln("  '$key': base64Decode(");
    _writeBase64Chunks(
      buffer,
      base64Encode(skillEntries[key]!),
      indent: '    ',
    );
    buffer.writeln('  ),');
  }

  buffer.writeln('});');
  return buffer.toString();
}

void _writeBase64Chunks(
  StringBuffer buffer,
  String encoded, {
  String indent = '  ',
}) {
  const width = 72;
  for (var i = 0; i < encoded.length; i += width) {
    final end = (i + width < encoded.length) ? i + width : encoded.length;
    final suffix = end == encoded.length ? ',' : '';
    buffer.writeln("$indent'${encoded.substring(i, end)}'$suffix");
  }
}
