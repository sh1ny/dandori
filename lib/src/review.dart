/// Default workflow review policy: review packets, line comparison, structured
/// report validation, replay, and advice handling.
library;

import 'checks.dart';
import 'codec.dart';
import 'integrity.dart';
import 'types.dart';
import 'workflow.dart';

/// Splits normalized text into lines without creating a phantom empty line
/// after a trailing newline.
List<String> splitNormalizedLines(String text) {
  final normalized = text.replaceAll('\r\n', '\n');
  if (normalized.isEmpty) return const [];
  final trimmed = normalized.endsWith('\n')
      ? normalized.substring(0, normalized.length - 1)
      : normalized;
  return trimmed.split('\n');
}

/// Escapes ASCII and C1 control characters so untrusted text cannot inject
/// terminal escapes or structural line breaks into plain output.
String escapeControlChars(String value) {
  final buffer = StringBuffer();
  for (final code in value.codeUnits) {
    if (code == 0x0A) {
      buffer.write(r'\n');
    } else if (code == 0x0D) {
      buffer.write(r'\r');
    } else if (code == 0x09) {
      buffer.write(r'\t');
    } else if (code < 0x20 || (code >= 0x7F && code <= 0x9F)) {
      buffer.write(r'\u');
      buffer.write(code.toRadixString(16).padLeft(4, '0'));
    } else {
      buffer.writeCharCode(code);
    }
  }
  return buffer.toString();
}

/// Builds the ordered name/text snapshot pairs covered by pass locks for [item].
List<Map<String, String>> buildReviewSnapshot(Item item, DocumentCodec codec) {
  final workflow = codec.workflow;
  final kindSpec = workflow.resolveKindForItem(item.fields)!;
  final raw = codec.rawSections(item);
  return [
    {'name': workflow.titleLockKey, 'text': item.title},
    {
      'name': workflow.summaryFieldName,
      'text': item.fields[workflow.summaryFieldName] as String,
    },
    for (final section in kindSpec.sections)
      if (kindSpec.lockedSections.contains(section.name))
        {'name': section.name, 'text': raw[section.name]!},
  ];
}

class ReviewUnit {
  const ReviewUnit({required this.name, required this.lines});

  final String name;
  final List<String> lines;
}

/// Expands a review snapshot into ordered comparison units using [codec] to
/// split Design-shaped sections without parsing Markdown here.
List<ReviewUnit> expandSnapshotUnits(
  List<Map<String, String>> snapshot,
  KindSpec kindSpec,
  DocumentCodec codec,
) {
  final units = <ReviewUnit>[];
  for (final pair in snapshot) {
    final name = pair['name']!;
    final text = pair['text']!;
    final sectionSpec = kindSpec.sectionByName(name);
    if (sectionSpec != null && sectionSpec.shape == SectionShape.designBlocks) {
      final split = codec.splitDesignSectionLines(text);
      units.add(ReviewUnit(name: name, lines: split.preambleLines));
      units.add(ReviewUnit(name: '$name@order', lines: split.blockOrder));
      for (final key in split.blockOrder) {
        units.add(
          ReviewUnit(name: '$name#$key', lines: split.blockLines[key]!),
        );
      }
    } else {
      units.add(ReviewUnit(name: name, lines: splitNormalizedLines(text)));
    }
  }
  return units;
}

/// Registered read step `reviewPacket` for the default workflow.
ReadStepResult runReviewPacketReadStep(ReadStepContext ctx) {
  final stored = ctx.graph.byId[ctx.id]!;
  final kindSpec = ctx.graph.kindOf(ctx.id);
  final status = ctx.graph.statusOf(ctx.id);

  final allowedStatuses = kindSpec.readStepStatuses[ctx.stepName];
  if (allowedStatuses == null) {
    return (
      data: null,
      plain: null,
      diagnostics: [
        Diagnostic(
          location: ctx.id,
          rule: 'review.unsupported',
          reason:
              'Record "${ctx.id}" (format ${stored.item.fields['format']}) does not support "${ctx.command}".',
          repair:
              'Run "${ctx.command}" only on records whose workflow version enables structured review.',
        ),
      ],
    );
  }
  if (!allowedStatuses.contains(status)) {
    return (
      data: null,
      plain: null,
      diagnostics: [
        Diagnostic(
          location: ctx.id,
          field: 'status',
          rule: 'review.status',
          reason:
              'Cannot run "${ctx.command}" on "${ctx.id}" in status "$status"; requires status in: ${allowedStatuses.join(', ')}.',
          repair:
              'Submit the record for review before generating a review packet.',
        ),
      ],
    );
  }

  final rawHistory = (stored.item.fields['history'] as List).cast<Fields>();
  final submitPosition = _activeSubmitPosition(rawHistory, status);
  if (submitPosition == null) {
    return (
      data: null,
      plain: null,
      diagnostics: [
        Diagnostic(
          location: ctx.id,
          field: 'history',
          rule: 'review.submit_missing',
          reason:
              'Could not determine the active submission event for "${ctx.id}".',
          repair:
              'Verify the record history includes a transition into "$status".',
        ),
      ],
    );
  }

  final snapshot = buildReviewSnapshot(stored.item, ctx.graph.codec);
  final units = expandSnapshotUnits(snapshot, kindSpec, ctx.graph.codec);

  final linesPayload = <Map<String, Object?>>[
    for (final unit in units)
      for (var i = 0; i < unit.lines.length; i++)
        {'unit': unit.name, 'line': i + 1, 'text': unit.lines[i]},
  ];

  final payload = <String, Object?>{
    'id': ctx.id,
    'revision': stored.revision,
    'submit': submitPosition,
    'round': 1,
    'lines': linesPayload,
    'findings': const <Map<String, Object?>>[],
  };

  final buffer = StringBuffer()
    ..writeln('ID: ${ctx.id}')
    ..writeln('Revision: ${stored.revision}')
    ..writeln('Submit: $submitPosition')
    ..writeln('Round: 1')
    ..writeln()
    ..writeln('Lines:');
  for (final row in linesPayload) {
    final unit = row['unit'] as String;
    final line = row['line'] as int;
    final text = escapeControlChars(row['text'] as String);
    buffer.writeln('$unit:$line: $text');
  }

  return (
    data: payload,
    plain: buffer.toString(),
    diagnostics: const <Diagnostic>[],
  );
}

int? _activeSubmitPosition(List<Fields> history, String activeStatus) {
  for (var i = history.length - 1; i >= 0; i--) {
    final eventTo = history[i]['to'];
    if (eventTo != activeStatus) continue;
    if (i == 0 || history[i - 1]['to'] != activeStatus) {
      return i + 1;
    }
  }
  return null;
}
