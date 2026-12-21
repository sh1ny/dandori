import 'dart:convert';

import 'codec.dart' show fullIdPattern;
import 'integrity.dart';
import 'workflow.dart';

const String legacyRootFileName = 'plan.md';
const String stagingDirPrefix = '.moving-';
const String sampleTempFileName = '.dandori-tmp-0000000000000000.tmp';
const String fallbackSlug = 'item';
const int maxSlugLength = 32;
const int minShortHexLength = 8;
const int fullHexLength = 32;

final RegExp readableStemPattern = RegExp(
  r'^([a-z0-9]+(?:-[a-z0-9]+)*)-([a-z])-([0-9a-f]{8,32})$',
);

enum RootLayout { legacy, readable }

typedef ParsedFullId = ({String prefix, String hex});
typedef ParsedReadableStem = ({String slug, String prefix, String shortHex});
typedef ClassifiedRootFolder = ({
  RootLayout layout,
  KindSpec kind,
  ParsedReadableStem? readable,
});
typedef ClassifiedChildStem = ({
  RootLayout layout,
  ParsedReadableStem? readable,
});

/// Normalizes a record title into a portable ASCII slug.
///
/// Lowercases ASCII A-Z, keeps ASCII letters and digits, replaces each other
/// run with one hyphen, trims edge hyphens, takes at most 32 ASCII characters,
/// trims any trailing hyphen, and falls back to `item` when empty.
String normalizeSlug(String title) {
  final buffer = StringBuffer();
  var pendingHyphen = false;
  for (final codeUnit in title.codeUnits) {
    if (codeUnit >= 0x41 && codeUnit <= 0x5A) {
      if (pendingHyphen && buffer.isNotEmpty) {
        buffer.write('-');
      }
      pendingHyphen = false;
      buffer.writeCharCode(codeUnit + 32);
    } else if ((codeUnit >= 0x61 && codeUnit <= 0x7A) ||
        (codeUnit >= 0x30 && codeUnit <= 0x39)) {
      if (pendingHyphen && buffer.isNotEmpty) {
        buffer.write('-');
      }
      pendingHyphen = false;
      buffer.writeCharCode(codeUnit);
    } else if (buffer.isNotEmpty) {
      pendingHyphen = true;
    }
  }

  var slug = buffer.toString();
  if (slug.length > maxSlugLength) {
    slug = slug.substring(0, maxSlugLength);
  }
  while (slug.endsWith('-')) {
    slug = slug.substring(0, slug.length - 1);
  }
  return slug.isEmpty ? fallbackSlug : slug;
}

ParsedFullId? parseFullId(String id) {
  final match = fullIdPattern.firstMatch(id);
  if (match == null) return null;
  return (prefix: match.group(1)!, hex: match.group(2)!);
}

ParsedReadableStem? parseReadableStem(String stem) {
  final match = readableStemPattern.firstMatch(stem);
  if (match == null) return null;
  final slug = match.group(1)!;
  if (slug.length > maxSlugLength) return null;
  return (slug: slug, prefix: match.group(2)!, shortHex: match.group(3)!);
}

bool readableStemMatchesId(ParsedReadableStem parsed, String fullId) {
  final id = parseFullId(fullId);
  if (id == null) return false;
  return id.prefix == parsed.prefix && id.hex.startsWith(parsed.shortHex);
}

ClassifiedRootFolder? classifyRootFolder(String folderName, Workflow workflow) {
  final legacy = parseFullId(folderName);
  if (legacy != null) {
    final kind = workflow.rootKindForPrefix(legacy.prefix);
    if (kind != null) {
      return (layout: RootLayout.legacy, kind: kind, readable: null);
    }
  }
  final readable = parseReadableStem(folderName);
  if (readable != null) {
    final kind = workflow.rootKindForPrefix(readable.prefix);
    if (kind != null) {
      return (layout: RootLayout.readable, kind: kind, readable: readable);
    }
  }
  return null;
}

ClassifiedChildStem? classifyChildStem(String stem, KindSpec expectedKind) {
  final legacy = parseFullId(stem);
  if (legacy != null && legacy.prefix == expectedKind.prefix) {
    return (layout: RootLayout.legacy, readable: null);
  }
  final readable = parseReadableStem(stem);
  if (readable != null && readable.prefix == expectedKind.prefix) {
    return (layout: RootLayout.readable, readable: readable);
  }
  return null;
}

/// Allocates the shortest unused readable stem for [fullId] and [title] under
/// case-insensitive reservation in [reservedLower], mutating [reservedLower]
/// when allocation succeeds. Returns null if every length through 32 hex
/// digits is already occupied.
String? allocateReadableStem({
  required String fullId,
  required String title,
  required Set<String> reservedLower,
}) {
  final parsed = parseFullId(fullId);
  if (parsed == null) return null;
  final slug = normalizeSlug(title);
  for (var len = minShortHexLength; len <= fullHexLength; len++) {
    final candidate = '$slug-${parsed.prefix}-${parsed.hex.substring(0, len)}';
    final key = candidate.toLowerCase();
    if (reservedLower.add(key)) {
      return candidate;
    }
  }
  return null;
}

/// Pure platform path-budget calculator for preflighting store directories,
/// record files, staging directories, temporary files, and the root index.
class PathBudget {
  const PathBudget({
    required this.separator,
    required this.isWindows,
    this.maxComponentUtf8Bytes = 255,
    this.maxComponentUtf16Units = 255,
    this.maxDirectoryUnits,
    this.maxFileUnits,
    this.countAbsoluteInUtf8Bytes = false,
  });

  factory PathBudget.forPlatform({
    required bool isWindows,
    bool isMacOS = false,
  }) {
    if (isWindows) {
      return const PathBudget(
        separator: r'\',
        isWindows: true,
        maxComponentUtf8Bytes: 255,
        maxComponentUtf16Units: 255,
        maxDirectoryUnits: 247,
        maxFileUnits: 259,
        countAbsoluteInUtf8Bytes: false,
      );
    }
    final nativeMax = isMacOS ? 1023 : 4095;
    return PathBudget(
      separator: '/',
      isWindows: false,
      maxComponentUtf8Bytes: 255,
      maxComponentUtf16Units: 255,
      maxDirectoryUnits: nativeMax,
      maxFileUnits: nativeMax,
      countAbsoluteInUtf8Bytes: true,
    );
  }

  final String separator;
  final bool isWindows;
  final int maxComponentUtf8Bytes;
  final int maxComponentUtf16Units;
  final int? maxDirectoryUnits;
  final int? maxFileUnits;
  final bool countAbsoluteInUtf8Bytes;

  String join(String checkoutPrefix, List<String> relativeSegments) {
    if (relativeSegments.isEmpty) return checkoutPrefix;
    var base = checkoutPrefix;
    while (base.length > 1 &&
        (base.endsWith('/') || base.endsWith(r'\')) &&
        !(isWindows && base.length == 3 && base[1] == ':')) {
      base = base.substring(0, base.length - 1);
    }
    final needsSep = !base.endsWith('/') && !base.endsWith(r'\');
    final suffix = relativeSegments.join(separator);
    return needsSep ? '$base$separator$suffix' : '$base$suffix';
  }

  int measureAbsolute(String absolutePath) => countAbsoluteInUtf8Bytes
      ? utf8.encode(absolutePath).length
      : absolutePath.length;

  String get _unitLabel =>
      countAbsoluteInUtf8Bytes ? 'UTF-8 bytes' : 'UTF-16 code units';

  List<Diagnostic> checkDirectory(
    String checkoutPrefix,
    List<String> relativeSegments,
  ) {
    final diagnostics = <Diagnostic>[];
    final dirPath = join(checkoutPrefix, relativeSegments);
    _checkComponents(relativeSegments, dirPath, diagnostics);
    final limit = maxDirectoryUnits;
    if (limit != null) {
      final length = measureAbsolute(dirPath);
      if (length > limit) {
        final excess = length - limit;
        diagnostics.add(
          Diagnostic(
            location: dirPath,
            rule: 'store.path_too_long',
            reason:
                'Directory path "$dirPath" is $length $_unitLabel, exceeding the directory limit of $limit by $excess.',
            repair:
                'Move the checkout to a path at least $excess $_unitLabel shorter and retry.',
          ),
        );
      }
    }
    return diagnostics;
  }

  List<Diagnostic> checkFile(
    String checkoutPrefix,
    List<String> relativeSegments, {
    bool includeTemp = true,
  }) {
    final diagnostics = <Diagnostic>[];
    final filePath = join(checkoutPrefix, relativeSegments);
    _checkComponents(relativeSegments, filePath, diagnostics);

    if (relativeSegments.length > 1) {
      final parentSegments = relativeSegments.sublist(
        0,
        relativeSegments.length - 1,
      );
      diagnostics.addAll(checkDirectory(checkoutPrefix, parentSegments));
    }

    final fileLimit = maxFileUnits;
    if (fileLimit != null) {
      final length = measureAbsolute(filePath);
      if (length > fileLimit) {
        final excess = length - fileLimit;
        diagnostics.add(
          Diagnostic(
            location: filePath,
            rule: 'store.path_too_long',
            reason:
                'File path "$filePath" is $length $_unitLabel, exceeding the file limit of $fileLimit by $excess.',
            repair:
                'Move the checkout to a path at least $excess $_unitLabel shorter and retry.',
          ),
        );
      }
    }

    if (includeTemp && relativeSegments.isNotEmpty) {
      final parentSegments = relativeSegments.sublist(
        0,
        relativeSegments.length - 1,
      );
      final tempSegments = [...parentSegments, sampleTempFileName];
      final tempPath = join(checkoutPrefix, tempSegments);
      _checkComponents([sampleTempFileName], tempPath, diagnostics);
      if (fileLimit != null) {
        final tempLength = measureAbsolute(tempPath);
        if (tempLength > fileLimit) {
          final excess = tempLength - fileLimit;
          diagnostics.add(
            Diagnostic(
              location: tempPath,
              rule: 'store.path_too_long',
              reason:
                  'Temporary file path "$tempPath" is $tempLength $_unitLabel, exceeding the file limit of $fileLimit by $excess.',
              repair:
                  'Move the checkout to a path at least $excess $_unitLabel shorter and retry.',
            ),
          );
        }
      }
    }

    return diagnostics;
  }

  void _checkComponents(
    List<String> segments,
    String fullPath,
    List<Diagnostic> diagnostics,
  ) {
    for (final segment in segments) {
      final utf8Length = utf8.encode(segment).length;
      if (utf8Length > maxComponentUtf8Bytes) {
        final excess = utf8Length - maxComponentUtf8Bytes;
        diagnostics.add(
          Diagnostic(
            location: fullPath,
            rule: 'store.path_too_long',
            reason:
                'Path component "$segment" is $utf8Length UTF-8 bytes, exceeding the $maxComponentUtf8Bytes-byte limit by $excess.',
            repair:
                'Shorten the path component by at least $excess UTF-8 bytes and retry.',
          ),
        );
      } else if (segment.length > maxComponentUtf16Units) {
        final excess = segment.length - maxComponentUtf16Units;
        diagnostics.add(
          Diagnostic(
            location: fullPath,
            rule: 'store.path_too_long',
            reason:
                'Path component "$segment" is ${segment.length} UTF-16 code units, exceeding the $maxComponentUtf16Units-unit limit by $excess.',
            repair:
                'Shorten the path component by at least $excess UTF-16 code units and retry.',
          ),
        );
      }
    }
  }
}
