import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'default_workflow_bundle.dart';
import 'workflow.dart';

final RegExp exactSemverPattern = RegExp(r'^\d+\.\d+\.\d+$');
final RegExp _safePathSegmentPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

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

/// Resolves `SKILL.md` path for [directory] relative to [sourceLayer].
String resolveSkillResourcePath(String sourceLayer, String directory) {
  final layer = normalizeResourcePath(sourceLayer);
  final slash = layer.lastIndexOf('/');
  final baseDir = slash >= 0 ? layer.substring(0, slash + 1) : '';
  return '$baseDir$directory/SKILL.md';
}

/// Validates raw UTF-8 bytes of a `SKILL.md` file against [skill]'s SHA-256
/// pin and `name` front matter, returning the LF-normalized text.
String validateSkillBytes(SkillSpec skill, List<int> rawBytes) {
  final layer = skill.sourceLayer ?? 'workflow.yaml';
  final String decoded;
  try {
    decoded = utf8.decode(rawBytes, allowMalformed: false);
  } on FormatException {
    throw FormatException(
      '$layer: Skill "${skill.id}" resource "${skill.resourcePath}" is not valid UTF-8.',
    );
  }
  if (decoded.contains('\x00')) {
    throw FormatException(
      '$layer: Skill "${skill.id}" resource "${skill.resourcePath}" contains a NUL byte.',
    );
  }
  final normalized = decoded.replaceAll('\r\n', '\n');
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
    final dirPrefix = path.substring(0, path.length - 'SKILL.md'.length);
    final sourceMap = isBundled ? bundledDefaultSkills : resources;
    final companionFiles = <String, String>{};
    final companionKeys =
        sourceMap.keys
            .where((k) => k.startsWith(dirPrefix) && k != path)
            .toList()
          ..sort();
    for (final companionPath in companionKeys) {
      final relName = companionPath.substring(dirPrefix.length);
      if (relName.isEmpty ||
          relName.contains('/') ||
          relName.contains('\\') ||
          !_safePathSegmentPattern.hasMatch(relName)) {
        continue;
      }
      final rawCompanion = sourceMap[companionPath]!;
      final String decoded;
      try {
        decoded = utf8.decode(rawCompanion, allowMalformed: false);
      } on FormatException {
        throw FormatException(
          '${skill.sourceLayer ?? 'workflow.yaml'}: Skill "${skill.id}" companion file "$companionPath" is not valid UTF-8.',
        );
      }
      if (decoded.contains('\x00')) {
        throw FormatException(
          '${skill.sourceLayer ?? 'workflow.yaml'}: Skill "${skill.id}" companion file "$companionPath" contains a NUL byte.',
        );
      }
      companionFiles[relName] = decoded.replaceAll('\r\n', '\n');
      if (!isBundled && seenReferenced.add(companionPath)) {
        referenced.add(companionPath);
      }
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
    gates: workflow.gates,
    loops: workflow.loops,
    steps: workflow.steps,
    providers: workflow.providers,
    skills: List<SkillSpec>.unmodifiable(resolved),
    reviewers: workflow.reviewers,
    raiseRules: workflow.raiseRules,
    levels: workflow.levels,
    triageTriggers: workflow.triageTriggers,
    designProfiles: workflow.designProfiles,
    ratingScales: workflow.ratingScales,
    policySources: workflow.policySources,
    fromYaml: workflow.fromYaml,
  );
  return (
    workflow: updated,
    referencedResourcePaths: List<String>.unmodifiable(referenced),
  );
}
