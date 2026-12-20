/// Strict RFC 8259 JSON parser with exact character offsets, duplicate-key
/// rejection, nesting-depth enforcement, and arbitrary-precision number
/// preservation for lossless range splicing.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

const int claudeSettingsMaxBytes = 1024 * 1024;
const int claudeSettingsMaxDepth = 64;
const String claudeSettingsRelPath = '.claude/settings.local.json';
const String claudeSessionHookCommand = 'dandori prime --session';

const Map<String, Object?> managedClaudeHookGroup = {
  'hooks': [
    {'type': 'command', 'command': claudeSessionHookCommand},
  ],
};

final String managedClaudeHookGroupJson = jsonEncode(managedClaudeHookGroup);
final String managedClaudeHookGroupDigest = sha256
    .convert(utf8.encode(managedClaudeHookGroupJson))
    .toString();

sealed class JsonSpanNode {
  const JsonSpanNode(this.start, this.end);

  final int start;
  final int end;
}

class JsonObjectEntry {
  const JsonObjectEntry({
    required this.key,
    required this.keyStart,
    required this.keyEnd,
    required this.value,
  });

  final String key;
  final int keyStart;
  final int keyEnd;
  final JsonSpanNode value;
}

class JsonObjectSpan extends JsonSpanNode {
  const JsonObjectSpan(super.start, super.end, this.entries);

  final List<JsonObjectEntry> entries;

  JsonObjectEntry? entry(String key) {
    for (final e in entries) {
      if (e.key == key) return e;
    }
    return null;
  }

  int indexOf(String key) {
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].key == key) return i;
    }
    return -1;
  }
}

class JsonArraySpan extends JsonSpanNode {
  const JsonArraySpan(super.start, super.end, this.items);

  final List<JsonSpanNode> items;
}

class JsonStringSpan extends JsonSpanNode {
  const JsonStringSpan(super.start, super.end, this.value);

  final String value;
}

class JsonPrimitiveSpan extends JsonSpanNode {
  const JsonPrimitiveSpan(super.start, super.end, this.raw);

  final String raw;
}

/// Parses [source] as strict JSON with duplicate-key detection and [maxDepth]
/// enforcement while preserving raw number tokens without float/int rounding.
JsonSpanNode parseStrictJsonSpans(
  String source, {
  int maxDepth = claudeSettingsMaxDepth,
}) {
  final parser = _SpanJsonParser(source, maxDepth: maxDepth);
  final node = parser.parseValue();
  parser.skipWhitespace();
  if (!parser.isAtEnd) {
    throw FormatException(
      'Unexpected trailing content in JSON.',
      source,
      parser.offset,
    );
  }
  return node;
}

class _SpanJsonParser {
  _SpanJsonParser(this.source, {required this.maxDepth});

  final String source;
  final int maxDepth;
  int offset = 0;
  int _depth = 0;

  bool get isAtEnd => offset >= source.length;

  void skipWhitespace() {
    while (!isAtEnd) {
      final c = source.codeUnitAt(offset);
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        offset++;
      } else {
        break;
      }
    }
  }

  JsonSpanNode parseValue() {
    skipWhitespace();
    if (isAtEnd) {
      throw FormatException('Unexpected end of JSON input.', source, offset);
    }
    final c = source.codeUnitAt(offset);
    return switch (c) {
      0x7B => _parseObject(),
      0x5B => _parseArray(),
      0x22 => _parseStringNode(),
      0x74 => _parseLiteral('true'),
      0x66 => _parseLiteral('false'),
      0x6E => _parseLiteral('null'),
      0x2D || >= 0x30 && <= 0x39 => _parseNumber(),
      _ => throw FormatException(
        'Unexpected character "${source[offset]}" in JSON.',
        source,
        offset,
      ),
    };
  }

  JsonObjectSpan _parseObject() {
    _enterContainer();
    try {
      final start = offset;
      offset++; // {
      skipWhitespace();
      final entries = <JsonObjectEntry>[];
      final seenKeys = <String>{};
      if (!isAtEnd && source.codeUnitAt(offset) == 0x7D) {
        offset++;
        return JsonObjectSpan(start, offset, entries);
      }
      while (true) {
        skipWhitespace();
        if (isAtEnd || source.codeUnitAt(offset) != 0x22) {
          throw FormatException(
            'Expected string key in JSON object.',
            source,
            offset,
          );
        }
        final keyNode = _parseStringNode();
        if (!seenKeys.add(keyNode.value)) {
          throw FormatException(
            'Duplicate JSON object key "${keyNode.value}".',
            source,
            keyNode.start,
          );
        }
        skipWhitespace();
        if (isAtEnd || source.codeUnitAt(offset) != 0x3A) {
          throw FormatException(
            'Expected ":" after JSON object key "${keyNode.value}".',
            source,
            offset,
          );
        }
        offset++; // :
        final value = parseValue();
        entries.add(
          JsonObjectEntry(
            key: keyNode.value,
            keyStart: keyNode.start,
            keyEnd: keyNode.end,
            value: value,
          ),
        );
        skipWhitespace();
        if (isAtEnd) {
          throw FormatException('Unterminated JSON object.', source, offset);
        }
        final next = source.codeUnitAt(offset);
        if (next == 0x7D) {
          offset++;
          return JsonObjectSpan(start, offset, entries);
        }
        if (next != 0x2C) {
          throw FormatException(
            'Expected "," or "}" in JSON object.',
            source,
            offset,
          );
        }
        offset++; // ,
      }
    } finally {
      _depth--;
    }
  }

  JsonArraySpan _parseArray() {
    _enterContainer();
    try {
      final start = offset;
      offset++; // [
      skipWhitespace();
      final items = <JsonSpanNode>[];
      if (!isAtEnd && source.codeUnitAt(offset) == 0x5D) {
        offset++;
        return JsonArraySpan(start, offset, items);
      }
      while (true) {
        items.add(parseValue());
        skipWhitespace();
        if (isAtEnd) {
          throw FormatException('Unterminated JSON array.', source, offset);
        }
        final next = source.codeUnitAt(offset);
        if (next == 0x5D) {
          offset++;
          return JsonArraySpan(start, offset, items);
        }
        if (next != 0x2C) {
          throw FormatException(
            'Expected "," or "]" in JSON array.',
            source,
            offset,
          );
        }
        offset++; // ,
      }
    } finally {
      _depth--;
    }
  }

  JsonStringSpan _parseStringNode() {
    final start = offset;
    offset++; // "
    final buffer = StringBuffer();
    while (!isAtEnd) {
      final code = source.codeUnitAt(offset++);
      if (code == 0x22) {
        return JsonStringSpan(start, offset, buffer.toString());
      }
      if (code < 0x20) {
        throw FormatException(
          'Unescaped control character in JSON string.',
          source,
          offset - 1,
        );
      }
      if (code == 0x5C) {
        if (isAtEnd) {
          throw FormatException(
            'Unterminated escape in JSON string.',
            source,
            offset,
          );
        }
        final esc = source.codeUnitAt(offset++);
        switch (esc) {
          case 0x22:
            buffer.write('"');
          case 0x5C:
            buffer.write(r'\');
          case 0x2F:
            buffer.write('/');
          case 0x62:
            buffer.write('\b');
          case 0x66:
            buffer.write('\f');
          case 0x6E:
            buffer.write('\n');
          case 0x72:
            buffer.write('\r');
          case 0x74:
            buffer.write('\t');
          case 0x75:
            if (offset + 4 > source.length) {
              throw FormatException(
                'Incomplete unicode escape in JSON string.',
                source,
                offset,
              );
            }
            final hex = source.substring(offset, offset + 4);
            final parsed = int.tryParse(hex, radix: 16);
            if (parsed == null) {
              throw FormatException(
                'Invalid unicode escape "\\u$hex".',
                source,
                offset,
              );
            }
            offset += 4;
            buffer.writeCharCode(parsed);
          default:
            throw FormatException(
              'Invalid escape sequence "\\${String.fromCharCode(esc)}".',
              source,
              offset - 1,
            );
        }
      } else {
        buffer.writeCharCode(code);
      }
    }
    throw FormatException('Unterminated JSON string.', source, offset);
  }

  JsonPrimitiveSpan _parseLiteral(String literal) {
    final start = offset;
    if (source.startsWith(literal, offset)) {
      offset += literal.length;
      return JsonPrimitiveSpan(start, offset, literal);
    }
    throw FormatException('Invalid JSON literal.', source, start);
  }

  JsonPrimitiveSpan _parseNumber() {
    final start = offset;
    if (!isAtEnd && source.codeUnitAt(offset) == 0x2D) {
      offset++;
    }
    if (isAtEnd) {
      throw FormatException('Invalid JSON number.', source, start);
    }
    if (source.codeUnitAt(offset) == 0x30) {
      offset++;
    } else if (_isDigit(source.codeUnitAt(offset))) {
      while (!isAtEnd && _isDigit(source.codeUnitAt(offset))) {
        offset++;
      }
    } else {
      throw FormatException('Invalid JSON number.', source, start);
    }
    if (!isAtEnd && source.codeUnitAt(offset) == 0x2E) {
      offset++;
      if (isAtEnd || !_isDigit(source.codeUnitAt(offset))) {
        throw FormatException('Invalid fractional JSON number.', source, start);
      }
      while (!isAtEnd && _isDigit(source.codeUnitAt(offset))) {
        offset++;
      }
    }
    if (!isAtEnd &&
        (source.codeUnitAt(offset) == 0x65 ||
            source.codeUnitAt(offset) == 0x45)) {
      offset++;
      if (!isAtEnd &&
          (source.codeUnitAt(offset) == 0x2B ||
              source.codeUnitAt(offset) == 0x2D)) {
        offset++;
      }
      if (isAtEnd || !_isDigit(source.codeUnitAt(offset))) {
        throw FormatException(
          'Invalid exponent in JSON number.',
          source,
          start,
        );
      }
      while (!isAtEnd && _isDigit(source.codeUnitAt(offset))) {
        offset++;
      }
    }
    return JsonPrimitiveSpan(start, offset, source.substring(start, offset));
  }

  void _enterContainer() {
    _depth++;
    if (_depth > maxDepth) {
      throw FormatException(
        'JSON nesting exceeds maximum depth of $maxDepth.',
        source,
        offset,
      );
    }
  }

  bool _isDigit(int code) => code >= 0x30 && code <= 0x39;
}

/// Parses a shell-like command string into argv tokens for exact argv-prefix
/// identification (`['dandori', 'prime', ...]`).
List<String> parseCommandArgv(String command) {
  final tokens = <String>[];
  final current = StringBuffer();
  var inToken = false;
  var inSingle = false;
  var inDouble = false;
  var i = 0;
  while (i < command.length) {
    final ch = command[i];
    if (inSingle) {
      if (ch == "'") {
        inSingle = false;
      } else {
        current.write(ch);
      }
      i++;
      continue;
    }
    if (inDouble) {
      if (ch == '"') {
        inDouble = false;
      } else if (ch == r'\' && i + 1 < command.length) {
        current.write(command[i + 1]);
        i += 2;
        continue;
      } else {
        current.write(ch);
      }
      i++;
      continue;
    }
    if (ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n') {
      if (inToken) {
        tokens.add(current.toString());
        current.clear();
        inToken = false;
      }
      i++;
      continue;
    }
    if (ch == "'") {
      inSingle = true;
      inToken = true;
      i++;
      continue;
    }
    if (ch == '"') {
      inDouble = true;
      inToken = true;
      i++;
      continue;
    }
    current.write(ch);
    inToken = true;
    i++;
  }
  if (inToken) {
    tokens.add(current.toString());
  }
  return tokens;
}

/// Returns true iff [command]'s parsed argv begins with the exact two tokens
/// `dandori` and `prime`.
bool isDandoriPrimeCommand(String command) {
  final argv = parseCommandArgv(command);
  return argv.length >= 2 && argv[0] == 'dandori' && argv[1] == 'prime';
}

bool _isExactManagedHookGroup(JsonSpanNode node) {
  if (node is! JsonObjectSpan) return false;
  if (node.entries.length != 1) return false;
  final hooksEntry = node.entries.single;
  if (hooksEntry.key != 'hooks') return false;
  final hooksVal = hooksEntry.value;
  if (hooksVal is! JsonArraySpan || hooksVal.items.length != 1) return false;
  final hookObj = hooksVal.items.single;
  if (hookObj is! JsonObjectSpan || hookObj.entries.length != 2) return false;
  final typeEntry = hookObj.entry('type');
  final cmdEntry = hookObj.entry('command');
  if (typeEntry == null || cmdEntry == null) return false;
  final typeVal = typeEntry.value;
  final cmdVal = cmdEntry.value;
  return typeVal is JsonStringSpan &&
      typeVal.value == 'command' &&
      cmdVal is JsonStringSpan &&
      cmdVal.value == claudeSessionHookCommand;
}

bool _isIdentifiableDandoriGroup(JsonSpanNode node) {
  if (node is! JsonObjectSpan) return false;
  final hooksEntry = node.entry('hooks');
  if (hooksEntry == null) return false;
  final hooksVal = hooksEntry.value;
  if (hooksVal is! JsonArraySpan) return false;
  for (final item in hooksVal.items) {
    if (item is! JsonObjectSpan) continue;
    final typeEntry = item.entry('type');
    final cmdEntry = item.entry('command');
    if (typeEntry != null &&
        typeEntry.value is JsonStringSpan &&
        (typeEntry.value as JsonStringSpan).value == 'command' &&
        cmdEntry != null &&
        cmdEntry.value is JsonStringSpan &&
        isDandoriPrimeCommand((cmdEntry.value as JsonStringSpan).value)) {
      return true;
    }
  }
  return false;
}

class ClaudeHookOwnership {
  const ClaudeHookOwnership({
    required this.sha256,
    required this.createdFile,
    required this.createdHooks,
    required this.createdSessionStart,
  });

  final String sha256;
  final bool createdFile;
  final bool createdHooks;
  final bool createdSessionStart;

  bool equals(ClaudeHookOwnership other) =>
      sha256 == other.sha256 &&
      createdFile == other.createdFile &&
      createdHooks == other.createdHooks &&
      createdSessionStart == other.createdSessionStart;

  Map<String, Object?> toJson() => {
    'path': claudeSettingsRelPath,
    'sha256': sha256,
    'createdFile': createdFile,
    'createdHooks': createdHooks,
    'createdSessionStart': createdSessionStart,
  };
}

enum ClaudeHookAction { ensureInstalled, ensureRemoved, reconcileOnly }

class ClaudeHookPlan {
  const ClaudeHookPlan({
    required this.operation,
    required this.observedPresent,
    required this.reconciledAbsence,
    required this.originalBytes,
    required this.desiredBytes,
    required this.deleteFile,
    required this.newOwnership,
  });

  final String operation; // create | update | remove | unchanged
  final bool observedPresent;
  final bool reconciledAbsence;
  final List<int>? originalBytes;
  final List<int>? desiredBytes;
  final bool deleteFile;
  final ClaudeHookOwnership? newOwnership;
}

/// Pure lossless JSON transform for `.claude/settings.local.json`. Performs no I/O.
ClaudeHookPlan planClaudeHookTransform({
  required List<int>? existingBytes,
  required ClaudeHookOwnership? receiptOwnership,
  required ClaudeHookAction action,
}) {
  if (existingBytes == null) {
    final reconciledAbsence = receiptOwnership != null;
    if (action == ClaudeHookAction.ensureInstalled) {
      final createdText =
          '{"hooks":{"SessionStart":[$managedClaudeHookGroupJson]}}\n';
      final desired = utf8.encode(createdText);
      return ClaudeHookPlan(
        operation: 'create',
        observedPresent: false,
        reconciledAbsence: reconciledAbsence,
        originalBytes: null,
        desiredBytes: desired,
        deleteFile: false,
        newOwnership: ClaudeHookOwnership(
          sha256: managedClaudeHookGroupDigest,
          createdFile: true,
          createdHooks: true,
          createdSessionStart: true,
        ),
      );
    }
    return ClaudeHookPlan(
      operation: 'unchanged',
      observedPresent: false,
      reconciledAbsence: reconciledAbsence,
      originalBytes: null,
      desiredBytes: null,
      deleteFile: false,
      newOwnership: null,
    );
  }

  if (existingBytes.length > claudeSettingsMaxBytes) {
    throw FormatException(
      'Claude settings "$claudeSettingsRelPath" exceeds the $claudeSettingsMaxBytes-byte limit.',
    );
  }

  final String text;
  try {
    text = utf8.decode(existingBytes, allowMalformed: false);
  } on FormatException catch (e) {
    throw FormatException(
      'Claude settings "$claudeSettingsRelPath" is not valid UTF-8: ${e.message}',
    );
  }

  final JsonSpanNode rootNode;
  try {
    rootNode = parseStrictJsonSpans(text, maxDepth: claudeSettingsMaxDepth);
  } on FormatException catch (e) {
    throw FormatException(
      'Claude settings "$claudeSettingsRelPath" is not valid strict JSON: ${e.message}',
    );
  }

  if (rootNode is! JsonObjectSpan) {
    throw FormatException(
      'Claude settings "$claudeSettingsRelPath" must contain a top-level JSON object.',
    );
  }

  final hooksEntry = rootNode.entry('hooks');
  JsonObjectSpan? hooksObj;
  if (hooksEntry != null) {
    if (hooksEntry.value is! JsonObjectSpan) {
      throw FormatException(
        'Field "hooks" in "$claudeSettingsRelPath" must be a JSON object.',
      );
    }
    hooksObj = hooksEntry.value as JsonObjectSpan;
  }

  final sessionStartEntry = hooksObj?.entry('SessionStart');
  JsonArraySpan? sessionStartArray;
  if (sessionStartEntry != null) {
    if (sessionStartEntry.value is! JsonArraySpan) {
      throw FormatException(
        'Field "hooks.SessionStart" in "$claudeSettingsRelPath" must be a JSON array.',
      );
    }
    sessionStartArray = sessionStartEntry.value as JsonArraySpan;
  }

  final matchingIndices = <int>[];
  if (sessionStartArray != null) {
    for (var i = 0; i < sessionStartArray.items.length; i++) {
      if (_isIdentifiableDandoriGroup(sessionStartArray.items[i])) {
        matchingIndices.add(i);
      }
    }
  }

  if (matchingIndices.length > 1) {
    throw FormatException(
      'Duplicate Dandori SessionStart hook groups found in "$claudeSettingsRelPath".',
    );
  }

  int? ownedIndex;
  if (matchingIndices.length == 1) {
    final idx = matchingIndices.single;
    final groupNode = sessionStartArray!.items[idx];
    if (!_isExactManagedHookGroup(groupNode)) {
      throw FormatException(
        'Dandori SessionStart hook group in "$claudeSettingsRelPath" was locally edited; refusing to overwrite.',
      );
    }
    if (receiptOwnership == null ||
        receiptOwnership.sha256 != managedClaudeHookGroupDigest) {
      throw FormatException(
        'Unowned Dandori SessionStart hook group found in "$claudeSettingsRelPath"; refusing to adopt or overwrite.',
      );
    }
    ownedIndex = idx;
  }

  final observedPresent = ownedIndex != null;
  final reconciledAbsence = !observedPresent && receiptOwnership != null;

  if (action == ClaudeHookAction.reconcileOnly) {
    return ClaudeHookPlan(
      operation: 'unchanged',
      observedPresent: observedPresent,
      reconciledAbsence: reconciledAbsence,
      originalBytes: existingBytes,
      desiredBytes: existingBytes,
      deleteFile: false,
      newOwnership: observedPresent ? receiptOwnership : null,
    );
  }

  if (action == ClaudeHookAction.ensureInstalled) {
    if (observedPresent) {
      return ClaudeHookPlan(
        operation: 'unchanged',
        observedPresent: true,
        reconciledAbsence: false,
        originalBytes: existingBytes,
        desiredBytes: existingBytes,
        deleteFile: false,
        newOwnership: receiptOwnership,
      );
    }

    // Splice into existing JSON without touching unrelated bytes or numbers.
    final String updatedText;
    final bool createdHooks;
    final bool createdSessionStart;
    if (hooksObj == null) {
      updatedText = _insertObjectEntry(
        text,
        rootNode,
        '"hooks":{"SessionStart":[$managedClaudeHookGroupJson]}',
      );
      createdHooks = true;
      createdSessionStart = true;
    } else if (sessionStartArray == null) {
      updatedText = _insertObjectEntry(
        text,
        hooksObj,
        '"SessionStart":[$managedClaudeHookGroupJson]',
      );
      createdHooks = false;
      createdSessionStart = true;
    } else {
      updatedText = _appendArrayItem(
        text,
        sessionStartArray,
        managedClaudeHookGroupJson,
      );
      createdHooks = false;
      createdSessionStart = false;
    }

    final desired = utf8.encode(updatedText);
    if (desired.length > claudeSettingsMaxBytes) {
      throw FormatException(
        'Updated "$claudeSettingsRelPath" would exceed the $claudeSettingsMaxBytes-byte limit.',
      );
    }
    return ClaudeHookPlan(
      operation: 'update',
      observedPresent: false,
      reconciledAbsence: reconciledAbsence,
      originalBytes: existingBytes,
      desiredBytes: desired,
      deleteFile: false,
      newOwnership: ClaudeHookOwnership(
        sha256: managedClaudeHookGroupDigest,
        createdFile: false,
        createdHooks: createdHooks,
        createdSessionStart: createdSessionStart,
      ),
    );
  }

  // ClaudeHookAction.ensureRemoved
  if (!observedPresent) {
    return ClaudeHookPlan(
      operation: 'unchanged',
      observedPresent: false,
      reconciledAbsence: reconciledAbsence,
      originalBytes: existingBytes,
      desiredBytes: existingBytes,
      deleteFile: false,
      newOwnership: null,
    );
  }

  final ownership = receiptOwnership!;
  final arr = sessionStartArray!;
  final hooks = hooksObj!;

  if (arr.items.length > 1) {
    final updatedText = _removeArrayItem(text, arr, ownedIndex);
    return ClaudeHookPlan(
      operation: 'remove',
      observedPresent: true,
      reconciledAbsence: false,
      originalBytes: existingBytes,
      desiredBytes: utf8.encode(updatedText),
      deleteFile: false,
      newOwnership: null,
    );
  }

  // Our group is the only element in SessionStart.
  if (!ownership.createdSessionStart) {
    final updatedText =
        '${text.substring(0, arr.start)}[]${text.substring(arr.end)}';
    return ClaudeHookPlan(
      operation: 'remove',
      observedPresent: true,
      reconciledAbsence: false,
      originalBytes: existingBytes,
      desiredBytes: utf8.encode(updatedText),
      deleteFile: false,
      newOwnership: null,
    );
  }

  if (hooks.entries.length > 1) {
    final updatedText = _removeObjectEntry(text, hooks, 'SessionStart');
    return ClaudeHookPlan(
      operation: 'remove',
      observedPresent: true,
      reconciledAbsence: false,
      originalBytes: existingBytes,
      desiredBytes: utf8.encode(updatedText),
      deleteFile: false,
      newOwnership: null,
    );
  }

  if (!ownership.createdHooks) {
    final updatedText =
        '${text.substring(0, hooks.start)}{}${text.substring(hooks.end)}';
    return ClaudeHookPlan(
      operation: 'remove',
      observedPresent: true,
      reconciledAbsence: false,
      originalBytes: existingBytes,
      desiredBytes: utf8.encode(updatedText),
      deleteFile: false,
      newOwnership: null,
    );
  }

  if (rootNode.entries.length > 1) {
    final updatedText = _removeObjectEntry(text, rootNode, 'hooks');
    return ClaudeHookPlan(
      operation: 'remove',
      observedPresent: true,
      reconciledAbsence: false,
      originalBytes: existingBytes,
      desiredBytes: utf8.encode(updatedText),
      deleteFile: false,
      newOwnership: null,
    );
  }

  if (!ownership.createdFile) {
    final updatedText =
        '${text.substring(0, rootNode.start)}{}${text.substring(rootNode.end)}';
    return ClaudeHookPlan(
      operation: 'remove',
      observedPresent: true,
      reconciledAbsence: false,
      originalBytes: existingBytes,
      desiredBytes: utf8.encode(updatedText),
      deleteFile: false,
      newOwnership: null,
    );
  }

  return ClaudeHookPlan(
    operation: 'remove',
    observedPresent: true,
    reconciledAbsence: false,
    originalBytes: existingBytes,
    desiredBytes: null,
    deleteFile: true,
    newOwnership: null,
  );
}

String _insertObjectEntry(String source, JsonObjectSpan obj, String entryJson) {
  if (obj.entries.isEmpty) {
    return '${source.substring(0, obj.start)}{$entryJson}${source.substring(obj.end)}';
  }
  final lastEnd = obj.entries.last.value.end;
  return '${source.substring(0, lastEnd)},$entryJson${source.substring(lastEnd)}';
}

String _appendArrayItem(String source, JsonArraySpan arr, String itemJson) {
  if (arr.items.isEmpty) {
    return '${source.substring(0, arr.start)}[$itemJson]${source.substring(arr.end)}';
  }
  final lastEnd = arr.items.last.end;
  return '${source.substring(0, lastEnd)},$itemJson${source.substring(lastEnd)}';
}

String _removeArrayItem(String source, JsonArraySpan arr, int index) {
  if (index == 0) {
    return source.substring(0, arr.items[0].start) +
        source.substring(arr.items[1].start);
  }
  return source.substring(0, arr.items[index - 1].end) +
      source.substring(arr.items[index].end);
}

String _removeObjectEntry(String source, JsonObjectSpan obj, String key) {
  final index = obj.indexOf(key);
  if (index == 0) {
    return source.substring(0, obj.entries[0].keyStart) +
        source.substring(obj.entries[1].keyStart);
  }
  return source.substring(0, obj.entries[index - 1].value.end) +
      source.substring(obj.entries[index].value.end);
}
