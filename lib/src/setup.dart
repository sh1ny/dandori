import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'configuration.dart';
import 'default_workflow_bundle.dart'
    show bundledDefaultSkills, bundledSchemaV1Bytes;
import 'integrity.dart';
import 'json_splice.dart';
import 'json_strict.dart';
import 'modules/default/shipped_modules.dart';
import 'skills.dart';
import 'types.dart';
import 'core/workflow.dart';
import 'workflow_loader.dart';
import 'yaml_subset.dart' as yaml_subset;

const String _receiptFileName = '.dandori-skills-receipt.json';
const String _stageDirName = '.dandori-skills-stage';
const String _journalFileName = '.dandori-skills-setup-journal.json';
const String _projectReceiptFileName = '.dandori-setup.json';
const String _projectLockFileName = '.dandori-setup.lock';
const String _agentsFileName = 'AGENTS.md';
const int _setupDocumentMaxBytes = 1024 * 1024;
const int _projectReceiptVersion = 1;

const String _agentsBlockBegin = '<!-- dandori:begin -->';
const String _agentsBlockEnd = '<!-- dandori:end -->';
const String _currentAgentsBlockLf =
    '$_agentsBlockBegin\n'
    '## Dandori\n'
    '\n'
    'Run `dandori prime` before planning, reviewing, or changing records in this project.\n'
    'Follow its rules and the step skill it names, and leave person-only decisions to the person at a terminal.\n'
    '$_agentsBlockEnd\n';

final String _currentAgentsBlockDigest = _sha256Lf(_currentAgentsBlockLf);

/// Catalog of normalized LF SHA-256 fingerprints for current and all previously
/// released managed `AGENTS.md` blocks, independent of the selected workflow.
final Set<String> _knownAgentsBlockDigests = <String>{
  _currentAgentsBlockDigest,
};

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

/// Composes an effective workflow for disk hosts (CLI, setup, CI) using the
/// shipped module catalog with no extra modules, matching [loadWorkflow].
EffectiveWorkflow composeDiskWorkflow({
  WorkflowSource? project,
  String? projectDiskPath,
  List<WorkflowSource> patches = const [],
  List<String> patchDiskPaths = const [],
}) => composeEffectiveWorkflow(
  project: project,
  projectDiskPath: projectDiskPath,
  patches: patches,
  patchDiskPaths: patchDiskPaths,
  modules: const [],
);

/// Composes the effective workflow once, discovers its disk skill resources,
/// and compiles the configured workflow runner.
Future<ConfiguredWorkflowRunner> loadDiskWorkflow({
  WorkflowSource? project,
  String? projectDiskPath,
  List<({WorkflowSource source, String fullPath})> patches = const [],
  ComparisonSource? comparison,
  Map<String, String> plugins = const {},
  String? projectRoot,
  WorkflowComposer compose = composeDiskWorkflow,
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
    '  dandori setup --agent <$setupAgentTargetPipe> [--agent ...] [--no-session-hook | --session-hook] [--dry-run] [--json] [--root <dir>] [--patch <file>]\n'
    '  dandori setup --uninstall [--dry-run] [--json] [--root <dir>]\n'
    '  dandori setup --default-person <NAME> [--dry-run] [--json]\n'
    '  dandori setup --clear-person [--dry-run] [--json]\n';

/// Executes `dandori setup` for explicit agent targets or project-wide
/// `--uninstall` without requiring a store or launching external plugins.
Future<Result> runSetupCommand({
  required List<String> arguments,
  required String projectRoot,
  WorkflowSource? projectSource,
  String? projectDiskPath,
  List<({WorkflowSource source, String fullPath})> patches = const [],
  WorkflowComposer compose = composeDiskWorkflow,
}) async {
  final jsonRequested = arguments.contains('--json');
  final dryRun = arguments.contains('--dry-run');

  if (arguments.contains('--help') || arguments.contains('-h')) {
    return (code: 0, out: setupHelpText, err: '');
  }

  final agents = <String>[];
  final seenAgents = <String>{};
  var uninstall = false;
  var seenJson = false;
  var seenDryRun = false;
  bool? sessionHookFlag;
  var i = 1; // skip 'setup'
  while (i < arguments.length) {
    final token = arguments[i];
    if (token == '--json') {
      if (seenJson) {
        return _setupError(
          code: 2,
          json: jsonRequested,
          diagnostic: const Diagnostic(
            location: 'setup',
            field: 'json',
            rule: 'cli.usage',
            reason: 'Option "--json" cannot be repeated.',
            repair: 'Pass "--json" at most once.',
          ),
        );
      }
      seenJson = true;
      i++;
      continue;
    }
    if (token == '--dry-run') {
      if (seenDryRun) {
        return _setupError(
          code: 2,
          json: jsonRequested,
          diagnostic: const Diagnostic(
            location: 'setup',
            field: 'dry-run',
            rule: 'cli.usage',
            reason: 'Option "--dry-run" cannot be repeated.',
            repair: 'Pass "--dry-run" at most once.',
          ),
        );
      }
      seenDryRun = true;
      i++;
      continue;
    }
    if (token == '--uninstall') {
      if (uninstall) {
        return _setupError(
          code: 2,
          json: jsonRequested,
          diagnostic: const Diagnostic(
            location: 'setup',
            field: 'uninstall',
            rule: 'cli.usage',
            reason: 'Option "--uninstall" cannot be repeated.',
            repair: 'Pass "--uninstall" at most once.',
          ),
        );
      }
      uninstall = true;
      i++;
      continue;
    }
    if (token == '--session-hook' || token == '--no-session-hook') {
      if (sessionHookFlag != null) {
        return _setupError(
          code: 2,
          json: jsonRequested,
          diagnostic: Diagnostic(
            location: 'setup',
            field: token.substring(2),
            rule: 'cli.usage',
            reason: 'Pass at most one of "--session-hook" or "--no-session-hook", at most once.',
            repair: 'Remove the duplicate or conflicting session hook option.',
          ),
        );
      }
      sessionHookFlag = token == '--session-hook';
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
            'Run "dandori setup --agent <$setupAgentTargetPipe> [--dry-run] [--json]" or "dandori setup --uninstall".',
      ),
    );
  }

  if (uninstall) {
    if (agents.isNotEmpty || sessionHookFlag != null) {
      return _setupError(
        code: 2,
        json: jsonRequested,
        diagnostic: const Diagnostic(
          location: 'setup',
          field: 'uninstall',
          rule: 'cli.usage',
          reason: 'Option "--uninstall" cannot be combined with "--agent", "--session-hook", or "--no-session-hook".',
          repair: 'Run "dandori setup --uninstall [--dry-run] [--json]".',
        ),
      );
    }
    return _runUninstallCommand(
      projectRoot: projectRoot,
      dryRun: dryRun,
      jsonRequested: jsonRequested,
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
        reason:
            'Setup requires at least one "--agent" target or "--uninstall".',
        repair: 'Pass "--agent" with one or more of: $setupAgentTargetList.',
      ),
    );
  }

  if (sessionHookFlag != null && !agents.contains('claude')) {
    return _setupError(
      code: 2,
      json: jsonRequested,
      diagnostic: Diagnostic(
        location: 'setup',
        field: sessionHookFlag ? 'session-hook' : 'no-session-hook',
        rule: 'cli.usage',
        reason:
            'Session hook options require an explicit "--agent claude" target.',
        repair: 'Include "--agent claude" when passing --session-hook or --no-session-hook.',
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
      bundledSkills: bundledDefaultSkills,
      schemaV1Bytes: bundledSchemaV1Bytes,
      policySources: effective.policySources,
      modules: shippedModuleCatalog,
      defaultSelection: v1DefaultModuleIds,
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

  Future<Result> executeInstall() async {
    // Pre-flight check every target root, AGENTS.md, project receipt, and
    // skill receipts before any write.
    final rootPlans = <String, _RootPlan>{};
    final journalPath = _journalPathFor(projectRoot);

    final hasClaude = agents.contains('claude');
    final _SetupJournal? existingJournal;
    final Map<String, Map<String, Set<String>>> previousPendingRoots;
    final _ProjectReceipt? existingProjectReceipt;
    final _AgentsBlockPlan agentsPlan;
    final ClaudeHookPlan hookPlan;
    final bool? desiredClaudeChoice;
    final String claudeChoiceSource;
    try {
      existingJournal = _readSetupJournal(journalPath);
      previousPendingRoots =
          existingJournal?.pendingRoots ??
          const <String, Map<String, Set<String>>>{};
      if (existingJournal != null && existingJournal.operation != null) {
        if (existingJournal.operation != 'install') {
          throw FormatException(
            'An interrupted "${existingJournal.operation}" setup journal exists at "$journalPath"; '
            're-run the interrupted operation to recover before running install.',
          );
        }
        if (existingJournal.targets != null &&
            !_stringListsEqual(existingJournal.targets!, targetRoots)) {
          throw FormatException(
            'An interrupted install journal at "$journalPath" targets '
            '${existingJournal.targets!.join(', ')}; re-run with the same targets to recover.',
          );
        }
      }

      final projectReceiptPath = _resolveSafeDiskPath(
        projectRoot,
        const [_projectReceiptFileName],
        label: 'Project setup receipt "$_projectReceiptFileName"',
        allowMissing: true,
      );
      existingProjectReceipt = _readProjectReceipt(projectReceiptPath);

      if (sessionHookFlag != null) {
        desiredClaudeChoice = sessionHookFlag;
        claudeChoiceSource = 'flag';
      } else if (existingProjectReceipt?.claudeSessionHook != null) {
        desiredClaudeChoice = existingProjectReceipt!.claudeSessionHook!;
        claudeChoiceSource = 'saved';
      } else if (hasClaude) {
        desiredClaudeChoice = true;
        claudeChoiceSource = 'default';
      } else {
        desiredClaudeChoice = null;
        claudeChoiceSource = 'default';
      }

      if (existingJournal != null &&
          existingJournal.claudeSessionHook != null &&
          existingJournal.claudeSessionHook != desiredClaudeChoice) {
        throw FormatException(
          'An interrupted install journal at "$journalPath" recorded a different '
          'Claude session hook preference (${existingJournal.claudeSessionHook}); '
          're-run the interrupted command to recover.',
        );
      }

      final agentsPath = _resolveSafeDiskPath(
        projectRoot,
        const [_agentsFileName],
        label: 'Project instructions "$_agentsFileName"',
        allowMissing: true,
      );
      final existingAgentsBytes = _readBoundedRegularFile(
        agentsPath,
        label: 'Project instructions "$_agentsFileName"',
      );
      var recoveredInstructionsCreatedFile = false;
      if (existingJournal != null &&
          (existingJournal.instructionsBeforeRaw != null ||
              existingJournal.instructionsAfterRaw != null ||
              existingJournal.instructionsCreatedFile != null)) {
        final currentRaw = existingAgentsBytes == null
            ? null
            : sha256.convert(existingAgentsBytes).toString();
        final matchesBefore =
            currentRaw == existingJournal.instructionsBeforeRaw;
        final matchesAfter =
            existingJournal.instructionsAfterRaw != null &&
            currentRaw == existingJournal.instructionsAfterRaw;
        if (!matchesBefore && !matchesAfter) {
          throw FormatException(
            'Project instructions "$_agentsFileName" changed to an unexpected state '
            'while recovering "$journalPath"; inspect it before retrying.',
          );
        }
        if (matchesAfter && existingJournal.instructionsCreatedFile == true) {
          recoveredInstructionsCreatedFile = true;
        }
      }
      agentsPlan = _planAgentsBlockTransform(
        existingBytes: existingAgentsBytes,
        receiptBlockDigest: existingProjectReceipt?.instructionsSha256,
        receiptCreatedFile:
            existingProjectReceipt?.instructionsCreatedFile ?? false,
        journalCreatedFile: recoveredInstructionsCreatedFile,
        remove: false,
      );

      final needsHookInspect =
          hasClaude ||
          existingProjectReceipt?.hook != null ||
          existingJournal?.hookBeforeRaw != null ||
          existingJournal?.hookAfterRaw != null;
      if (needsHookInspect) {
        final settingsPath = _resolveSafeDiskPath(
          projectRoot,
          const ['.claude', 'settings.local.json'],
          label: 'Claude local settings "$claudeSettingsRelPath"',
          allowMissing: true,
        );
        final existingSettingsBytes = _readBoundedRegularFile(
          settingsPath,
          label: 'Claude local settings "$claudeSettingsRelPath"',
        );
        var hookAlreadyApplied = false;
        if (existingJournal != null &&
            (existingJournal.hookBeforeRaw != null ||
                existingJournal.hookAfterRaw != null)) {
          final currentHookRaw = existingSettingsBytes == null
              ? null
              : sha256.convert(existingSettingsBytes).toString();
          final matchesBefore = currentHookRaw == existingJournal.hookBeforeRaw;
          final matchesAfter = currentHookRaw == existingJournal.hookAfterRaw;
          if (!matchesBefore && !matchesAfter) {
            throw FormatException(
              'Claude local settings "$claudeSettingsRelPath" changed to an unexpected state '
              'while recovering "$journalPath"; inspect it before retrying.',
            );
          }
          if (!matchesBefore && matchesAfter) {
            hookAlreadyApplied = true;
          }
        }
        if (hookAlreadyApplied) {
          hookPlan = ClaudeHookPlan(
            operation: 'unchanged',
            observedPresent: desiredClaudeChoice == true,
            reconciledAbsence: false,
            originalBytes: existingSettingsBytes,
            desiredBytes: existingSettingsBytes,
            deleteFile: false,
            newOwnership: desiredClaudeChoice == true
                ? existingJournal?.hookAfterOwnership
                : null,
          );
        } else {
          final hookAction = hasClaude
              ? (desiredClaudeChoice == true
                    ? ClaudeHookAction.ensureInstalled
                    : ClaudeHookAction.ensureRemoved)
              : ClaudeHookAction.reconcileOnly;
          hookPlan = planClaudeHookTransform(
            existingBytes: existingSettingsBytes,
            receiptOwnership: existingProjectReceipt?.hook,
            action: hookAction,
          );
        }
      } else {
        hookPlan = const ClaudeHookPlan(
          operation: 'unchanged',
          observedPresent: false,
          reconciledAbsence: false,
          originalBytes: null,
          desiredBytes: null,
          deleteFile: false,
          newOwnership: null,
        );
      }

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

    // Reconcile participating roots: drop stale missing roots from existing receipt,
    // then union with current target roots.
    final reconciledExistingRoots = <String>[
      if (existingProjectReceipt != null)
        for (final r in existingProjectReceipt.roots)
          if (_skillRootExists(projectRoot, r)) r,
    ];
    final desiredRoots = <String>[
      ...reconciledExistingRoots,
      for (final r in targetRoots)
        if (!reconciledExistingRoots.contains(r)) r,
    ];
    final desiredProjectReceipt = _ProjectReceipt(
      version: _projectReceiptVersion,
      roots: desiredRoots,
      instructionsSha256: agentsPlan.newBlockDigest,
      instructionsCreatedFile: agentsPlan.createdFile,
      claudeSessionHook: desiredClaudeChoice,
      hook: hookPlan.newOwnership,
    );
    final projectReceiptNeedsWrite =
        existingProjectReceipt == null ||
        !existingProjectReceipt.equals(desiredProjectReceipt);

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
    final instructionsPayload = <String, Object?>{
      'path': _agentsFileName,
      'operation': agentsPlan.operation,
      'adopted': agentsPlan.adopted,
      'block': _currentAgentsBlockLf,
    };
    final sessionHookPayload = hasClaude || existingProjectReceipt?.hook != null
        ? <String, Object?>{
            'path': claudeSettingsRelPath,
            'command': claudeSessionHookCommand,
            'scope': 'checkout-local',
            'requiresPath': true,
            'enabled': desiredClaudeChoice ?? true,
            'source': claudeChoiceSource,
            'observedPresent': hookPlan.observedPresent,
            'reconciledAbsence': hookPlan.reconciledAbsence,
            'operation': hookPlan.operation,
            'preferenceChanged':
                existingProjectReceipt?.claudeSessionHook !=
                desiredClaudeChoice,
          }
        : null;
    final localFiles = <String>[
      _projectReceiptFileName,
      if (hasClaude) claudeSettingsRelPath,
    ];
    final trustNotice = hasClaude
        ? 'Inspect project-supplied workflow skills before trusting or running them. '
              'The Claude SessionStart hook runs "$claudeSessionHookCommand" locally '
              'from "$claudeSettingsRelPath" (requires dandori on PATH and project trust). '
              'Keep .dandori-setup.json and .claude/settings.local.json local and out of Git.'
        : 'Inspect project-supplied workflow skills before trusting or running them. '
              'Keep .dandori-setup.json local and out of Git.';

    if (dryRun) {
      final data = <String, Object?>{
        'workflow': workflow.id ?? 'default',
        'dryRun': true,
        'agents': agents,
        'roots': targetRoots,
        'skills': skillsPayload,
        'destinations': destinations,
        'instructions': instructionsPayload,
        if (sessionHookPayload != null) 'sessionHook': sessionHookPayload,
        'localFiles': localFiles,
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
    final agentsNeedsWrite =
        agentsPlan.operation == 'create' || agentsPlan.operation == 'update';
    final hookNeedsWrite = hookPlan.operation != 'unchanged';

    if (rootsToPublish.isEmpty &&
        existingJournal == null &&
        !agentsNeedsWrite &&
        !hookNeedsWrite &&
        !projectReceiptNeedsWrite) {
      final data = <String, Object?>{
        'workflow': workflow.id ?? 'default',
        'dryRun': false,
        'agents': agents,
        'roots': targetRoots,
        'skills': skillsPayload,
        'destinations': destinations,
        'instructions': instructionsPayload,
        if (sessionHookPayload != null) 'sessionHook': sessionHookPayload,
        'localFiles': localFiles,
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

    // Persist journal before publication so interruption can recover even after
    // partial file renames inside a root or before project receipt write.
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
    final instructionsBeforeRaw = agentsPlan.originalBytes == null
        ? null
        : sha256.convert(agentsPlan.originalBytes!).toString();
    final instructionsAfterRaw = agentsPlan.desiredBytes == null
        ? null
        : sha256.convert(agentsPlan.desiredBytes!).toString();
    final hookBeforeRaw = hookPlan.originalBytes == null
        ? null
        : sha256.convert(hookPlan.originalBytes!).toString();
    final hookAfterRaw = hookPlan.deleteFile || hookPlan.desiredBytes == null
        ? null
        : sha256.convert(hookPlan.desiredBytes!).toString();
    _SetupJournal currentJournal() => _SetupJournal(
      operation: 'install',
      targets: targetRoots,
      pendingRoots: remainingPending,
      instructionsBeforeRaw: instructionsBeforeRaw,
      instructionsAfterRaw: instructionsAfterRaw,
      instructionsCreatedFile: agentsPlan.createdFile,
      claudeSessionHook: desiredClaudeChoice,
      hookBeforeRaw: hookNeedsWrite ? hookBeforeRaw : null,
      hookAfterRaw: hookNeedsWrite ? hookAfterRaw : null,
      hookAfterOwnership: hookPlan.newOwnership,
    );
    _writeSetupJournal(journalPath, currentJournal());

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
        _writeSetupJournal(journalPath, currentJournal());
      }

      if (agentsNeedsWrite) {
        final agentsPath = _joinPath(projectRoot, _agentsFileName);
        _replaceFileAtomicallyWithCheck(
          targetPath: agentsPath,
          expectedOriginalBytes: agentsPlan.originalBytes,
          newBytes: agentsPlan.desiredBytes!,
          label: 'Project instructions "$_agentsFileName"',
        );
        totalWrites++;
      }

      if (hookNeedsWrite) {
        _applyClaudeHookPlan(projectRoot, hookPlan);
        totalWrites++;
      }

      if (projectReceiptNeedsWrite) {
        final projectReceiptPath = _joinPath(
          projectRoot,
          _projectReceiptFileName,
        );
        _writeProjectReceiptAtomically(
          projectReceiptPath,
          desiredProjectReceipt,
        );
        totalWrites++;
      }

      if (remainingPending.isEmpty) {
        _deleteFileIfExists(journalPath);
      }
    } on FormatException catch (error) {
      return _setupError(
        code: 1,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: 'setup',
          rule: 'setup.conflict',
          reason: error.message,
          repair: 'Inspect the concurrent change and re-run dandori setup.',
        ),
      );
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
      'instructions': instructionsPayload,
      if (sessionHookPayload != null) 'sessionHook': sessionHookPayload,
      'localFiles': localFiles,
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

  if (dryRun) {
    return executeInstall();
  }
  return _withProjectSetupLock(
    projectRoot: projectRoot,
    jsonRequested: jsonRequested,
    action: executeInstall,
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
    _validateReceiptSkillId(entry.key, receiptPath);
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
        validateSkillCompanionName(fEntry.key, entry.key);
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

class _SetupJournal {
  const _SetupJournal({
    this.operation,
    this.targets,
    required this.pendingRoots,
    this.instructionsBeforeRaw,
    this.instructionsAfterRaw,
    this.instructionsCreatedFile,
    this.claudeSessionHook,
    this.hookBeforeRaw,
    this.hookAfterRaw,
    this.hookAfterOwnership,
  });

  final String?
  operation; // null for legacy v1 journal; 'install' | 'uninstall'
  final List<String>? targets;
  final Map<String, Map<String, Set<String>>> pendingRoots;
  final String? instructionsBeforeRaw;
  final String? instructionsAfterRaw;
  final bool? instructionsCreatedFile;
  final bool? claudeSessionHook;
  final String? hookBeforeRaw;
  final String? hookAfterRaw;
  final ClaudeHookOwnership? hookAfterOwnership;
}

_SetupJournal? _readSetupJournal(String journalPath) {
  final type = FileSystemEntity.typeSync(journalPath, followLinks: false);
  if (type == FileSystemEntityType.notFound) return null;
  if (type != FileSystemEntityType.file) {
    throw FormatException(
      'Setup journal "$journalPath" is not a regular file.',
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(File(journalPath).readAsStringSync());
  } catch (e) {
    throw FormatException('Corrupt setup journal "$journalPath": $e');
  }
  if (decoded is! Map<String, Object?>) {
    throw FormatException(
      'Setup journal "$journalPath" must be a JSON object.',
    );
  }
  final operation = decoded['operation'] as String?;
  final rawTargets = decoded['targets'];
  final targets = rawTargets is List
      ? rawTargets.whereType<String>().toList()
      : null;
  final instructionsBeforeRaw = decoded['instructionsBeforeRaw'] as String?;
  final instructionsAfterRaw = decoded['instructionsAfterRaw'] as String?;
  bool? instructionsCreatedFile;
  if (decoded.containsKey('instructionsCreatedFile')) {
    final rawCreated = decoded['instructionsCreatedFile'];
    if (rawCreated is! bool) {
      throw FormatException(
        'Setup journal "$journalPath" has invalid "instructionsCreatedFile" flag.',
      );
    }
    if (instructionsAfterRaw == null || instructionsAfterRaw.isEmpty) {
      throw FormatException(
        'Setup journal "$journalPath" with "instructionsCreatedFile" is missing "instructionsAfterRaw".',
      );
    }
    instructionsCreatedFile = rawCreated;
  }
  final rawClaudeChoice = decoded['claudeSessionHook'];
  final claudeSessionHook = rawClaudeChoice is bool ? rawClaudeChoice : null;
  final hookBeforeRaw = decoded['hookBeforeRaw'] as String?;
  final hookAfterRaw = decoded['hookAfterRaw'] as String?;
  final hookAfterOwnership = _parseHookOwnership(
    decoded['hookAfterOwnership'],
    journalPath,
  );

  final pendingRoots = <String, Map<String, Set<String>>>{};
  final raw = decoded['pendingRoots'];
  if (raw is Map<String, Object?>) {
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
      pendingRoots[entry.key] = pins;
    }
  } else if (raw is List) {
    for (final r in raw.whereType<String>()) {
      pendingRoots[r] = const {};
    }
  }

  return _SetupJournal(
    operation: operation,
    targets: targets,
    pendingRoots: pendingRoots,
    instructionsBeforeRaw: instructionsBeforeRaw,
    instructionsAfterRaw: instructionsAfterRaw,
    instructionsCreatedFile: instructionsCreatedFile,
    claudeSessionHook: claudeSessionHook,
    hookBeforeRaw: hookBeforeRaw,
    hookAfterRaw: hookAfterRaw,
    hookAfterOwnership: hookAfterOwnership,
  );
}

void _writeSetupJournal(String journalPath, _SetupJournal journal) {
  final serializedPending = <String, Map<String, List<String>>>{
    for (final entry in journal.pendingRoots.entries)
      entry.key: {
        for (final p in entry.value.entries) p.key: p.value.toList()..sort(),
      },
  };
  final payload = <String, Object?>{
    'version': 2,
    if (journal.operation != null) 'operation': journal.operation,
    if (journal.targets != null) 'targets': journal.targets,
    'pendingRoots': serializedPending,
    if (journal.instructionsBeforeRaw != null)
      'instructionsBeforeRaw': journal.instructionsBeforeRaw,
    if (journal.instructionsAfterRaw != null)
      'instructionsAfterRaw': journal.instructionsAfterRaw,
    if (journal.instructionsCreatedFile != null)
      'instructionsCreatedFile': journal.instructionsCreatedFile,
    if (journal.claudeSessionHook != null)
      'claudeSessionHook': journal.claudeSessionHook,
    if (journal.hookBeforeRaw != null) 'hookBeforeRaw': journal.hookBeforeRaw,
    if (journal.hookAfterRaw != null) 'hookAfterRaw': journal.hookAfterRaw,
    if (journal.hookAfterOwnership != null)
      'hookAfterOwnership': journal.hookAfterOwnership!.toJson(),
  };
  final file = File(journalPath);
  file.writeAsStringSync('${jsonEncode(payload)}\n', flush: true);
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
  if (data['workflow'] != null) {
    buffer.writeln('Workflow: ${data['workflow']}');
  }
  final roots = (data['roots'] as List?)?.cast<String>() ?? const <String>[];
  buffer.writeln('Roots: ${roots.join(', ')}');
  final instructions = data['instructions'] as Map<String, Object?>?;
  if (instructions != null) {
    final adopted = instructions['adopted'] == true ? ' (adopted)' : '';
    buffer.writeln(
      'Instructions: ${instructions['path']} (${instructions['operation']}$adopted)',
    );
  }
  buffer.writeln('Writes: ${data['writes']}');
  final skills =
      (data['skills'] as List?)?.cast<Map<String, Object?>>() ?? const [];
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

String _sha256Lf(String text) =>
    sha256.convert(utf8.encode(text.replaceAll('\r\n', '\n'))).toString();

bool _bytesEqual(List<int>? a, List<int>? b) {
  if (a == null || b == null) return a == null && b == null;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _skillRootExists(String projectRoot, String relRoot) {
  final absRoot = _joinSegments(projectRoot, relRoot.split('/'));
  return FileSystemEntity.typeSync(absRoot, followLinks: false) ==
      FileSystemEntityType.directory;
}

List<int>? _readBoundedRegularFile(String path, {required String label}) {
  final type = FileSystemEntity.typeSync(path, followLinks: false);
  if (type == FileSystemEntityType.notFound) return null;
  if (type == FileSystemEntityType.link) {
    throw FormatException(
      '$label "$path" must not be a symbolic link or junction.',
    );
  }
  if (type != FileSystemEntityType.file) {
    throw FormatException('$label "$path" is not a regular file.');
  }
  final file = File(path);
  final len = file.lengthSync();
  if (len > _setupDocumentMaxBytes) {
    throw FormatException(
      '$label "$path" exceeds the $_setupDocumentMaxBytes-byte limit ($len bytes).',
    );
  }
  final bytes = file.readAsBytesSync();
  if (bytes.length > _setupDocumentMaxBytes) {
    throw FormatException(
      '$label "$path" exceeds the $_setupDocumentMaxBytes-byte limit.',
    );
  }
  return bytes;
}

class _ProjectReceipt {
  const _ProjectReceipt({
    required this.version,
    required this.roots,
    this.instructionsSha256,
    this.instructionsCreatedFile = false,
    this.claudeSessionHook,
    this.hook,
  });

  final int version;
  final List<String> roots;
  final String? instructionsSha256;
  final bool instructionsCreatedFile;
  final bool? claudeSessionHook;
  final ClaudeHookOwnership? hook;

  bool equals(_ProjectReceipt other) {
    if (version != other.version) return false;
    if (instructionsSha256 != other.instructionsSha256) return false;
    if (instructionsCreatedFile != other.instructionsCreatedFile) return false;
    if (claudeSessionHook != other.claudeSessionHook) return false;
    if ((hook == null) != (other.hook == null)) return false;
    if (hook != null && !hook!.equals(other.hook!)) return false;
    if (roots.length != other.roots.length) return false;
    for (var i = 0; i < roots.length; i++) {
      if (roots[i] != other.roots[i]) return false;
    }
    return true;
  }

  Map<String, Object?> toJson() => {
    'version': version,
    'roots': roots,
    if (instructionsSha256 != null)
      'instructions': {
        'path': _agentsFileName,
        'sha256': instructionsSha256,
        'createdFile': instructionsCreatedFile,
      },
    if (claudeSessionHook != null) 'claudeSessionHook': claudeSessionHook,
    if (hook != null) 'hook': hook!.toJson(),
  };
}

ClaudeHookOwnership? _parseHookOwnership(Object? raw, String sourcePath) {
  if (raw == null) return null;
  if (raw is! Map<String, Object?>) {
    throw FormatException(
      'Setup metadata "$sourcePath" has invalid "hook" field.',
    );
  }
  if (raw['path'] != claudeSettingsRelPath) {
    throw FormatException(
      'Setup metadata "$sourcePath" has invalid hook path "${raw['path']}".',
    );
  }
  final sha = raw['sha256'];
  final createdFile = raw['createdFile'];
  final createdHooks = raw['createdHooks'];
  final createdSessionStart = raw['createdSessionStart'];
  if (sha is! String ||
      sha.length != 64 ||
      createdFile is! bool ||
      createdHooks is! bool ||
      createdSessionStart is! bool) {
    throw FormatException(
      'Setup metadata "$sourcePath" has malformed hook ownership fields.',
    );
  }
  return ClaudeHookOwnership(
    sha256: sha,
    createdFile: createdFile,
    createdHooks: createdHooks,
    createdSessionStart: createdSessionStart,
  );
}

final Set<String> _knownSkillRoots = setupAgentTargetRoots.values.toSet();

_ProjectReceipt? _readProjectReceipt(String receiptPath) {
  final bytes = _readBoundedRegularFile(
    receiptPath,
    label: 'Project setup receipt "$_projectReceiptFileName"',
  );
  if (bytes == null) return null;
  final String text;
  try {
    text = utf8.decode(bytes, allowMalformed: false);
  } on FormatException catch (e) {
    throw FormatException(
      'Project setup receipt "$receiptPath" is not valid UTF-8: ${e.message}',
    );
  }
  final Object? decoded;
  try {
    decoded = strictJsonDecode(text, maxDepth: 64);
  } on FormatException catch (e) {
    throw FormatException(
      'Corrupt project setup receipt "$receiptPath": ${e.message}',
    );
  }
  if (decoded is! Map<String, Object?>) {
    throw FormatException(
      'Project setup receipt "$receiptPath" must be a JSON object.',
    );
  }
  final version = decoded['version'];
  if (version is! int || version != _projectReceiptVersion) {
    throw FormatException(
      'Unsupported project setup receipt version "$version" in "$receiptPath".',
    );
  }
  final rawRoots = decoded['roots'];
  if (rawRoots is! List) {
    throw FormatException(
      'Project setup receipt "$receiptPath" must contain a "roots" list.',
    );
  }
  final roots = <String>[];
  for (final item in rawRoots) {
    if (item is! String || !_knownSkillRoots.contains(item)) {
      throw FormatException(
        'Project setup receipt "$receiptPath" contains invalid skill root "$item".',
      );
    }
    if (!roots.contains(item)) {
      roots.add(item);
    }
  }

  String? instructionsSha256;
  var instructionsCreatedFile = false;
  final rawInstructions = decoded['instructions'];
  if (rawInstructions != null) {
    if (rawInstructions is! Map<String, Object?>) {
      throw FormatException(
        'Project setup receipt "$receiptPath" has invalid "instructions" field.',
      );
    }
    if (rawInstructions['path'] != _agentsFileName) {
      throw FormatException(
        'Project setup receipt "$receiptPath" has invalid instructions path "${rawInstructions['path']}".',
      );
    }
    final sha = rawInstructions['sha256'];
    if (sha is! String || sha.length != 64) {
      throw FormatException(
        'Project setup receipt "$receiptPath" has invalid instructions digest.',
      );
    }
    final created = rawInstructions['createdFile'];
    if (created is! bool) {
      throw FormatException(
        'Project setup receipt "$receiptPath" has invalid "createdFile" flag.',
      );
    }
    instructionsSha256 = sha;
    instructionsCreatedFile = created;
  }

  bool? claudeSessionHook;
  if (decoded.containsKey('claudeSessionHook') &&
      decoded['claudeSessionHook'] != null) {
    final rawChoice = decoded['claudeSessionHook'];
    if (rawChoice is! bool) {
      throw FormatException(
        'Project setup receipt "$receiptPath" has invalid "claudeSessionHook" value.',
      );
    }
    claudeSessionHook = rawChoice;
  }

  final hook = _parseHookOwnership(decoded['hook'], receiptPath);

  return _ProjectReceipt(
    version: version,
    roots: roots,
    instructionsSha256: instructionsSha256,
    instructionsCreatedFile: instructionsCreatedFile,
    claudeSessionHook: claudeSessionHook,
    hook: hook,
  );
}

void _writeProjectReceiptAtomically(String path, _ProjectReceipt receipt) {
  final text =
      '${const JsonEncoder.withIndent('  ').convert(receipt.toJson())}\n';
  final bytes = utf8.encode(text);
  _writeFileAtomicallySameDir(path, bytes);
}

class _AgentsBlockPlan {
  const _AgentsBlockPlan({
    required this.operation,
    required this.adopted,
    required this.createdFile,
    required this.originalBytes,
    required this.desiredBytes,
    required this.newBlockDigest,
    this.deleteFile = false,
  });

  final String operation; // create | update | remove | unchanged
  final bool adopted;
  final bool createdFile;
  final List<int>? originalBytes;
  final List<int>? desiredBytes;
  final String? newBlockDigest;
  final bool deleteFile;
}

typedef _TextLineSpan = ({
  int start,
  int endAfterEol,
  String content,
  String eol,
});

List<_TextLineSpan> _scanLines(String text) {
  final lines = <_TextLineSpan>[];
  var pos = 0;
  while (pos < text.length) {
    final start = pos;
    final lf = text.indexOf('\n', pos);
    if (lf == -1) {
      lines.add((
        start: start,
        endAfterEol: text.length,
        content: text.substring(start),
        eol: '',
      ));
      break;
    }
    if (lf > start && text.codeUnitAt(lf - 1) == 0x0D) {
      lines.add((
        start: start,
        endAfterEol: lf + 1,
        content: text.substring(start, lf - 1),
        eol: '\r\n',
      ));
    } else {
      lines.add((
        start: start,
        endAfterEol: lf + 1,
        content: text.substring(start, lf),
        eol: '\n',
      ));
    }
    pos = lf + 1;
  }
  return lines;
}

/// Pure byte transform for managed `AGENTS.md` instructions. Performs no I/O.
_AgentsBlockPlan _planAgentsBlockTransform({
  required List<int>? existingBytes,
  required String? receiptBlockDigest,
  required bool receiptCreatedFile,
  bool journalCreatedFile = false,
  required bool remove,
}) {
  if (existingBytes == null) {
    if (receiptBlockDigest != null) {
      throw FormatException(
        'Expected managed Dandori instruction block in "$_agentsFileName", but the file is missing.',
      );
    }
    if (remove) {
      return const _AgentsBlockPlan(
        operation: 'unchanged',
        adopted: false,
        createdFile: false,
        originalBytes: null,
        desiredBytes: null,
        newBlockDigest: null,
      );
    }
    final desired = utf8.encode(_currentAgentsBlockLf);
    return _AgentsBlockPlan(
      operation: 'create',
      adopted: false,
      createdFile: true,
      originalBytes: null,
      desiredBytes: desired,
      newBlockDigest: _currentAgentsBlockDigest,
    );
  }

  if (existingBytes.length > _setupDocumentMaxBytes) {
    throw FormatException(
      'Project instructions "$_agentsFileName" exceeds the $_setupDocumentMaxBytes-byte limit.',
    );
  }

  final hasBom =
      existingBytes.length >= 3 &&
      existingBytes[0] == 0xEF &&
      existingBytes[1] == 0xBB &&
      existingBytes[2] == 0xBF;
  final bodyBytes = hasBom ? existingBytes.sublist(3) : existingBytes;
  final String text;
  try {
    text = utf8.decode(bodyBytes, allowMalformed: false);
  } on FormatException catch (e) {
    throw FormatException(
      'Project instructions "$_agentsFileName" is not valid UTF-8: ${e.message}',
    );
  }

  final lines = _scanLines(text);
  final begins = <_TextLineSpan>[];
  final ends = <_TextLineSpan>[];
  for (final line in lines) {
    if (line.content == _agentsBlockBegin) {
      begins.add(line);
    } else if (line.content == _agentsBlockEnd) {
      ends.add(line);
    }
  }

  if (begins.isEmpty && ends.isEmpty) {
    if (receiptBlockDigest != null) {
      throw FormatException(
        'Expected managed Dandori instruction block in "$_agentsFileName", but its markers were removed.',
      );
    }
    if (remove) {
      return _AgentsBlockPlan(
        operation: 'unchanged',
        adopted: false,
        createdFile: false,
        originalBytes: existingBytes,
        desiredBytes: existingBytes,
        newBlockDigest: null,
      );
    }
    final firstEol = lines.isNotEmpty && lines.first.eol.isNotEmpty
        ? lines.first.eol
        : '\n';
    final renderedBlock = firstEol == '\r\n'
        ? _currentAgentsBlockLf.replaceAll('\n', '\r\n')
        : _currentAgentsBlockLf;
    final desired = <int>[
      if (hasBom) ...const [0xEF, 0xBB, 0xBF],
      ...utf8.encode(renderedBlock),
      ...bodyBytes,
    ];
    if (desired.length > _setupDocumentMaxBytes) {
      throw FormatException(
        'Updated "$_agentsFileName" would exceed the $_setupDocumentMaxBytes-byte limit.',
      );
    }
    return _AgentsBlockPlan(
      operation: 'update',
      adopted: false,
      createdFile: false,
      originalBytes: existingBytes,
      desiredBytes: desired,
      newBlockDigest: _currentAgentsBlockDigest,
    );
  }

  if (begins.length != 1 ||
      ends.length != 1 ||
      begins.single.start >= ends.single.start) {
    throw FormatException(
      'Ambiguous or malformed Dandori instruction markers in "$_agentsFileName".',
    );
  }

  final beginLine = begins.single;
  final endLine = ends.single;
  final existingSpan = text.substring(beginLine.start, endLine.endAfterEol);
  final spanDigest = _sha256Lf(existingSpan);

  final recognized = receiptBlockDigest != null
      ? (spanDigest == receiptBlockDigest ||
            _knownAgentsBlockDigests.contains(spanDigest))
      : _knownAgentsBlockDigests.contains(spanDigest);
  if (!recognized) {
    throw FormatException(
      'Dandori instruction block in "$_agentsFileName" is unrecognized or locally edited.',
    );
  }

  final adopted = receiptBlockDigest == null;
  final ownsFile =
      (receiptBlockDigest != null && receiptCreatedFile) || journalCreatedFile;

  if (remove) {
    final remainingText =
        text.substring(0, beginLine.start) +
        text.substring(endLine.endAfterEol);
    if (ownsFile && remainingText.isEmpty && !hasBom) {
      return _AgentsBlockPlan(
        operation: 'remove',
        adopted: adopted,
        createdFile: false,
        originalBytes: existingBytes,
        desiredBytes: null,
        newBlockDigest: null,
        deleteFile: true,
      );
    }
    final remainingBytes = <int>[
      if (hasBom) ...const [0xEF, 0xBB, 0xBF],
      ...utf8.encode(remainingText),
    ];
    return _AgentsBlockPlan(
      operation: 'remove',
      adopted: adopted,
      createdFile: false,
      originalBytes: existingBytes,
      desiredBytes: remainingBytes,
      newBlockDigest: null,
      deleteFile: false,
    );
  }

  if (spanDigest == _currentAgentsBlockDigest) {
    return _AgentsBlockPlan(
      operation: 'unchanged',
      adopted: adopted,
      createdFile: ownsFile,
      originalBytes: existingBytes,
      desiredBytes: existingBytes,
      newBlockDigest: _currentAgentsBlockDigest,
    );
  }

  final blockEol = beginLine.eol == '\r\n' ? '\r\n' : '\n';
  final renderedReplacement = blockEol == '\r\n'
      ? _currentAgentsBlockLf.replaceAll('\n', '\r\n')
      : _currentAgentsBlockLf;
  final updatedText =
      text.substring(0, beginLine.start) +
      renderedReplacement +
      text.substring(endLine.endAfterEol);
  final desired = <int>[
    if (hasBom) ...const [0xEF, 0xBB, 0xBF],
    ...utf8.encode(updatedText),
  ];
  if (desired.length > _setupDocumentMaxBytes) {
    throw FormatException(
      'Updated "$_agentsFileName" would exceed the $_setupDocumentMaxBytes-byte limit.',
    );
  }
  return _AgentsBlockPlan(
    operation: 'update',
    adopted: adopted,
    createdFile: ownsFile,
    originalBytes: existingBytes,
    desiredBytes: desired,
    newBlockDigest: _currentAgentsBlockDigest,
  );
}

void _replaceFileAtomicallyWithCheck({
  required String targetPath,
  required List<int>? expectedOriginalBytes,
  required List<int> newBytes,
  required String label,
}) {
  final currentBytes = _readBoundedRegularFile(targetPath, label: label);
  if (!_bytesEqual(currentBytes, expectedOriginalBytes)) {
    throw FormatException(
      '$label "$targetPath" changed concurrently before publication; aborting without overwriting.',
    );
  }
  _writeFileAtomicallySameDir(targetPath, newBytes);
}

void _writeFileAtomicallySameDir(String targetPath, List<int> bytes) {
  final targetFile = File(targetPath);
  final parentDir = targetFile.parent;
  if (!parentDir.existsSync()) {
    parentDir.createSync(recursive: true);
  }
  final random = Random.secure();
  final nonce = List.generate(
    8,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  final tempFile = File(_joinPath(parentDir.path, '.dandori-setup-$nonce.tmp'));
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
    _deleteFileIfExists(tempFile.path);
    rethrow;
  }
}

final RegExp _receiptSkillIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

void _validateReceiptSkillId(String id, String receiptPath) {
  if (id.isEmpty ||
      id == '.' ||
      id == '..' ||
      id.contains('/') ||
      id.contains(r'\') ||
      !_receiptSkillIdPattern.hasMatch(id)) {
    throw FormatException(
      'Setup receipt "$receiptPath" contains unsafe skill ID "$id".',
    );
  }
}

bool _stringListsEqual(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void _deleteFileWithCheck({
  required String targetPath,
  required List<int>? expectedOriginalBytes,
  required String label,
}) {
  final currentBytes = _readBoundedRegularFile(targetPath, label: label);
  if (!_bytesEqual(currentBytes, expectedOriginalBytes)) {
    throw FormatException(
      '$label "$targetPath" changed concurrently before removal; aborting without deleting.',
    );
  }
  if (currentBytes != null) {
    File(targetPath).deleteSync();
  }
}

Future<Result> _withProjectSetupLock({
  required String projectRoot,
  required bool jsonRequested,
  required Future<Result> Function() action,
}) async {
  final lockPath = _joinPath(projectRoot, _projectLockFileName);
  final lockType = FileSystemEntity.typeSync(lockPath, followLinks: false);
  if (lockType == FileSystemEntityType.link) {
    return _setupError(
      code: 1,
      json: jsonRequested,
      diagnostic: Diagnostic(
        location: lockPath,
        rule: 'setup.refused',
        reason: 'Setup lock "$lockPath" must not be a symbolic link.',
        repair: 'Remove the symbolic link at "$lockPath" and retry.',
      ),
    );
  }
  if (lockType != FileSystemEntityType.notFound &&
      lockType != FileSystemEntityType.file) {
    return _setupError(
      code: 1,
      json: jsonRequested,
      diagnostic: Diagnostic(
        location: lockPath,
        rule: 'setup.refused',
        reason: 'Setup lock "$lockPath" is not a regular file.',
        repair: 'Remove the conflicting entry at "$lockPath" and retry.',
      ),
    );
  }

  RandomAccessFile? handle;
  try {
    handle = File(lockPath).openSync(mode: FileMode.append);
    handle.lockSync(FileLock.exclusive);
  } on FileSystemException catch (error) {
    if (handle != null) {
      try {
        handle.closeSync();
      } on FileSystemException {
        // Best-effort close.
      }
    }
    return _setupError(
      code: 3,
      json: jsonRequested,
      diagnostic: Diagnostic(
        location: lockPath,
        rule: 'setup.locked',
        reason: 'Failed to lock setup at "$lockPath": ${error.message}',
        repair: 'Wait for the other dandori setup process to finish and retry.',
      ),
    );
  }

  try {
    return await action();
  } finally {
    try {
      handle.unlockSync();
    } on FileSystemException {
      // Best-effort unlock.
    }
    try {
      handle.closeSync();
    } on FileSystemException {
      // Best-effort close.
    }
  }
}

class _UninstallRootPlan {
  const _UninstallRootPlan({
    required this.relRoot,
    required this.absRoot,
    required this.receiptPath,
    required this.receiptExists,
    required this.entries,
    required this.destinations,
  });

  final String relRoot;
  final String absRoot;
  final String receiptPath;
  final bool receiptExists;
  final Map<String, _ReceiptEntry> entries;
  final List<String> destinations;
}

Future<Result> _runUninstallCommand({
  required String projectRoot,
  required bool dryRun,
  required bool jsonRequested,
}) async {
  Future<Result> executeUninstall() async {
    final journalPath = _journalPathFor(projectRoot);
    final _SetupJournal? existingJournal;
    final _ProjectReceipt? existingProjectReceipt;
    final _AgentsBlockPlan agentsPlan;
    final ClaudeHookPlan hookPlan;
    final rootPlans = <_UninstallRootPlan>[];

    try {
      existingJournal = _readSetupJournal(journalPath);
      if (existingJournal != null && existingJournal.operation != 'uninstall') {
        throw FormatException(
          'An interrupted "${existingJournal.operation ?? 'install'}" setup journal exists at "$journalPath"; '
          're-run the interrupted install before uninstalling.',
        );
      }

      final projectReceiptPath = _resolveSafeDiskPath(
        projectRoot,
        const [_projectReceiptFileName],
        label: 'Project setup receipt "$_projectReceiptFileName"',
        allowMissing: true,
      );
      existingProjectReceipt = _readProjectReceipt(projectReceiptPath);

      final agentsPath = _resolveSafeDiskPath(
        projectRoot,
        const [_agentsFileName],
        label: 'Project instructions "$_agentsFileName"',
        allowMissing: true,
      );
      final existingAgentsBytes = _readBoundedRegularFile(
        agentsPath,
        label: 'Project instructions "$_agentsFileName"',
      );
      var instructionsAlreadyRemoved = false;
      if (existingJournal != null &&
          existingJournal.instructionsBeforeRaw != null) {
        final currentRaw = existingAgentsBytes == null
            ? null
            : sha256.convert(existingAgentsBytes).toString();
        final matchesBefore =
            currentRaw == existingJournal.instructionsBeforeRaw;
        final matchesAfter = currentRaw == existingJournal.instructionsAfterRaw;
        if (!matchesBefore && !matchesAfter) {
          throw FormatException(
            'Project instructions "$_agentsFileName" changed to an unexpected state '
            'while recovering uninstall journal "$journalPath".',
          );
        }
        if (!matchesBefore && matchesAfter) {
          instructionsAlreadyRemoved = true;
        }
      }
      agentsPlan = instructionsAlreadyRemoved
          ? _AgentsBlockPlan(
              operation: 'unchanged',
              adopted: false,
              createdFile: false,
              originalBytes: existingAgentsBytes,
              desiredBytes: existingAgentsBytes,
              newBlockDigest: null,
            )
          : _planAgentsBlockTransform(
              existingBytes: existingAgentsBytes,
              receiptBlockDigest: existingProjectReceipt?.instructionsSha256,
              receiptCreatedFile:
                  existingProjectReceipt?.instructionsCreatedFile ?? false,
              remove: true,
            );

      final needsHookUninstall =
          existingProjectReceipt?.hook != null ||
          existingJournal?.hookBeforeRaw != null;
      if (needsHookUninstall) {
        final settingsPath = _resolveSafeDiskPath(
          projectRoot,
          const ['.claude', 'settings.local.json'],
          label: 'Claude local settings "$claudeSettingsRelPath"',
          allowMissing: true,
        );
        final existingSettingsBytes = _readBoundedRegularFile(
          settingsPath,
          label: 'Claude local settings "$claudeSettingsRelPath"',
        );
        var hookAlreadyRemoved = false;
        if (existingJournal != null && existingJournal.hookBeforeRaw != null) {
          final currentHookRaw = existingSettingsBytes == null
              ? null
              : sha256.convert(existingSettingsBytes).toString();
          final matchesBefore = currentHookRaw == existingJournal.hookBeforeRaw;
          final matchesAfter = currentHookRaw == existingJournal.hookAfterRaw;
          if (!matchesBefore && !matchesAfter) {
            throw FormatException(
              'Claude local settings "$claudeSettingsRelPath" changed to an unexpected state '
              'while recovering uninstall journal "$journalPath".',
            );
          }
          if (!matchesBefore && matchesAfter) {
            hookAlreadyRemoved = true;
          }
        }
        hookPlan = hookAlreadyRemoved
            ? ClaudeHookPlan(
                operation: 'unchanged',
                observedPresent: false,
                reconciledAbsence: false,
                originalBytes: existingSettingsBytes,
                desiredBytes: existingSettingsBytes,
                deleteFile: false,
                newOwnership: null,
              )
            : planClaudeHookTransform(
                existingBytes: existingSettingsBytes,
                receiptOwnership: existingProjectReceipt?.hook,
                action: ClaudeHookAction.ensureRemoved,
              );
      } else {
        hookPlan = const ClaudeHookPlan(
          operation: 'unchanged',
          observedPresent: false,
          reconciledAbsence: false,
          originalBytes: null,
          desiredBytes: null,
          deleteFile: false,
          newOwnership: null,
        );
      }

      final candidateRoots = <String>[
        for (final r in _knownSkillRoots.toList()..sort()) r,
      ];
      for (final relRoot in candidateRoots) {
        final absRoot = _resolveSafeDiskPath(
          projectRoot,
          relRoot.split('/'),
          label: 'Installation root "$relRoot"',
          allowMissing: true,
        );
        final rootType = FileSystemEntity.typeSync(absRoot, followLinks: false);
        if (rootType == FileSystemEntityType.notFound) {
          continue;
        }
        if (rootType != FileSystemEntityType.directory) {
          throw FormatException(
            'Installation root "$absRoot" exists and is not a directory.',
          );
        }
        final receiptPath = _joinPath(absRoot, _receiptFileName);
        final receiptExists =
            FileSystemEntity.typeSync(receiptPath, followLinks: false) !=
            FileSystemEntityType.notFound;
        final entries = _readReceipt(receiptPath);
        final destinations = <String>[];
        for (final entry in entries.entries) {
          final skillId = entry.key;
          final skillFilePath = _resolveSafeDiskPath(
            absRoot,
            [skillId, 'SKILL.md'],
            label: 'Managed skill "$relRoot/$skillId/SKILL.md"',
            allowMissing: true,
          );
          final skillType = FileSystemEntity.typeSync(
            skillFilePath,
            followLinks: false,
          );
          if (skillType == FileSystemEntityType.file) {
            if (_digestFileLf(skillFilePath) != entry.value.installedSha256) {
              throw FormatException(
                'Managed skill "$relRoot/$skillId/SKILL.md" has local edits; '
                'revert or remove it before running dandori setup --uninstall.',
              );
            }
            destinations.add('$relRoot/$skillId/SKILL.md');
          } else if (skillType != FileSystemEntityType.notFound) {
            throw FormatException(
              'Managed skill path "$skillFilePath" is not a regular file.',
            );
          }

          for (final comp in entry.value.files.entries) {
            final compPath = _resolveSafeDiskPath(
              absRoot,
              [skillId, comp.key],
              label: 'Managed skill companion "$relRoot/$skillId/${comp.key}"',
              allowMissing: true,
            );
            final compType = FileSystemEntity.typeSync(
              compPath,
              followLinks: false,
            );
            if (compType == FileSystemEntityType.file) {
              if (_digestFileLf(compPath) != comp.value) {
                throw FormatException(
                  'Managed skill file "$relRoot/$skillId/${comp.key}" has local edits; '
                  'revert or remove it before running dandori setup --uninstall.',
                );
              }
              destinations.add('$relRoot/$skillId/${comp.key}');
            } else if (compType != FileSystemEntityType.notFound) {
              throw FormatException(
                'Managed skill file "$compPath" is not a regular file.',
              );
            }
          }
        }
        if (receiptExists || entries.isNotEmpty) {
          rootPlans.add(
            _UninstallRootPlan(
              relRoot: relRoot,
              absRoot: absRoot,
              receiptPath: receiptPath,
              receiptExists: receiptExists,
              entries: entries,
              destinations: destinations,
            ),
          );
        }
      }
    } on FormatException catch (error) {
      return _setupError(
        code: 1,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: 'setup',
          rule: 'setup.refused',
          reason: error.message,
          repair:
              'Resolve the local conflict or unsafe path and retry uninstall.',
        ),
      );
    }

    final allDestinations = <String>[
      for (final rp in rootPlans) ...rp.destinations,
    ];
    final instructionsPayload = <String, Object?>{
      'path': _agentsFileName,
      'operation': agentsPlan.operation,
      'adopted': agentsPlan.adopted,
    };
    const notice =
        'Uninstall leaves your saved account person preference alone.';

    if (dryRun) {
      final data = <String, Object?>{
        'operation': 'uninstall',
        'dryRun': true,
        'roots': [for (final rp in rootPlans) rp.relRoot],
        'destinations': allDestinations,
        'instructions': instructionsPayload,
        'localFiles': const [_projectReceiptFileName],
        'writes': 0,
        'notice': notice,
      };
      return (
        code: 0,
        out: jsonRequested
            ? '${jsonEncode({'ok': true, 'data': data, 'errors': const <Object>[]})}\n'
            : _renderSetupPlain(data),
        err: '',
      );
    }

    final agentsNeedsChange = agentsPlan.operation == 'remove';
    final hookNeedsChange = hookPlan.operation == 'remove';
    final hasProjectReceipt = existingProjectReceipt != null;
    if (rootPlans.isEmpty &&
        !agentsNeedsChange &&
        !hookNeedsChange &&
        !hasProjectReceipt &&
        existingJournal == null) {
      final data = <String, Object?>{
        'operation': 'uninstall',
        'dryRun': false,
        'roots': const <String>[],
        'destinations': const <String>[],
        'instructions': instructionsPayload,
        'localFiles': const [_projectReceiptFileName],
        'writes': 0,
        'notice': notice,
      };
      return (
        code: 0,
        out: jsonRequested
            ? '${jsonEncode({'ok': true, 'data': data, 'errors': const <Object>[]})}\n'
            : _renderSetupPlain(data),
        err: '',
      );
    }

    final instructionsBeforeRaw = agentsPlan.originalBytes == null
        ? null
        : sha256.convert(agentsPlan.originalBytes!).toString();
    final instructionsAfterRaw = agentsPlan.desiredBytes == null
        ? null
        : sha256.convert(agentsPlan.desiredBytes!).toString();
    final hookBeforeRaw = hookPlan.originalBytes == null
        ? null
        : sha256.convert(hookPlan.originalBytes!).toString();
    final hookAfterRaw = hookPlan.deleteFile || hookPlan.desiredBytes == null
        ? null
        : sha256.convert(hookPlan.desiredBytes!).toString();
    _writeSetupJournal(
      journalPath,
      _SetupJournal(
        operation: 'uninstall',
        targets: [for (final rp in rootPlans) rp.relRoot],
        pendingRoots: const {},
        instructionsBeforeRaw: instructionsBeforeRaw,
        instructionsAfterRaw: instructionsAfterRaw,
        hookBeforeRaw: hookNeedsChange ? hookBeforeRaw : null,
        hookAfterRaw: hookNeedsChange ? hookAfterRaw : null,
      ),
    );

    var totalWrites = 0;
    try {
      for (final rp in rootPlans) {
        for (final entry in rp.entries.entries) {
          final skillId = entry.key;
          final skillDirPath = _joinPath(rp.absRoot, skillId);
          final skillFilePath = _joinPath(skillDirPath, 'SKILL.md');
          if (FileSystemEntity.typeSync(skillFilePath, followLinks: false) ==
              FileSystemEntityType.file) {
            if (_digestFileLf(skillFilePath) != entry.value.installedSha256) {
              throw FormatException(
                'Managed skill "$skillFilePath" changed concurrently before removal.',
              );
            }
            File(skillFilePath).deleteSync();
            totalWrites++;
          }
          for (final comp in entry.value.files.entries) {
            final compPath = _joinPath(skillDirPath, comp.key);
            if (FileSystemEntity.typeSync(compPath, followLinks: false) ==
                FileSystemEntityType.file) {
              if (_digestFileLf(compPath) != comp.value) {
                throw FormatException(
                  'Managed skill file "$compPath" changed concurrently before removal.',
                );
              }
              File(compPath).deleteSync();
              totalWrites++;
            }
          }
          final skillDir = Directory(skillDirPath);
          if (FileSystemEntity.typeSync(skillDirPath, followLinks: false) ==
                  FileSystemEntityType.directory &&
              skillDir.listSync().isEmpty) {
            skillDir.deleteSync();
          }
        }
        if (rp.receiptExists &&
            FileSystemEntity.typeSync(rp.receiptPath, followLinks: false) ==
                FileSystemEntityType.file) {
          File(rp.receiptPath).deleteSync();
          totalWrites++;
        }
        final rootDir = Directory(rp.absRoot);
        if (FileSystemEntity.typeSync(rp.absRoot, followLinks: false) ==
                FileSystemEntityType.directory &&
            rootDir.listSync().isEmpty) {
          rootDir.deleteSync();
        }
      }

      if (agentsNeedsChange) {
        final agentsPath = _joinPath(projectRoot, _agentsFileName);
        if (agentsPlan.deleteFile) {
          _deleteFileWithCheck(
            targetPath: agentsPath,
            expectedOriginalBytes: agentsPlan.originalBytes,
            label: 'Project instructions "$_agentsFileName"',
          );
        } else {
          _replaceFileAtomicallyWithCheck(
            targetPath: agentsPath,
            expectedOriginalBytes: agentsPlan.originalBytes,
            newBytes: agentsPlan.desiredBytes!,
            label: 'Project instructions "$_agentsFileName"',
          );
        }
        totalWrites++;
      }

      if (hookNeedsChange) {
        _applyClaudeHookPlan(projectRoot, hookPlan);
        totalWrites++;
      }

      final projectReceiptPath = _joinPath(
        projectRoot,
        _projectReceiptFileName,
      );
      if (FileSystemEntity.typeSync(projectReceiptPath, followLinks: false) ==
          FileSystemEntityType.file) {
        File(projectReceiptPath).deleteSync();
        totalWrites++;
      }

      _deleteFileIfExists(journalPath);
    } on FormatException catch (error) {
      return _setupError(
        code: 1,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: 'setup',
          rule: 'setup.conflict',
          reason: error.message,
          repair: 'Inspect the concurrent change and re-run dandori setup --uninstall.',
        ),
      );
    } on FileSystemException catch (error) {
      return _setupError(
        code: 3,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: error.path ?? 'setup',
          rule: 'setup.io',
          reason: error.message,
          repair: 'Resolve the filesystem fault and re-run dandori setup --uninstall.',
        ),
      );
    }

    final data = <String, Object?>{
      'operation': 'uninstall',
      'dryRun': false,
      'roots': [for (final rp in rootPlans) rp.relRoot],
      'destinations': allDestinations,
      'instructions': instructionsPayload,
      'localFiles': const [_projectReceiptFileName],
      'writes': totalWrites,
      'notice': notice,
    };
    return (
      code: 0,
      out: jsonRequested
          ? '${jsonEncode({'ok': true, 'data': data, 'errors': const <Object>[]})}\n'
          : _renderSetupPlain(data),
      err: '',
    );
  }

  if (dryRun) {
    return executeUninstall();
  }
  return _withProjectSetupLock(
    projectRoot: projectRoot,
    jsonRequested: jsonRequested,
    action: executeUninstall,
  );
}

void _applyClaudeHookPlan(String projectRoot, ClaudeHookPlan plan) {
  final settingsPath = _joinSegments(projectRoot, const [
    '.claude',
    'settings.local.json',
  ]);
  if (plan.deleteFile) {
    _deleteFileWithCheck(
      targetPath: settingsPath,
      expectedOriginalBytes: plan.originalBytes,
      label: 'Claude local settings "$claudeSettingsRelPath"',
    );
    final claudeDir = Directory(_joinPath(projectRoot, '.claude'));
    if (FileSystemEntity.typeSync(claudeDir.path, followLinks: false) ==
            FileSystemEntityType.directory &&
        claudeDir.listSync().isEmpty) {
      claudeDir.deleteSync();
    }
    return;
  }
  _replaceFileAtomicallyWithCheck(
    targetPath: settingsPath,
    expectedOriginalBytes: plan.originalBytes,
    newBytes: plan.desiredBytes!,
    label: 'Claude local settings "$claudeSettingsRelPath"',
  );
}
