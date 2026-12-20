import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'configuration.dart';
import 'integrity.dart';
import 'skills.dart';
import 'types.dart';
import 'workflow.dart';
import 'workflow_loader.dart';
import 'yaml_subset.dart' as yaml_subset;

const String _receiptFileName = '.dandori-skills-receipt.json';
const String _stageDirName = '.dandori-skills-stage';
const String _journalFileName = '.dandori-skills-setup-journal.json';

typedef DiskSkillResourceLocation = ({
  String baseDir,
  List<String> segments,
  String label,
});

typedef DiskSkillDiscovery = ({
  List<WorkflowSource> resources,
  Map<String, DiskSkillResourceLocation> locations,
});

typedef BoundDiskSkillResource = ({
  String resourcePath,
  DiskSkillResourceLocation location,
});

/// Binds compiler-ordered [referencedResourcePaths] to their discovered disk
/// [locations] once at load time. Throws [StateError] naming the unmatched
/// path if discovery and compilation disagree.
List<BoundDiskSkillResource> bindDiskSkillResources(
  List<String> referencedResourcePaths,
  Map<String, DiskSkillResourceLocation> locations,
) {
  final bound = <BoundDiskSkillResource>[];
  for (final resPath in referencedResourcePaths) {
    final location = locations[normalizeResourcePath(resPath)];
    if (location == null) {
      throw StateError(
        'Internal workflow resource mismatch: compiler referenced "$resPath", '
        'which has no discovered disk location.',
      );
    }
    bound.add((resourcePath: resPath, location: location));
  }
  return List<BoundDiskSkillResource>.unmodifiable(bound);
}

/// Collects non-bundled skill `SKILL.md` and companion resources from disk
/// relative to their declaring YAML layer, rejecting symbolic links and
/// junctions.
Future<DiskSkillDiscovery> collectDiskSkillResources(
  EffectiveWorkflow effective,
) async {
  final skillsNode = effective.document['skills'];
  if (skillsNode is! yaml_subset.YamlListNode) {
    return (
      resources: const <WorkflowSource>[],
      locations: const <String, DiskSkillResourceLocation>{},
    );
  }

  final resources = <WorkflowSource>[];
  final locations = <String, DiskSkillResourceLocation>{};
  final seenResourcePaths = <String>{};

  for (final item in skillsNode.items) {
    if (item is! yaml_subset.YamlMapNode) continue;
    final idNode = item['id'];
    final dirNode = item['directory'];
    if (idNode is! yaml_subset.YamlScalarNode || idNode.value is! String) {
      continue;
    }
    if (dirNode is! yaml_subset.YamlScalarNode || dirNode.value is! String) {
      continue;
    }
    final id = idNode.value as String;
    final directory = dirNode.value as String;
    final sourceLayer = dirNode.sourceName;
    if (sourceLayer == 'default.yaml') continue;

    validateSkillDirectory(directory, id);
    final baseDir = effective.layerBaseDirs[normalizeResourcePath(sourceLayer)];
    if (baseDir == null) continue;

    final resourcePath = normalizeResourcePath(
      resolveSkillResourcePath(sourceLayer, directory),
    );
    if (seenResourcePaths.add(resourcePath)) {
      final location = (
        baseDir: baseDir,
        segments: List<String>.unmodifiable([
          ...directory.split('/'),
          'SKILL.md',
        ]),
        label: 'Skill "$id" source',
      );
      final filePath = _resolveSafeDiskPath(
        location.baseDir,
        location.segments,
        label: location.label,
      );
      final fileType = FileSystemEntity.typeSync(filePath, followLinks: false);
      if (fileType == FileSystemEntityType.notFound) {
        throw FormatException(
          'Missing skill file "$filePath" for skill "$id".',
        );
      }
      if (fileType != FileSystemEntityType.file) {
        throw FormatException(
          'Skill "$id" source "$filePath" is not a regular file.',
        );
      }
      final bytes = await File(filePath).readAsBytes();
      resources.add((name: resourcePath, bytes: bytes));
      locations[resourcePath] = location;
    }

    final companionsNode = item['companions'];
    if (companionsNode is yaml_subset.YamlListNode) {
      final seenCompLower = <String>{};
      for (final compItem in companionsNode.items) {
        if (compItem is! yaml_subset.YamlMapNode) continue;
        final nameNode = compItem['name'];
        if (nameNode is! yaml_subset.YamlScalarNode ||
            nameNode.value is! String) {
          continue;
        }
        final compName = nameNode.value as String;
        validateSkillCompanionName(compName, id);
        if (!seenCompLower.add(compName.toLowerCase())) {
          throw FormatException(
            'Skill "$id" declares duplicate or case-colliding companion "$compName".',
          );
        }
        final compResourcePath = normalizeResourcePath(
          resolveSkillCompanionResourcePath(sourceLayer, directory, compName),
        );
        if (!seenResourcePaths.add(compResourcePath)) continue;
        final location = (
          baseDir: baseDir,
          segments: List<String>.unmodifiable([
            ...directory.split('/'),
            compName,
          ]),
          label: 'Skill "$id" companion "$compName" source',
        );
        final compFilePath = _resolveSafeDiskPath(
          location.baseDir,
          location.segments,
          label: location.label,
        );
        final compType = FileSystemEntity.typeSync(
          compFilePath,
          followLinks: false,
        );
        if (compType == FileSystemEntityType.notFound) {
          throw FormatException(
            'Missing companion file "$compFilePath" for skill "$id".',
          );
        }
        if (compType != FileSystemEntityType.file) {
          throw FormatException(
            'Skill "$id" companion "$compName" source "$compFilePath" is not a regular file.',
          );
        }
        final compBytes = await File(compFilePath).readAsBytes();
        resources.add((name: compResourcePath, bytes: compBytes));
        locations[compResourcePath] = location;
      }
    }
  }

  return (
    resources: List<WorkflowSource>.unmodifiable(resources),
    locations: Map<String, DiskSkillResourceLocation>.unmodifiable(locations),
  );
}

/// Re-reads a previously discovered disk skill or companion file with the same
/// path safety checks, returning fresh bytes under [resourcePath].
Future<WorkflowSource> rereadDiskSkillResource(
  String resourcePath,
  DiskSkillResourceLocation location,
) async {
  final filePath = _resolveSafeDiskPath(
    location.baseDir,
    location.segments,
    label: location.label,
  );
  final fileType = FileSystemEntity.typeSync(filePath, followLinks: false);
  if (fileType == FileSystemEntityType.notFound) {
    throw FormatException('Missing resource "$filePath" for "$resourcePath".');
  }
  if (fileType != FileSystemEntityType.file) {
    throw FormatException(
      '${location.label} "$filePath" is not a regular file.',
    );
  }
  final bytes = await File(filePath).readAsBytes();
  return (name: resourcePath, bytes: bytes);
}

/// Composes the effective workflow once, discovers its disk skill resources,
/// and compiles the configured workflow runner.
Future<ConfiguredWorkflowRunner> loadDiskWorkflow({
  WorkflowSource? project,
  String? projectDiskPath,
  List<({WorkflowSource source, String fullPath})> patches = const [],
  ComparisonSource? comparison,
  Map<String, String> plugins = const {},
  String? projectRoot,
  WorkflowComposer compose = composeEffectiveWorkflow,
  Future<List<WorkflowSource>> Function(
    List<BoundDiskSkillResource> boundResources,
  )?
  rereadSources,
}) async {
  final effective = compose(
    project: project,
    projectDiskPath: projectDiskPath,
    patches: [for (final p in patches) p.source],
    patchDiskPaths: [for (final p in patches) p.fullPath],
  );
  final discovery = await collectDiskSkillResources(effective);
  return loadComposedWorkflow(
    effective,
    comparison: comparison,
    resources: discovery.resources,
    plugins: plugins,
    projectRoot: projectRoot,
    buildRereadSources: rereadSources == null
        ? null
        : (referencedPaths) {
            final bound = bindDiskSkillResources(
              referencedPaths,
              discovery.locations,
            );
            return () => rereadSources(bound);
          },
  );
}

final String setupHelpText =
    'Usage:\n'
    '  dandori setup --agent <$setupAgentTargetPipe> [--agent ...] [--dry-run] [--json] [--root <dir>] [--patch <file>]\n'
    '  dandori setup --default-person <NAME> [--dry-run] [--json]\n'
    '  dandori setup --clear-person [--dry-run] [--json]\n';

/// Executes `dandori setup` for explicit agent targets without requiring a store
/// or launching any external plugin providers.
Future<Result> runSetupCommand({
  required List<String> arguments,
  required String projectRoot,
  WorkflowSource? projectSource,
  String? projectDiskPath,
  List<({WorkflowSource source, String fullPath})> patches = const [],
  WorkflowComposer compose = composeEffectiveWorkflow,
}) async {
  final jsonRequested = arguments.contains('--json');
  final dryRun = arguments.contains('--dry-run');

  if (arguments.contains('--help') || arguments.contains('-h')) {
    return (code: 0, out: setupHelpText, err: '');
  }

  final agents = <String>[];
  final seenAgents = <String>{};
  var i = 1; // skip 'setup'
  while (i < arguments.length) {
    final token = arguments[i];
    if (token == '--json' || token == '--dry-run') {
      i++;
      continue;
    }
    if (token == '--agent') {
      if (i + 1 >= arguments.length) {
        return _setupError(
          code: 2,
          json: jsonRequested,
          diagnostic: Diagnostic(
            location: 'setup',
            field: 'agent',
            rule: 'cli.usage',
            reason: 'Option "--agent" requires a target name.',
            repair: 'Pass one or more of: $setupAgentTargetList.',
          ),
        );
      }
      final target = arguments[i + 1];
      if (!setupAgentTargetRoots.containsKey(target)) {
        return _setupError(
          code: 2,
          json: jsonRequested,
          diagnostic: Diagnostic(
            location: 'setup',
            field: 'agent',
            rule: 'cli.usage',
            reason: 'Unknown setup agent target "$target".',
            repair: 'Pass one or more of: $setupAgentTargetList.',
          ),
        );
      }
      if (!seenAgents.add(target)) {
        return _setupError(
          code: 2,
          json: jsonRequested,
          diagnostic: Diagnostic(
            location: 'setup',
            field: 'agent',
            rule: 'cli.usage',
            reason: 'Duplicate setup agent target "$target".',
            repair: 'Pass each "--agent" target at most once.',
          ),
        );
      }
      agents.add(target);
      i += 2;
      continue;
    }
    return _setupError(
      code: 2,
      json: jsonRequested,
      diagnostic: Diagnostic(
        location: 'setup',
        rule: 'cli.usage',
        reason: 'Unexpected argument "$token" for setup.',
        repair:
            'Run "dandori setup --agent <$setupAgentTargetPipe> [--dry-run] [--json]".',
      ),
    );
  }

  if (agents.isEmpty) {
    return _setupError(
      code: 2,
      json: jsonRequested,
      diagnostic: Diagnostic(
        location: 'setup',
        field: 'agent',
        rule: 'cli.usage',
        reason: 'Setup requires at least one "--agent" target.',
        repair: 'Pass "--agent" with one or more of: $setupAgentTargetList.',
      ),
    );
  }

  // Deduplicate destination roots in order of first appearance.
  final targetRoots = <String>[];
  for (final agent in agents) {
    final root = setupAgentTargetRoots[agent]!;
    if (!targetRoots.contains(root)) {
      targetRoots.add(root);
    }
  }

  // Load and validate workflow + patches + skill resources without launching plugins.
  final Workflow workflow;
  try {
    final effective = compose(
      project: projectSource,
      projectDiskPath: projectDiskPath,
      patches: [for (final p in patches) p.source],
      patchDiskPaths: [for (final p in patches) p.fullPath],
    );
    final discovery = await collectDiskSkillResources(effective);
    final resourceMap = <String, List<int>>{
      for (final r in discovery.resources)
        normalizeResourcePath(r.name): r.bytes,
    };
    workflow = compileWorkflowNodeForSetup(
      effective.document,
      resources: resourceMap,
      policySources: effective.policySources,
    ).workflow;
  } on FormatException catch (error) {
    return _setupError(
      code: 1,
      json: jsonRequested,
      diagnostic: Diagnostic(
        location: 'setup',
        rule: 'workflow.invalid',
        reason: error.message,
        repair: 'Fix the workflow configuration or skill pins and retry.',
      ),
    );
  }

  // Pre-flight check every target root, destination, and receipt before any write.
  final rootPlans = <String, _RootPlan>{};
  final journalPath = _journalPathFor(projectRoot);
  final previousPendingRoots = _readJournalPendingRoots(journalPath);

  try {
    for (final relRoot in targetRoots) {
      rootPlans[relRoot] = _inspectRoot(
        projectRoot: projectRoot,
        relRoot: relRoot,
        workflow: workflow,
        journaledPins: previousPendingRoots[relRoot],
      );
    }
  } on FormatException catch (error) {
    return _setupError(
      code: 1,
      json: jsonRequested,
      diagnostic: Diagnostic(
        location: 'setup',
        rule: 'setup.refused',
        reason: error.message,
        repair: 'Resolve the local conflict or unsafe path and retry setup.',
      ),
    );
  }

  final skillsPayload = [
    for (final s in workflow.skills)
      {
        'id': s.id,
        'version': s.version,
        'directory': s.directory,
        'sha256': s.sha256,
        'source': s.resourcePath ?? '${s.directory}/SKILL.md',
      },
  ];
  final destinations = [
    for (final relRoot in targetRoots)
      for (final s in workflow.skills) ...[
        '$relRoot/${s.id}/SKILL.md',
        for (final name in s.files.keys) '$relRoot/${s.id}/$name',
      ],
  ];
  const trustNotice =
      'Inspect project-supplied workflow skills before trusting or running them.';

  if (dryRun) {
    final data = <String, Object?>{
      'workflow': workflow.id ?? 'default',
      'dryRun': true,
      'agents': agents,
      'roots': targetRoots,
      'skills': skillsPayload,
      'destinations': destinations,
      'writes': 0,
      'updatedRoots': const <String>[],
      'recoveredRoots': const <String>[],
      'notice': trustNotice,
    };
    return (
      code: 0,
      out: jsonRequested
          ? '${jsonEncode({'ok': true, 'data': data, 'errors': const <Object>[]})}\n'
          : _renderSetupPlain(data),
      err: '',
    );
  }

  final rootsToPublish = [
    for (final relRoot in targetRoots)
      if (rootPlans[relRoot]!.needsWrite) relRoot,
  ];

  if (rootsToPublish.isEmpty && previousPendingRoots.isEmpty) {
    final data = <String, Object?>{
      'workflow': workflow.id ?? 'default',
      'dryRun': false,
      'agents': agents,
      'roots': targetRoots,
      'skills': skillsPayload,
      'destinations': destinations,
      'writes': 0,
      'updatedRoots': const <String>[],
      'recoveredRoots': const <String>[],
      'notice': trustNotice,
    };
    return (
      code: 0,
      out: jsonRequested
          ? '${jsonEncode({'ok': true, 'data': data, 'errors': const <Object>[]})}\n'
          : _renderSetupPlain(data),
      err: '',
    );
  }

  // Persist journal before multi-root publication so interruption can recover
  // even after partial file renames inside a root. Preserve both previous and
  // newly planned pins per skill ID until each journaled root completes.
  final remainingPending = <String, Map<String, Set<String>>>{
    for (final entry in previousPendingRoots.entries)
      entry.key: {
        for (final p in entry.value.entries) p.key: Set<String>.from(p.value),
      },
  };
  for (final relRoot in rootsToPublish) {
    final rootPins = remainingPending.putIfAbsent(
      relRoot,
      () => <String, Set<String>>{},
    );
    for (final s in workflow.skills) {
      rootPins.putIfAbsent(s.id, () => <String>{}).add(s.sha256);
    }
  }
  _writeJournal(journalPath, remainingPending);

  final completedRoots = <String>[];
  final updatedRoots = <String>[];
  final recoveredRoots = <String>[];
  var totalWrites = 0;

  try {
    for (final relRoot in rootsToPublish) {
      final plan = rootPlans[relRoot]!;
      final writesForRoot = _publishRoot(
        projectRoot: projectRoot,
        relRoot: relRoot,
        workflow: workflow,
        plan: plan,
      );
      totalWrites += writesForRoot;
      completedRoots.add(relRoot);
      updatedRoots.add(relRoot);
      if (plan.wasPendingInJournal) {
        recoveredRoots.add(relRoot);
      }
      remainingPending.remove(relRoot);
      if (remainingPending.isEmpty) {
        _deleteFileIfExists(journalPath);
      } else {
        _writeJournal(journalPath, remainingPending);
      }
    }
    if (remainingPending.isEmpty) {
      _deleteFileIfExists(journalPath);
    }
  } on FileSystemException catch (error) {
    final diag = Diagnostic(
      location: error.path ?? 'setup',
      rule: 'setup.io',
      reason: error.message,
      repair:
          'Resolve the filesystem fault and re-run dandori setup to recover.',
    );
    if (jsonRequested) {
      return (
        code: 3,
        out:
            '${jsonEncode({
              'ok': false,
              'data': null,
              'completedRoots': completedRoots,
              'errors': [diag.toJson()],
            })}\n',
        err: '',
      );
    }
    return (
      code: 3,
      out: '',
      err:
          'Setup interrupted after completing ${completedRoots.join(', ')}: ${error.message}\n',
    );
  }

  final data = <String, Object?>{
    'workflow': workflow.id ?? 'default',
    'dryRun': false,
    'agents': agents,
    'roots': targetRoots,
    'skills': skillsPayload,
    'destinations': destinations,
    'writes': totalWrites,
    'updatedRoots': updatedRoots,
    'recoveredRoots': recoveredRoots,
    'notice': trustNotice,
  };
  return (
    code: 0,
    out: jsonRequested
        ? '${jsonEncode({'ok': true, 'data': data, 'errors': const <Object>[]})}\n'
        : _renderSetupPlain(data),
    err: '',
  );
}

class _ReceiptEntry {
  const _ReceiptEntry({
    required this.version,
    required this.sha256,
    required this.installedSha256,
    this.files = const {},
  });

  final String version;
  final String sha256;
  final String installedSha256;
  final Map<String, String> files;
}

class _RootPlan {
  const _RootPlan({
    required this.needsWrite,
    required this.wasPendingInJournal,
    required this.skillsToWrite,
    required this.obsoleteSkillIds,
    required this.previousReceipt,
  });

  final bool needsWrite;
  final bool wasPendingInJournal;
  final List<SkillSpec> skillsToWrite;
  final List<String> obsoleteSkillIds;
  final Map<String, _ReceiptEntry> previousReceipt;
}

_RootPlan _inspectRoot({
  required String projectRoot,
  required String relRoot,
  required Workflow workflow,
  required Map<String, Set<String>>? journaledPins,
}) {
  final wasPendingInJournal = journaledPins != null;
  final rootSegments = relRoot.split('/');
  final absRoot = _resolveSafeDiskPath(
    projectRoot,
    rootSegments,
    label: 'Installation root "$relRoot"',
    allowMissing: true,
  );
  final rootType = FileSystemEntity.typeSync(absRoot, followLinks: false);
  if (rootType != FileSystemEntityType.notFound &&
      rootType != FileSystemEntityType.directory) {
    throw FormatException(
      'Installation root "$absRoot" exists and is not a directory.',
    );
  }

  final receiptPath = _joinPath(absRoot, _receiptFileName);
  final receipt = _readReceipt(receiptPath);
  final desiredIds = {for (final s in workflow.skills) s.id};

  final skillsToWrite = <SkillSpec>[];
  for (final skill in workflow.skills) {
    final skillDirPath = _resolveSafeDiskPath(
      absRoot,
      [skill.id],
      label: 'Skill destination "$relRoot/${skill.id}"',
      allowMissing: true,
    );
    final skillFilePath = _resolveSafeDiskPath(
      absRoot,
      [skill.id, 'SKILL.md'],
      label: 'Skill file "$relRoot/${skill.id}/SKILL.md"',
      allowMissing: true,
    );
    final dirType = FileSystemEntity.typeSync(skillDirPath, followLinks: false);
    final fileType = FileSystemEntity.typeSync(
      skillFilePath,
      followLinks: false,
    );
    final managed = receipt[skill.id];
    final journaledPinSet = journaledPins?[skill.id];
    final hasJournaledPins =
        journaledPinSet != null && journaledPinSet.isNotEmpty;
    final desiredCompanionDigests = <String, String>{
      for (final e in skill.files.entries)
        e.key: sha256.convert(utf8.encode(e.value)).toString(),
    };

    if (managed == null) {
      if (dirType != FileSystemEntityType.notFound) {
        if (hasJournaledPins &&
            dirType == FileSystemEntityType.directory &&
            fileType == FileSystemEntityType.notFound &&
            Directory(skillDirPath).listSync().isEmpty) {
          skillsToWrite.add(skill);
          continue;
        }
        if (hasJournaledPins && fileType == FileSystemEntityType.file) {
          final currentDigest = _digestFileLf(skillFilePath);
          if (journaledPinSet.contains(currentDigest)) {
            var needsWrite = currentDigest != skill.sha256;
            for (final entry in desiredCompanionDigests.entries) {
              final companionPath = _resolveSafeDiskPath(
                absRoot,
                [skill.id, entry.key],
                label: 'Skill companion "$relRoot/${skill.id}/${entry.key}"',
                allowMissing: true,
              );
              final cType = FileSystemEntity.typeSync(
                companionPath,
                followLinks: false,
              );
              if (cType == FileSystemEntityType.notFound) {
                needsWrite = true;
              } else if (cType != FileSystemEntityType.file) {
                throw FormatException(
                  'Managed skill file "$companionPath" is not a regular file.',
                );
              } else if (_digestFileLf(companionPath) != entry.value) {
                needsWrite = true;
              }
            }
            if (needsWrite) {
              skillsToWrite.add(skill);
            }
            continue;
          }
        }
        throw FormatException(
          'Refusing to overwrite unrelated directory "$skillDirPath" not managed by dandori setup.',
        );
      }
      skillsToWrite.add(skill);
      continue;
    }

    if (skill.version == managed.version &&
        (skill.sha256 != managed.sha256 ||
            !_companionMapsEqual(desiredCompanionDigests, managed.files))) {
      throw FormatException(
        'Skill "${skill.id}" bytes changed without a new version (still "${skill.version}"); '
        'bump the skill version to update.',
      );
    }

    var mainNeedsWrite = false;
    if (fileType == FileSystemEntityType.notFound) {
      // Repair missing managed file.
      mainNeedsWrite = true;
    } else if (fileType != FileSystemEntityType.file) {
      throw FormatException(
        'Managed skill path "$skillFilePath" is not a regular file.',
      );
    } else {
      final currentDigest = _digestFileLf(skillFilePath);
      if (currentDigest != managed.installedSha256) {
        if (hasJournaledPins && journaledPinSet.contains(currentDigest)) {
          if (currentDigest != skill.sha256) {
            mainNeedsWrite = true;
          }
        } else {
          throw FormatException(
            'Managed skill "$relRoot/${skill.id}/SKILL.md" has local edits; '
            'revert or remove it before running dandori setup.',
          );
        }
      }
    }

    var companionNeedsWrite = false;
    final allCompanionNames = <String>{
      ...managed.files.keys,
      ...desiredCompanionDigests.keys,
    }.toList()..sort();
    for (final name in allCompanionNames) {
      final companionPath = _resolveSafeDiskPath(
        absRoot,
        [skill.id, name],
        label: 'Skill companion "$relRoot/${skill.id}/$name"',
        allowMissing: true,
      );
      final cType = FileSystemEntity.typeSync(
        companionPath,
        followLinks: false,
      );
      final expectedOld = managed.files[name];
      final expectedNew = desiredCompanionDigests[name];
      if (expectedOld == null) {
        if (cType != FileSystemEntityType.notFound) {
          if (hasJournaledPins &&
              cType == FileSystemEntityType.file &&
              expectedNew != null &&
              _digestFileLf(companionPath) == expectedNew) {
            continue;
          }
          throw FormatException(
            'Refusing to overwrite unrelated file "$companionPath" not managed by dandori setup.',
          );
        }
        companionNeedsWrite = true;
      } else {
        if (cType == FileSystemEntityType.notFound) {
          if (expectedNew != null) companionNeedsWrite = true;
        } else if (cType != FileSystemEntityType.file) {
          throw FormatException(
            'Managed skill file "$companionPath" is not a regular file.',
          );
        } else {
          final currentCompanionDigest = _digestFileLf(companionPath);
          if (currentCompanionDigest == expectedOld) {
            if (expectedNew != expectedOld) {
              companionNeedsWrite = true;
            }
          } else if (hasJournaledPins &&
              expectedNew != null &&
              currentCompanionDigest == expectedNew) {
            // Companion already updated before interruption.
          } else {
            throw FormatException(
              'Managed skill file "$relRoot/${skill.id}/$name" has local edits; '
              'revert or remove it before running dandori setup.',
            );
          }
        }
      }
    }

    if (mainNeedsWrite ||
        skill.version != managed.version ||
        skill.sha256 != managed.sha256 ||
        companionNeedsWrite) {
      skillsToWrite.add(skill);
    }
  }

  final obsoleteIds = <String>[];
  for (final entry in receipt.entries) {
    final oldId = entry.key;
    if (desiredIds.contains(oldId)) continue;
    final skillFilePath = _resolveSafeDiskPath(
      absRoot,
      [oldId, 'SKILL.md'],
      label: 'Obsolete managed skill "$relRoot/$oldId/SKILL.md"',
      allowMissing: true,
    );
    final fileType = FileSystemEntity.typeSync(
      skillFilePath,
      followLinks: false,
    );
    if (fileType == FileSystemEntityType.file) {
      final currentDigest = _digestFileLf(skillFilePath);
      if (currentDigest != entry.value.installedSha256) {
        throw FormatException(
          'Obsolete managed skill "$relRoot/$oldId/SKILL.md" has local edits; '
          'revert or remove it before running dandori setup.',
        );
      }
    } else if (fileType != FileSystemEntityType.notFound) {
      throw FormatException(
        'Obsolete managed skill path "$skillFilePath" is not a regular file.',
      );
    }
    obsoleteIds.add(oldId);
  }

  final receiptExists =
      FileSystemEntity.typeSync(receiptPath, followLinks: false) ==
      FileSystemEntityType.file;
  final needsReceiptUpdate =
      (workflow.skills.isNotEmpty && !receiptExists) ||
      skillsToWrite.isNotEmpty ||
      obsoleteIds.isNotEmpty;

  return _RootPlan(
    needsWrite: wasPendingInJournal || needsReceiptUpdate,
    wasPendingInJournal: wasPendingInJournal,
    skillsToWrite: skillsToWrite,
    obsoleteSkillIds: obsoleteIds,
    previousReceipt: receipt,
  );
}

int _publishRoot({
  required String projectRoot,
  required String relRoot,
  required Workflow workflow,
  required _RootPlan plan,
}) {
  final absRoot = _joinSegments(projectRoot, relRoot.split('/'));
  var writes = 0;

  if (workflow.skills.isNotEmpty || plan.obsoleteSkillIds.isNotEmpty) {
    Directory(absRoot).createSync(recursive: true);
  }

  final stageRoot = _joinPath(absRoot, _stageDirName);
  if (plan.skillsToWrite.isNotEmpty) {
    final stageDir = Directory(stageRoot);
    if (stageDir.existsSync()) {
      stageDir.deleteSync(recursive: true);
    }
    stageDir.createSync(recursive: true);
    for (final skill in plan.skillsToWrite) {
      final stagedFile = File(_joinSegments(stageRoot, [skill.id, 'SKILL.md']));
      stagedFile.parent.createSync(recursive: true);
      stagedFile.writeAsBytesSync(
        utf8.encode(skill.instructions!),
        flush: true,
      );
      for (final entry in skill.files.entries) {
        final stagedCompanion = File(
          _joinSegments(stageRoot, [skill.id, entry.key]),
        );
        stagedCompanion.writeAsBytesSync(utf8.encode(entry.value), flush: true);
      }
    }
    for (final skill in plan.skillsToWrite) {
      final stagedPath = _joinSegments(stageRoot, [skill.id, 'SKILL.md']);
      final destDir = Directory(_joinPath(absRoot, skill.id));
      destDir.createSync(recursive: true);
      final destPath = _joinPath(destDir.path, 'SKILL.md');
      final destFile = File(destPath);
      if (destFile.existsSync()) {
        destFile.deleteSync();
      }
      File(stagedPath).renameSync(destPath);
      writes++;
      for (final entry in skill.files.entries) {
        final stagedCompanion = _joinSegments(stageRoot, [skill.id, entry.key]);
        final destCompanion = _joinPath(destDir.path, entry.key);
        final destCompanionFile = File(destCompanion);
        if (destCompanionFile.existsSync()) {
          destCompanionFile.deleteSync();
        }
        File(stagedCompanion).renameSync(destCompanion);
        writes++;
      }
      final prevFiles = plan.previousReceipt[skill.id]?.files ?? const {};
      for (final oldName in prevFiles.keys) {
        if (skill.files.containsKey(oldName)) continue;
        final obsoleteCompanion = File(_joinPath(destDir.path, oldName));
        if (obsoleteCompanion.existsSync()) {
          obsoleteCompanion.deleteSync();
          writes++;
        }
      }
    }
    if (stageDir.existsSync()) {
      stageDir.deleteSync(recursive: true);
    }
  }

  for (final oldId in plan.obsoleteSkillIds) {
    final oldDir = Directory(_joinPath(absRoot, oldId));
    final oldFile = File(_joinPath(oldDir.path, 'SKILL.md'));
    if (oldFile.existsSync()) {
      oldFile.deleteSync();
      writes++;
    }
    final oldCompanions = plan.previousReceipt[oldId]?.files ?? const {};
    for (final name in oldCompanions.keys) {
      final oldComp = File(_joinPath(oldDir.path, name));
      if (oldComp.existsSync()) {
        oldComp.deleteSync();
        writes++;
      }
    }
    if (oldDir.existsSync() && oldDir.listSync().isEmpty) {
      oldDir.deleteSync();
    }
  }

  final receiptPath = _joinPath(absRoot, _receiptFileName);
  final receiptData = <String, Object?>{
    'workflow': workflow.id ?? 'default',
    'skills': {
      for (final s in workflow.skills)
        s.id: {
          'version': s.version,
          'sha256': s.sha256,
          'installedSha256': s.sha256,
          if (s.files.isNotEmpty)
            'files': {
              for (final e in s.files.entries)
                e.key: sha256.convert(utf8.encode(e.value)).toString(),
            },
        },
    },
  };
  final receiptFile = File(receiptPath);
  if (workflow.skills.isEmpty) {
    if (receiptFile.existsSync()) {
      receiptFile.deleteSync();
      writes++;
    }
  } else {
    receiptFile.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(receiptData)}\n',
      flush: true,
    );
  }

  return writes;
}

Map<String, _ReceiptEntry> _readReceipt(String receiptPath) {
  final type = FileSystemEntity.typeSync(receiptPath, followLinks: false);
  if (type == FileSystemEntityType.notFound) return const {};
  if (type == FileSystemEntityType.link) {
    throw FormatException(
      'Setup receipt "$receiptPath" must not be a symbolic link.',
    );
  }
  if (type != FileSystemEntityType.file) {
    throw FormatException(
      'Setup receipt "$receiptPath" is not a regular file.',
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(File(receiptPath).readAsStringSync());
  } catch (e) {
    throw FormatException('Corrupt setup receipt "$receiptPath": $e');
  }
  if (decoded is! Map<String, Object?>) {
    throw FormatException(
      'Setup receipt "$receiptPath" must be a JSON object.',
    );
  }
  final rawSkills = decoded['skills'];
  if (rawSkills is! Map<String, Object?>) {
    throw FormatException(
      'Setup receipt "$receiptPath" must contain a "skills" object.',
    );
  }
  final result = <String, _ReceiptEntry>{};
  for (final entry in rawSkills.entries) {
    final val = entry.value;
    if (val is! Map<String, Object?> ||
        val['version'] is! String ||
        val['sha256'] is! String ||
        val['installedSha256'] is! String) {
      throw FormatException(
        'Setup receipt "$receiptPath" has invalid entry for "${entry.key}".',
      );
    }
    final rawFiles = val['files'];
    final files = <String, String>{};
    if (rawFiles != null) {
      if (rawFiles is! Map<String, Object?>) {
        throw FormatException(
          'Setup receipt "$receiptPath" has invalid "files" for "${entry.key}".',
        );
      }
      for (final fEntry in rawFiles.entries) {
        if (fEntry.value is! String) {
          throw FormatException(
            'Setup receipt "$receiptPath" has invalid digest for "${entry.key}/${fEntry.key}".',
          );
        }
        files[fEntry.key] = fEntry.value as String;
      }
    }
    result[entry.key] = _ReceiptEntry(
      version: val['version'] as String,
      sha256: val['sha256'] as String,
      installedSha256: val['installedSha256'] as String,
      files: files,
    );
  }
  return result;
}

String _journalPathFor(String projectRoot) {
  final dandoriDir = _joinPath(projectRoot, '.dandori');
  if (FileSystemEntity.typeSync(dandoriDir, followLinks: false) ==
      FileSystemEntityType.directory) {
    return _joinPath(dandoriDir, _journalFileName);
  }
  return _joinPath(projectRoot, _journalFileName);
}

Map<String, Map<String, Set<String>>> _readJournalPendingRoots(
  String journalPath,
) {
  final type = FileSystemEntity.typeSync(journalPath, followLinks: false);
  if (type != FileSystemEntityType.file) return const {};
  try {
    final decoded = jsonDecode(File(journalPath).readAsStringSync());
    if (decoded is Map<String, Object?>) {
      final raw = decoded['pendingRoots'];
      if (raw is Map<String, Object?>) {
        final result = <String, Map<String, Set<String>>>{};
        for (final entry in raw.entries) {
          final pins = <String, Set<String>>{};
          if (entry.value is Map<String, Object?>) {
            for (final p in (entry.value as Map<String, Object?>).entries) {
              if (p.value is String) {
                pins[p.key] = {p.value as String};
              } else if (p.value is List) {
                pins[p.key] = {
                  for (final v in (p.value as List).whereType<String>()) v,
                };
              }
            }
          }
          result[entry.key] = pins;
        }
        return result;
      }
      if (raw is List) {
        return {for (final r in raw.whereType<String>()) r: const {}};
      }
    }
  } catch (_) {}
  return const {};
}

void _writeJournal(
  String journalPath,
  Map<String, Map<String, Set<String>>> pendingRoots,
) {
  final serialized = <String, Map<String, List<String>>>{
    for (final entry in pendingRoots.entries)
      entry.key: {
        for (final p in entry.value.entries) p.key: p.value.toList()..sort(),
      },
  };
  final file = File(journalPath);
  file.writeAsStringSync(
    '${jsonEncode({'pendingRoots': serialized})}\n',
    flush: true,
  );
}

void _deleteFileIfExists(String path) {
  final file = File(path);
  if (file.existsSync()) {
    file.deleteSync();
  }
}

String _digestFileLf(String path) {
  final text = File(path).readAsStringSync().replaceAll('\r\n', '\n');
  return sha256.convert(utf8.encode(text)).toString();
}

bool _companionMapsEqual(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

String _resolveSafeDiskPath(
  String baseDir,
  List<String> segments, {
  required String label,
  bool allowMissing = false,
}) {
  var current = baseDir;
  for (final seg in segments) {
    current = _joinPath(current, seg);
    final type = FileSystemEntity.typeSync(current, followLinks: false);
    if (type == FileSystemEntityType.link) {
      throw FormatException(
        '$label path "$current" must not be a symbolic link or junction.',
      );
    }
    if (!allowMissing && type == FileSystemEntityType.notFound) {
      return current;
    }
  }
  return current;
}

String _joinPath(String a, String b) {
  final sep = Platform.pathSeparator;
  if (a.endsWith(sep) || a.endsWith('/')) return '$a$b';
  return '$a$sep$b';
}

String _joinSegments(String base, List<String> segments) {
  var current = base;
  for (final s in segments) {
    current = _joinPath(current, s);
  }
  return current;
}

String _renderSetupPlain(Map<String, Object?> data) {
  final buffer = StringBuffer();
  final dryRun = data['dryRun'] == true;
  buffer.writeln(dryRun ? 'Setup preview (dry run)' : 'Setup complete');
  buffer.writeln('Workflow: ${data['workflow']}');
  buffer.writeln('Roots: ${(data['roots'] as List).join(', ')}');
  buffer.writeln('Writes: ${data['writes']}');
  final skills = (data['skills'] as List).cast<Map<String, Object?>>();
  for (final s in skills) {
    buffer.writeln(
      '- ${s['id']}@${s['version']} (${s['source']}) sha256=${s['sha256']}',
    );
  }
  buffer.writeln('Notice: ${data['notice']}');
  return buffer.toString();
}

Result _setupError({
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
  return (code: code, out: '', err: '${diagnostic.reason}\n');
}
