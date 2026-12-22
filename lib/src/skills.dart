import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'default_workflow_bundle.dart';
import 'workflow.dart';

final RegExp exactSemverPattern = RegExp(r'^\d+\.\d+\.\d+$');
final RegExp _safePathSegmentPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');
const Set<String> _windowsReservedDeviceNames = {
  'con',
  'prn',
  'aux',
  'nul',
  'com1',
  'com2',
  'com3',
  'com4',
  'com5',
  'com6',
  'com7',
  'com8',
  'com9',
  'lpt1',
  'lpt2',
  'lpt3',
  'lpt4',
  'lpt5',
  'lpt6',
  'lpt7',
  'lpt8',
  'lpt9',
};

const Map<String, String> setupAgentTargetRoots = {
  'claude': '.claude/skills',
  'omp': '.claude/skills',
  'codex': '.agents/skills',
  'agy': '.agents/skills',
};

String get setupAgentTargetList => setupAgentTargetRoots.keys.join(', ');
String get setupAgentTargetPipe => setupAgentTargetRoots.keys.join('|');
String get setupInstallHint =>
    'Run "dandori setup --agent <$setupAgentTargetPipe>" to install workflow skills.';

/// Normalizes a logical resource path to forward slashes without leading `./`.
String normalizeResourcePath(String path) {
  var normalized = path.replaceAll('\\', '/');
  while (normalized.startsWith('./')) {
    normalized = normalized.substring(2);
  }
  return normalized;
}

/// Validates that [directory] is a safe relative POSIX path with no traversal,
/// absolute prefix, drive letter, backslashes, or unsafe characters.
void validateSkillDirectory(String directory, String skillId) {
  if (directory.isEmpty) {
    throw FormatException('Skill "$skillId" directory must be nonblank.');
  }
  if (directory.contains('\\') ||
      directory.startsWith('/') ||
      directory.endsWith('/') ||
      directory.contains(':')) {
    throw FormatException(
      'Skill "$skillId" directory "$directory" must be a safe relative path.',
    );
  }
  final segments = directory.split('/');
  for (final seg in segments) {
    if (seg.isEmpty ||
        seg == '.' ||
        seg == '..' ||
        !_safePathSegmentPattern.hasMatch(seg)) {
      throw FormatException(
        'Skill "$skillId" directory "$directory" contains unsafe segment "$seg".',
      );
    }
  }
}

/// Validates that [name] is a safe single-segment ASCII companion file name
/// directly beside `SKILL.md` (not an alias of `SKILL.md`, no traversal, no
/// trailing dot, and no Windows reserved device name).
void validateSkillCompanionName(String name, String skillId) {
  if (name.isEmpty) {
    throw FormatException('Skill "$skillId" companion name must be nonblank.');
  }
  if (name.contains('/') ||
      name.contains('\\') ||
      name.contains(':') ||
      name == '.' ||
      name == '..' ||
      !_safePathSegmentPattern.hasMatch(name) ||
      name.endsWith('.')) {
    throw FormatException(
      'Skill "$skillId" companion name "$name" must be a safe single-segment file name.',
    );
  }
  if (name.toLowerCase() == 'skill.md') {
    throw FormatException(
      'Skill "$skillId" companion name "$name" must not alias SKILL.md.',
    );
  }
  final dot = name.indexOf('.');
  final stem = (dot == -1 ? name : name.substring(0, dot)).toLowerCase();
  if (_windowsReservedDeviceNames.contains(stem)) {
    throw FormatException(
      'Skill "$skillId" companion name "$name" uses a reserved Windows device name.',
    );
  }
}

/// Resolves `SKILL.md` path for [directory] relative to [sourceLayer].
String resolveSkillResourcePath(String sourceLayer, String directory) {
  final layer = normalizeResourcePath(sourceLayer);
  final slash = layer.lastIndexOf('/');
  final baseDir = slash >= 0 ? layer.substring(0, slash + 1) : '';
  return '$baseDir$directory/SKILL.md';
}

/// Resolves a companion file path for [directory]/[fileName] relative to
/// [sourceLayer].
String resolveSkillCompanionResourcePath(
  String sourceLayer,
  String directory,
  String fileName,
) {
  final layer = normalizeResourcePath(sourceLayer);
  final slash = layer.lastIndexOf('/');
  final baseDir = slash >= 0 ? layer.substring(0, slash + 1) : '';
  return '$baseDir$directory/$fileName';
}

String _decodeAndNormalizeSkillText(
  List<int> rawBytes, {
  required String layer,
  required String skillId,
  required String resourcePath,
  required bool isCompanion,
}) {
  final kind = isCompanion ? 'companion file' : 'resource';
  final String decoded;
  try {
    decoded = utf8.decode(rawBytes, allowMalformed: false);
  } on FormatException {
    throw FormatException(
      '$layer: Skill "$skillId" $kind "$resourcePath" is not valid UTF-8.',
    );
  }
  if (decoded.contains('\x00')) {
    throw FormatException(
      '$layer: Skill "$skillId" $kind "$resourcePath" contains a NUL byte.',
    );
  }
  final normalized = decoded.replaceAll('\r\n', '\n');
  if (normalized.contains('\r')) {
    throw FormatException(
      '$layer: Skill "$skillId" $kind "$resourcePath" contains a carriage return not followed by LF.',
    );
  }
  return normalized;
}

/// Validates raw UTF-8 bytes of a `SKILL.md` file against [skill]'s SHA-256
/// pin and `name` front matter, returning the LF-normalized text.
String validateSkillBytes(SkillSpec skill, List<int> rawBytes) {
  final layer = skill.sourceLayer ?? 'workflow.yaml';
  final normalized = _decodeAndNormalizeSkillText(
    rawBytes,
    layer: layer,
    skillId: skill.id,
    resourcePath: skill.resourcePath ?? '${skill.directory}/SKILL.md',
    isCompanion: false,
  );
  final actualDigest = sha256.convert(utf8.encode(normalized)).toString();
  if (actualDigest != skill.sha256) {
    throw FormatException(
      '$layer: Skill "${skill.id}" SHA-256 mismatch for "${skill.resourcePath}": '
      'expected ${skill.sha256}, got $actualDigest.',
    );
  }
  _validateSkillFrontMatter(skill, normalized, layer);
  return normalized;
}

void _validateSkillFrontMatter(
  SkillSpec skill,
  String normalized,
  String layer,
) {
  final lines = normalized.split('\n');
  if (lines.isEmpty || lines.first != '---') {
    throw FormatException(
      '$layer: Skill "${skill.id}" SKILL.md must start with "---" front matter.',
    );
  }
  var closing = -1;
  for (var i = 1; i < lines.length; i++) {
    if (lines[i] == '---') {
      closing = i;
      break;
    }
  }
  if (closing < 0) {
    throw FormatException(
      '$layer: Skill "${skill.id}" SKILL.md front matter is missing closing "---".',
    );
  }
  String? foundName;
  for (var i = 1; i < closing; i++) {
    final line = lines[i].trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final colon = line.indexOf(':');
    if (colon <= 0) continue;
    final key = line.substring(0, colon).trim();
    if (key == 'name') {
      var val = line.substring(colon + 1).trim();
      if ((val.startsWith('"') && val.endsWith('"')) ||
          (val.startsWith("'") && val.endsWith("'"))) {
        if (val.length >= 2) {
          val = val.substring(1, val.length - 1);
        }
      }
      foundName = val;
    }
  }
  if (foundName != skill.id) {
    throw FormatException(
      '$layer: Skill "${skill.id}" SKILL.md front matter name "$foundName" does not match skill ID "${skill.id}".',
    );
  }
  final body = lines.sublist(closing + 1).join('\n').trim();
  if (body.isEmpty) {
    throw FormatException(
      '$layer: Skill "${skill.id}" SKILL.md must have a nonblank body.',
    );
  }
}

/// Resolves and validates every skill declared by [workflow] against either
/// [bundledDefaultSkills] (when declared by `default.yaml`) or [resources].
({Workflow workflow, List<String> referencedResourcePaths})
resolveWorkflowSkills(Workflow workflow, Map<String, List<int>> resources) {
  if (workflow.skills.isEmpty) {
    return (workflow: workflow, referencedResourcePaths: const []);
  }
  final resolved = <SkillSpec>[];
  final referenced = <String>[];
  final seenReferenced = <String>{};

  for (final skill in workflow.skills) {
    final path =
        skill.resourcePath ??
        resolveSkillResourcePath(
          skill.sourceLayer ?? 'default.yaml',
          skill.directory,
        );
    List<int>? bytes;
    var isBundled = false;
    if (skill.sourceLayer == 'default.yaml' &&
        bundledDefaultSkills.containsKey(path)) {
      bytes = bundledDefaultSkills[path]!;
      isBundled = true;
    } else {
      bytes = resources[path];
    }
    if (bytes == null) {
      final layer = skill.sourceLayer ?? 'workflow.yaml';
      throw FormatException(
        '$layer: Missing skill resource "$path" for skill "${skill.id}".',
      );
    }
    final normalized = validateSkillBytes(skill, bytes);
    final layer = skill.sourceLayer ?? 'workflow.yaml';
    final dirPrefix = path.substring(0, path.length - 'SKILL.md'.length);
    final sourceMap = isBundled ? bundledDefaultSkills : resources;
    final companionFiles = <String, String>{};
    final companionKeys =
        sourceMap.keys
            .where((k) => k.startsWith(dirPrefix) && k != path)
            .toList()
          ..sort();
    final installableSiblings = <String, String>{};
    for (final companionPath in companionKeys) {
      final relName = companionPath.substring(dirPrefix.length);
      if (relName.isEmpty ||
          relName.contains('/') ||
          relName.contains('\\') ||
          !_safePathSegmentPattern.hasMatch(relName)) {
        continue;
      }
      installableSiblings[relName] = companionPath;
    }

    final seenDeclaredLower = <String>{};
    final declaredNames = skill.companions.keys.toList()..sort();
    for (final name in declaredNames) {
      validateSkillCompanionName(name, skill.id);
      if (!seenDeclaredLower.add(name.toLowerCase())) {
        throw FormatException(
          '$layer: Skill "${skill.id}" declares duplicate or case-colliding companion "$name".',
        );
      }
      final expectedSha = skill.companions[name]!;
      final companionPath = '$dirPrefix$name';
      final rawCompanion = sourceMap[companionPath];
      if (rawCompanion == null) {
        throw FormatException(
          '$layer: Missing companion resource "$companionPath" for skill "${skill.id}".',
        );
      }
      final normalizedCompanion = _decodeAndNormalizeSkillText(
        rawCompanion,
        layer: layer,
        skillId: skill.id,
        resourcePath: companionPath,
        isCompanion: true,
      );
      final actualDigest = sha256
          .convert(utf8.encode(normalizedCompanion))
          .toString();
      if (actualDigest != expectedSha) {
        throw FormatException(
          '$layer: Skill "${skill.id}" companion "$name" ("$companionPath") SHA-256 mismatch: '
          'expected $expectedSha, got $actualDigest. '
          'Inspect the file, compute SHA-256 over LF-normalized UTF-8, update companions, and bump the skill version.',
        );
      }
      companionFiles[name] = normalizedCompanion;
      if (!isBundled && seenReferenced.add(companionPath)) {
        referenced.add(companionPath);
      }
    }

    for (final entry in installableSiblings.entries) {
      final relName = entry.key;
      final companionPath = entry.value;
      if (skill.companions.containsKey(relName)) continue;
      final normalizedCompanion = _decodeAndNormalizeSkillText(
        sourceMap[companionPath]!,
        layer: layer,
        skillId: skill.id,
        resourcePath: companionPath,
        isCompanion: true,
      );
      final actualDigest = sha256
          .convert(utf8.encode(normalizedCompanion))
          .toString();
      throw FormatException(
        '$layer: Skill "${skill.id}" has unpinned companion "$relName" ("$companionPath", sha256 $actualDigest). '
        'Inspect the file, compute SHA-256 over LF-normalized UTF-8, add it to companions, and bump the skill version.',
      );
    }

    resolved.add(skill.withInstructions(normalized, files: companionFiles));
    if (!isBundled && seenReferenced.add(path)) {
      referenced.add(path);
    }
  }

  final updated = Workflow(
    id: workflow.id,
    formatVersion: workflow.formatVersion,
    summaryMaxScalarLength: workflow.summaryMaxScalarLength,
    summaryFieldName: workflow.summaryFieldName,
    fieldOrder: workflow.fieldOrder,
    cliChannel: workflow.cliChannel,
    bootstrapChannel: workflow.bootstrapChannel,
    terminalApprovalProvider: workflow.terminalApprovalProvider,
    createAction: workflow.createAction,
    editAction: workflow.editAction,
    editSectionField: workflow.editSectionField,
    importAction: workflow.importAction,
    lockExtraFields: workflow.lockExtraFields,
    titleLockKey: workflow.titleLockKey,
    identityLockKey: workflow.identityLockKey,
    identityLockFields: workflow.identityLockFields,
    evidenceFields: workflow.evidenceFields,
    kinds: workflow.kinds,
    readCommands: workflow.readCommands,
    readCommandOptions: workflow.readCommandOptions,
    readCommandActorRoles: workflow.readCommandActorRoles,
    roles: workflow.roles,
    gates: workflow.gates,
    loops: workflow.loops,
    steps: workflow.steps,
    reviewCycles: workflow.reviewCycles,
    providers: workflow.providers,
    skills: List<SkillSpec>.unmodifiable(resolved),
    reviewers: workflow.reviewers,
    raiseRules: workflow.raiseRules,
    levels: workflow.levels,
    triageTriggers: workflow.triageTriggers,
    designProfiles: workflow.designProfiles,
    ratingScales: workflow.ratingScales,
    policySources: workflow.policySources,
    extensions: workflow.extensions,
    scopedExtensions: workflow.scopedExtensions,
    fromYaml: workflow.fromYaml,
  );
  return (
    workflow: updated,
    referencedResourcePaths: List<String>.unmodifiable(referenced),
  );
}
