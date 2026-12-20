/// Read-only committed Git object framing, strict UTF-8 path decoding, and
/// complete-inventory validation.
///
/// Portions of this file are adapted from Specwright
/// (https://github.com/sh1ny/specwright) at revision
/// `fbb3cc40009c6c4138b27ed4ac26282551a0cc62`:
/// - `cli/lib/src/vcs/codec.dart` (`decodeStrict`, `decodeReplacing`, `decodeText`, `_decode`)
/// - `cli/lib/src/vcs/git_backend.dart` (`Framing`, `failedRead`, `checkRead`, `readInventory`)
/// - `cli/lib/src/vcs/git_common.dart` (three-way `gitAncestor` exit handling)
///
/// Local changes: adapted to Dandori's `ComparisonSource` interface,
/// `FormatException` diagnostics with 4 KiB bounded control-escaped excerpts,
/// and strict `ls-tree -r -l -z --full-tree` header/mode/size/blob validation.
///
/// ---
/// MIT License
///
/// Copyright (c) 2026 Nikolay Bochev
///
/// Permission is hereby granted, free of charge, to any person obtaining a copy
/// of this software and associated documentation files (the "Software"), to deal
/// in the Software without restriction, including without limitation the rights
/// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
/// copies of the Software, and to permit persons to whom the Software is
/// furnished to do so, subject to the following conditions:
///
/// The above copyright notice and this permission notice shall be included in all
/// copies or substantial portions of the Software.
///
/// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
/// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
/// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
/// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
/// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
/// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
/// SOFTWARE.
library;

import 'dart:typed_data';

import 'configuration.dart' show ComparisonSource, TreeEntry;

/// Raw result of one read-only Git transport operation.
typedef GitReadResult = ({
  List<int> stdout,
  List<int> stderr,
  int exitCode,
  Object? streamError,
});

/// Transport callback supplying raw bytes and status for one logical Git read.
/// Operations: `head`, `parents`, `ancestor`, `tree`, `size`, and `blob`.
typedef GitReadTransport = Future<GitReadResult> Function(
  String operation,
  List<String> objects,
);

enum _Framing { nul, lf }

const int _maxDiagnosticBytes = 4096;
final RegExp _nonNegativeIntPattern = RegExp(r'^\d+$');

/// Decodes [bytes] strictly as UTF-8, throwing [FormatException] naming [what]
/// with invalid bytes escaped as `\xHH`.
///
/// Adapted from Specwright `cli/lib/src/vcs/codec.dart` (`decodeStrict`).
String decodeStrictUtf8(List<int> bytes, String what) {
  var valid = true;
  final shown = _decodeUtf8(bytes, (units, run) {
    valid = false;
    for (final b in run) {
      final hex = b.toRadixString(16).toUpperCase().padLeft(2, '0');
      units.addAll('\\x$hex'.codeUnits);
    }
  });
  if (!valid) {
    throw FormatException(
      '$what is not valid UTF-8: ${escapeControlCharacters(shown)}',
    );
  }
  return shown;
}

/// Decodes [bytes] for display with U+FFFD replacement and normalized newlines,
/// bounded to [_maxDiagnosticBytes] and with control characters escaped.
///
/// Adapted from Specwright `cli/lib/src/vcs/codec.dart` (`decodeText`,
/// `decodeReplacing`).
String formatDiagnosticBytes(List<int> bytes) {
  final bounded = bytes.length > _maxDiagnosticBytes
      ? bytes.sublist(0, _maxDiagnosticBytes)
      : bytes;
  final text = _decodeUtf8(
    bounded,
    (units, _) => units.add(0xfffd),
  ).replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  return escapeControlCharacters(text);
}

/// Escapes ASCII control characters in [text] so diagnostics never emit raw
/// terminal escapes or unescaped control bytes.
String escapeControlCharacters(String text) {
  final buffer = StringBuffer();
  for (final unit in text.codeUnits) {
    if (unit == 0x0A) {
      buffer.write(r'\n');
    } else if (unit == 0x0D) {
      buffer.write(r'\r');
    } else if (unit == 0x09) {
      buffer.write(r'\t');
    } else if (unit < 0x20 || unit == 0x7F) {
      buffer.write(
        '\\x${unit.toRadixString(16).toUpperCase().padLeft(2, '0')}',
      );
    } else {
      buffer.writeCharCode(unit);
    }
  }
  return buffer.toString();
}

/// Adapted from Specwright `cli/lib/src/vcs/codec.dart` (`_decode`).
String _decodeUtf8(
  List<int> b,
  void Function(List<int> units, List<int> invalidRun) onInvalid,
) {
  final units = <int>[];
  final n = b.length;
  var i = 0;
  while (i < n) {
    final b0 = b[i];
    if (b0 < 0x80) {
      units.add(b0);
      i++;
      continue;
    }
    int need;
    var lo = 0x80;
    var hi = 0xbf;
    if (b0 >= 0xc2 && b0 <= 0xdf) {
      need = 1;
    } else if (b0 >= 0xe0 && b0 <= 0xef) {
      need = 2;
      if (b0 == 0xe0) lo = 0xa0;
      if (b0 == 0xed) hi = 0x9f;
    } else if (b0 >= 0xf0 && b0 <= 0xf4) {
      need = 3;
      if (b0 == 0xf0) lo = 0x90;
      if (b0 == 0xf4) hi = 0x8f;
    } else {
      onInvalid(units, [b0]);
      i++;
      continue;
    }
    var cp = b0 & (0x3f >> need);
    var k = 1;
    for (; k <= need; k++) {
      if (i + k >= n) break;
      final c = b[i + k];
      if (c < (k == 1 ? lo : 0x80) || c > (k == 1 ? hi : 0xbf)) break;
      cp = (cp << 6) | (c & 0x3f);
    }
    if (k <= need) {
      onInvalid(units, b.sublist(i, i + k));
      i += k;
      continue;
    }
    if (cp >= 0x10000) {
      units
        ..add(0xd800 + ((cp - 0x10000) >> 10))
        ..add(0xdc00 + ((cp - 0x10000) & 0x3ff));
    } else {
      units.add(cp);
    }
    i += need + 1;
  }
  return String.fromCharCodes(units);
}

/// Builds a bounded [FormatException] for a failed Git read.
///
/// Adapted from Specwright `cli/lib/src/vcs/git_backend.dart` (`failedRead`).
FormatException _failedRead(
  String label, {
  int? exitCode,
  List<int> stderr = const <int>[],
  Object? streamError,
  String? why,
}) {
  final said = formatDiagnosticBytes(stderr);
  final String message;
  if (exitCode != null && exitCode != 0) {
    message = said.isNotEmpty
        ? '$label failed: $said'
        : '$label failed with exit status $exitCode';
  } else if (said.isNotEmpty) {
    message = '$label wrote to stderr, so its output is not trusted: $said';
  } else if (streamError != null) {
    message =
        '$label output ended with an error: ${escapeControlCharacters(streamError.toString())}';
  } else {
    message =
        '$label output ended inside a record${why == null ? '' : ' ($why)'}';
  }
  return FormatException(message);
}

/// Verifies exit status 0, empty stderr, and no stream error.
///
/// Adapted from Specwright `cli/lib/src/vcs/git_backend.dart` (`checkRead`).
void _checkRead(GitReadResult r, String label) {
  if (r.exitCode != 0 || r.stderr.isNotEmpty || r.streamError != null) {
    throw _failedRead(
      label,
      exitCode: r.exitCode,
      stderr: r.stderr,
      streamError: r.streamError,
    );
  }
}

/// Frames a complete listing into raw byte records on NUL or LF terminators.
///
/// Adapted from Specwright `cli/lib/src/vcs/git_backend.dart` (`readInventory`).
List<List<int>> _readInventory(
  GitReadResult r,
  String label, {
  required _Framing framing,
}) {
  _checkRead(r, label);
  final bytes = r.stdout;
  final terminator = framing == _Framing.nul ? 0 : 0x0a;
  final tokens = <List<int>>[];
  var start = 0;
  for (var i = 0; i < bytes.length; i++) {
    if (bytes[i] == terminator) {
      tokens.add(bytes.sublist(start, i));
      start = i + 1;
    }
  }
  if (start != bytes.length) {
    throw _failedRead(label, why: 'the last record has no terminator');
  }
  return tokens;
}

/// Committed-object reader over a checked repository transport.
/// Operations: head, parents, ancestor, tree, size and blob.
ComparisonSource gitObjectReader(
  GitReadTransport read, {
  required int objectWidth,
}) => _GitObjectReader(read, objectWidth: objectWidth);

class _GitObjectReader implements ComparisonSource {
  _GitObjectReader(this._read, {required this.objectWidth}) {
    if (objectWidth != 40 && objectWidth != 64) {
      throw FormatException(
        'Unsupported Git object width $objectWidth; expected 40 or 64.',
      );
    }
    _objectIdPattern = RegExp('^[0-9a-f]{$objectWidth}\$');
  }

  final GitReadTransport _read;
  final int objectWidth;
  late final RegExp _objectIdPattern;
  final Map<String, int> _blobSizes = <String, int>{};

  void _requireObjectId(String id, String label) {
    if (!_objectIdPattern.hasMatch(id)) {
      throw FormatException(
        'Invalid Git $label "${escapeControlCharacters(id)}" (expected $objectWidth lowercase hex characters).',
      );
    }
  }

  @override
  Future<String> head() async {
    final result = await _read('head', const []);
    final lines = _readInventory(result, 'git head', framing: _Framing.lf);
    if (lines.length != 1) {
      throw FormatException(
        'git head returned ${lines.length} records; expected 1.',
      );
    }
    final sha = decodeStrictUtf8(lines.single, 'HEAD commit');
    _requireObjectId(sha, 'HEAD commit');
    return sha;
  }

  @override
  Future<List<String>> parents(String commit) async {
    _requireObjectId(commit, 'commit');
    final result = await _read('parents', [commit]);
    final lines = _readInventory(result, 'git parents', framing: _Framing.lf);
    if (lines.length != 1) {
      throw FormatException(
        'git parents for "$commit" returned ${lines.length} records; expected 1.',
      );
    }
    final line = decodeStrictUtf8(lines.single, 'parent list');
    if (line.isEmpty) {
      throw FormatException(
        'git parents for "$commit" returned an empty line.',
      );
    }
    final parts = line.split(' ');
    if (parts.first != commit) {
      throw FormatException(
        'git parents returned commit "${escapeControlCharacters(parts.first)}", expected "$commit".',
      );
    }
    final parentIds = parts.sublist(1);
    for (final parent in parentIds) {
      _requireObjectId(parent, 'parent commit');
    }
    return List<String>.unmodifiable(parentIds);
  }

  @override
  Future<bool> isAncestor(String ancestor, String descendant) async {
    _requireObjectId(ancestor, 'ancestor commit');
    _requireObjectId(descendant, 'descendant commit');
    final result = await _read('ancestor', [ancestor, descendant]);
    // Adapted from Specwright `cli/lib/src/vcs/git_common.dart` (`gitAncestor`):
    // only a clean exit 0 or exit 1 with no stderr, stdout, or stream error is
    // a valid ancestry answer.
    if (result.streamError != null ||
        result.stderr.isNotEmpty ||
        result.stdout.isNotEmpty ||
        (result.exitCode != 0 && result.exitCode != 1)) {
      throw _failedRead(
        'git merge-base --is-ancestor',
        exitCode: result.exitCode,
        stderr: result.stderr,
        streamError: result.streamError,
        why: result.stdout.isNotEmpty ? 'unexpected stdout output' : null,
      );
    }
    return result.exitCode == 0;
  }

  @override
  Future<Map<String, TreeEntry>> tree(String commit) async {
    _requireObjectId(commit, 'commit');
    final result = await _read('tree', [commit]);
    final records = _readInventory(
      result,
      'git ls-tree',
      framing: _Framing.nul,
    );
    final entries = <String, TreeEntry>{};
    final pendingSizes = <String, int>{};

    for (final record in records) {
      if (record.isEmpty) {
        throw const FormatException('git ls-tree returned an empty record.');
      }
      final tab = record.indexOf(0x09);
      if (tab <= 0) {
        throw const FormatException(
          'Malformed git ls-tree record: missing header tab.',
        );
      }
      final headerText = decodeStrictUtf8(
        record.sublist(0, tab),
        'ls-tree header',
      );
      final headerParts = headerText
          .split(' ')
          .where((part) => part.isNotEmpty)
          .toList();
      if (headerParts.length != 4) {
        throw FormatException(
          'Malformed git ls-tree header "${escapeControlCharacters(headerText)}".',
        );
      }
      final mode = headerParts[0];
      final type = headerParts[1];
      final object = headerParts[2];
      final sizeText = headerParts[3];

      _requireObjectId(object, 'tree object');

      if (mode == '100644' || mode == '100755' || mode == '120000') {
        if (type != 'blob') {
          throw FormatException(
            'git ls-tree mode "$mode" requires object type "blob", got "$type".',
          );
        }
        if (!_nonNegativeIntPattern.hasMatch(sizeText)) {
          throw FormatException(
            'git ls-tree blob "$object" has invalid size "$sizeText".',
          );
        }
        final size = int.parse(sizeText);
        final priorSize = pendingSizes[object];
        if (priorSize != null && priorSize != size) {
          throw FormatException(
            'git ls-tree reported conflicting sizes ($priorSize vs $size) for blob "$object".',
          );
        }
        pendingSizes[object] = size;
      } else if (mode == '160000') {
        if (type != 'commit' || sizeText != '-') {
          throw FormatException(
            'git ls-tree gitlink mode "160000" requires type "commit" and size "-", got "$type" "$sizeText".',
          );
        }
      } else {
        throw FormatException(
          'Unsupported git ls-tree mode "$mode" for object "$object".',
        );
      }

      final pathBytes = record.sublist(tab + 1);
      if (pathBytes.isEmpty) {
        throw const FormatException(
          'Malformed git ls-tree record: empty path.',
        );
      }
      final path = decodeStrictUtf8(pathBytes, 'tree path');
      if (entries.containsKey(path)) {
        throw FormatException(
          'Duplicate path "${escapeControlCharacters(path)}" in git ls-tree output.',
        );
      }
      entries[path] = (mode: mode, object: object);
    }

    // Publish size cache only after the complete inventory validates cleanly.
    _blobSizes.addAll(pendingSizes);
    return Map<String, TreeEntry>.unmodifiable(entries);
  }

  @override
  Future<int> blobSize(String object) async {
    _requireObjectId(object, 'blob object');
    final cached = _blobSizes[object];
    if (cached != null) return cached;
    final result = await _read('size', [object]);
    final lines = _readInventory(result, 'git blob size', framing: _Framing.lf);
    if (lines.length != 1) {
      throw FormatException(
        'git blob size for "$object" returned ${lines.length} records; expected 1.',
      );
    }
    final text = decodeStrictUtf8(lines.single, 'blob size');
    if (!_nonNegativeIntPattern.hasMatch(text)) {
      throw FormatException(
        'Invalid Git blob size "${escapeControlCharacters(text)}" for "$object".',
      );
    }
    final parsed = int.parse(text);
    _blobSizes[object] = parsed;
    return parsed;
  }

  @override
  Future<List<int>> blob(String object) async {
    _requireObjectId(object, 'blob object');
    final expectedSize = await blobSize(object);
    final result = await _read('blob', [object]);
    _checkRead(result, 'git blob');
    if (result.stdout.length != expectedSize) {
      throw FormatException(
        'Git blob "$object" length ${result.stdout.length} does not match expected size $expectedSize.',
      );
    }
    return Uint8List.fromList(result.stdout).asUnmodifiableView();
  }
}
