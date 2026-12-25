/// Strict, bounded YAML subset reader for dandori workflow and patch files.
///
/// Resolves scalars at the token level before any YAML 1.1 implicit conversion:
/// - Quoted scalars are always strings.
/// - Plain `true`, `false`, `null`, and canonical decimal integers (`0` or
///   `-?[1-9][0-9]*`) produce their JSON types.
/// - All other plain scalars are strings (`yes`, `012`, `1.0`, ISO dates, etc.).
/// - Rejects tags (`!`), anchors (`&`), aliases (`*`), merge keys (`<<`),
///   directives (`%`), document markers (`---`/`...`), multiple documents,
///   implicit empty values, non-string keys, duplicate keys (after escape
///   decoding), invalid UTF-8, inputs over 1 MiB, and nesting deeper than 64.
library;

import 'dart:convert';

import 'core/configuration_types.dart' show WorkflowSource;
import 'core/workflow.dart' show ActingRole;
import 'types.dart' show Fields;

const int maxWorkflowYamlBytes = 1048576; // 1 MiB
const int maxWorkflowYamlDepth = 64;

final RegExp _canonicalIntPattern = RegExp(r'^(?:0|-?[1-9][0-9]*)$');

sealed class YamlNode {
  const YamlNode({required this.sourceName, required this.line});

  final String sourceName;
  final int line;

  String get location => '$sourceName:$line';

  Object? toPlain();
}

final class YamlScalarNode extends YamlNode {
  const YamlScalarNode({
    required super.sourceName,
    required super.line,
    required this.value,
    required this.quoted,
  });

  final Object? value;
  final bool quoted;

  @override
  Object? toPlain() => value;
}

final class YamlListNode extends YamlNode {
  const YamlListNode({
    required super.sourceName,
    required super.line,
    required this.items,
  });

  final List<YamlNode> items;

  @override
  List<Object?> toPlain() => [for (final item in items) item.toPlain()];
}

final class YamlMapNode extends YamlNode {
  const YamlMapNode({
    required super.sourceName,
    required super.line,
    required this.entries,
    required this.keyLines,
  });

  final Map<String, YamlNode> entries;
  final Map<String, int> keyLines;

  YamlNode? operator [](String key) => entries[key];

  bool containsKey(String key) => entries.containsKey(key);

  int lineOf(String key) => keyLines[key] ?? line;

  @override
  Fields toPlain() => {
    for (final entry in entries.entries) entry.key: entry.value.toPlain(),
  };
}

/// A composed document with the roles its host supplies. YAML cannot declare
/// these fields.
final class HostedWorkflowNode extends YamlMapNode {
  HostedWorkflowNode(
    YamlMapNode document, {
    required this.actingRoles,
    required this.createRole,
  }) : super(
         sourceName: document.sourceName,
         line: document.line,
         entries: document.entries,
         keyLines: document.keyLines,
       );

  final List<ActingRole> actingRoles;
  final ActingRole createRole;
}

/// Parses a single UTF-8 workflow or patch YAML document into a location-aware
/// [YamlMapNode].
YamlMapNode parseWorkflowYamlNode(WorkflowSource source) {
  if (source.bytes.length > maxWorkflowYamlBytes) {
    throw FormatException(
      '${source.name}:1: Input exceeds maximum size of $maxWorkflowYamlBytes bytes.',
    );
  }

  final String raw;
  try {
    raw = utf8.decode(source.bytes, allowMalformed: false);
  } on FormatException catch (error) {
    throw FormatException(
      '${source.name}:1: Invalid UTF-8 in workflow YAML: ${error.message}',
    );
  }

  if (raw.startsWith('\uFEFF')) {
    throw FormatException(
      '${source.name}:1: UTF-8 BOM is not allowed in workflow YAML.',
    );
  }
  if (raw.contains('\x00')) {
    throw FormatException(
      '${source.name}:1: NUL byte is not allowed in workflow YAML.',
    );
  }

  final normalized = raw.replaceAll('\r\n', '\n');
  if (normalized.contains('\r')) {
    throw FormatException(
      '${source.name}:1: Bare carriage return is not allowed in workflow YAML.',
    );
  }

  return _YamlParser(source.name, normalized).parseDocument();
}

/// Parses a single UTF-8 workflow or patch YAML document into plain Dart maps,
/// lists, and JSON-typed scalars.
Fields parseWorkflowYaml(WorkflowSource source) =>
    parseWorkflowYamlNode(source).toPlain();

class _YamlParser {
  _YamlParser(this.name, this.text);

  final String name;
  final String text;

  int _pos = 0;
  int _line = 1;
  int _col = 0;

  bool get _isEof => _pos >= text.length;

  int get _char => text.codeUnitAt(_pos);

  Never _fail(String message, [int? line]) {
    throw FormatException('$name:${line ?? _line}: $message');
  }

  void _advance() {
    if (_pos >= text.length) return;
    if (text.codeUnitAt(_pos) == 0x0A) {
      _line++;
      _col = 0;
    } else {
      _col++;
    }
    _pos++;
  }

  YamlMapNode parseDocument() {
    _skipBlankAndCommentLines();
    if (_isEof) {
      _fail('Empty YAML document; expected a top-level mapping.', 1);
    }

    final YamlMapNode root;
    if (_char == 0x7B) {
      // '{'
      root = _parseFlowMapping(1);
    } else {
      if (_isSequenceMarkerAtCurrent()) {
        _fail('Top-level YAML document must be a mapping, not a sequence.');
      }
      root = _parseBlockMapping(_col, 1);
    }

    _skipBlankAndCommentLines();
    if (!_isEof) {
      _fail('Unexpected trailing content in YAML document.');
    }
    return root;
  }

  void _checkLineStartDirectives() {
    if (_isEof || _col != 0) return;
    final c = _char;
    if (c == 0x25) {
      // '%'
      _fail('YAML directives are not allowed.');
    }
    if ((c == 0x2D && _matchesMarker('---')) ||
        (c == 0x2E && _matchesMarker('...'))) {
      _fail('YAML document markers and multiple documents are not allowed.');
    }
  }

  bool _matchesMarker(String marker) {
    if (_pos + marker.length > text.length) return false;
    if (!text.startsWith(marker, _pos)) return false;
    if (_pos + marker.length == text.length) return true;
    final next = text.codeUnitAt(_pos + marker.length);
    return next == 0x20 || next == 0x09 || next == 0x0A;
  }

  void _skipBlankAndCommentLines() {
    while (!_isEof) {
      if (_col == 0) {
        _checkLineStartDirectives();
      }
      final startPos = _pos;
      final startLine = _line;
      final startCol = _col;
      while (!_isEof && (_char == 0x20 || _char == 0x09)) {
        if (_char == 0x09) {
          _fail('Tab characters are not allowed in indentation.');
        }
        _advance();
      }
      if (_isEof) return;
      if (_char == 0x0A) {
        _advance();
        continue;
      }
      if (_char == 0x23) {
        // '#'
        _skipToEndOfLine();
        if (!_isEof && _char == 0x0A) _advance();
        continue;
      }
      // Line has real content; stay positioned at first non-space token.
      // (If we started mid-line, we only skipped trailing spaces.)
      if (startCol > 0 && _pos > startPos && _line == startLine) {
        return;
      }
      return;
    }
  }

  void _skipHorizontalSpaces() {
    while (!_isEof && _char == 0x20) {
      _advance();
    }
    if (!_isEof && _char == 0x09) {
      _fail('Tab characters are not allowed outside quoted strings.');
    }
  }

  void _skipToEndOfLine() {
    while (!_isEof && _char != 0x0A) {
      _advance();
    }
  }

  void _expectEndOfLine() {
    _skipHorizontalSpaces();
    if (_isEof) return;
    if (_char == 0x23) {
      _skipToEndOfLine();
    }
    if (_isEof) return;
    if (_char == 0x0A) {
      _advance();
      return;
    }
    _fail('Unexpected trailing characters "${text[_pos]}".');
  }

  void _skipFlowWhitespaceAndComments() {
    while (!_isEof) {
      if (_col == 0) {
        _checkLineStartDirectives();
      }
      final c = _char;
      if (c == 0x20 || c == 0x0A) {
        _advance();
        continue;
      }
      if (c == 0x09) {
        _fail('Tab characters are not allowed outside quoted strings.');
      }
      if (c == 0x23) {
        // '#'
        _skipToEndOfLine();
        continue;
      }
      break;
    }
  }

  bool _isSequenceMarkerAtCurrent() {
    if (_isEof || _char != 0x2D) return false; // '-'
    if (_pos + 1 >= text.length) return true;
    final next = text.codeUnitAt(_pos + 1);
    return next == 0x20 || next == 0x0A;
  }

  void _checkDepth(int depth, int line) {
    if (depth > maxWorkflowYamlDepth) {
      _fail(
        'YAML nesting exceeds maximum depth of $maxWorkflowYamlDepth.',
        line,
      );
    }
  }

  YamlMapNode _parseBlockMapping(int mapIndent, int depth) {
    final startLine = _line;
    _checkDepth(depth, startLine);
    final entries = <String, YamlNode>{};
    final keyLines = <String, int>{};

    while (true) {
      _skipBlankAndCommentLines();
      if (_isEof) break;
      if (_col < mapIndent) break;
      if (_col > mapIndent) {
        _fail(
          'Unexpected indentation in mapping (expected column $mapIndent, got $_col).',
        );
      }
      if (_isSequenceMarkerAtCurrent()) {
        break;
      }

      final keyLine = _line;
      final key = _parseMappingKey(inFlow: false);
      if (entries.containsKey(key)) {
        _fail('Duplicate mapping key "$key".', keyLine);
      }

      // Consume ':'
      if (_isEof || _char != 0x3A) {
        _fail('Expected ":" after mapping key "$key".', keyLine);
      }
      _advance();

      // In block context, ':' must be followed by space, newline, or EOF
      // (unless key was quoted, where ':' still needs space/newline/EOF in
      // block mappings; in practice valid YAML always separates block values).
      if (!_isEof && _char != 0x20 && _char != 0x0A && _char != 0x09) {
        _fail(
          'Expected whitespace or newline after ":" for key "$key".',
          keyLine,
        );
      }

      final value = _parseBlockMappingValue(mapIndent, keyLine, depth);
      entries[key] = value;
      keyLines[key] = keyLine;
    }

    if (entries.isEmpty) {
      _fail('Empty mapping is not allowed.', startLine);
    }

    return YamlMapNode(
      sourceName: name,
      line: startLine,
      entries: entries,
      keyLines: keyLines,
    );
  }

  YamlNode _parseBlockMappingValue(int keyIndent, int keyLine, int depth) {
    _skipHorizontalSpaces();
    if (!_isEof && _char != 0x0A && _char != 0x23) {
      final value = _parseInlineValue(depth + 1);
      _expectEndOfLine();
      return value;
    }

    // Consume comment / newline on the key line.
    if (!_isEof && _char == 0x23) {
      _skipToEndOfLine();
    }
    if (!_isEof && _char == 0x0A) {
      _advance();
    }

    _skipBlankAndCommentLines();
    if (_isEof) {
      _fail('Empty implicit value is not allowed.', keyLine);
    }

    final childIndent = _col;
    if (_isSequenceMarkerAtCurrent() && childIndent >= keyIndent) {
      return _parseBlockSequence(childIndent, depth + 1);
    }
    if (childIndent <= keyIndent) {
      _fail('Empty implicit value is not allowed.', keyLine);
    }

    if (_char == 0x7B) {
      final map = _parseFlowMapping(depth + 1);
      _expectEndOfLine();
      return map;
    }
    if (_char == 0x5B) {
      final list = _parseFlowSequence(depth + 1);
      _expectEndOfLine();
      return list;
    }
    if (_looksLikeMappingEntryOnCurrentLine()) {
      return _parseBlockMapping(childIndent, depth + 1);
    }
    final scalar = _parseBlockScalarValue();
    _expectEndOfLine();
    return scalar;
  }

  YamlListNode _parseBlockSequence(int seqIndent, int depth) {
    final startLine = _line;
    _checkDepth(depth, startLine);
    final items = <YamlNode>[];

    while (true) {
      _skipBlankAndCommentLines();
      if (_isEof) break;
      if (_col < seqIndent) break;
      if (_col > seqIndent) {
        _fail(
          'Unexpected indentation in sequence (expected column $seqIndent, got $_col).',
        );
      }
      if (!_isSequenceMarkerAtCurrent()) {
        break;
      }

      final dashLine = _line;
      _advance(); // consume '-'
      _skipHorizontalSpaces();

      if (_isEof || _char == 0x0A || _char == 0x23) {
        if (!_isEof && _char == 0x23) _skipToEndOfLine();
        if (!_isEof && _char == 0x0A) _advance();
        _skipBlankAndCommentLines();
        if (_isEof || _col <= seqIndent) {
          _fail('Empty sequence element is not allowed.', dashLine);
        }
        final itemIndent = _col;
        if (_isSequenceMarkerAtCurrent()) {
          items.add(_parseBlockSequence(itemIndent, depth + 1));
        } else if (_char == 0x7B) {
          final map = _parseFlowMapping(depth + 1);
          _expectEndOfLine();
          items.add(map);
        } else if (_char == 0x5B) {
          final list = _parseFlowSequence(depth + 1);
          _expectEndOfLine();
          items.add(list);
        } else if (_looksLikeMappingEntryOnCurrentLine()) {
          items.add(_parseBlockMapping(itemIndent, depth + 1));
        } else {
          final scalar = _parseBlockScalarValue();
          _expectEndOfLine();
          items.add(scalar);
        }
        continue;
      }

      final itemCol = _col;
      if (_isSequenceMarkerAtCurrent()) {
        items.add(_parseBlockSequence(itemCol, depth + 1));
      } else if (_char == 0x7B) {
        final map = _parseFlowMapping(depth + 1);
        _expectEndOfLine();
        items.add(map);
      } else if (_char == 0x5B) {
        final list = _parseFlowSequence(depth + 1);
        _expectEndOfLine();
        items.add(list);
      } else if (_looksLikeMappingEntryOnCurrentLine()) {
        items.add(_parseBlockMapping(itemCol, depth + 1));
      } else {
        final scalar = _parseBlockScalarValue();
        _expectEndOfLine();
        items.add(scalar);
      }
    }

    return YamlListNode(sourceName: name, line: startLine, items: items);
  }

  YamlNode _parseInlineValue(int depth) {
    final c = _char;
    if (c == 0x7B) return _parseFlowMapping(depth);
    if (c == 0x5B) return _parseFlowSequence(depth);
    return _parseBlockScalarValue();
  }

  YamlScalarNode _parseBlockScalarValue() {
    final startLine = _line;
    final c = _char;
    if (c == 0x22) {
      return YamlScalarNode(
        sourceName: name,
        line: startLine,
        value: _parseDoubleQuoted(),
        quoted: true,
      );
    }
    if (c == 0x27) {
      return YamlScalarNode(
        sourceName: name,
        line: startLine,
        value: _parseSingleQuoted(),
        quoted: true,
      );
    }
    _rejectForbiddenLeadingIndicator(c, startLine);

    final start = _pos;
    var end = _pos;
    while (!_isEof && _char != 0x0A) {
      if (_char == 0x23 && _pos > start && text.codeUnitAt(_pos - 1) == 0x20) {
        break;
      }
      if (_char == 0x09) {
        _fail('Tab characters are not allowed outside quoted strings.');
      }
      _advance();
      end = _pos;
    }
    final raw = text.substring(start, end).trimRight();
    if (raw.isEmpty) {
      _fail('Empty implicit value is not allowed.', startLine);
    }
    return YamlScalarNode(
      sourceName: name,
      line: startLine,
      value: _resolvePlainScalar(raw, startLine),
      quoted: false,
    );
  }

  YamlListNode _parseFlowSequence(int depth) {
    final startLine = _line;
    _checkDepth(depth, startLine);
    _advance(); // consume '['
    final items = <YamlNode>[];

    _skipFlowWhitespaceAndComments();
    if (!_isEof && _char == 0x5D) {
      // ']'
      _advance();
      return YamlListNode(sourceName: name, line: startLine, items: items);
    }

    while (true) {
      _skipFlowWhitespaceAndComments();
      if (_isEof) {
        _fail('Unclosed flow sequence "[".', startLine);
      }
      if (_char == 0x2C || _char == 0x5D) {
        // ',' or ']'
        _fail('Empty element is not allowed in flow sequence.');
      }
      items.add(_parseFlowValue(depth + 1));
      _skipFlowWhitespaceAndComments();
      if (_isEof) {
        _fail('Unclosed flow sequence "[".', startLine);
      }
      if (_char == 0x2C) {
        // ','
        _advance();
        continue;
      }
      if (_char == 0x5D) {
        // ']'
        _advance();
        return YamlListNode(sourceName: name, line: startLine, items: items);
      }
      _fail('Expected "," or "]" in flow sequence.');
    }
  }

  YamlMapNode _parseFlowMapping(int depth) {
    final startLine = _line;
    _checkDepth(depth, startLine);
    _advance(); // consume '{'
    final entries = <String, YamlNode>{};
    final keyLines = <String, int>{};

    _skipFlowWhitespaceAndComments();
    if (!_isEof && _char == 0x7D) {
      // '}'
      _advance();
      return YamlMapNode(
        sourceName: name,
        line: startLine,
        entries: entries,
        keyLines: keyLines,
      );
    }

    while (true) {
      _skipFlowWhitespaceAndComments();
      if (_isEof) {
        _fail('Unclosed flow mapping "{".', startLine);
      }
      if (_char == 0x2C || _char == 0x7D) {
        _fail('Empty entry is not allowed in flow mapping.');
      }
      final keyLine = _line;
      final key = _parseMappingKey(inFlow: true);
      if (entries.containsKey(key)) {
        _fail('Duplicate mapping key "$key".', keyLine);
      }
      _skipFlowWhitespaceAndComments();
      if (_isEof || _char != 0x3A) {
        _fail('Expected ":" after flow mapping key "$key".', keyLine);
      }
      _advance(); // consume ':'
      _skipFlowWhitespaceAndComments();
      if (_isEof || _char == 0x2C || _char == 0x7D) {
        _fail('Empty implicit value is not allowed for key "$key".', keyLine);
      }
      final value = _parseFlowValue(depth + 1);
      entries[key] = value;
      keyLines[key] = keyLine;

      _skipFlowWhitespaceAndComments();
      if (_isEof) {
        _fail('Unclosed flow mapping "{".', startLine);
      }
      if (_char == 0x2C) {
        // ','
        _advance();
        continue;
      }
      if (_char == 0x7D) {
        // '}'
        _advance();
        return YamlMapNode(
          sourceName: name,
          line: startLine,
          entries: entries,
          keyLines: keyLines,
        );
      }
      _fail('Expected "," or "}" in flow mapping.');
    }
  }

  YamlNode _parseFlowValue(int depth) {
    final startLine = _line;
    final c = _char;
    if (c == 0x7B) return _parseFlowMapping(depth);
    if (c == 0x5B) return _parseFlowSequence(depth);
    if (c == 0x22) {
      return YamlScalarNode(
        sourceName: name,
        line: startLine,
        value: _parseDoubleQuoted(),
        quoted: true,
      );
    }
    if (c == 0x27) {
      return YamlScalarNode(
        sourceName: name,
        line: startLine,
        value: _parseSingleQuoted(),
        quoted: true,
      );
    }
    _rejectForbiddenLeadingIndicator(c, startLine);

    final start = _pos;
    var end = _pos;
    while (!_isEof) {
      final ch = _char;
      if (ch == 0x0A || ch == 0x2C || ch == 0x5D || ch == 0x7D) {
        break;
      }
      if (ch == 0x5B || ch == 0x7B) {
        _fail(
          'Unexpected flow collection indicator "${text[_pos]}" inside plain scalar.',
        );
      }
      if (ch == 0x23 && _pos > start && text.codeUnitAt(_pos - 1) == 0x20) {
        break;
      }
      if (ch == 0x09) {
        _fail('Tab characters are not allowed outside quoted strings.');
      }
      _advance();
      end = _pos;
    }
    final raw = text.substring(start, end).trimRight();
    if (raw.isEmpty) {
      _fail('Empty implicit value is not allowed.', startLine);
    }
    return YamlScalarNode(
      sourceName: name,
      line: startLine,
      value: _resolvePlainScalar(raw, startLine),
      quoted: false,
    );
  }

  String _parseMappingKey({required bool inFlow}) {
    final keyLine = _line;
    final c = _char;
    if (c == 0x22) {
      final decoded = _parseDoubleQuoted();
      _skipHorizontalSpaces();
      return decoded;
    }
    if (c == 0x27) {
      final decoded = _parseSingleQuoted();
      _skipHorizontalSpaces();
      return decoded;
    }
    if (c == 0x3F) {
      // '?'
      _fail('Complex mapping keys ("?") are not allowed.', keyLine);
    }
    if (c == 0x5B || c == 0x7B) {
      _fail('Collection mapping keys are not allowed.', keyLine);
    }
    _rejectForbiddenLeadingIndicator(c, keyLine);

    final start = _pos;
    var end = _pos;
    while (!_isEof) {
      final ch = _char;
      if (ch == 0x0A) {
        _fail('Expected ":" after mapping key.', keyLine);
      }
      if (ch == 0x3A) {
        final next = _pos + 1 < text.length ? text.codeUnitAt(_pos + 1) : -1;
        if (next == -1 ||
            next == 0x20 ||
            next == 0x0A ||
            next == 0x09 ||
            (inFlow && (next == 0x2C || next == 0x7D || next == 0x5D))) {
          break;
        }
      }
      if (inFlow &&
          (ch == 0x2C ||
              ch == 0x7D ||
              ch == 0x5D ||
              ch == 0x7B ||
              ch == 0x5B)) {
        _fail('Expected ":" after mapping key.', keyLine);
      }
      if (ch == 0x23 && _pos > start && text.codeUnitAt(_pos - 1) == 0x20) {
        _fail('Expected ":" before comment on mapping key line.', keyLine);
      }
      if (ch == 0x09) {
        _fail('Tab characters are not allowed outside quoted strings.');
      }
      _advance();
      end = _pos;
    }

    final raw = text.substring(start, end).trimRight();
    if (raw.isEmpty) {
      _fail('Empty mapping key is not allowed.', keyLine);
    }
    if (raw == '<<') {
      _fail('YAML merge keys ("<<") are not allowed.', keyLine);
    }
    final resolved = _resolvePlainScalar(raw, keyLine);
    if (resolved is! String) {
      _fail(
        'Mapping key "$raw" must be a string, not ${resolved.runtimeType}.',
        keyLine,
      );
    }
    return resolved;
  }

  bool _looksLikeMappingEntryOnCurrentLine() {
    var i = _pos;
    if (i >= text.length) return false;
    final first = text.codeUnitAt(i);
    if (first == 0x22) {
      // Double-quoted key.
      i++;
      while (i < text.length) {
        final ch = text.codeUnitAt(i);
        if (ch == 0x5C) {
          i += 2;
          continue;
        }
        if (ch == 0x22) {
          i++;
          break;
        }
        if (ch == 0x0A) return false;
        i++;
      }
      while (i < text.length && text.codeUnitAt(i) == 0x20) {
        i++;
      }
      if (i >= text.length || text.codeUnitAt(i) != 0x3A) return false;
      final after = i + 1 < text.length ? text.codeUnitAt(i + 1) : -1;
      return after == -1 || after == 0x20 || after == 0x0A || after == 0x09;
    }
    if (first == 0x27) {
      // Single-quoted key.
      i++;
      while (i < text.length) {
        final ch = text.codeUnitAt(i);
        if (ch == 0x27) {
          if (i + 1 < text.length && text.codeUnitAt(i + 1) == 0x27) {
            i += 2;
            continue;
          }
          i++;
          break;
        }
        if (ch == 0x0A) return false;
        i++;
      }
      while (i < text.length && text.codeUnitAt(i) == 0x20) {
        i++;
      }
      if (i >= text.length || text.codeUnitAt(i) != 0x3A) return false;
      final after = i + 1 < text.length ? text.codeUnitAt(i + 1) : -1;
      return after == -1 || after == 0x20 || after == 0x0A || after == 0x09;
    }

    // Plain key.
    while (i < text.length) {
      final ch = text.codeUnitAt(i);
      if (ch == 0x0A) return false;
      if (ch == 0x23 && i > _pos && text.codeUnitAt(i - 1) == 0x20) {
        return false;
      }
      if (ch == 0x3A) {
        final next = i + 1 < text.length ? text.codeUnitAt(i + 1) : -1;
        if (next == -1 || next == 0x20 || next == 0x0A || next == 0x09) {
          return i > _pos;
        }
      }
      i++;
    }
    return false;
  }

  void _rejectForbiddenLeadingIndicator(int c, int line) {
    switch (c) {
      case 0x21: // '!'
        _fail(
          'YAML tags ("!") are not allowed; quote values starting with "!".',
          line,
        );
      case 0x26: // '&'
        _fail('YAML anchors ("&") are not allowed.', line);
      case 0x2A: // '*'
        _fail('YAML aliases ("*") are not allowed.', line);
      case 0x7C: // '|'
      case 0x3E: // '>'
        _fail(
          'YAML block scalars ("|" / ">") are not allowed in workflow YAML.',
          line,
        );
      case 0x25: // '%'
        _fail('YAML directives ("%") are not allowed.', line);
      case 0x40: // '@'
      case 0x60: // '`'
        _fail(
          'Reserved YAML indicator "${String.fromCharCode(c)}" must be quoted.',
          line,
        );
    }
  }

  Object? _resolvePlainScalar(String raw, int line) {
    if (raw == 'true') return true;
    if (raw == 'false') return false;
    if (raw == 'null') return null;
    if (_canonicalIntPattern.hasMatch(raw)) {
      final parsed = int.tryParse(raw);
      if (parsed == null) {
        _fail('Integer literal "$raw" is out of 64-bit signed range.', line);
      }
      return parsed;
    }
    return raw;
  }

  String _parseDoubleQuoted() {
    final startLine = _line;
    _advance(); // consume opening '"'
    final buffer = StringBuffer();
    while (!_isEof) {
      final c = _char;
      if (c == 0x22) {
        _advance();
        return buffer.toString();
      }
      if (c == 0x0A) {
        _fail('Unterminated double-quoted string.', startLine);
      }
      if (c == 0x5C) {
        _advance();
        if (_isEof) _fail('Unterminated escape sequence.', startLine);
        final esc = _char;
        _advance();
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
          case 0x30:
            buffer.writeCharCode(0);
          case 0x61:
            buffer.writeCharCode(0x07);
          case 0x76:
            buffer.writeCharCode(0x0B);
          case 0x65:
            buffer.writeCharCode(0x1B);
          case 0x20:
            buffer.write(' ');
          case 0x5F:
            buffer.writeCharCode(0xA0);
          case 0x4E:
            buffer.writeCharCode(0x85);
          case 0x4C:
            buffer.writeCharCode(0x2028);
          case 0x50:
            buffer.writeCharCode(0x2029);
          case 0x78:
            buffer.writeCharCode(_readHexEscape(2, startLine));
          case 0x75:
            final codeUnit = _readHexEscape(4, startLine);
            if (codeUnit >= 0xD800 && codeUnit <= 0xDBFF) {
              if (_pos + 6 <= text.length &&
                  text.codeUnitAt(_pos) == 0x5C &&
                  text.codeUnitAt(_pos + 1) == 0x75) {
                _advance();
                _advance();
                final low = _readHexEscape(4, startLine);
                if (low >= 0xDC00 && low <= 0xDFFF) {
                  final cp =
                      0x10000 + ((codeUnit - 0xD800) << 10) + (low - 0xDC00);
                  buffer.writeCharCode(cp);
                  continue;
                }
              }
              _fail('Invalid UTF-16 surrogate escape in string.', startLine);
            }
            if (codeUnit >= 0xDC00 && codeUnit <= 0xDFFF) {
              _fail('Invalid lone low surrogate escape in string.', startLine);
            }
            buffer.writeCharCode(codeUnit);
          case 0x55:
            final cp = _readHexEscape(8, startLine);
            if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) {
              _fail('Invalid Unicode code point escape.', startLine);
            }
            buffer.writeCharCode(cp);
          default:
            _fail(
              'Unsupported escape sequence "\\${String.fromCharCode(esc)}".',
              startLine,
            );
        }
        continue;
      }
      buffer.writeCharCode(c);
      _advance();
    }
    _fail('Unterminated double-quoted string.', startLine);
  }

  int _readHexEscape(int digits, int line) {
    if (_pos + digits > text.length) {
      _fail('Truncated hex escape sequence.', line);
    }
    var value = 0;
    for (var i = 0; i < digits; i++) {
      final c = _char;
      final int digit;
      if (c >= 0x30 && c <= 0x39) {
        digit = c - 0x30;
      } else if (c >= 0x41 && c <= 0x46) {
        digit = c - 0x41 + 10;
      } else if (c >= 0x61 && c <= 0x66) {
        digit = c - 0x61 + 10;
      } else {
        _fail('Invalid hex digit in escape sequence.', line);
      }
      value = (value << 4) | digit;
      _advance();
    }
    return value;
  }

  String _parseSingleQuoted() {
    final startLine = _line;
    _advance(); // consume opening '\''
    final buffer = StringBuffer();
    while (!_isEof) {
      final c = _char;
      if (c == 0x27) {
        _advance();
        if (!_isEof && _char == 0x27) {
          buffer.write("'");
          _advance();
          continue;
        }
        return buffer.toString();
      }
      if (c == 0x0A) {
        _fail('Unterminated single-quoted string.', startLine);
      }
      buffer.writeCharCode(c);
      _advance();
    }
    _fail('Unterminated single-quoted string.', startLine);
  }
}
