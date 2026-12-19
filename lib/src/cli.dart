import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../dandori.dart';
import 'checks.dart' show defaultCheckRegistry;
import 'engine.dart'
    show engineValueOptions, isHelpRequested, renderWorkflowHelp;
import 'integrity.dart';
import 'store.dart' show StorageException;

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
/// behavior to [runDandori]. Unexpected exceptions are mapped to documented
/// exit codes (3 for storage or I/O failures, 1 otherwise).
Future<int> runCli(
  List<String> arguments, {
  Directory? workingDirectory,
  Terminal terminal = const StdioTerminal(),
  DateTime Function()? now,
  Store Function(String root)? openStore,
  Future<List<int>> Function(String path)? readText,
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

    final extracted = extractRootFlag(arguments, workflow: defaultWorkflow);
    if (extracted.error != null) {
      return await emit(
        _cliError(code: 2, json: jsonRequested, diagnostic: extracted.error!),
      );
    }

    final forwarded = extracted.forwarded!;
    if (isHelpRequested(forwarded, defaultWorkflow)) {
      return await emit((
        code: 0,
        out: renderWorkflowHelp(defaultWorkflow, defaultCheckRegistry),
        err: '',
      ));
    }
    if (forwarded.isEmpty) {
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

    final String rootPath;
    if (extracted.root != null) {
      rootPath = _resolveAgainstCwd(cwd, extracted.root!);
    } else {
      final discovered = findNearestStoreRoot(cwd);
      if (discovered == null) {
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
      rootPath = discovered.path;
    }

    final store = (openStore ?? markdownStore)(rootPath);
    final result = await runDandori(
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
