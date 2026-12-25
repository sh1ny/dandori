import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'core/checks.dart' show CheckRegistry, resolveRegistryForCodec;
import 'core/modules.dart' show ModuleSectionContext;
import 'integrity.dart' show Diagnostic;
import 'json_strict.dart';
import 'triage.dart';
import 'types.dart';
import 'core/workflow.dart';

final RegExp designKeyPattern = RegExp(r'^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$');
final RegExp digestHexPattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp fullIdPattern = RegExp(r'^([a-z])-([0-9a-f]{32})$');
final RegExp _fenceOpenPattern = RegExp(r'^(`{3,}|~{3,})(.*)$');
final RegExp _structuralHeadingPattern = RegExp(r'^(#{1,3})(?: (.*))?$');
final RegExp _designHeadingPattern = RegExp(
  r'^### \[([a-z][a-z0-9]*(?:-[a-z0-9]+)*)\] (.+)$',
);

class DesignBlock {
  const DesignBlock({
    required this.key,
    required this.heading,
    required this.title,
    required this.body,
  });

  final String key;
  final String heading;
  final String title;
  final String body;
}

class ParsedBody {
  const ParsedBody({
    required this.title,
    required this.sections,
    required this.rawSections,
    required this.structuralHeadings,
  });

  final String title;
  final Map<String, String> sections;
  final Map<String, String> rawSections;
  final List<String> structuralHeadings;
}

class DesignSectionLines {
  const DesignSectionLines({
    required this.preambleLines,
    required this.blockOrder,
    required this.blockLines,
  });

  final List<String> preambleLines;
  final List<String> blockOrder;
  final Map<String, List<String>> blockLines;
}

/// Format exception carrying a structured [Diagnostic] from a registered
/// section validator so callers can surface its rule, location, field, reason,
/// and repair verbatim while preserving [FormatException] compatibility.
class SectionDiagnosticException extends FormatException {
  SectionDiagnosticException(this.diagnostic) : super(diagnostic.reason);

  final Diagnostic diagnostic;
}

/// Format codec abstraction so alternative document formats can be swapped in
/// without changing the engine or store contracts.
abstract interface class DocumentCodec {
  Workflow get workflow;

  Stored decode(String text, {bool allowDraftEdits = false});

  String encode(Item item);

  Map<String, String> computeLocks(Item item);

  Map<String, String> rawSections(Item item);

  ParsedBody parseBody(String kind, String text, {int? format});

  List<DesignBlock> parseDesignBlocks(String designBody);

  DesignSectionLines splitDesignSectionLines(String rawSectionText);

  String renderDesignBlocks(List<DesignBlock> blocks);

  String renderBody(Item item);

  String sha256Hex(String value);
}

/// Internal codec extension exposing module section validators and registry
/// bindings without adding members to the public [DocumentCodec] interface.
abstract interface class RegistryAwareCodec implements DocumentCodec {
  Map<String, Object? Function(ModuleSectionContext)> get sectionValidators;

  /// Registry pinned to this codec by a configured workflow runner. Passing a
  /// different explicit registry to engine, graph, or replay calls is rejected.
  CheckRegistry? get boundRegistry;

  /// Fallback registry supplied by a host compatibility adapter (such as
  /// [MarkdownCodec]) when callers omit an explicit registry.
  CheckRegistry? get defaultRegistry;
}

/// Record validator hook invoked by the codec after structural decoding.
typedef RecordValidator = void Function(
  Item item,
  DocumentCodec codec, {
  String? planOwner,
});

class CoreMarkdownCodec implements DocumentCodec, RegistryAwareCodec {
  const CoreMarkdownCodec({
    required Workflow workflow,
    this.validateRecord,
    this.sectionValidators = const {},
    this.boundRegistry,
  }) : _workflow = workflow;

  /// Protected constructor for host compatibility adapters that resolve a
  /// deferred workflow getter when [workflow] is omitted.
  const CoreMarkdownCodec.deferred({
    Workflow? workflow,
    this.validateRecord,
    this.sectionValidators = const {},
    this.boundRegistry,
  }) : _workflow = workflow;

  final Workflow? _workflow;

  @override
  Workflow get workflow {
    final resolved = _workflow;
    if (resolved == null) {
      throw StateError('CoreMarkdownCodec requires an explicit Workflow.');
    }
    return resolved;
  }

  final RecordValidator? validateRecord;

  @override
  final Map<String, Object? Function(ModuleSectionContext)> sectionValidators;

  @override
  final CheckRegistry? boundRegistry;

  @override
  CheckRegistry? get defaultRegistry => null;

  @override
  String sha256Hex(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  @override
  Stored decode(String text, {bool allowDraftEdits = false}) {
    final normalized = _normalizeText(text);
    final lines = normalized.split('\n');
    // normalized ends with '\n', so the last split entry is empty.
    lines.removeLast();

    if (lines.isEmpty || lines.first != '---') {
      throw const FormatException(
        'Document must start with "---" front matter.',
      );
    }

    final fmEnd = _findClosingFrontMatter(lines);
    final frontMatterLines = lines.sublist(1, fmEnd);
    final parsedFront = _parseFrontMatter(frontMatterLines);
    final fields = parsedFront.fields;
    final seal = parsedFront.seal;

    final kindName = fields['kind'];
    if (kindName is! String || !workflow.kinds.containsKey(kindName)) {
      throw FormatException('Unknown or invalid kind "$kindName".');
    }
    final format = fields['format'];
    if (format is! int) {
      throw FormatException(
        'Unsupported or invalid format version "$format"; expected an integer.',
      );
    }
    final kindSpec = workflow.resolveKind(kindName, format);
    if (kindSpec == null) {
      throw FormatException(
        'Unsupported format version "$format" for kind "$kindName".',
      );
    }

    _validateFrontMatterKeyOrder(parsedFront.keyOrder, kindSpec);

    final bodyLines = lines.sublist(fmEnd + 1);
    final parsedBody = _parseBodyLines(kindSpec, bodyLines);

    final item = (
      fields: fields,
      title: parsedBody.title,
      sections: parsedBody.sections,
    );

    _validateSeal(
      seal: seal,
      kindSpec: kindSpec,
      status: fields['status'],
      hasLocks: fields.containsKey('locks'),
      metadataText: parsedFront.metadataForHash,
      structuralHeadings: parsedBody.structuralHeadings,
      rawSections: parsedBody.rawSections,
      allowDraftEdits: allowDraftEdits,
    );

    final changed = _changedSections(
      seal: seal,
      kindSpec: kindSpec,
      rawSections: parsedBody.rawSections,
    );

    // Validate basic fields and section shapes even before full replay.
    validateRecordFieldsAndShapes(item, this);
    validateRecord?.call(item, this);

    return (
      item: item,
      revision: sha256Hex(normalized),
      changed: List<String>.unmodifiable(changed),
    );
  }

  @override
  String encode(Item item) {
    validateRecordFieldsAndShapes(item, this);
    final format = item.fields['format'] as int;
    final kindSpec = workflow.resolveKind(
      item.fields['kind'] as String,
      format,
    )!;

    final front = StringBuffer('---\n');
    final fieldKeys = [
      ...workflow.fieldOrder,
      for (final cf in kindSpec.customFields) cf.id,
    ];
    for (final key in fieldKeys) {
      if (!item.fields.containsKey(key)) continue;
      final value = item.fields[key];
      if (key == 'history') {
        front.writeln('history:');
        for (final event in value as List) {
          front.writeln('  - ${jsonEncode(event)}');
        }
      } else {
        front.writeln('$key: ${jsonEncode(value)}');
      }
    }

    final renderedBody = renderBody(item);
    final parsedBody = parseBody(kindSpec.name, renderedBody, format: format);
    final structureText = '${parsedBody.structuralHeadings.join('\n')}\n';

    final seal = <String, String>{
      'metadata': sha256Hex('$front---\n'),
      'structure': sha256Hex(structureText),
      for (final section in kindSpec.sections)
        section.name: sha256Hex(parsedBody.rawSections[section.name]!),
    };

    return '${front}seal: ${jsonEncode(seal)}\n---\n$renderedBody';
  }

  @override
  Map<String, String> computeLocks(Item item) {
    final kindSpec = workflow.resolveKindForItem(item.fields);
    if (kindSpec == null) {
      throw FormatException(
        'Invalid kind "${item.fields['kind']}" or format "${item.fields['format']}" for lock calculation.',
      );
    }
    final raw = _renderRawSections(kindSpec, item.sections);
    final identityValues = [
      for (final key in workflow.identityLockFields) '${item.fields[key]}',
      if (kindSpec.allowsAssignee && item.fields.containsKey('assignee'))
        'assignee=${item.fields['assignee']}',
    ].join('\n');

    final result = <String, String>{
      for (final section in kindSpec.sections)
        if (kindSpec.lockedSections.contains(section.name))
          section.name: sha256Hex(raw[section.name]!),
    };
    for (final extra in workflow.lockExtraFields) {
      if (extra == workflow.titleLockKey) {
        result[extra] = sha256Hex(item.title);
      } else if (extra == workflow.identityLockKey) {
        result[extra] = sha256Hex(identityValues);
      } else {
        result[extra] = sha256Hex('${item.fields[extra]}');
      }
    }
    return result;
  }

  @override
  Map<String, String> rawSections(Item item) {
    final kindSpec = workflow.resolveKindForItem(item.fields);
    if (kindSpec == null) {
      throw FormatException(
        'Invalid kind "${item.fields['kind']}" or format "${item.fields['format']}".',
      );
    }
    return _renderRawSections(kindSpec, item.sections);
  }

  @override
  ParsedBody parseBody(String kind, String text, {int? format}) {
    final targetFormat = format ?? workflow.creationFormatFor(kind);
    final kindSpec = workflow.resolveKind(kind, targetFormat);
    if (kindSpec == null) {
      throw FormatException(
        'Unknown kind "$kind" or unsupported format "$targetFormat".',
      );
    }
    final normalized = _normalizeText(text, requireTrailingNewline: false);
    final lines = normalized.split('\n');
    if (lines.isNotEmpty && lines.last.isEmpty && normalized.endsWith('\n')) {
      lines.removeLast();
    }
    return _parseBodyLines(kindSpec, lines);
  }

  @override
  String renderBody(Item item) {
    final kindSpec = workflow.resolveKindForItem(item.fields)!;
    final raw = _renderRawSections(kindSpec, item.sections);
    final buffer = StringBuffer('# ${item.title}\n\n');
    for (final section in kindSpec.sections) {
      buffer.write(raw[section.name]!);
    }
    return buffer.toString();
  }

  @override
  DesignSectionLines splitDesignSectionLines(String rawSectionText) {
    final normalized = _normalizeText(
      rawSectionText,
      requireTrailingNewline: false,
    );
    final trimmed = normalized.endsWith('\n')
        ? normalized.substring(0, normalized.length - 1)
        : normalized;
    final lines = trimmed.isEmpty ? const <String>[] : trimmed.split('\n');

    final preambleLines = <String>[];
    final blockOrder = <String>[];
    final blockLines = <String, List<String>>{};
    String? currentKey;
    List<String>? currentLines;
    String? fenceChar;
    var fenceLength = 0;

    for (final line in lines) {
      if (fenceChar != null) {
        if (_closesFence(line, fenceChar, fenceLength)) {
          fenceChar = null;
          fenceLength = 0;
        }
        (currentLines ?? preambleLines).add(line);
        continue;
      }

      final opened = _matchFenceOpen(line);
      if (opened != null) {
        fenceChar = opened.$1;
        fenceLength = opened.$2;
        (currentLines ?? preambleLines).add(line);
        continue;
      }

      final designMatch = _designHeadingPattern.firstMatch(line);
      if (designMatch != null) {
        final key = designMatch.group(1)!;
        if (blockLines.containsKey(key)) {
          throw FormatException('Duplicate Design block key "$key".');
        }
        currentKey = key;
        blockOrder.add(key);
        currentLines = <String>[line];
        blockLines[currentKey] = currentLines;
        continue;
      }

      (currentLines ?? preambleLines).add(line);
    }

    if (fenceChar != null) {
      throw const FormatException('Unclosed code fence inside Design section.');
    }

    return DesignSectionLines(
      preambleLines: preambleLines,
      blockOrder: blockOrder,
      blockLines: blockLines,
    );
  }

  @override
  List<DesignBlock> parseDesignBlocks(String designBody) {
    final normalized = _normalizeText(
      designBody,
      requireTrailingNewline: false,
    );
    final lines = normalized.split('\n');
    final blocks = <DesignBlock>[];
    final seenKeys = <String>{};

    String? currentKey;
    String? currentHeading;
    String? currentTitle;
    var blockBodyLines = <String>[];
    String? fenceChar;
    int fenceLength = 0;

    void finishBlock() {
      if (currentKey == null) return;
      if (blockBodyLines.isEmpty || blockBodyLines.first.isNotEmpty) {
        throw FormatException(
          'Design block "$currentKey" must separate its heading and body with a blank line.',
        );
      }
      final contentLines = blockBodyLines.sublist(1);
      while (contentLines.isNotEmpty && contentLines.last.isEmpty) {
        contentLines.removeLast();
      }
      final body = contentLines.join('\n');
      if (body.trim().isEmpty) {
        throw FormatException('Design block "$currentKey" has an empty body.');
      }
      blocks.add(
        DesignBlock(
          key: currentKey,
          heading: currentHeading!,
          title: currentTitle!,
          body: body,
        ),
      );
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (fenceChar != null) {
        if (_closesFence(line, fenceChar, fenceLength)) {
          fenceChar = null;
          fenceLength = 0;
        }
        if (currentKey == null) {
          throw const FormatException(
            'Design section cannot have a preamble before the first block.',
          );
        }
        blockBodyLines.add(line);
        continue;
      }

      final opened = _matchFenceOpen(line);
      if (opened != null) {
        if (currentKey == null) {
          throw const FormatException(
            'Design section cannot have a preamble before the first block.',
          );
        }
        fenceChar = opened.$1;
        fenceLength = opened.$2;
        blockBodyLines.add(line);
        continue;
      }

      final headingMatch = _structuralHeadingPattern.firstMatch(line);
      if (headingMatch != null) {
        final hashes = headingMatch.group(1)!;
        if (hashes != '###') {
          throw FormatException(
            'Unexpected heading "$line" inside Design section.',
          );
        }
        final designMatch = _designHeadingPattern.firstMatch(line);
        if (designMatch == null) {
          throw FormatException(
            'Invalid Design block heading "$line"; expected "### [key] Title".',
          );
        }
        final key = designMatch.group(1)!;
        final title = designMatch.group(2)!;
        if (title.trim().isEmpty) {
          throw FormatException(
            'Design block "$key" must have a nonblank title.',
          );
        }
        if (!seenKeys.add(key)) {
          throw FormatException('Duplicate Design block key "$key".');
        }
        if (currentKey != null) {
          if (blockBodyLines.isEmpty || blockBodyLines.last.isNotEmpty) {
            throw FormatException(
              'Design block "$currentKey" must end with a blank separator line before "$key".',
            );
          }
          blockBodyLines.removeLast();
          finishBlock();
        }
        currentKey = key;
        currentHeading = line;
        currentTitle = title;
        blockBodyLines = <String>[];
        continue;
      }

      if (currentKey == null) {
        throw const FormatException(
          'Design section must start directly with a "### [key] Title" heading.',
        );
      }
      blockBodyLines.add(line);
    }

    if (fenceChar != null) {
      throw const FormatException('Unclosed code fence inside Design section.');
    }
    if (currentKey == null) {
      throw const FormatException(
        'Design section must contain at least one block.',
      );
    }
    finishBlock();
    return blocks;
  }

  @override
  String renderDesignBlocks(List<DesignBlock> blocks) {
    if (blocks.isEmpty) {
      throw const FormatException(
        'Design section must contain at least one block.',
      );
    }
    return [for (final block in blocks) '${block.heading}\n\n${block.body}']
        .join('\n\n');
  }

  Map<String, String> _renderRawSections(
    KindSpec kindSpec,
    Map<String, String> sections,
  ) {
    final result = <String, String>{};
    for (var i = 0; i < kindSpec.sections.length; i++) {
      final name = kindSpec.sections[i].name;
      final value = sections[name];
      if (value == null) {
        throw FormatException('Missing required section "$name".');
      }
      final isLast = i == kindSpec.sections.length - 1;
      result[name] = '## $name\n\n$value\n${isLast ? '' : '\n'}';
    }
    return result;
  }

  String _normalizeText(String text, {bool requireTrailingNewline = true}) {
    if (text.startsWith('\uFEFF')) {
      throw const FormatException('UTF-8 BOM is not allowed.');
    }
    if (text.contains('\x00')) {
      throw const FormatException('NUL byte is not allowed.');
    }
    final normalized = text.replaceAll('\r\n', '\n');
    if (normalized.contains('\r')) {
      throw const FormatException('Bare carriage return is not allowed.');
    }
    if (requireTrailingNewline && !normalized.endsWith('\n')) {
      throw const FormatException('Document must end with a final newline.');
    }
    return normalized;
  }

  int _findClosingFrontMatter(List<String> lines) {
    for (var i = 1; i < lines.length; i++) {
      if (lines[i] == '---') {
        return i;
      }
    }
    throw const FormatException(
      'Unterminated front matter; missing closing "---".',
    );
  }

  ({
    Fields fields,
    Map<String, String> seal,
    String metadataForHash,
    List<String> keyOrder,
  })
  _parseFrontMatter(List<String> frontLines) {
    final fields = <String, Object?>{};
    final keyOrder = <String>[];
    Map<String, String>? seal;
    final metadataBuffer = StringBuffer('---\n');

    var i = 0;
    while (i < frontLines.length) {
      final line = frontLines[i];
      if (line.isEmpty) {
        throw FormatException(
          'Blank line inside front matter at line ${i + 2}.',
        );
      }
      if (line.startsWith('  - ')) {
        throw FormatException(
          'Unexpected history list item outside "history:" at line ${i + 2}.',
        );
      }

      if (line == 'history:') {
        if (seal != null) {
          throw const FormatException(
            'Front matter key "history" cannot appear after "seal".',
          );
        }
        if (fields.containsKey('history')) {
          throw const FormatException('Duplicate front matter key "history".');
        }
        keyOrder.add('history');
        metadataBuffer.writeln(line);
        i++;

        final events = <Fields>[];
        while (i < frontLines.length && frontLines[i].startsWith('  - ')) {
          final eventLine = frontLines[i];
          final rawEvent = eventLine.substring(4);
          final decoded = strictJsonDecode(rawEvent);
          if (decoded is! Map<String, Object?>) {
            throw FormatException(
              'History event at line ${i + 2} must be a JSON object.',
            );
          }
          events.add(decoded);
          metadataBuffer.writeln(eventLine);
          i++;
        }
        fields['history'] = events;
        continue;
      }

      final colon = line.indexOf(': ');
      if (colon <= 0) {
        throw FormatException(
          'Invalid front matter line ${i + 2}: expected "key: value".',
        );
      }
      final key = line.substring(0, colon);
      final rawValue = line.substring(colon + 2);
      if (key == 'seal') {
        if (seal != null) {
          throw const FormatException('Duplicate front matter key "seal".');
        }
      } else {
        if (seal != null) {
          throw FormatException(
            'Front matter key "$key" cannot appear after "seal".',
          );
        }
        if (fields.containsKey(key)) {
          throw FormatException('Duplicate front matter key "$key".');
        }
      }
      keyOrder.add(key);

      final decoded = strictJsonDecode(rawValue);
      if (key == 'seal') {
        if (decoded is! Map<String, Object?>) {
          throw const FormatException(
            'Front matter "seal" must be a JSON object.',
          );
        }
        final sealMap = <String, String>{};
        for (final entry in decoded.entries) {
          final value = entry.value;
          if (value is! String || !digestHexPattern.hasMatch(value)) {
            throw FormatException('Invalid seal digest for "${entry.key}".');
          }
          sealMap[entry.key] = value;
        }
        seal = sealMap;
      } else {
        fields[key] = decoded;
        metadataBuffer.writeln(line);
      }
      i++;
    }

    if (seal == null) {
      throw const FormatException(
        'Missing required "seal" field in front matter.',
      );
    }
    metadataBuffer.writeln('---');
    return (
      fields: fields,
      seal: seal,
      metadataForHash: metadataBuffer.toString(),
      keyOrder: keyOrder,
    );
  }

  void _validateFrontMatterKeyOrder(List<String> keyOrder, KindSpec kindSpec) {
    final allowedOrder = [
      ...workflow.fieldOrder,
      for (final cf in kindSpec.customFields) cf.id,
      'seal',
    ];
    var lastOrderIndex = -1;
    for (final key in keyOrder) {
      final orderIndex = allowedOrder.indexOf(key);
      if (orderIndex == -1) {
        throw FormatException('Unknown front matter key "$key".');
      }
      if (orderIndex < lastOrderIndex) {
        throw FormatException('Front matter key "$key" is out of order.');
      }
      lastOrderIndex = orderIndex;
    }
  }

  ParsedBody _parseBodyLines(KindSpec kindSpec, List<String> lines) {
    if (lines.length < 3) {
      throw const FormatException('Document body is incomplete.');
    }
    final titleLine = lines[0];
    if (!titleLine.startsWith('# ')) {
      throw const FormatException('Document body must start with "# <title>".');
    }
    final title = titleLine.substring(2);
    if (title.trim().isEmpty) {
      throw const FormatException('Document title must be nonblank.');
    }
    if (lines[1].isNotEmpty) {
      throw const FormatException(
        'Require exactly one empty line after the title before the first section.',
      );
    }

    final expectedNames = kindSpec.sectionNames;
    final structuralHeadings = <String>[titleLine];
    final sectionSlices = <String, List<String>>{};
    final encounteredOrder = <String>[];

    String? currentSection;
    var currentLines = <String>[];
    String? fenceChar;
    int fenceLength = 0;

    for (var i = 2; i < lines.length; i++) {
      final line = lines[i];
      if (fenceChar != null) {
        if (_closesFence(line, fenceChar, fenceLength)) {
          fenceChar = null;
          fenceLength = 0;
        }
        currentLines.add(line);
        continue;
      }

      final opened = _matchFenceOpen(line);
      if (opened != null) {
        if (currentSection == null) {
          throw const FormatException(
            'Document body must begin with its first "## " heading after the title.',
          );
        }
        fenceChar = opened.$1;
        fenceLength = opened.$2;
        currentLines.add(line);
        continue;
      }

      final headingMatch = _structuralHeadingPattern.firstMatch(line);
      if (headingMatch != null) {
        final hashes = headingMatch.group(1)!;
        final headingText = headingMatch.group(2);
        if (hashes == '#') {
          throw FormatException('Unexpected level-1 heading "$line" in body.');
        }
        if (hashes == '##') {
          if (headingText == null || headingText.isEmpty) {
            throw const FormatException('Empty level-2 heading.');
          }
          if (currentSection != null) {
            sectionSlices[currentSection] = currentLines;
          }
          if (sectionSlices.containsKey(headingText)) {
            throw FormatException(
              'Duplicate section heading "## $headingText".',
            );
          }
          currentSection = headingText;
          encounteredOrder.add(headingText);
          structuralHeadings.add(line);
          currentLines = <String>[line];
          continue;
        }
        if (hashes == '###') {
          if (currentSection == null) {
            throw FormatException(
              'Unexpected level-3 heading "$line" before any section.',
            );
          }
          final sectionSpec = kindSpec.sectionByName(currentSection);
          if (sectionSpec == null ||
              sectionSpec.shape != SectionShape.designBlocks) {
            throw FormatException(
              'Unexpected level-3 heading "$line" inside section "$currentSection".',
            );
          }
          structuralHeadings.add(line);
          currentLines.add(line);
          continue;
        }
      }

      if (currentSection == null) {
        throw const FormatException(
          'Expected first section heading immediately after the blank line following title.',
        );
      }
      currentLines.add(line);
    }

    if (fenceChar != null) {
      throw const FormatException('Unclosed code fence in document body.');
    }
    if (currentSection != null) {
      sectionSlices[currentSection] = currentLines;
    }

    if (encounteredOrder.length != expectedNames.length) {
      throw FormatException(
        'Expected sections ${expectedNames.join(', ')}, found ${encounteredOrder.join(', ')}.',
      );
    }
    for (var i = 0; i < expectedNames.length; i++) {
      if (encounteredOrder[i] != expectedNames[i]) {
        throw FormatException(
          'Expected section "${expectedNames[i]}" at position ${i + 1}, found "${encounteredOrder[i]}".',
        );
      }
    }

    final sections = <String, String>{};
    final rawSections = <String, String>{};

    for (var i = 0; i < expectedNames.length; i++) {
      final name = expectedNames[i];
      final slice = sectionSlices[name]!;
      final isLast = i == expectedNames.length - 1;
      rawSections[name] = '${slice.join('\n')}\n';

      if (slice.length < 3 || slice[1].isNotEmpty) {
        throw FormatException(
          'Section "$name" must have a blank line after its heading and a nonblank body.',
        );
      }
      List<String> bodySlice;
      if (isLast) {
        bodySlice = slice.sublist(2);
      } else {
        if (slice.last.isNotEmpty) {
          throw FormatException(
            'Section "$name" must be separated from the next heading by a blank line.',
          );
        }
        bodySlice = slice.sublist(2, slice.length - 1);
      }
      final bodyText = bodySlice.join('\n');
      if (bodyText.trim().isEmpty) {
        throw FormatException('Section "$name" body must be nonblank.');
      }
      sections[name] = bodyText;
    }

    return ParsedBody(
      title: title,
      sections: sections,
      rawSections: rawSections,
      structuralHeadings: structuralHeadings,
    );
  }

  void _validateSeal({
    required Map<String, String> seal,
    required KindSpec kindSpec,
    required Object? status,
    required bool hasLocks,
    required String metadataText,
    required List<String> structuralHeadings,
    required Map<String, String> rawSections,
    required bool allowDraftEdits,
  }) {
    final expectedKeys = <String>{
      'metadata',
      'structure',
      ...kindSpec.sectionNames,
    };
    if (seal.length != expectedKeys.length ||
        !seal.keys.every(expectedKeys.contains)) {
      throw FormatException(
        'Seal keys ${seal.keys.toList()} do not match expected ${expectedKeys.toList()}.',
      );
    }

    final actualMetadata = sha256Hex(metadataText);
    if (seal['metadata'] != actualMetadata) {
      throw const FormatException('Front matter metadata does not match seal.');
    }

    final actualStructure = sha256Hex('${structuralHeadings.join('\n')}\n');
    if (seal['structure'] != actualStructure) {
      throw const FormatException(
        'Document heading structure does not match seal.',
      );
    }

    final changed = _changedSections(
      seal: seal,
      kindSpec: kindSpec,
      rawSections: rawSections,
    );
    if (changed.isEmpty) {
      return;
    }

    if (!allowDraftEdits) {
      throw FormatException(
        'Section seal mismatch for: ${changed.join(', ')}.',
      );
    }
    if (status is! String || !kindSpec.importableStatuses.contains(status)) {
      throw FormatException(
        'Cannot recover edits in status "$status"; only draft plans may be imported.',
      );
    }
    if (hasLocks) {
      throw const FormatException('Cannot import edits on a locked plan.');
    }
  }

  List<String> _changedSections({
    required Map<String, String> seal,
    required KindSpec kindSpec,
    required Map<String, String> rawSections,
  }) {
    final changed = <String>[];
    for (final section in kindSpec.sections) {
      final expected = seal[section.name];
      final actual = sha256Hex(rawSections[section.name]!);
      if (expected != actual) {
        changed.add(section.name);
      }
    }
    return changed;
  }

  (String, int)? _matchFenceOpen(String line) {
    final match = _fenceOpenPattern.firstMatch(line);
    if (match == null) return null;
    final run = match.group(1)!;
    final info = match.group(2)!;
    final ch = run[0];
    if (ch == '`' && info.contains('`')) {
      return null;
    }
    return (ch, run.length);
  }

  bool _closesFence(String line, String fenceChar, int minLength) {
    if (line.length < minLength) return false;
    var count = 0;
    while (count < line.length && line[count] == fenceChar) {
      count++;
    }
    if (count < minLength) return false;
    for (var i = count; i < line.length; i++) {
      if (line[i] != ' ') return false;
    }
    return true;
  }
}

/// Validates field types, constraints, and section body shapes against the
/// codec's workflow specification.
void validateRecordFieldsAndShapes(
  Item item,
  DocumentCodec codec, {
  Map<String, Object? Function(ModuleSectionContext)>? sectionValidators,
  CheckRegistry? registry,
}) {
  final workflow = codec.workflow;
  final fields = item.fields;

  final kindName = fields['kind'];
  if (kindName is! String || !workflow.kinds.containsKey(kindName)) {
    throw FormatException('Invalid kind "$kindName".');
  }

  final format = fields['format'];
  if (format is! int) {
    throw FormatException(
      'Unsupported or invalid format version "$format"; expected an integer.',
    );
  }
  final kindSpec = workflow.resolveKind(kindName, format);
  if (kindSpec == null) {
    throw FormatException(
      'Unsupported or invalid format version "$format" for kind "$kindName".',
    );
  }

  final id = fields['id'];
  if (id is! String) {
    throw const FormatException('Field "id" must be a string.');
  }
  final idMatch = fullIdPattern.firstMatch(id);
  if (idMatch == null || idMatch.group(1) != kindSpec.prefix) {
    throw FormatException(
      'Field "id" ("$id") must match "${kindSpec.prefix}-<32 lowercase hex digits>".',
    );
  }

  final status = fields['status'];
  if (status is! String || !kindSpec.allStatuses.contains(status)) {
    throw FormatException('Invalid status "$status" for kind "$kindName".');
  }

  final summaryField = workflow.summaryFieldName;
  final summary = fields[summaryField];
  if (summary is! String ||
      summary.trim().isEmpty ||
      summary.contains('\n') ||
      summary.contains('\r')) {
    throw FormatException(
      'Field "$summaryField" must be a nonblank single-line string.',
    );
  }
  if (summary.runes.length > workflow.summaryMaxScalarLength) {
    throw FormatException(
      'Field "$summaryField" exceeds ${workflow.summaryMaxScalarLength} Unicode scalar values.',
    );
  }

  if (kindSpec.hasOwner) {
    final owner = fields['owner'];
    if (owner is! String || owner.trim().isEmpty) {
      throw const FormatException('Field "owner" must be a nonblank string.');
    }
  } else if (fields.containsKey('owner')) {
    throw FormatException('Field "owner" is not allowed on kind "$kindName".');
  }

  if (fields.containsKey('assignee')) {
    if (!kindSpec.allowsAssignee) {
      throw FormatException(
        'Field "assignee" is not allowed on kind "$kindName".',
      );
    }
    final assignee = fields['assignee'];
    if (assignee is! String || assignee.trim().isEmpty) {
      throw const FormatException(
        'Field "assignee" must be a nonblank string when present.',
      );
    }
  }

  if (!fields.containsKey('parent')) {
    throw const FormatException('Missing required field "parent".');
  }
  final parent = fields['parent'];
  if (kindSpec.isRoot) {
    if (parent != null) {
      throw FormatException('Field "parent" must be null on kind "$kindName".');
    }
  } else {
    if (parent is! String || !fullIdPattern.hasMatch(parent)) {
      throw FormatException(
        'Field "parent" must be a full item ID on kind "$kindName".',
      );
    }
  }

  final depends = fields['depends'];
  if (depends is! List) {
    throw const FormatException('Field "depends" must be a list of task IDs.');
  }
  if (!kindSpec.allowsDepends && depends.isNotEmpty) {
    throw FormatException('Field "depends" must be empty on kind "$kindName".');
  }
  for (final dep in depends) {
    if (dep is! String || !fullIdPattern.hasMatch(dep)) {
      throw FormatException('Invalid dependency ID "$dep".');
    }
  }

  final design = fields['design'];
  if (design is! List) {
    throw const FormatException(
      'Field "design" must be a list of design references.',
    );
  }
  if (!kindSpec.allowsDesignRefs && design.isNotEmpty) {
    throw FormatException('Field "design" must be empty on kind "$kindName".');
  }
  for (final ref in design) {
    if (ref is! String || !_isValidDesignReferenceSyntax(ref, workflow)) {
      throw FormatException('Invalid design reference "$ref".');
    }
  }

  final history = fields['history'];
  if (history is! List || history.isEmpty) {
    throw const FormatException(
      'Field "history" must be a nonempty list of events.',
    );
  }
  for (final entry in history) {
    if (entry is! Map<String, Object?>) {
      throw const FormatException('Each history entry must be an object.');
    }
  }
  final lastEvent = history.last as Map<String, Object?>;
  if (lastEvent['to'] != status) {
    throw FormatException(
      'Field "status" ("$status") does not match last history event "to" ("${lastEvent['to']}").',
    );
  }

  final allowedFieldKeys = <String>{
    ...workflow.fieldOrder,
    for (final cf in kindSpec.customFields) cf.id,
  };
  for (final key in fields.keys) {
    if (!allowedFieldKeys.contains(key)) {
      throw FormatException('Unknown field "$key".');
    }
  }
  for (final cf in kindSpec.customFields) {
    if (!fields.containsKey(cf.id)) {
      if (cf.required) {
        throw FormatException('Missing required custom field "${cf.id}".');
      }
      continue;
    }
    final value = fields[cf.id];
    final valid = switch (cf.type) {
      CustomFieldType.string => value is String,
      CustomFieldType.integer => value is int,
      CustomFieldType.boolean => value is bool,
    };
    if (!valid) {
      throw FormatException(
        'Custom field "${cf.id}" must be of type ${cf.type.name}.',
      );
    }
    if (cf.ratingScale != null) {
      final scale = workflow.ratingScaleById(cf.ratingScale!);
      if (scale == null || scale.optionById(value as String) == null) {
        final allowed = scale?.values.map((v) => v.id).join(', ') ?? '';
        throw FormatException(
          'Custom field "${cf.id}" has invalid rating "$value"; expected one of: $allowed.',
        );
      }
    }
  }

  if (item.title.trim().isEmpty ||
      item.title.contains('\n') ||
      item.title.contains('\r')) {
    throw const FormatException('Title must be a nonblank single line.');
  }

  final expectedSectionNames = kindSpec.sectionNames;
  if (item.sections.length != expectedSectionNames.length) {
    throw FormatException(
      'Sections must match ${expectedSectionNames.join(', ')}.',
    );
  }
  final actualNames = item.sections.keys.toList();
  for (var i = 0; i < expectedSectionNames.length; i++) {
    if (actualNames[i] != expectedSectionNames[i]) {
      throw FormatException(
        'Expected section "${expectedSectionNames[i]}" at position ${i + 1}, got "${actualNames[i]}".',
      );
    }
  }

  final recordLocation = item.fields['id'] is String
      ? item.fields['id'] as String
      : '<record>';
  for (final spec in kindSpec.sections) {
    final body = item.sections[spec.name]!;
    validateSectionBody(
      spec,
      body,
      codec,
      kindSpec: kindSpec,
      formatVersion: format,
      location: recordLocation,
      sectionValidators: sectionValidators,
      registry: registry,
    );
  }

  if (kindSpec.designProfile != null) {
    final profile = workflow.designProfileById(kindSpec.designProfile!);
    if (profile == null) {
      throw FormatException(
        'Kind "${kindSpec.name}" references unknown designProfile "${kindSpec.designProfile}".',
      );
    }
    final designSection = kindSpec.designSection;
    if (designSection != null) {
      final blocks = codec.parseDesignBlocks(
        item.sections[designSection.name]!,
      );
      validateDesignBlocksProfile(blocks, workflow, profile);
    }
    final triageSection = kindSpec.triageChecklistSection;
    final detailSection = kindSpec.designDetailSection;
    if (triageSection != null) {
      final rows = parseTriageChecklist(
        item.sections[triageSection.name]!,
        workflow,
        profile,
        sectionLabel: triageSection.name,
      );
      if (detailSection != null) {
        final eval = evaluateTriage(rows, workflow, profile);
        final detailEntries = parseDesignDetail(
          item.sections[detailSection.name]!,
          detailSection.name,
          eval.requiredBlocks,
        );
        final declaredDesign = design.cast<String>().toSet();
        for (final entry in detailEntries.entries) {
          final value = entry.value;
          if (_isValidDesignReferenceSyntax(value, workflow)) {
            final refKey = value.substring(value.indexOf('#') + 1);
            if (refKey != entry.key) {
              throw FormatException(
                'Section "${detailSection.name}" entry "${entry.key}" references design block "#$refKey", expected "#${entry.key}".',
              );
            }
            if (!declaredDesign.contains(value)) {
              throw FormatException(
                'Section "${detailSection.name}" entry "${entry.key}" references "$value", which is not listed in design references.',
              );
            }
          }
        }
      }
    }
  }
}

/// Validates [body] against the shape of [spec].
///
/// Count limits apply only when [kindSpec] is given. They come from [registry],
/// or from the codec's registry when it is omitted.
void validateSectionBody(
  SectionSpec spec,
  String body,
  DocumentCodec codec, {
  KindSpec? kindSpec,
  int? formatVersion,
  String? location,
  Map<String, Object? Function(ModuleSectionContext)>? sectionValidators,
  CheckRegistry? registry,
}) {
  if (body.trim().isEmpty) {
    throw FormatException('Section "${spec.name}" must be nonblank.');
  }
  if (body.contains('\x00') || body.contains('\r')) {
    throw FormatException(
      'Section "${spec.name}" contains invalid control characters.',
    );
  }
  final shapeId = spec.effectiveShapeId;
  final effectiveLocation = location ?? spec.name;
  final effectiveValidators =
      sectionValidators ??
      (codec is RegistryAwareCodec ? codec.sectionValidators : const {});
  final validator = effectiveValidators[shapeId];
  if (validator != null) {
    _validateFencesAndNoStructuralHeadings(body, spec.name);
    final Object? result;
    try {
      result = validator(
        ModuleSectionContext(
          body: body,
          location: effectiveLocation,
          sectionName: spec.name,
          shapeId: shapeId,
        ),
      );
    } catch (error) {
      throw SectionDiagnosticException(
        Diagnostic(
          location: effectiveLocation,
          field: spec.name,
          rule: 'modules.section_validator_failed',
          reason:
              'Section validator "$shapeId" for "${spec.name}" threw: $error',
          repair:
              'Fix the section validator or supply valid content for "${spec.name}".',
        ),
      );
    }
    if (result is Future) {
      unawaited(result.then<void>((_) {}, onError: (_) {}));
      throw SectionDiagnosticException(
        Diagnostic(
          location: effectiveLocation,
          field: spec.name,
          rule: 'modules.section_validator_failed',
          reason:
              'Section validator "$shapeId" for "${spec.name}" returned a Future; section validators must be synchronous.',
          repair: 'Return a parsed value or Diagnostic synchronously from the section validator.',
        ),
      );
    }
    if (result is Diagnostic) {
      throw SectionDiagnosticException(result);
    }
    return;
  }
  switch (shapeId) {
    case 'prose':
      _validateFencesAndNoStructuralHeadings(body, spec.name);
    case 'designBlocks':
      codec.parseDesignBlocks(body);
    case 'bulletList':
      _validateFencesAndNoStructuralHeadings(body, spec.name);
      _validateBulletList(body, spec.name);
    case 'ratedBulletList':
      _validateFencesAndNoStructuralHeadings(body, spec.name);
      final limits = kindSpec == null
          ? null
          : resolveRegistryForCodec(codec, registry)
                .formatPolicyFor(
                  codec.workflow,
                  kindSpec,
                  formatVersion ??
                      kindSpec.formatNumber ??
                      codec.workflow.formatVersion,
                )
                ?.limits[spec.id ?? spec.name];
      parseRatedBulletList(
        body,
        codec.workflow,
        spec.ratingScale!,
        sectionName: spec.name,
        min: limits?.min,
        max: limits?.max,
      );
    case 'labeledFields':
      _validateFencesAndNoStructuralHeadings(body, spec.name);
      _validateLabeledFields(body, spec.name, spec.requiredLabels);
    case 'triageChecklist':
      _validateFencesAndNoStructuralHeadings(body, spec.name);
    case 'designDetail':
      _validateFencesAndNoStructuralHeadings(body, spec.name);
    default:
      throw SectionDiagnosticException(
        Diagnostic(
          location: effectiveLocation,
          field: spec.name,
          rule: 'modules.unknown_shape',
          reason:
              'Unknown section shape "$shapeId" for section "${spec.name}".',
          repair:
              'Register a section validator for "$shapeId" or select its module.',
        ),
      );
  }
}

void _validateLabeledFields(
  String body,
  String sectionName,
  List<String> requiredLabels,
) {
  final nonEmptyLines = <String>[];
  for (final line in body.split('\n')) {
    if (line.isEmpty) continue;
    nonEmptyLines.add(line);
  }
  if (nonEmptyLines.length != requiredLabels.length) {
    throw FormatException(
      'Section "$sectionName" must contain exactly ${requiredLabels.length} labeled fields in order: ${requiredLabels.join(', ')}.',
    );
  }
  for (var i = 0; i < requiredLabels.length; i++) {
    final label = requiredLabels[i];
    final prefix = '$label:';
    final line = nonEmptyLines[i];
    if (!line.startsWith(prefix)) {
      throw FormatException(
        'Section "$sectionName" line ${i + 1} must start with "$prefix", found "$line".',
      );
    }
    final value = line.substring(prefix.length);
    if (value.trim().isEmpty) {
      throw FormatException(
        'Section "$sectionName" field "$label" must have a nonblank single-line value.',
      );
    }
  }
}

/// Validates a replacement body for a single Design block: nonblank, no control
/// characters, balanced fences, and no structural level 1-3 headings.
void validateDesignBlockBody(String blockKey, String body) {
  if (body.trim().isEmpty) {
    throw FormatException('Design block "$blockKey" body must be nonblank.');
  }
  if (body.contains('\x00') || body.contains('\r')) {
    throw FormatException(
      'Design block "$blockKey" contains invalid control characters.',
    );
  }
  _validateFencesAndNoStructuralHeadings(body, 'Design#$blockKey');
}

void _validateFencesAndNoStructuralHeadings(String body, String sectionName) {
  final lines = body.split('\n');
  String? fenceChar;
  int fenceLength = 0;
  for (final line in lines) {
    if (fenceChar != null) {
      if (_closesFenceLine(line, fenceChar, fenceLength)) {
        fenceChar = null;
        fenceLength = 0;
      }
      continue;
    }
    final open = _fenceOpenPattern.firstMatch(line);
    if (open != null) {
      final run = open.group(1)!;
      final info = open.group(2)!;
      if (run[0] != '`' || !info.contains('`')) {
        fenceChar = run[0];
        fenceLength = run.length;
        continue;
      }
    }
    if (_structuralHeadingPattern.hasMatch(line)) {
      throw FormatException(
        'Unexpected structural heading "$line" in section "$sectionName".',
      );
    }
  }
  if (fenceChar != null) {
    throw FormatException('Unclosed code fence in section "$sectionName".');
  }
}

bool _closesFenceLine(String line, String fenceChar, int minLength) {
  if (line.length < minLength) return false;
  var count = 0;
  while (count < line.length && line[count] == fenceChar) {
    count++;
  }
  if (count < minLength) return false;
  for (var i = count; i < line.length; i++) {
    if (line[i] != ' ') return false;
  }
  return true;
}

void _validateBulletList(String body, String sectionName) {
  var count = 0;
  for (final line in body.split('\n')) {
    if (line.isEmpty) continue;
    if (!line.startsWith('- ') || line.substring(2).trim().isEmpty) {
      throw FormatException(
        'Invalid line "$line" in "$sectionName"; expected "- <criterion>".',
      );
    }
    count++;
  }
  if (count == 0) {
    throw FormatException(
      'Section "$sectionName" must contain at least one "- " item.',
    );
  }
}

bool _isValidDesignReferenceSyntax(String ref, Workflow workflow) {
  final hash = ref.indexOf('#');
  if (hash <= 0 || hash != ref.lastIndexOf('#')) {
    return false;
  }
  final targetId = ref.substring(0, hash);
  final key = ref.substring(hash + 1);
  final idMatch = fullIdPattern.firstMatch(targetId);
  if (idMatch == null ||
      workflow.rootKindForPrefix(idMatch.group(1)!) == null) {
    return false;
  }
  return designKeyPattern.hasMatch(key);
}

final RegExp _sectionMessagePattern = RegExp(r'^Section "([^"]+)"');

/// Extracts the failing section name from a validation [FormatException]
/// message when it targets a declared section on [kindSpec].
String? extractSectionErrorField(String message, KindSpec? kindSpec) {
  if (kindSpec == null) return null;
  final match = _sectionMessagePattern.firstMatch(message);
  if (match != null) {
    final name = match.group(1)!;
    if (kindSpec.sectionByName(name) != null) return name;
  }
  final designSec = kindSpec.designSection;
  if (designSec != null &&
      (message.startsWith('${designSec.name} ') ||
          message.startsWith('${designSec.name}#'))) {
    return designSec.name;
  }
  return null;
}
