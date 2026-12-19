/// Explicit plugin grant validation, single-call JSON-line transport,
/// handshake/framing/size/deadline enforcement, and provider contract
/// registration into [CheckRegistry].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'checks.dart';
import 'configuration.dart';
import 'graph_eval.dart' show PluginCallException;
import 'json_strict.dart';
import 'types.dart';
import 'workflow_loader.dart'
    show parseOutputsContract, parseParamContract, validWorkflowIdPattern;

const Duration defaultPluginTimeout = Duration(seconds: 10);
const int maxPluginRequestBytes = 1048576; // 1 MiB
const int maxPluginStdoutBytes = 1048576; // 1 MiB
const int maxPluginStderrBytes = 65536; // 64 KiB

const List<String> _safeInheritedEnvKeys = [
  'SystemRoot',
  'TEMP',
  'TMP',
  'TMPDIR',
  'HOME',
  'USERPROFILE',
  'LANG',
];

final RegExp _windowsAbsolutePathPattern = RegExp(
  r'^(?:[A-Za-z]:[\\/]|\\\\[^\\/]+[\\/][^\\/]+)',
);
final RegExp _localHandlerNamePattern = RegExp(r'^[A-Za-z][A-Za-z0-9_-]*$');

/// Returns true when [path] targets a Windows command-shell batch script
/// (`.bat` or `.cmd`, case-insensitive, ignoring trailing dots/spaces), which
/// Windows executes through `cmd.exe` even when `runInShell: false`.
bool isWindowsBatchScriptPath(String path) {
  var end = path.length;
  while (end > 0) {
    final code = path.codeUnitAt(end - 1);
    if (code == 0x20 || code == 0x2E) {
      end--;
    } else {
      break;
    }
  }
  final normalized = path.substring(0, end).toLowerCase();
  return normalized.endsWith('.bat') || normalized.endsWith('.cmd');
}

/// Returns true when [path] is a valid, nonblank absolute executable path for
/// the current OS (no relative paths, no control characters, and no `.bat` or
/// `.cmd` batch scripts that implicitly run through `cmd.exe` on Windows).
bool isValidAbsolutePluginPath(String path) {
  if (path.isEmpty || path.trim().isEmpty) return false;
  for (final unit in path.codeUnits) {
    if (unit < 0x20 || unit == 0x7F) return false;
  }
  if (isWindowsBatchScriptPath(path)) return false;
  if (Platform.isWindows) {
    return _windowsAbsolutePathPattern.hasMatch(path);
  }
  return path.startsWith('/');
}

/// Builds the minimal sanitized environment passed to every plugin launch.
Map<String, String> buildPluginEnvironment() => {
  for (final key in _safeInheritedEnvKeys)
    if (Platform.environment[key] case final value?) key: value,
  'DANDORI_PLUGIN': 'dandori-v1',
};

/// Returns an explicit working directory that resolves outside [projectRoot]
/// (if provided) and outside any project checkout.
String defaultPluginWorkingDirectory({
  String? projectRoot,
  Directory? tempDir,
}) {
  String resolveDir(Directory dir) {
    try {
      return dir.resolveSymbolicLinksSync();
    } on FileSystemException {
      return dir.absolute.path;
    }
  }

  final candidate = resolveDir(tempDir ?? Directory.systemTemp);
  if (projectRoot == null) return candidate;

  final resolvedRoot = resolveDir(Directory(projectRoot));
  if (!_isSameOrWithinPath(candidate, resolvedRoot)) {
    return candidate;
  }
  // Fall back to the parent of projectRoot (or filesystem root if already root).
  final parent = Directory(resolvedRoot).parent;
  return resolveDir(parent);
}

bool _isSameOrWithinPath(String path, String root) {
  final normPath = (Platform.isWindows || Platform.isMacOS)
      ? path.toLowerCase()
      : path;
  final normRoot = (Platform.isWindows || Platform.isMacOS)
      ? root.toLowerCase()
      : root;
  if (normPath == normRoot) return true;
  final sep = Platform.pathSeparator;
  final prefix = normRoot.endsWith(sep) ? normRoot : '$normRoot$sep';
  return normPath.startsWith(prefix);
}

/// Resolves symlinks on [rawPath] (or its nearest existing ancestor) and
/// returns true when it resolves to [rootPath] or inside [rootPath].
bool isPathWithinDirectory(String rawPath, String rootPath) {
  String resolveBest(String p) {
    final abs = File(p).absolute.path;
    try {
      return File(abs).resolveSymbolicLinksSync();
    } on FileSystemException {
      try {
        return Directory(abs).resolveSymbolicLinksSync();
      } on FileSystemException {
        final parent = File(abs).parent;
        try {
          final resolvedParent = parent.resolveSymbolicLinksSync();
          final base = abs.substring(parent.path.length);
          if (base.isEmpty) return resolvedParent;
          final sep = Platform.pathSeparator;
          final cleanBase = (base.startsWith('/') || base.startsWith(r'\'))
              ? base.substring(1)
              : base;
          return resolvedParent.endsWith(sep)
              ? '$resolvedParent$cleanBase'
              : '$resolvedParent$sep$cleanBase';
        } on FileSystemException {
          return abs;
        }
      }
    }
  }

  return _isSameOrWithinPath(resolveBest(rawPath), resolveBest(rootPath));
}

/// Sanitizes control characters (including ANSI escapes) from untrusted plugin
/// error strings before surfacing them in diagnostics.
String sanitizePluginMessage(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune < 0x20 || rune == 0x7F) {
      buffer.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// Native OS [PluginHost] backed by `Process.start` with `runInShell: false`
/// and `includeParentEnvironment: false`.
class NativePluginHost implements PluginHost {
  const NativePluginHost();

  @override
  Future<PluginProcess> start(
    String executable, {
    required String workingDirectory,
    required Map<String, String> environment,
  }) async {
    final process = await Process.start(
      executable,
      const [],
      workingDirectory: workingDirectory,
      environment: environment,
      includeParentEnvironment: false,
      runInShell: false,
    );
    return _NativePluginProcess(process);
  }

  @override
  void Function() deadline(Duration duration, void Function() expire) {
    final timer = Timer(duration, expire);
    return timer.cancel;
  }
}

class _NativePluginProcess implements PluginProcess {
  _NativePluginProcess(this._process);

  final Process _process;

  @override
  Stream<List<int>> get stdout => _process.stdout;

  @override
  Stream<List<int>> get stderr => _process.stderr;

  @override
  Future<void> send(List<int> bytes) async {
    _process.stdin.add(bytes);
    await _process.stdin.flush();
  }

  @override
  Future<void> closeInput() async {
    try {
      await _process.stdin.close();
    } catch (_) {
      // Best-effort stdin close on broken pipe or killed child.
    }
  }

  @override
  void kill() {
    _process.kill(ProcessSignal.sigkill);
  }

  @override
  Future<int> get exitCode => _process.exitCode;
}

/// Validates explicit plugin grants for all [requiredProviders], describes each
/// required provider once in declaration order, and returns the qualified
/// [HandlerSpec] entries ready to register into [CheckRegistry].
Future<List<HandlerSpec>> resolveAndDescribePlugins({
  required List<String> requiredProviders,
  required Map<String, String> grants,
  required PluginHost host,
  Duration timeout = defaultPluginTimeout,
  String? projectRoot,
  Directory? tempDir,
}) async {
  if (requiredProviders.isEmpty) return const [];

  // Validate all grants BEFORE launching any executable.
  final resolvedPaths = <String, String>{};
  for (final providerId in requiredProviders) {
    if (!validWorkflowIdPattern.hasMatch(providerId)) {
      throw FormatException('Invalid provider ID "$providerId".');
    }
    final executable = grants[providerId];
    if (executable == null) {
      throw FormatException(
        'Missing required plugin grant for provider "$providerId". Pass --plugin $providerId=<ABSOLUTE_PATH>.',
      );
    }
    if (isWindowsBatchScriptPath(executable)) {
      throw FormatException(
        'Plugin grant for "$providerId" cannot be a shell batch script (.bat/.cmd): "$executable".',
      );
    }
    if (!isValidAbsolutePluginPath(executable)) {
      throw FormatException(
        'Plugin grant for "$providerId" must be an absolute executable path, got "$executable".',
      );
    }
    resolvedPaths[providerId] = executable;
  }

  final handlers = <HandlerSpec>[];
  for (final providerId in requiredProviders) {
    final executable = resolvedPaths[providerId]!;
    final Fields described;
    try {
      described = await callPlugin(
        host: host,
        providerId: providerId,
        executable: executable,
        method: 'describe',
        request: const {'method': 'describe'},
        timeout: timeout,
        projectRoot: projectRoot,
        tempDir: tempDir,
      );
    } on PluginCallException catch (error) {
      throw FormatException(
        'Plugin "$providerId" describe failed (${error.stage}): ${error.message}',
      );
    }

    handlers.addAll(
      _parseProviderDescription(
        providerId: providerId,
        executable: executable,
        described: described,
        host: host,
        timeout: timeout,
        projectRoot: projectRoot,
        tempDir: tempDir,
      ),
    );
  }

  return handlers;
}

List<HandlerSpec> _parseProviderDescription({
  required String providerId,
  required String executable,
  required Fields described,
  required PluginHost host,
  required Duration timeout,
  String? projectRoot,
  Directory? tempDir,
}) {
  const allowedKeys = {'id', 'checks', 'actions', 'approvals'};
  for (final key in described.keys) {
    if (!allowedKeys.contains(key)) {
      throw FormatException(
        'Plugin "$providerId" describe returned unknown key "$key".',
      );
    }
  }
  final returnedId = described['id'];
  if (returnedId != providerId) {
    throw FormatException(
      'Plugin "$providerId" describe returned mismatched id "$returnedId".',
    );
  }

  final seenLocalNames = <String>{};
  final handlers = <HandlerSpec>[];

  final rawChecks = described['checks'];
  if (rawChecks != null) {
    if (rawChecks is! List) {
      throw FormatException(
        'Plugin "$providerId" describe "checks" must be a list.',
      );
    }
    for (final entry in rawChecks) {
      if (entry is! Map<String, Object?>) {
        throw FormatException(
          'Plugin "$providerId" check descriptor must be an object.',
        );
      }
      for (final key in entry.keys) {
        if (key != 'name' && key != 'params') {
          throw FormatException(
            'Plugin "$providerId" check descriptor contains unknown key "$key".',
          );
        }
      }
      final localName = entry['name'];
      if (localName is! String ||
          !_localHandlerNamePattern.hasMatch(localName)) {
        throw FormatException(
          'Plugin "$providerId" check has invalid local name "$localName".',
        );
      }
      if (!seenLocalNames.add(localName)) {
        throw FormatException(
          'Plugin "$providerId" declares duplicate handler "$localName".',
        );
      }
      final rawParams = entry['params'];
      if (rawParams != null && rawParams is! Map<String, Object?>) {
        throw FormatException(
          'Plugin "$providerId" check "$localName" params must be an object.',
        );
      }
      final params = parseParamContract(
        (rawParams as Map<String, Object?>?) ?? const {},
        location: 'plugin:$providerId.$localName',
      );
      handlers.add(
        HandlerSpec(
          name: '$providerId.$localName',
          kind: 'check',
          params: params,
          isExternal: true,
          invoke: (callParams, context) => callPlugin(
            host: host,
            providerId: providerId,
            executable: executable,
            method: 'check',
            request: {
              'method': 'check',
              'name': localName,
              'params': callParams,
              'context': context,
            },
            timeout: timeout,
            projectRoot: projectRoot,
            tempDir: tempDir,
          ),
        ),
      );
    }
  }

  final rawActions = described['actions'];
  if (rawActions != null) {
    if (rawActions is! List) {
      throw FormatException(
        'Plugin "$providerId" describe "actions" must be a list.',
      );
    }
    for (final entry in rawActions) {
      if (entry is! Map<String, Object?>) {
        throw FormatException(
          'Plugin "$providerId" action descriptor must be an object.',
        );
      }
      for (final key in entry.keys) {
        if (key != 'name' && key != 'params' && key != 'outputs') {
          throw FormatException(
            'Plugin "$providerId" action descriptor contains unknown key "$key".',
          );
        }
      }
      final localName = entry['name'];
      if (localName is! String ||
          !_localHandlerNamePattern.hasMatch(localName)) {
        throw FormatException(
          'Plugin "$providerId" action has invalid local name "$localName".',
        );
      }
      if (!seenLocalNames.add(localName)) {
        throw FormatException(
          'Plugin "$providerId" declares duplicate handler "$localName".',
        );
      }
      final rawParams = entry['params'];
      if (rawParams != null && rawParams is! Map<String, Object?>) {
        throw FormatException(
          'Plugin "$providerId" action "$localName" params must be an object.',
        );
      }
      final params = parseParamContract(
        (rawParams as Map<String, Object?>?) ?? const {},
        location: 'plugin:$providerId.$localName',
      );
      final rawOutputs = entry['outputs'];
      if (rawOutputs != null && rawOutputs is! Map<String, Object?>) {
        throw FormatException(
          'Plugin "$providerId" action "$localName" outputs must be an object.',
        );
      }
      final outputs = parseOutputsContract(
        (rawOutputs as Map<String, Object?>?) ?? const {},
        kind: 'action',
        location: 'plugin:$providerId.$localName',
      );
      handlers.add(
        HandlerSpec(
          name: '$providerId.$localName',
          kind: 'action',
          params: params,
          outputSections: outputs.sections,
          outputEvidence: outputs.evidence,
          isExternal: true,
          invoke: (callParams, context) => callPlugin(
            host: host,
            providerId: providerId,
            executable: executable,
            method: 'action',
            request: {
              'method': 'action',
              'name': localName,
              'params': callParams,
              'context': context,
            },
            timeout: timeout,
            projectRoot: projectRoot,
            tempDir: tempDir,
          ),
        ),
      );
    }
  }

  final rawApprovals = described['approvals'];
  if (rawApprovals != null) {
    if (rawApprovals is! List) {
      throw FormatException(
        'Plugin "$providerId" describe "approvals" must be a list.',
      );
    }
    for (final entry in rawApprovals) {
      if (entry is! Map<String, Object?>) {
        throw FormatException(
          'Plugin "$providerId" approval descriptor must be an object.',
        );
      }
      for (final key in entry.keys) {
        if (key != 'name') {
          throw FormatException(
            'Plugin "$providerId" approval descriptor contains unknown key "$key".',
          );
        }
      }
      final localName = entry['name'];
      if (localName is! String ||
          !_localHandlerNamePattern.hasMatch(localName)) {
        throw FormatException(
          'Plugin "$providerId" approval has invalid local name "$localName".',
        );
      }
      if (!seenLocalNames.add(localName)) {
        throw FormatException(
          'Plugin "$providerId" declares duplicate handler "$localName".',
        );
      }
      handlers.add(
        HandlerSpec(
          name: '$providerId.$localName',
          kind: 'approval',
          isExternal: true,
          invoke: (callParams, context) => callPlugin(
            host: host,
            providerId: providerId,
            executable: executable,
            method: 'approve',
            request: {'method': 'approve', 'name': localName, ...callParams},
            timeout: timeout,
            projectRoot: projectRoot,
            tempDir: tempDir,
          ),
        ),
      );
    }
  }

  return handlers;
}

/// Executes one fresh-process plugin call (`describe`, `check`, or `action`),
/// enforcing the handshake, request/stdout/stderr byte bounds, single deadline,
/// strict JSON reply parsing, and deterministic process + pipe cleanup.
Future<Fields> callPlugin({
  required PluginHost host,
  required String providerId,
  required String executable,
  required String method,
  required Fields request,
  Duration timeout = defaultPluginTimeout,
  String? projectRoot,
  Directory? tempDir,
}) async {
  // Enforce request size limit BEFORE launching any executable.
  final Uint8List requestBytes;
  try {
    requestBytes = Uint8List.fromList(utf8.encode('${jsonEncode(request)}\n'));
  } catch (error) {
    throw PluginCallException(
      provider: providerId,
      method: method,
      stage: 'request',
      message:
          'Failed to encode plugin request: ${sanitizePluginMessage('$error')}',
    );
  }
  if (requestBytes.length > maxPluginRequestBytes) {
    throw PluginCallException(
      provider: providerId,
      method: method,
      stage: 'request',
      message:
          'Plugin request exceeds maximum size of $maxPluginRequestBytes bytes.',
    );
  }

  var stage = 'launch';
  var timedOut = false;
  var killed = false;
  PluginProcess? process;
  StreamSubscription<List<int>>? stdoutSub;
  StreamSubscription<List<int>>? stderrSub;

  final failure = Completer<PluginCallException>();
  void recordFailure(PluginCallException err) {
    if (!failure.isCompleted) {
      failure.complete(err);
    }
  }

  void killOnce() {
    if (process != null && !killed) {
      killed = true;
      process.kill();
    }
  }

  final cancelDeadline = host.deadline(timeout, () {
    timedOut = true;
    recordFailure(
      PluginCallException(
        provider: providerId,
        method: method,
        stage: stage,
        message: 'Plugin "$providerId" timed out during $stage.',
      ),
    );
    killOnce();
  });

  Future<void> cleanup({required bool forceKill}) async {
    cancelDeadline();
    final proc = process;
    if (proc != null) {
      try {
        await proc.closeInput();
      } catch (_) {
        // Best-effort stdin close.
      }
      if (forceKill) {
        killOnce();
      }
      try {
        await proc.exitCode;
      } catch (_) {
        // Best-effort reap.
      }
    }
    final outSub = stdoutSub;
    if (outSub != null) {
      stdoutSub = null;
      try {
        await outSub.cancel();
      } catch (_) {
        // Best-effort stream cancel.
      }
    }
    final errSub = stderrSub;
    if (errSub != null) {
      stderrSub = null;
      try {
        await errSub.cancel();
      } catch (_) {
        // Best-effort stream cancel.
      }
    }
  }

  try {
    try {
      process = await host.start(
        executable,
        workingDirectory: defaultPluginWorkingDirectory(
          projectRoot: projectRoot,
          tempDir: tempDir,
        ),
        environment: buildPluginEnvironment(),
      );
    } catch (error) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'launch',
        message:
            'Failed to start plugin "$providerId": ${sanitizePluginMessage('$error')}',
      );
    }

    if (timedOut) {
      throw await failure.future;
    }

    // Drain stderr concurrently with strict 64 KiB bound.
    var stderrByteCount = 0;
    stderrSub = process.stderr.listen(
      (chunk) {
        stderrByteCount += chunk.length;
        if (stderrByteCount > maxPluginStderrBytes) {
          recordFailure(
            PluginCallException(
              provider: providerId,
              method: method,
              stage: 'stderr',
              message:
                  'Plugin "$providerId" stderr exceeded $maxPluginStderrBytes bytes.',
            ),
          );
          killOnce();
        }
      },
      onError: (Object error) {
        recordFailure(
          PluginCallException(
            provider: providerId,
            method: method,
            stage: 'stderr',
            message:
                'Plugin "$providerId" stderr read error: ${sanitizePluginMessage('$error')}',
          ),
        );
        killOnce();
      },
      cancelOnError: true,
    );

    // Collect stdout lines with strict 1 MiB total bound and CRLF/LF framing.
    var stdoutByteCount = 0;
    final lineBuffer = <int>[];
    final readyLines = <List<int>>[];
    Completer<List<int>?>? nextLineWaiter;
    var stdoutDone = false;

    void deliverLine(List<int>? lineBytes) {
      if (nextLineWaiter != null && !nextLineWaiter!.isCompleted) {
        final w = nextLineWaiter!;
        nextLineWaiter = null;
        w.complete(lineBytes);
      } else if (lineBytes != null) {
        readyLines.add(lineBytes);
      }
    }

    stdoutSub = process.stdout.listen(
      (chunk) {
        stdoutByteCount += chunk.length;
        if (stdoutByteCount > maxPluginStdoutBytes) {
          recordFailure(
            PluginCallException(
              provider: providerId,
              method: method,
              stage: stage,
              message:
                  'Plugin "$providerId" stdout exceeded $maxPluginStdoutBytes bytes.',
            ),
          );
          killOnce();
          return;
        }
        for (final byte in chunk) {
          if (byte == 0x0A) {
            final line = List<int>.from(lineBuffer);
            lineBuffer.clear();
            if (line.isNotEmpty && line.last == 0x0D) {
              line.removeLast();
            }
            deliverLine(line);
          } else {
            lineBuffer.add(byte);
          }
        }
      },
      onDone: () {
        if (lineBuffer.isNotEmpty) {
          final trailing = List<int>.from(lineBuffer);
          lineBuffer.clear();
          if (trailing.isNotEmpty && trailing.last == 0x0D) {
            trailing.removeLast();
          }
          deliverLine(trailing);
        }
        stdoutDone = true;
        deliverLine(null);
      },
      onError: (Object error) {
        recordFailure(
          PluginCallException(
            provider: providerId,
            method: method,
            stage: stage,
            message:
                'Plugin "$providerId" stdout read error: ${sanitizePluginMessage('$error')}',
          ),
        );
        killOnce();
      },
      cancelOnError: true,
    );

    Future<List<int>?> readNextLine() async {
      if (failure.isCompleted) {
        throw await failure.future;
      }
      if (readyLines.isNotEmpty) {
        return readyLines.removeAt(0);
      }
      if (stdoutDone) return null;
      final waiter = Completer<List<int>?>();
      nextLineWaiter = waiter;
      final winner = await Future.any<Object?>([
        waiter.future.then<Object?>((line) => (line: line, error: null)),
        failure.future.then<Object?>((err) => (line: null, error: err)),
      ]);
      final result = winner as ({List<int>? line, PluginCallException? error});
      if (result.error != null) {
        throw result.error!;
      }
      return result.line;
    }

    String decodeUtf8Line(List<int> lineBytes, String currentStage) {
      try {
        return utf8.decode(lineBytes, allowMalformed: false);
      } on FormatException catch (error) {
        throw PluginCallException(
          provider: providerId,
          method: method,
          stage: currentStage,
          message:
              'Invalid UTF-8 in plugin "$providerId" $currentStage: ${sanitizePluginMessage(error.message)}',
        );
      }
    }

    // 1. Handshake BEFORE sending any record data.
    stage = 'handshake';
    final handshakeBytes = await readNextLine();
    if (handshakeBytes == null) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'handshake',
        message: 'Plugin "$providerId" closed stdout before handshake.',
      );
    }
    final handshakeText = decodeUtf8Line(handshakeBytes, 'handshake');
    final Object? handshakeDecoded;
    try {
      handshakeDecoded = strictJsonDecode(handshakeText);
    } on FormatException catch (error) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'handshake',
        message:
            'Malformed plugin "$providerId" handshake JSON: ${sanitizePluginMessage(error.message)}',
      );
    }
    if (handshakeDecoded is! Map<String, Object?> ||
        handshakeDecoded.length != 2 ||
        handshakeDecoded['magic'] != 'dandori' ||
        handshakeDecoded['protocol'] != 1) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'handshake',
        message:
            'Invalid plugin "$providerId" handshake; expected {"magic":"dandori","protocol":1}.',
      );
    }

    // 2. Send single JSON request line and close stdin.
    stage = 'request';
    if (failure.isCompleted) throw await failure.future;
    try {
      await process.send(requestBytes);
      await process.closeInput();
    } catch (error) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'request',
        message:
            'Failed writing request to plugin "$providerId": ${sanitizePluginMessage('$error')}',
      );
    }

    // 3. Read exactly one JSON reply line, then require EOF.
    stage = 'reply';
    final replyBytes = await readNextLine();
    if (replyBytes == null) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'reply',
        message: 'Plugin "$providerId" closed stdout without a reply.',
      );
    }
    final extraBytes = await readNextLine();
    if (extraBytes != null) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'reply',
        message: 'Plugin "$providerId" emitted unexpected extra stdout output.',
      );
    }

    // 4. Wait for exit code 0 and check async stderr/timeout failures.
    stage = 'exit';
    final exitWinner = await Future.any<Object?>([
      process.exitCode.then<Object?>((code) => (code: code, error: null)),
      failure.future.then<Object?>((err) => (code: null, error: err)),
    ]);
    final exitRes = exitWinner as ({int? code, PluginCallException? error});
    if (exitRes.error != null) {
      throw exitRes.error!;
    }
    if (failure.isCompleted) {
      throw await failure.future;
    }
    if (exitRes.code != 0) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'exit',
        message: 'Plugin "$providerId" exited with status ${exitRes.code}.',
      );
    }

    // 5. Strictly decode and validate reply envelope.
    stage = 'reply';
    final replyText = decodeUtf8Line(replyBytes, 'reply');
    final Object? replyDecoded;
    try {
      replyDecoded = strictJsonDecode(replyText);
    } on FormatException catch (error) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'reply',
        message:
            'Malformed plugin "$providerId" reply JSON: ${sanitizePluginMessage(error.message)}',
      );
    }
    if (replyDecoded is! Map<String, Object?>) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'reply',
        message: 'Plugin "$providerId" reply must be a JSON object.',
      );
    }
    final ok = replyDecoded['ok'];
    if (ok is! bool) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'reply',
        message: 'Plugin "$providerId" reply requires boolean "ok".',
      );
    }
    if (!ok) {
      if (replyDecoded.length != 2 || replyDecoded['error'] is! String) {
        throw PluginCallException(
          provider: providerId,
          method: method,
          stage: 'reply',
          message:
              'Plugin "$providerId" error reply must contain only "ok": false and string "error".',
        );
      }
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'error',
        message: sanitizePluginMessage(replyDecoded['error'] as String),
      );
    }
    if (replyDecoded.length != 2 ||
        !replyDecoded.containsKey('result') ||
        replyDecoded['result'] is! Map<String, Object?>) {
      throw PluginCallException(
        provider: providerId,
        method: method,
        stage: 'reply',
        message:
            'Plugin "$providerId" ok reply must contain only "ok": true and object "result".',
      );
    }

    await cleanup(forceKill: false);
    return replyDecoded['result'] as Fields;
  } catch (error) {
    await cleanup(forceKill: true);
    rethrow;
  }
}
