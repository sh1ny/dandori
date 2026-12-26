import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../dandori.dart';
import 'checks.dart' show ChildReceiptFailure, defaultCheckRegistry;
import 'configuration.dart' show WorkflowComposer;
import 'engine.dart'
    show engineValueOptions, isHelpRequested, renderWorkflowHelp;
import 'preference.dart';
import 'prime.dart';
import 'setup.dart';
import 'store.dart' show MarkdownStore, StorageException;
import 'workflow_loader.dart' show ConfiguredWorkflowRunner;

const List<String> _hostHelpCommands = [
  '  prime          Brief an agent on rules, identity, and live work [--person <PERSON>] [--json] | [--session]',
  '  setup          Manage agent skills, project setup, and saved person [--help]',
];

class StdioTerminal implements Terminal {
  const StdioTerminal();

  @override
  bool get interactive =>
      stdin.hasTerminal && stdout.hasTerminal && stderr.hasTerminal;

  @override
  Future<String?> confirm(String prompt) async {
    stderr.write(prompt);
    await stderr.flush();
    return stdin.readLineSync(encoding: utf8);
  }
}

/// Extracted host-level CLI flags (`--root`, repeatable `--patch`, repeatable
/// `--plugin ID=ABSOLUTE_PATH`) and remaining command arguments.
typedef ExtractedHostFlags = ({
  String? root,
  List<String> patches,
  Map<String, String> plugins,
  List<String>? forwarded,
  Diagnostic? error,
});

/// Thin native CLI host: parses host flags (`--root`, `--patch`, `--plugin`),
/// discovers the nearest `.dandori` ancestor, loads the effective YAML
/// workflow and patches via [loadWorkflow], wires native stdio/file adapters,
/// and delegates all workflow behavior to the loaded [ConfiguredWorkflow].
/// Unexpected exceptions are mapped to documented exit codes (3 for storage or
/// I/O failures, 2 for CLI usage, 1 otherwise).
Future<int> runCli(
  List<String> arguments, {
  Directory? workingDirectory,
  WorkflowComposer compose = composeDiskWorkflow,
  Terminal terminal = const StdioTerminal(),
  DateTime Function()? now,
  Store Function(String root)? openStore,
  Future<List<int>> Function(String path)? readText,
  String? Function()? resolveConfigDir,
  StringSink? outSink,
  StringSink? errSink,
}) async {
  final jsonRequested = arguments.contains('--json');

  Future<int> emit(Result result) async {
    await _writeResult(result, outSink: outSink, errSink: errSink);
    return result.code;
  }

  try {
    final cwd = (workingDirectory ?? Directory.current).absolute;

    final extracted = extractHostFlags(arguments);
    if (extracted.error != null) {
      return await emit(
        _cliError(code: 2, json: jsonRequested, diagnostic: extracted.error!),
      );
    }

    final forwarded = extracted.forwarded!;
    final patchArgs = extracted.patches;
    final pluginGrants = extracted.plugins;

    final isSetup = forwarded.isNotEmpty && forwarded.first == 'setup';
    final isPrime = forwarded.isNotEmpty && forwarded.first == 'prime';

    if (isSetup) {
      if (_isSetupHelpRequested(forwarded)) {
        return await emit((code: 0, out: setupHelpText, err: ''));
      }
      final prefMode = _parseSetupPreferenceArgs(
        forwarded,
        hasProjectHostFlags:
            extracted.root != null ||
            patchArgs.isNotEmpty ||
            pluginGrants.isNotEmpty,
      );
      if (prefMode != null) {
        if (prefMode.error != null) {
          return await emit(
            _cliError(
              code: 2,
              json: prefMode.json,
              diagnostic: prefMode.error!,
            ),
          );
        }
        final result = await runPersonPreferenceSetup(
          clear: prefMode.clear,
          person: prefMode.person,
          dryRun: prefMode.dryRun,
          json: prefMode.json,
          userConfigDir: (resolveConfigDir ?? resolveUserConfigDir)(),
        );
        return await emit(result);
      }
    }

    final helpRequested =
        !isSetup && isHelpRequested(forwarded, defaultWorkflow);

    if (isPrime && !helpRequested) {
      final primeArgs = _parsePrimeArgs(
        forwarded,
        hasPatchOrPlugin: patchArgs.isNotEmpty || pluginGrants.isNotEmpty,
      );
      if (primeArgs.error != null) {
        return await emit(
          _cliError(
            code: 2,
            json: primeArgs.json,
            diagnostic: primeArgs.error!,
          ),
        );
      }
      final result = await _runPrimeHost(
        cwd: cwd,
        explicitRoot: extracted.root,
        patchArgs: patchArgs,
        pluginGrants: pluginGrants,
        primeArgs: primeArgs,
        compose: compose,
        openStore: openStore,
        resolveConfigDir: resolveConfigDir ?? resolveUserConfigDir,
      );
      return await emit(result);
    }

    String? rootPath;
    if (extracted.root != null) {
      rootPath = _resolveAgainstCwd(cwd, extracted.root!);
    } else {
      final discovered = findNearestStoreRoot(cwd);
      if (discovered != null) {
        rootPath = discovered.path;
      }
    }

    // General help outside a store with no explicit layers uses the shipped
    // default workflow and starts no plugin.
    if (helpRequested &&
        rootPath == null &&
        patchArgs.isEmpty &&
        pluginGrants.isEmpty) {
      return await emit((
        code: 0,
        out: renderWorkflowHelp(
          defaultWorkflow,
          defaultCheckRegistry,
          hostCommands: _hostHelpCommands,
        ),
        err: '',
      ));
    }

    if (!helpRequested && forwarded.isEmpty) {
      return await emit(
        _cliError(
          code: 2,
          json: jsonRequested,
          diagnostic: const Diagnostic(
            location: 'cli',
            rule: 'cli.usage',
            reason: 'Missing command.',
            repair: 'Run "dandori <command> [options]".',
          ),
        ),
      );
    }

    if (!helpRequested && !isSetup && rootPath == null) {
      return await emit(
        _cliError(
          code: 1,
          json: jsonRequested,
          diagnostic: Diagnostic(
            location: cwd.path,
            rule: 'store.not_found',
            reason:
                'No ".dandori" store found in "${cwd.path}" or any parent directory.',
            repair: 'Run inside an existing project or pass "--root <dir>" when creating the first plan.',
          ),
        ),
      );
    }

    // Read optional project configuration (.dandori/workflow.yaml) without
    // ever following a symbolic link or junction. Project-wide uninstall never
    // loads workflows or patches.
    final configRoot = rootPath ?? cwd.path;
    final isSetupUninstall = isSetup && forwarded.contains('--uninstall');
    if (isSetupUninstall && (patchArgs.isNotEmpty || pluginGrants.isNotEmpty)) {
      return await emit(
        _cliError(
          code: 2,
          json: jsonRequested,
          diagnostic: const Diagnostic(
            location: 'setup',
            field: 'uninstall',
            rule: 'cli.usage',
            reason: 'Option "--uninstall" cannot be combined with "--patch" or "--plugin".',
            repair: 'Run "dandori setup --uninstall [--dry-run] [--json] [--root <dir>]".',
          ),
        ),
      );
    }
    WorkflowSource? projectSource;
    String? projectDiskPath;
    if (!isSetupUninstall && (rootPath != null || isSetup)) {
      projectSource = await _readProjectWorkflow(configRoot);
      if (projectSource != null) {
        projectDiskPath = projectSource.name;
      }
    }

    // Read explicit --patch layers in command-line order relative to cwd.
    final resolvedPatches = <({String displayName, String fullPath})>[];
    final patchSources = <WorkflowSource>[];
    for (final rawPatch in patchArgs) {
      final fullPath = _resolveAgainstCwd(cwd, rawPatch);
      final bytes = await _readExplicitPatch(rawPatch, fullPath);
      resolvedPatches.add((displayName: rawPatch, fullPath: fullPath));
      patchSources.add((name: rawPatch, bytes: bytes));
    }

    if (isSetup) {
      final result = await runSetupCommand(
        arguments: forwarded,
        projectRoot: configRoot,
        projectSource: projectSource,
        projectDiskPath: projectDiskPath,
        patches: [
          for (var i = 0; i < patchSources.length; i++)
            (source: patchSources[i], fullPath: resolvedPatches[i].fullPath),
        ],
        compose: compose,
      );
      return await emit(result);
    }

    final capturedRootPath = rootPath;
    final hadProjectSource = projectSource != null;
    Future<List<WorkflowSource>> rereadSources(
      List<BoundDiskSkillResource> boundResources,
    ) async {
      final list = <WorkflowSource>[];
      if (capturedRootPath != null) {
        final currentProject = await _readProjectWorkflow(capturedRootPath);
        if (currentProject != null) {
          list.add(currentProject);
        } else if (hadProjectSource) {
          throw StorageException(
            'Project workflow ".dandori/workflow.yaml" was removed before commit.',
            location: _joinPath(
              _joinPath(capturedRootPath, '.dandori'),
              'workflow.yaml',
            ),
          );
        }
      }
      for (final p in resolvedPatches) {
        final bytes = await _readExplicitPatch(p.displayName, p.fullPath);
        list.add((name: p.displayName, bytes: bytes));
      }
      for (final entry in boundResources) {
        list.add(
          await rereadDiskSkillResource(entry.resourcePath, entry.location),
        );
      }
      return list;
    }

    final ConfiguredWorkflow configured;
    try {
      configured = await loadDiskWorkflow(
        project: projectSource,
        projectDiskPath: projectDiskPath,
        patches: [
          for (var i = 0; i < patchSources.length; i++)
            (source: patchSources[i], fullPath: resolvedPatches[i].fullPath),
        ],
        comparison: rootPath != null ? gitComparison(rootPath) : null,
        plugins: pluginGrants,
        projectRoot: rootPath,
        compose: compose,
        rereadSources: rereadSources,
      );
    } on FormatException catch (error) {
      final fallbackLocation =
          projectSource?.name ??
          (patchSources.isNotEmpty ? patchSources.last.name : 'workflow');
      return await emit(
        _cliError(
          code: 1,
          json: jsonRequested,
          diagnostic: Diagnostic(
            location: fallbackLocation,
            rule: 'workflow.invalid',
            reason: error.message,
            repair: 'Fix the workflow configuration, patch layers, or plugin grants and retry.',
          ),
        ),
      );
    }

    if (isHelpRequested(forwarded, configured.codec.workflow)) {
      final runner = configured is ConfiguredWorkflowRunner ? configured : null;
      return await emit((
        code: 0,
        out: renderWorkflowHelp(
          configured.codec.workflow,
          runner?.registry ?? defaultCheckRegistry,
          hostCommands: _hostHelpCommands,
        ),
        err: '',
      ));
    }

    final effectiveRoot = rootPath!;
    final store = openStore != null
        ? openStore(effectiveRoot)
        : MarkdownStore(effectiveRoot, codec: configured.codec);
    final result = await configured.run(
      forwarded,
      store: store,
      now: now ?? () => DateTime.now().toUtc(),
      terminal: terminal,
      readText: readText ?? (path) => _readNativeText(cwd, path),
    );
    return await emit(result);
  } on StorageException catch (error) {
    return emit(
      _cliError(
        code: 3,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: error.location,
          rule: 'store.io',
          reason: error.message,
          repair: 'Retry once the storage conflict or lock clears.',
        ),
      ),
    );
  } on FileSystemException catch (error) {
    return emit(
      _cliError(
        code: 3,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: error.path ?? 'store',
          rule: 'store.io',
          reason: error.message,
          repair: 'Check filesystem permissions and retry.',
        ),
      ),
    );
  } on IOException catch (error) {
    return emit(
      _cliError(
        code: 3,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: 'store',
          rule: 'store.io',
          reason: '$error',
          repair: 'Check I/O state and retry.',
        ),
      ),
    );
  } catch (error) {
    return emit(
      _cliError(
        code: 1,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: 'cli',
          rule: 'cli.internal_error',
          reason: 'Unexpected internal error: $error',
          repair: 'Inspect inputs and store state, then retry.',
        ),
      ),
    );
  }
}

Future<WorkflowSource?> _readProjectWorkflow(String rootPath) async {
  final dandoriPath = _joinPath(rootPath, '.dandori');
  final dandoriType = FileSystemEntity.typeSync(
    dandoriPath,
    followLinks: false,
  );
  if (dandoriType == FileSystemEntityType.link) {
    throw StorageException(
      'Store directory "$dandoriPath" must not be a symbolic link or junction.',
      location: dandoriPath,
    );
  }
  if (dandoriType == FileSystemEntityType.notFound) {
    return null;
  }
  if (dandoriType != FileSystemEntityType.directory) {
    throw StorageException(
      'Store path "$dandoriPath" exists and is not a directory.',
      location: dandoriPath,
    );
  }

  final workflowPath = _joinPath(dandoriPath, 'workflow.yaml');
  final workflowType = FileSystemEntity.typeSync(
    workflowPath,
    followLinks: false,
  );
  if (workflowType == FileSystemEntityType.link) {
    throw StorageException(
      'Project workflow "$workflowPath" must not be a symbolic link.',
      location: workflowPath,
    );
  }
  if (workflowType == FileSystemEntityType.notFound) {
    return null;
  }
  if (workflowType != FileSystemEntityType.file) {
    throw StorageException(
      'Project workflow "$workflowPath" is not a regular file.',
      location: workflowPath,
    );
  }

  final bytes = await File(workflowPath).readAsBytes();
  return (name: workflowPath, bytes: bytes);
}

Future<List<int>> _readExplicitPatch(
  String displayName,
  String fullPath,
) async {
  final type = FileSystemEntity.typeSync(fullPath, followLinks: true);
  if (type == FileSystemEntityType.notFound) {
    throw StorageException(
      'Patch file "$displayName" was not found at "$fullPath".',
      location: displayName,
    );
  }
  if (type != FileSystemEntityType.file) {
    throw StorageException(
      'Patch path "$displayName" is not a readable file.',
      location: displayName,
    );
  }
  return File(fullPath).readAsBytes();
}

/// Walks upward from [start] to find the nearest ancestor containing a real
/// `.dandori` directory (without following links). Throws [StorageException]
/// if a linked `.dandori` directory is encountered.
Directory? findNearestStoreRoot(Directory start) {
  var current = start.absolute;
  while (true) {
    final candidate = _joinPath(current.path, '.dandori');
    final type = FileSystemEntity.typeSync(candidate, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      return current;
    }
    if (type == FileSystemEntityType.link) {
      throw StorageException(
        'Store directory "$candidate" must not be a symbolic link or junction.',
        location: candidate,
      );
    }
    final parent = current.parent;
    if (parent.path == current.path) {
      return null;
    }
    current = parent;
  }
}

/// Extracts `--root <dir>`, repeatable `--patch <file>`, and repeatable
/// `--plugin <ID=ABSOLUTE_PATH>` when they appear in option position, without
/// consuming them when they appear as values of other value-taking options.
ExtractedHostFlags extractHostFlags(List<String> args, {Workflow? workflow}) {
  final valueOptions = {
    ...engineValueOptions(workflow ?? defaultWorkflow),
    'default-person',
  };
  const hostOrFlagTokens = {
    '--root',
    '--patch',
    '--plugin',
    '--json',
    '--dry-run',
    '--help',
    '-h',
    '--default-person',
    '--clear-person',
    '--uninstall',
    '--session',
    '--no-session-hook',
    '--session-hook',
  };
  const booleanFlags = {
    'json',
    'dry-run',
    'help',
    'clear-person',
    'uninstall',
    'session',
    'no-session-hook',
    'session-hook',
  };

  ExtractedHostFlags fail(String field, String reason, String repair) => (
    root: null,
    patches: const [],
    plugins: const {},
    forwarded: null,
    error: Diagnostic(
      location: 'cli',
      field: field,
      rule: 'cli.usage',
      reason: reason,
      repair: repair,
    ),
  );

  String? root;
  final patches = <String>[];
  final plugins = <String, String>{};
  final forwarded = <String>[];

  var i = 0;
  while (i < args.length) {
    final token = args[i];
    if (token == '--root') {
      if (i + 1 >= args.length) {
        return fail(
          'root',
          'Option "--root" requires a directory path.',
          'Pass "--root <directory>".',
        );
      }
      if (root != null) {
        return fail(
          'root',
          'Option "--root" cannot be repeated.',
          'Pass "--root" at most once.',
        );
      }
      final value = args[i + 1];
      if (value.trim().isEmpty) {
        return fail(
          'root',
          'Option "--root" must be a nonblank directory path.',
          'Pass a nonblank path to "--root".',
        );
      }
      root = value;
      i += 2;
      continue;
    }

    if (token == '--patch') {
      if (i + 1 >= args.length) {
        return fail(
          'patch',
          'Option "--patch" requires a file path.',
          'Pass "--patch <file>".',
        );
      }
      final value = args[i + 1];
      if (value.trim().isEmpty) {
        return fail(
          'patch',
          'Option "--patch" must be a nonblank file path.',
          'Pass a nonblank file path to "--patch".',
        );
      }
      patches.add(value);
      i += 2;
      continue;
    }

    if (token == '--plugin') {
      if (i + 1 >= args.length) {
        return fail(
          'plugin',
          'Option "--plugin" requires ID=ABSOLUTE_PATH.',
          'Pass "--plugin <ID=ABSOLUTE_PATH>".',
        );
      }
      final value = args[i + 1];
      final eq = value.indexOf('=');
      if (eq <= 0 || eq == value.length - 1) {
        return fail(
          'plugin',
          'Invalid "--plugin" value "$value"; expected ID=ABSOLUTE_PATH.',
          'Pass "--plugin <ID=ABSOLUTE_PATH>".',
        );
      }
      final id = value.substring(0, eq);
      final execPath = value.substring(eq + 1);
      if (id.trim().isEmpty || execPath.trim().isEmpty) {
        return fail(
          'plugin',
          'Invalid "--plugin" value "$value"; provider ID and path must be nonblank.',
          'Pass "--plugin <ID=ABSOLUTE_PATH>".',
        );
      }
      if (plugins.containsKey(id)) {
        return fail(
          'plugin',
          'Duplicate "--plugin" grant for provider "$id".',
          'Grant each plugin provider ID at most once per invocation.',
        );
      }
      plugins[id] = execPath;
      i += 2;
      continue;
    }

    forwarded.add(token);
    if (token.startsWith('--') && token.length > 2) {
      final name = token.substring(2);
      if (valueOptions.contains(name) && i + 1 < args.length) {
        forwarded.add(args[i + 1]);
        i += 2;
        continue;
      }
      if (!booleanFlags.contains(name) &&
          i + 1 < args.length &&
          !hostOrFlagTokens.contains(args[i + 1])) {
        forwarded.add(args[i + 1]);
        i += 2;
        continue;
      }
    }
    i++;
  }

  return (
    root: root,
    patches: List<String>.unmodifiable(patches),
    plugins: Map<String, String>.unmodifiable(plugins),
    forwarded: forwarded,
    error: null,
  );
}

/// Extracts `--root <dir>` when it appears in option position, without
/// consuming `--root` when it is the argument value of another value-taking
/// option defined by [engineValueOptions].
({String? root, List<String>? forwarded, Diagnostic? error}) extractRootFlag(
  List<String> args, {
  Workflow? workflow,
}) {
  final valueOptions = engineValueOptions(workflow ?? defaultWorkflow);

  String? root;
  final forwarded = <String>[];
  var i = 0;
  while (i < args.length) {
    final token = args[i];
    if (token == '--root') {
      if (i + 1 >= args.length) {
        return (
          root: null,
          forwarded: null,
          error: const Diagnostic(
            location: 'cli',
            field: 'root',
            rule: 'cli.usage',
            reason: 'Option "--root" requires a directory path.',
            repair: 'Pass "--root <directory>".',
          ),
        );
      }
      if (root != null) {
        return (
          root: null,
          forwarded: null,
          error: const Diagnostic(
            location: 'cli',
            field: 'root',
            rule: 'cli.usage',
            reason: 'Option "--root" cannot be repeated.',
            repair: 'Pass "--root" at most once.',
          ),
        );
      }
      final value = args[i + 1];
      if (value.trim().isEmpty) {
        return (
          root: null,
          forwarded: null,
          error: const Diagnostic(
            location: 'cli',
            field: 'root',
            rule: 'cli.usage',
            reason: 'Option "--root" must be a nonblank directory path.',
            repair: 'Pass a nonblank path to "--root".',
          ),
        );
      }
      root = value;
      i += 2;
      continue;
    }

    forwarded.add(token);
    if (token.startsWith('--') &&
        token.length > 2 &&
        valueOptions.contains(token.substring(2)) &&
        i + 1 < args.length) {
      forwarded.add(args[i + 1]);
      i += 2;
      continue;
    }
    i++;
  }
  return (root: root, forwarded: forwarded, error: null);
}

Future<List<int>> _readNativeText(Directory cwd, String path) async {
  if (path == '-') {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stdin) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }
  final resolved = _resolveAgainstCwd(cwd, path);
  return File(resolved).readAsBytes();
}

String _resolveAgainstCwd(Directory cwd, String inputPath) {
  final file = File(inputPath);
  if (file.isAbsolute) return file.path;
  return _joinPath(cwd.path, inputPath);
}

String _joinPath(String a, String b) {
  final sep = Platform.pathSeparator;
  if (a.endsWith('/') || a.endsWith(r'\')) {
    return '$a$b';
  }
  return '$a$sep$b';
}

Result _cliError({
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

Future<void> _writeResult(
  Result result, {
  StringSink? outSink,
  StringSink? errSink,
}) async {
  if (result.out.isNotEmpty) {
    if (outSink != null) {
      outSink.write(result.out);
    } else {
      stdout.write(result.out);
      await stdout.flush();
    }
  }
  if (result.err.isNotEmpty) {
    if (errSink != null) {
      errSink.write(result.err);
    } else {
      stderr.write(result.err);
      await stderr.flush();
    }
  }
}

bool _isSetupHelpRequested(List<String> forwarded) {
  var i = 1;
  while (i < forwarded.length) {
    final token = forwarded[i];
    if (token == '--help' || token == '-h') return true;
    if ((token == '--agent' || token == '--default-person') &&
        i + 1 < forwarded.length) {
      i += 2;
      continue;
    }
    i++;
  }
  return false;
}

typedef _SetupPreferenceArgs = ({
  bool clear,
  String? person,
  bool dryRun,
  bool json,
  Diagnostic? error,
});

_SetupPreferenceArgs? _parseSetupPreferenceArgs(
  List<String> forwarded, {
  required bool hasProjectHostFlags,
}) {
  var sawDefaultPerson = false;
  var sawClearPerson = false;
  var i = 1;
  while (i < forwarded.length) {
    final token = forwarded[i];
    if (token == '--default-person') {
      sawDefaultPerson = true;
      i += (i + 1 < forwarded.length) ? 2 : 1;
      continue;
    }
    if (token == '--clear-person') {
      sawClearPerson = true;
      i++;
      continue;
    }
    if (token == '--agent' && i + 1 < forwarded.length) {
      i += 2;
      continue;
    }
    i++;
  }
  if (!sawDefaultPerson && !sawClearPerson) {
    return null;
  }

  final jsonRequested = forwarded.contains('--json');
  _SetupPreferenceArgs fail(String field, String reason, String repair) => (
    clear: false,
    person: null,
    dryRun: false,
    json: jsonRequested,
    error: Diagnostic(
      location: 'setup',
      field: field,
      rule: 'cli.usage',
      reason: reason,
      repair: repair,
    ),
  );

  if (hasProjectHostFlags) {
    return fail(
      'setup',
      'Account person preference options cannot be combined with project options (--root, --patch, --plugin).',
      'Run "dandori setup --default-person <NAME>" or "dandori setup --clear-person" without project options.',
    );
  }

  String? person;
  var clear = false;
  var dryRun = false;
  var json = false;
  var idx = 1;
  while (idx < forwarded.length) {
    final token = forwarded[idx];
    if (token == '--default-person') {
      if (clear) {
        return fail(
          'default-person',
          'Options "--default-person" and "--clear-person" are mutually exclusive.',
          'Pass either "--default-person <NAME>" or "--clear-person".',
        );
      }
      if (person != null) {
        return fail(
          'default-person',
          'Option "--default-person" cannot be repeated.',
          'Pass "--default-person" at most once.',
        );
      }
      if (idx + 1 >= forwarded.length) {
        return fail(
          'default-person',
          'Option "--default-person" requires a person name.',
          'Pass "--default-person <NAME>".',
        );
      }
      person = forwarded[idx + 1];
      idx += 2;
      continue;
    }
    if (token == '--clear-person') {
      if (person != null) {
        return fail(
          'clear-person',
          'Options "--default-person" and "--clear-person" are mutually exclusive.',
          'Pass either "--default-person <NAME>" or "--clear-person".',
        );
      }
      if (clear) {
        return fail(
          'clear-person',
          'Option "--clear-person" cannot be repeated.',
          'Pass "--clear-person" at most once.',
        );
      }
      clear = true;
      idx++;
      continue;
    }
    if (token == '--dry-run') {
      if (dryRun) {
        return fail(
          'dry-run',
          'Option "--dry-run" cannot be repeated.',
          'Pass "--dry-run" at most once.',
        );
      }
      dryRun = true;
      idx++;
      continue;
    }
    if (token == '--json') {
      if (json) {
        return fail(
          'json',
          'Option "--json" cannot be repeated.',
          'Pass "--json" at most once.',
        );
      }
      json = true;
      idx++;
      continue;
    }
    return fail(
      'setup',
      'Option "$token" cannot be combined with account person preference options.',
      'Use only "--dry-run" and "--json" with "--default-person" or "--clear-person".',
    );
  }

  return (
    clear: clear,
    person: person,
    dryRun: dryRun,
    json: json,
    error: null,
  );
}

typedef _PrimeArgs = ({
  String? person,
  bool json,
  bool session,
  Diagnostic? error,
});

_PrimeArgs _parsePrimeArgs(
  List<String> forwarded, {
  required bool hasPatchOrPlugin,
}) {
  final jsonRequested = forwarded.contains('--json');
  _PrimeArgs fail(String field, String reason, String repair) => (
    person: null,
    json: jsonRequested,
    session: false,
    error: Diagnostic(
      location: 'prime',
      field: field,
      rule: 'cli.usage',
      reason: reason,
      repair: repair,
    ),
  );

  String? person;
  var json = false;
  var session = false;
  var i = 1;
  while (i < forwarded.length) {
    final token = forwarded[i];
    if (token == '--person') {
      if (person != null) {
        return fail(
          'person',
          'Option "--person" cannot be repeated.',
          'Pass "--person" at most once.',
        );
      }
      if (i + 1 >= forwarded.length) {
        return fail(
          'person',
          'Option "--person" requires a person name.',
          'Pass "--person <NAME>".',
        );
      }
      person = forwarded[i + 1];
      i += 2;
      continue;
    }
    if (token == '--json') {
      if (json) {
        return fail(
          'json',
          'Option "--json" cannot be repeated.',
          'Pass "--json" at most once.',
        );
      }
      json = true;
      i++;
      continue;
    }
    if (token == '--session') {
      if (session) {
        return fail(
          'session',
          'Option "--session" cannot be repeated.',
          'Pass "--session" at most once.',
        );
      }
      session = true;
      i++;
      continue;
    }
    return fail(
      'prime',
      'Unexpected argument "$token" for prime.',
      'Run "dandori prime [--person <NAME>] [--json]" or "dandori prime --session".',
    );
  }

  if (session) {
    if (json || person != null || hasPatchOrPlugin) {
      return fail(
        'session',
        'Option "--session" cannot be combined with "--json", "--person", "--patch", or "--plugin".',
        'Run "dandori prime --session" by itself.',
      );
    }
  }

  if (person != null) {
    final nameError = validatePersonName(
      person,
      location: 'prime',
      field: 'person',
      rule: 'cli.usage',
    );
    if (nameError != null) {
      return (person: null, json: json, session: false, error: nameError);
    }
  }

  return (person: person, json: json, session: session, error: null);
}

Future<Result> _runPrimeHost({
  required Directory cwd,
  required String? explicitRoot,
  required List<String> patchArgs,
  required Map<String, String> pluginGrants,
  required _PrimeArgs primeArgs,
  required WorkflowComposer compose,
  required Store Function(String root)? openStore,
  required String? Function() resolveConfigDir,
}) async {
  Future<Result> execute() async {
    String? resolvedPerson;
    String personSource;
    final warnings = <Diagnostic>[];
    if (primeArgs.person != null) {
      resolvedPerson = primeArgs.person;
      personSource = 'explicit';
    } else {
      final pref = readPersonPreference(resolveConfigDir());
      if (pref.error != null) {
        final code = pref.error!.rule == 'preference.io' ? 3 : 1;
        return _cliError(
          code: code,
          json: primeArgs.json,
          diagnostic: pref.error!,
        );
      }
      if (pref.warning != null) {
        warnings.add(pref.warning!);
      }
      resolvedPerson = pref.person;
      personSource = resolvedPerson != null ? 'saved' : 'ask';
    }

    String? rootPath;
    if (explicitRoot != null) {
      rootPath = _resolveAgainstCwd(cwd, explicitRoot);
      final rootType = FileSystemEntity.typeSync(rootPath, followLinks: false);
      if (rootType == FileSystemEntityType.file) {
        throw StorageException(
          'Root path "$rootPath" is a file, not a directory.',
          location: rootPath,
        );
      }
    } else {
      rootPath = findNearestStoreRoot(cwd)?.path;
    }

    WorkflowSource? projectSource;
    String? projectDiskPath;
    if (rootPath != null) {
      projectSource = await _readProjectWorkflow(rootPath);
      if (projectSource != null) {
        projectDiskPath = projectSource.name;
      }
    }

    final resolvedPatches = <({String displayName, String fullPath})>[];
    final patchSources = <WorkflowSource>[];
    for (final rawPatch in patchArgs) {
      final fullPath = _resolveAgainstCwd(cwd, rawPatch);
      final bytes = await _readExplicitPatch(rawPatch, fullPath);
      resolvedPatches.add((displayName: rawPatch, fullPath: fullPath));
      patchSources.add((name: rawPatch, bytes: bytes));
    }

    final ConfiguredWorkflow configured;
    try {
      configured = await loadDiskWorkflow(
        project: projectSource,
        projectDiskPath: projectDiskPath,
        patches: [
          for (var i = 0; i < patchSources.length; i++)
            (source: patchSources[i], fullPath: resolvedPatches[i].fullPath),
        ],
        comparison: rootPath != null ? gitComparison(rootPath) : null,
        plugins: pluginGrants,
        projectRoot: rootPath,
        compose: compose,
      );
    } on FormatException catch (error) {
      final fallbackLocation =
          projectSource?.name ??
          (patchSources.isNotEmpty ? patchSources.last.name : 'workflow');
      return _cliError(
        code: 1,
        json: primeArgs.json,
        diagnostic: Diagnostic(
          location: fallbackLocation,
          rule: 'workflow.invalid',
          reason: error.message,
          repair: 'Fix the workflow configuration, patch layers, or plugin grants and retry.',
        ),
      );
    }

    final bool storePresent;
    if (openStore != null) {
      storePresent = true;
    } else if (rootPath == null) {
      storePresent = false;
    } else {
      final dandoriPath = _joinPath(rootPath, '.dandori');
      storePresent =
          FileSystemEntity.typeSync(dandoriPath, followLinks: false) ==
          FileSystemEntityType.directory;
    }

    final Store? store;
    if (openStore != null) {
      store = openStore(rootPath ?? cwd.path);
    } else if (storePresent) {
      store = MarkdownStore(rootPath!, codec: configured.codec);
    } else {
      store = null;
    }

    final runner = configured is ConfiguredWorkflowRunner ? configured : null;
    try {
      return await runPrime(
        codec: configured.codec,
        registry: runner?.registry ?? defaultCheckRegistry,
        store: store,
        person: resolvedPerson,
        personSource: personSource,
        warnings: warnings,
        json: primeArgs.json,
        session: primeArgs.session,
      );
    } on ChildReceiptFailure catch (error) {
      return _cliError(
        code: 1,
        json: primeArgs.json,
        diagnostic: error.diagnostic,
      );
    }
  }

  final isExactHook = primeArgs.session && explicitRoot == null;
  if (!isExactHook) {
    return execute();
  }

  try {
    final result = await execute();
    if (result.code != 0) {
      return (code: 0, out: '$primeSessionFallbackLine\n', err: '');
    }
    return result;
  } catch (_) {
    return (code: 0, out: '$primeSessionFallbackLine\n', err: '');
  }
}
