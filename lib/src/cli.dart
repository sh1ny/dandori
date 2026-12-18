import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../dandori.dart';
import 'integrity.dart';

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

/// Thin native CLI host: parses `--root`, discovers the nearest `.dandori`
/// ancestor, wires native stdio/file adapters, and delegates all workflow
/// behavior to [runDandori].
Future<int> runCli(
  List<String> arguments, {
  Directory? workingDirectory,
  Terminal terminal = const StdioTerminal(),
  DateTime Function()? now,
}) async {
  final cwd = (workingDirectory ?? Directory.current).absolute;
  final jsonRequested = arguments.contains('--json');

  final extracted = extractRootFlag(arguments, workflow: defaultWorkflow);
  if (extracted.error != null) {
    final result = _cliError(
      code: 2,
      json: jsonRequested,
      diagnostic: extracted.error!,
    );
    await _writeResult(result);
    return result.code;
  }

  final forwarded = extracted.forwarded!;
  if (forwarded.isEmpty) {
    final result = _cliError(
      code: 2,
      json: jsonRequested,
      diagnostic: const Diagnostic(
        location: 'cli',
        rule: 'cli.usage',
        reason: 'Missing command.',
        repair: 'Run "dandori <command> [options]".',
      ),
    );
    await _writeResult(result);
    return result.code;
  }

  final String rootPath;
  if (extracted.root != null) {
    rootPath = _resolveAgainstCwd(cwd, extracted.root!);
  } else {
    final discovered = findNearestStoreRoot(cwd);
    if (discovered == null) {
      final result = _cliError(
        code: 1,
        json: jsonRequested,
        diagnostic: Diagnostic(
          location: cwd.path,
          rule: 'store.not_found',
          reason:
              'No ".dandori" store found in "${cwd.path}" or any parent directory.',
          repair: 'Run inside an existing project or pass "--root <dir>" when creating the first plan.',
        ),
      );
      await _writeResult(result);
      return result.code;
    }
    rootPath = discovered.path;
  }

  final store = markdownStore(rootPath);
  final result = await runDandori(
    forwarded,
    store: store,
    now: now ?? () => DateTime.now().toUtc(),
    terminal: terminal,
    readText: (path) => _readNativeText(cwd, path),
  );
  await _writeResult(result);
  return result.code;
}

/// Walks upward from [start] to find the nearest ancestor containing a real
/// `.dandori` directory (without following links).
Directory? findNearestStoreRoot(Directory start) {
  var current = start.absolute;
  while (true) {
    final candidate = _joinPath(current.path, '.dandori');
    final type = FileSystemEntity.typeSync(candidate, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      return current;
    }
    final parent = current.parent;
    if (parent.path == current.path) {
      return null;
    }
    current = parent;
  }
}

/// Extracts `--root <dir>` when it appears in option position, without
/// consuming `--root` when it is the argument value of another value-taking
/// option (such as `--summary --root` or `--reason --root`).
({String? root, List<String>? forwarded, Diagnostic? error}) extractRootFlag(
  List<String> args, {
  Workflow workflow = defaultWorkflow,
}) {
  final valueOptions = <String>{
    'kind',
    'status',
    'plan',
    'match',
    'person',
    'agent',
    'revision',
    'section',
    'summary',
    'text-file',
    'parent',
    'assignee',
    'design',
    'depends',
    for (final spec in workflow.evidenceFields.values)
      if (spec.cliOption != null) spec.cliOption!,
  };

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

Future<void> _writeResult(Result result) async {
  if (result.out.isNotEmpty) {
    stdout.write(result.out);
    await stdout.flush();
  }
  if (result.err.isNotEmpty) {
    stderr.write(result.err);
    await stderr.flush();
  }
}
