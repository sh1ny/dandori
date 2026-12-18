import 'dart:convert';

import '../dandori.dart';
import 'graph.dart';
import 'integrity.dart';

/// Storage-level failure mapped to exit code 3 by the engine.
class StorageException implements Exception {
  const StorageException(this.message, {this.location = 'store'});

  final String location;
  final String message;

  @override
  String toString() => message;
}

class _ParsedArgs {
  const _ParsedArgs({
    required this.command,
    required this.positionals,
    required this.options,
    required this.multiOptions,
    required this.flags,
  });

  final String command;
  final List<String> positionals;
  final Map<String, String> options;
  final Map<String, List<String>> multiOptions;
  final Set<String> flags;

  bool get json => flags.contains('json');
}

class _UsageError implements Exception {
  const _UsageError(this.message, {this.field});

  final String message;
  final String? field;
}

class DandoriEngine {
  const DandoriEngine({required this.codec});

  final DocumentCodec codec;

  Workflow get workflow => codec.workflow;

  Future<Result> run(
    List<String> arguments, {
    required Store store,
    required DateTime Function() now,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
  }) async {
    final jsonRequested = arguments.contains('--json');
    final _ParsedArgs parsed;
    try {
      parsed = _parseArguments(arguments);
    } on _UsageError catch (error) {
      return _errorResult(
        code: 2,
        json: jsonRequested,
        diagnostics: [
          Diagnostic(
            location: 'cli',
            field: error.field,
            rule: 'cli.usage',
            reason: error.message,
            repair: 'Pass a valid dandori command and required arguments.',
          ),
        ],
      );
    }

    try {
      switch (parsed.command) {
        case 'check':
          return await _runCheck(parsed, store);
        default:
          return _errorResult(
            code: 2,
            json: parsed.json,
            diagnostics: [
              Diagnostic(
                location: 'cli',
                rule: 'cli.unknown_command',
                reason: 'Unknown or unimplemented command "${parsed.command}".',
                repair: 'Use a supported dandori command.',
              ),
            ],
          );
      }
    } on StorageException catch (error) {
      return _errorResult(
        code: 3,
        json: parsed.json,
        diagnostics: [
          Diagnostic(
            location: error.location,
            rule: 'store.io',
            reason: error.message,
            repair: 'Retry once the lock or file conflict clears.',
          ),
        ],
      );
    }
  }

  Future<Result> _runCheck(_ParsedArgs args, Store store) async {
    if (args.positionals.isNotEmpty ||
        args.options.isNotEmpty ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json')) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'check',
            rule: 'cli.usage',
            reason: 'check takes no positional arguments or extra options.',
            repair: 'Run "dandori check" optionally with "--json".',
          ),
        ],
      );
    }

    final graph = await store.locked((snapshot) async {
      return analyzeGraph(snapshot.list(), codec);
    });

    if (!graph.isValid) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: graph.diagnostics,
      );
    }

    if (args.json) {
      return _okJson({'counts': graph.kindCounts});
    }
    final summary = [
      for (final entry in graph.kindCounts.entries)
        '${entry.key}: ${entry.value}',
    ].join(', ');
    return (code: 0, out: 'OK ($summary)\n', err: '');
  }

  Result _okJson(Map<String, Object?> data) => (
    code: 0,
    out: '${jsonEncode({'ok': true, 'data': data, 'errors': const []})}\n',
    err: '',
  );

  Result _errorResult({
    required int code,
    required bool json,
    required List<Diagnostic> diagnostics,
  }) {
    if (json) {
      return (
        code: code,
        out:
            '${jsonEncode({
              'ok': false,
              'data': null,
              'errors': [for (final d in diagnostics) d.toJson()],
            })}\n',
        err: '',
      );
    }
    final buffer = StringBuffer();
    for (final d in diagnostics) {
      buffer.writeln(d.toPlainLine());
    }
    return (code: code, out: '', err: buffer.toString());
  }

  _ParsedArgs _parseArguments(List<String> args) {
    if (args.isEmpty) {
      throw const _UsageError('Missing command.');
    }

    const booleanFlags = {'json', 'dry-run'};
    const singleValueOptions = {
      'kind',
      'status',
      'plan',
      'match',
      'person',
      'agent',
      'revision',
      'reason',
      'review',
      'section',
      'summary',
      'text-file',
      'parent',
      'assignee',
    };
    const multiValueOptions = {'design', 'depends'};

    String? command;
    final positionals = <String>[];
    final options = <String, String>{};
    final multiOptions = <String, List<String>>{};
    final flags = <String>{};

    var i = 0;
    while (i < args.length) {
      final token = args[i];
      if (token.startsWith('--') && token.length > 2) {
        final name = token.substring(2);
        if (booleanFlags.contains(name)) {
          flags.add(name);
          i++;
          continue;
        }
        if (singleValueOptions.contains(name)) {
          if (i + 1 >= args.length) {
            throw _UsageError(
              'Option "--$name" requires a value.',
              field: name,
            );
          }
          if (options.containsKey(name)) {
            throw _UsageError(
              'Option "--$name" cannot be repeated.',
              field: name,
            );
          }
          options[name] = args[i + 1];
          i += 2;
          continue;
        }
        if (multiValueOptions.contains(name)) {
          if (i + 1 >= args.length) {
            throw _UsageError(
              'Option "--$name" requires a value.',
              field: name,
            );
          }
          multiOptions.putIfAbsent(name, () => <String>[]).add(args[i + 1]);
          i += 2;
          continue;
        }
        throw _UsageError('Unknown option "$token".');
      }
      if (command == null) {
        command = token;
      } else {
        positionals.add(token);
      }
      i++;
    }

    if (command == null) {
      throw const _UsageError('Missing command.');
    }
    return _ParsedArgs(
      command: command,
      positionals: positionals,
      options: options,
      multiOptions: multiOptions,
      flags: flags,
    );
  }
}
