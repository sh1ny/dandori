import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'integrity.dart';
import 'json_strict.dart';
import 'types.dart';

/// Maximum allowed length of a person name in Unicode scalar values.
const int personNameMaxScalars = 240;

/// Maximum allowed byte size of `dandori/person.json`.
const int personPreferenceMaxBytes = 4096;

/// Supported schema version for `dandori/person.json`.
const int personPreferenceVersion = 1;

/// Resolves the platform user configuration directory from environment
/// variables without ever falling back to a relative or project path.
String? resolveUserConfigDir({
  Map<String, String>? environment,
  bool? isWindows,
}) {
  final env = environment ?? Platform.environment;
  final windows = isWindows ?? Platform.isWindows;
  if (windows) {
    final appData = env['APPDATA'];
    if (appData != null &&
        appData.trim().isNotEmpty &&
        Directory(appData).isAbsolute) {
      return appData;
    }
    return null;
  }

  final xdg = env['XDG_CONFIG_HOME'];
  if (xdg != null && xdg.trim().isNotEmpty && Directory(xdg).isAbsolute) {
    return xdg;
  }
  final home = env['HOME'];
  if (home != null && home.trim().isNotEmpty && Directory(home).isAbsolute) {
    return _joinPath(home, '.config');
  }
  return null;
}

/// Validates a person name for explicit `--person`, `--default-person`, and
/// saved preference files.
Diagnostic? validatePersonName(
  String value, {
  String location = 'cli',
  String field = 'person',
  String rule = 'cli.usage',
}) {
  if (value.isEmpty || value.trim().isEmpty) {
    return Diagnostic(
      location: location,
      field: field,
      rule: rule,
      reason: 'Person name must not be blank.',
      repair: 'Provide a nonblank single-line person name.',
    );
  }
  if (value != value.trim()) {
    return Diagnostic(
      location: location,
      field: field,
      rule: rule,
      reason: 'Person name must not have leading or trailing whitespace.',
      repair: 'Remove leading and trailing spaces from the person name.',
    );
  }
  var scalarCount = 0;
  for (final rune in value.runes) {
    scalarCount++;
    if (rune <= 0x1F || (rune >= 0x7F && rune <= 0x9F)) {
      return Diagnostic(
        location: location,
        field: field,
        rule: rule,
        reason: 'Person name must be single-line without control characters.',
        repair: 'Provide a single-line person name without control characters.',
      );
    }
    if (scalarCount > personNameMaxScalars) {
      return Diagnostic(
        location: location,
        field: field,
        rule: rule,
        reason:
            'Person name exceeds maximum length of $personNameMaxScalars characters.',
        repair:
            'Shorten the person name to at most $personNameMaxScalars Unicode scalars.',
      );
    }
  }
  return null;
}

typedef PersonPreferenceRead = ({
  String? person,
  String? path,
  Diagnostic? error,
  Diagnostic? warning,
});

/// Reads the saved account person preference from [userConfigDir], validating
/// path safety, byte limit, strict JSON structure, version, and name format.
PersonPreferenceRead readPersonPreference(String? userConfigDir) {
  if (userConfigDir == null ||
      userConfigDir.trim().isEmpty ||
      !Directory(userConfigDir).isAbsolute) {
    return (
      person: null,
      path: null,
      error: null,
      warning: const Diagnostic(
        location: 'config',
        rule: 'preference.no_config_home',
        reason:
            'No absolute user configuration directory is set in the environment.',
        repair:
            'Set APPDATA on Windows or XDG_CONFIG_HOME/HOME on Unix, or pass "--person <NAME>".',
      ),
    );
  }

  final configType = FileSystemEntity.typeSync(
    userConfigDir,
    followLinks: false,
  );
  if (configType == FileSystemEntityType.link) {
    return (
      person: null,
      path: userConfigDir,
      error: Diagnostic(
        location: userConfigDir,
        rule: 'preference.invalid',
        reason:
            'User configuration directory "$userConfigDir" must not be a symbolic link.',
        repair: 'Point the configuration directory to a real directory.',
      ),
      warning: null,
    );
  }

  final dirPath = _joinPath(userConfigDir, 'dandori');
  final filePath = _joinPath(dirPath, 'person.json');

  final dirType = FileSystemEntity.typeSync(dirPath, followLinks: false);
  if (dirType == FileSystemEntityType.notFound) {
    return (person: null, path: filePath, error: null, warning: null);
  }
  if (dirType == FileSystemEntityType.link) {
    return (
      person: null,
      path: dirPath,
      error: Diagnostic(
        location: dirPath,
        rule: 'preference.invalid',
        reason:
            'Preference directory "$dirPath" must not be a symbolic link or junction.',
        repair: 'Replace the link with a real directory or remove it.',
      ),
      warning: null,
    );
  }
  if (dirType != FileSystemEntityType.directory) {
    return (
      person: null,
      path: dirPath,
      error: Diagnostic(
        location: dirPath,
        rule: 'preference.invalid',
        reason: 'Preference path "$dirPath" exists and is not a directory.',
        repair: 'Remove or rename the conflicting file at "$dirPath".',
      ),
      warning: null,
    );
  }

  final fileType = FileSystemEntity.typeSync(filePath, followLinks: false);
  if (fileType == FileSystemEntityType.notFound) {
    return (person: null, path: filePath, error: null, warning: null);
  }
  if (fileType == FileSystemEntityType.link) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        rule: 'preference.invalid',
        reason:
            'Preference file "$filePath" must not be a symbolic link or junction.',
        repair: 'Remove the symbolic link at "$filePath".',
      ),
      warning: null,
    );
  }
  if (fileType != FileSystemEntityType.file) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        rule: 'preference.invalid',
        reason: 'Preference path "$filePath" is not a regular file.',
        repair: 'Remove or rename the non-file entry at "$filePath".',
      ),
      warning: null,
    );
  }

  final file = File(filePath);
  final List<int> bytes;
  try {
    final length = file.lengthSync();
    if (length > personPreferenceMaxBytes) {
      return (
        person: null,
        path: filePath,
        error: Diagnostic(
          location: filePath,
          rule: 'preference.invalid',
          reason:
              'Preference file "$filePath" exceeds the $personPreferenceMaxBytes-byte limit ($length bytes).',
          repair:
              'Inspect and remove or fix "$filePath" before retrying.',
        ),
        warning: null,
      );
    }
    bytes = file.readAsBytesSync();
  } on FileSystemException catch (error) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        rule: 'preference.io',
        reason: 'Failed to read preference file "$filePath": ${error.message}',
        repair: 'Check permissions on "$filePath" and retry.',
      ),
      warning: null,
    );
  }

  if (bytes.length > personPreferenceMaxBytes) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        rule: 'preference.invalid',
        reason:
            'Preference file "$filePath" exceeds the $personPreferenceMaxBytes-byte limit.',
        repair: 'Inspect and remove or fix "$filePath" before retrying.',
      ),
      warning: null,
    );
  }

  final String text;
  try {
    text = utf8.decode(bytes, allowMalformed: false);
  } on FormatException catch (error) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        rule: 'preference.invalid',
        reason:
            'Preference file "$filePath" is not valid UTF-8: ${error.message}',
        repair: 'Inspect and remove or fix "$filePath" before retrying.',
      ),
      warning: null,
    );
  }

  final Object? decoded;
  try {
    decoded = strictJsonDecode(text, maxDepth: 64);
  } on FormatException catch (error) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        rule: 'preference.invalid',
        reason:
            'Preference file "$filePath" is not valid strict JSON: ${error.message}',
        repair: 'Inspect and remove or fix "$filePath" before retrying.',
      ),
      warning: null,
    );
  }

  if (decoded is! Map<String, Object?>) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        rule: 'preference.invalid',
        reason: 'Preference file "$filePath" must contain a JSON object.',
        repair: 'Inspect and remove or fix "$filePath" before retrying.',
      ),
      warning: null,
    );
  }

  for (final key in decoded.keys) {
    if (key != 'version' && key != 'person') {
      return (
        person: null,
        path: filePath,
        error: Diagnostic(
          location: filePath,
          field: key,
          rule: 'preference.invalid',
          reason: 'Unknown field "$key" in preference file "$filePath".',
          repair: 'Inspect and remove or fix "$filePath" before retrying.',
        ),
        warning: null,
      );
    }
  }

  final version = decoded['version'];
  if (version is! int || version != personPreferenceVersion) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        field: 'version',
        rule: 'preference.invalid',
        reason:
            'Unsupported preference version "$version" in "$filePath"; expected $personPreferenceVersion.',
        repair: 'Inspect and remove or fix "$filePath" before retrying.',
      ),
      warning: null,
    );
  }

  final person = decoded['person'];
  if (person is! String) {
    return (
      person: null,
      path: filePath,
      error: Diagnostic(
        location: filePath,
        field: 'person',
        rule: 'preference.invalid',
        reason:
            'Field "person" in "$filePath" must be a string.',
        repair: 'Inspect and remove or fix "$filePath" before retrying.',
      ),
      warning: null,
    );
  }

  final nameError = validatePersonName(
    person,
    location: filePath,
    field: 'person',
    rule: 'preference.invalid',
  );
  if (nameError != null) {
    return (person: null, path: filePath, error: nameError, warning: null);
  }

  return (person: person, path: filePath, error: null, warning: null);
}

/// Executes standalone `setup --default-person NAME` or `setup --clear-person`.
Future<Result> runPersonPreferenceSetup({
  required bool clear,
  String? person,
  required bool dryRun,
  required bool json,
  required String? userConfigDir,
}) async {
  if (!clear) {
    final nameError = validatePersonName(
      person ?? '',
      location: 'setup',
      field: 'default-person',
      rule: 'cli.usage',
    );
    if (nameError != null) {
      return _prefError(code: 2, json: json, diagnostic: nameError);
    }
  }

  if (userConfigDir == null ||
      userConfigDir.trim().isEmpty ||
      !Directory(userConfigDir).isAbsolute) {
    return _prefError(
      code: 1,
      json: json,
      diagnostic: const Diagnostic(
        location: 'config',
        rule: 'preference.no_config_home',
        reason:
            'No absolute user configuration directory is set in the environment.',
        repair:
            'Set APPDATA on Windows or XDG_CONFIG_HOME/HOME on Unix and retry.',
      ),
    );
  }

  final existing = readPersonPreference(userConfigDir);
  if (existing.error != null) {
    final code = existing.error!.rule == 'preference.io' ? 3 : 1;
    return _prefError(code: code, json: json, diagnostic: existing.error!);
  }

  final filePath = existing.path!;
  final String operation;
  if (clear) {
    operation = existing.person == null ? 'unchanged' : 'remove';
  } else if (existing.person == null) {
    operation = 'create';
  } else if (existing.person == person) {
    operation = 'unchanged';
  } else {
    operation = 'update';
  }

  if (!dryRun && operation != 'unchanged') {
    if (clear) {
      final type = FileSystemEntity.typeSync(filePath, followLinks: false);
      if (type == FileSystemEntityType.link) {
        return _prefError(
          code: 1,
          json: json,
          diagnostic: Diagnostic(
            location: filePath,
            rule: 'preference.invalid',
            reason:
                'Preference file "$filePath" must not be a symbolic link or junction.',
            repair: 'Remove the symbolic link at "$filePath".',
          ),
        );
      }
      if (type == FileSystemEntityType.file) {
        File(filePath).deleteSync();
      }
    } else {
      final dirPath = _joinPath(userConfigDir, 'dandori');
      final dir = Directory(dirPath);
      final dirType = FileSystemEntity.typeSync(dirPath, followLinks: false);
      if (dirType == FileSystemEntityType.notFound) {
        dir.createSync(recursive: true);
      } else if (dirType != FileSystemEntityType.directory) {
        return _prefError(
          code: 1,
          json: json,
          diagnostic: Diagnostic(
            location: dirPath,
            rule: 'preference.invalid',
            reason: 'Preference directory "$dirPath" is not a real directory.',
            repair: 'Remove or fix "$dirPath" and retry.',
          ),
        );
      }

      final payload =
          '${jsonEncode({'version': personPreferenceVersion, 'person': person})}\n';
      final bytes = utf8.encode(payload);
      if (bytes.length > personPreferenceMaxBytes) {
        return _prefError(
          code: 1,
          json: json,
          diagnostic: Diagnostic(
            location: filePath,
            rule: 'preference.invalid',
            reason:
                'Encoded preference exceeds $personPreferenceMaxBytes bytes.',
            repair: 'Use a shorter person name.',
          ),
        );
      }
      _writeFileAtomically(filePath, bytes);
    }
  }

  final payloadData = <String, Object?>{
    'scope': 'account',
    'path': filePath,
    'dryRun': dryRun,
    'operation': operation,
    'previousPerson': existing.person,
    'person': clear ? null : person,
  };

  if (json) {
    return (
      code: 0,
      out:
          '${jsonEncode({'ok': true, 'data': payloadData, 'errors': const <Object?>[]})}\n',
      err: '',
    );
  }

  final buffer = StringBuffer();
  if (dryRun) {
    buffer.writeln('Preview (dry run; no files changed):');
  }
  buffer
    ..writeln('Scope: account-wide (applies across projects)')
    ..writeln('Path: $filePath')
    ..writeln('Operation: $operation');
  if (clear) {
    buffer.writeln(
      existing.person == null
          ? 'Default person: none (already absent)'
          : 'Default person: ${existing.person} -> cleared',
    );
  } else {
    buffer.writeln('Default person: $person');
  }
  return (code: 0, out: buffer.toString(), err: '');
}

void _writeFileAtomically(String targetPath, List<int> bytes) {
  final targetFile = File(targetPath);
  final parentDir = targetFile.parent;
  final random = Random.secure();
  final nonce = List.generate(
    8,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  final tempFile = File(_joinPath(parentDir.path, '.dandori-person-$nonce.tmp'));

  RandomAccessFile? handle;
  try {
    handle = tempFile.openSync(mode: FileMode.writeOnly);
    handle.writeFromSync(bytes);
    handle.flushSync();
    handle.closeSync();
    handle = null;
    tempFile.renameSync(targetPath);
  } on FileSystemException {
    if (handle != null) {
      try {
        handle.closeSync();
      } on FileSystemException {
        // Best-effort close.
      }
    }
    try {
      if (tempFile.existsSync()) {
        tempFile.deleteSync();
      }
    } on FileSystemException {
      // Best-effort cleanup.
    }
    rethrow;
  }
}

Result _prefError({
  required int code,
  required bool json,
  required Diagnostic diagnostic,
}) {
  if (json) {
    return (
      code: code,
      out:
          '${jsonEncode({
            'ok': false,
            'data': null,
            'errors': [diagnostic.toJson()],
          })}\n',
      err: '',
    );
  }
  return (code: code, out: '', err: '${diagnostic.toPlainLine()}\n');
}

String _joinPath(String a, String b) {
  final sep = Platform.pathSeparator;
  if (a.endsWith('/') || a.endsWith(r'\')) {
    return '$a$b';
  }
  return '$a$sep$b';
}
