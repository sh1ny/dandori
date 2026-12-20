/// Strict JSON decoder that rejects duplicate object keys at every nesting
/// level and distinguishes integer literals from floating-point literals.
library;

Object? strictJsonDecode(String source, {int? maxDepth}) {
  final parser = _StrictJsonParser(source, maxDepth: maxDepth);
  final value = parser.parseValue();
  parser.skipWhitespace();
  if (!parser.isAtEnd) {
    throw FormatException(
      'Unexpected trailing content in JSON.',
      source,
      parser.offset,
    );
  }
  return value;
}

class _StrictJsonParser {
  _StrictJsonParser(this.source, {this.maxDepth});

  final String source;
  final int? maxDepth;
  int offset = 0;
  int _depth = 0;

  bool get isAtEnd => offset >= source.length;

  void skipWhitespace() {
    while (!isAtEnd) {
      final code = source.codeUnitAt(offset);
      if (code == 0x20 || code == 0x09 || code == 0x0A || code == 0x0D) {
        offset++;
      } else {
        break;
      }
    }
  }

  Object? parseValue() {
    skipWhitespace();
    if (isAtEnd) {
      throw FormatException('Unexpected end of JSON input.', source, offset);
    }
    final code = source.codeUnitAt(offset);
    return switch (code) {
      0x7B => _parseObject(), // {
      0x5B => _parseArray(), // [
      0x22 => _parseString(), // "
      0x74 => _parseLiteral('true', true),
      0x66 => _parseLiteral('false', false),
      0x6E => _parseLiteral('null', null),
      0x2D || >= 0x30 && <= 0x39 => _parseNumber(),
      _ => throw FormatException(
        'Unexpected character "${source[offset]}" in JSON.',
        source,
        offset,
      ),
    };
  }

  Map<String, Object?> _parseObject() {
    _enterContainer();
    try {
      offset++; // {
      skipWhitespace();
      final result = <String, Object?>{};
      if (!isAtEnd && source.codeUnitAt(offset) == 0x7D) {
        offset++;
        return result;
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
        final keyOffset = offset;
        final key = _parseString();
        if (result.containsKey(key)) {
          throw FormatException(
            'Duplicate JSON object key "$key".',
            source,
            keyOffset,
          );
        }
        skipWhitespace();
        if (isAtEnd || source.codeUnitAt(offset) != 0x3A) {
          throw FormatException(
            'Expected ":" after JSON object key "$key".',
            source,
            offset,
          );
        }
        offset++; // :
        result[key] = parseValue();
        skipWhitespace();
        if (isAtEnd) {
          throw FormatException('Unterminated JSON object.', source, offset);
        }
        final next = source.codeUnitAt(offset);
        if (next == 0x7D) {
          offset++;
          return result;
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

  List<Object?> _parseArray() {
    _enterContainer();
    try {
      offset++; // [
      skipWhitespace();
      final result = <Object?>[];
      if (!isAtEnd && source.codeUnitAt(offset) == 0x5D) {
        offset++;
        return result;
      }
      while (true) {
        result.add(parseValue());
        skipWhitespace();
        if (isAtEnd) {
          throw FormatException('Unterminated JSON array.', source, offset);
        }
        final next = source.codeUnitAt(offset);
        if (next == 0x5D) {
          offset++;
          return result;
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

  void _enterContainer() {
    _depth++;
    if (maxDepth != null && _depth > maxDepth!) {
      throw FormatException(
        'JSON nesting exceeds maximum depth of $maxDepth.',
        source,
        offset,
      );
    }
  }

  String _parseString() {
    offset++; // "
    final buffer = StringBuffer();
    while (!isAtEnd) {
      final code = source.codeUnitAt(offset++);
      if (code == 0x22) {
        return buffer.toString();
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

  Object? _parseLiteral(String literal, Object? value) {
    if (source.startsWith(literal, offset)) {
      offset += literal.length;
      return value;
    }
    throw FormatException('Invalid JSON literal.', source, offset);
  }

  num _parseNumber() {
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

    var isFloat = false;
    if (!isAtEnd && source.codeUnitAt(offset) == 0x2E) {
      isFloat = true;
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
      isFloat = true;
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

    final text = source.substring(start, offset);
    if (isFloat) {
      return double.parse(text);
    }
    final parsed = int.tryParse(text);
    if (parsed == null) {
      throw FormatException(
        'JSON integer out of range: "$text".',
        source,
        start,
      );
    }
    return parsed;
  }

  bool _isDigit(int code) => code >= 0x30 && code <= 0x39;
}
