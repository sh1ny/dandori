/// Shipped `openQuestions` section validator, lookup, and locked-record check.
library;

import '../../core/checks.dart';
import '../../core/modules.dart';
import '../../integrity.dart';
import '../../core/workflow.dart';

/// Canonical shape ID for the shipped Open questions section grammar.
const String openQuestionsShapeId = 'openQuestions';

/// Selects the first section in [kindSpec] whose effective shape ID is
/// [openQuestionsShapeId], preserving section declaration order.
SectionSpec? firstOpenQuestionsSection(KindSpec kindSpec) {
  for (final section in kindSpec.sections) {
    if (section.effectiveShapeId == openQuestionsShapeId) return section;
  }
  return null;
}

/// Parses an Open questions body and returns whether any blocking question
/// exists. Throws [FormatException] on invalid syntax.
bool parseOpenQuestions(String body) {
  if (body == 'None.') {
    return false;
  }
  var count = 0;
  var hasBlocking = false;
  for (final line in body.split('\n')) {
    if (line.isEmpty) continue;
    if (line.startsWith('- [blocking] ')) {
      if (line.substring('- [blocking] '.length).trim().isEmpty) {
        throw const FormatException('Blocking question text must be nonblank.');
      }
      hasBlocking = true;
      count++;
    } else if (line.startsWith('- [nonblocking] ')) {
      if (line.substring('- [nonblocking] '.length).trim().isEmpty) {
        throw const FormatException(
          'Nonblocking question text must be nonblank.',
        );
      }
      count++;
    } else {
      throw FormatException(
        'Invalid Open questions line "$line"; expected "None.", "- [blocking] ...", or "- [nonblocking] ...".',
      );
    }
  }
  if (count == 0) {
    throw const FormatException(
      'Open questions must be "None." or list one or more questions.',
    );
  }
  return hasBlocking;
}

/// Registered section validator for [openQuestionsShapeId].
Object validateOpenQuestionsSection(ModuleSectionContext ctx) {
  try {
    return parseOpenQuestions(ctx.body);
  } on FormatException catch (error) {
    return Diagnostic(
      location: ctx.location,
      field: ctx.sectionName,
      rule: 'record.section_shape',
      reason: error.message,
      repair:
          'Use "None.", "- [blocking] ...", or "- [nonblocking] ..." in "${ctx.sectionName}".',
    );
  }
}

/// Locked-record phase check preventing blocking open questions on locked
/// records.
Diagnostic? checkLockedOpenQuestions(LockedRecordCheckContext ctx) {
  final questionsSpec = firstOpenQuestionsSection(ctx.kindSpec);
  if (questionsSpec == null) return null;
  final body = ctx.item.sections[questionsSpec.name];
  if (body == null) return null;
  if (parseOpenQuestions(body)) {
    return Diagnostic(
      location: ctx.id,
      field: questionsSpec.name,
      rule: 'digests.blocking_questions',
      reason: 'A locked record cannot contain blocking open questions.',
      repair:
          'Revise, resolve all blocking questions, and obtain a fresh pass.',
    );
  }
  return null;
}
