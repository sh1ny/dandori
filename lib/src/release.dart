/// How the shipped format policy drafts children from rated bullets, and how it
/// writes and reads the `release` receipt for them.
library;

import 'codec.dart';
import 'core/checks.dart' show ChildEvidence, ChildReceipt, ChildReceipts;
import 'integrity.dart';
import 'triage.dart';
import 'types.dart';
import 'core/workflow.dart';

const String releaseReceiptKey = 'release';

/// Drafts one [target] record for each bullet in the [rated] section of
/// [source]. A missing workflow setting or section is named in the diagnostic.
///
/// [limits] are those of the caller's own policy, not those of [codec]. If a
/// bullet or the target cannot be used, the drafts are empty records, one for
/// each bullet, because repair reports a wrong count first.
({Diagnostic? error, List<Item> drafts}) draftRatedChildren({
  required Item source,
  required ActorPair actor,
  required DocumentCodec codec,
  required KindSpec sourceKind,
  required SectionSpec rated,
  required ({int? min, int? max}) limits,
  required String targetKind,
  required int targetFormat,
}) {
  final workflow = codec.workflow;
  final sourceId = source.fields['id'] as String;
  Never refuse(String reason, String repair, {String? missing}) =>
      throw SectionDiagnosticException(
        Diagnostic(
          location: sourceId,
          field: rated.name,
          rule: 'record.format',
          reason: reason,
          repair: repair,
          extra: {if (missing != null) 'missing': missing},
        ),
      );
  T need<T extends Object>(T? value, KindSpec kind, String name) =>
      value ??
      refuse(
        'Format "${kind.formatId ?? kind.name}" cannot generate records without a usable "$name".',
        'Add "$name" to the format, then retry.',
        missing: name,
      );

  final profile = need(
    workflow.designProfileById(
      need(sourceKind.designProfile, sourceKind, 'designProfile'),
    ),
    sourceKind,
    'designProfile',
  );
  final triage = need(
    evaluateItemTriage(source, codec, limits: limits),
    sourceKind,
    'designBlocks',
  );
  final bullets = triage.ratedBullets;
  if (bullets.isEmpty) return (error: null, drafts: const []);

  try {
    final design = need(sourceKind.designSection, sourceKind, 'designBlocks');
    final target = workflow.resolveKind(targetKind, targetFormat)!;
    final checklist = need(
      target.triageChecklistSection,
      target,
      'triageChecklist',
    );
    final detail = need(target.designDetailSection, target, 'designDetail');
    final description = need(
      target.descriptionSection,
      target,
      'descriptionSection',
    );
    final ratingField = need(target.ratingField, target, 'ratingField');
    final criteria = sourceKind.sectionByRole('criteria');
    final triageBody = codec
        .parseDesignBlocks(source.sections[design.name]!)
        .firstWhere((block) => block.key == profile.triageBlock)
        .body;
    final detailBody = [
      for (final key in triage.requiredBlocks) '$key: $sourceId#$key',
    ].join('\n');
    final assignee =
        (source.fields['assignee'] as String?) ??
        (source.fields['owner'] as String?) ??
        actor.person;

    final drafts = <Item>[];
    for (final (i, bullet) in bullets.indexed) {
      if (bullet.scope.runes.length > workflow.summaryMaxScalarLength) {
        refuse(
          'Bullet ${i + 1} exceeds ${workflow.summaryMaxScalarLength} Unicode scalar values.',
          'Shorten the bullet, then retry.',
        );
      }
      drafts.add((
        fields: {
          workflow.summaryFieldName: bullet.scope,
          if (target.allowsAssignee) 'assignee': assignee,
          'depends': const <String>[],
          'design': [for (final key in triage.requiredBlocks) '$sourceId#$key'],
          ratingField: bullet.rating,
        },
        title: bullet.scope,
        sections: {
          for (final section in target.sections)
            section.name: section.name == checklist.name
                ? triageBody
                : section.name == detail.name
                ? detailBody
                : section.name == description
                ? bullet.scope
                : section.role == 'criteria'
                ? source.sections[need(criteria, sourceKind, 'criteria').name]!
                : section.defaultText ??
                      refuse(
                        'Section "${section.name}" of format "${target.formatId ?? target.name}" has no generation source or defaultText.',
                        'Give the section a defaultText, then retry.',
                        missing: section.name,
                      ),
        },
      ));
    }
    if (drafts.length != bullets.length) {
      refuse(
        'Section "${rated.name}" has ${bullets.length} bullets, but the format generated ${drafts.length} records.',
        'Restore the shipped format policy, then retry.',
      );
    }
    return (error: null, drafts: drafts);
  } catch (error) {
    return (
      error: error is SectionDiagnosticException
          ? error.diagnostic
          : Diagnostic(
              location: sourceId,
              field: rated.name,
              rule: 'record.format',
              reason: error is FormatException ? error.message : '$error',
              repair: 'Fix the record or the workflow format, then retry.',
            ),
      drafts: [
        for (final bullet in bullets)
          (fields: const {}, title: bullet.scope, sections: const {}),
      ],
    );
  }
}

/// The receipt for released children, in the order of [entries].
Fields sealReleaseReceipt(
  ActorPair? sourceAuthor,
  String timestamp,
  List<({String id, String digest})> entries,
) => {
  if (sourceAuthor != null)
    'sourceAuthor': <String, Object?>{
      'person': sourceAuthor.person,
      if (sourceAuthor.agent != null) 'agent': sourceAuthor.agent,
    },
  'at': timestamp,
  'children': <Fields>[
    for (final entry in entries) {'id': entry.id, 'digest': entry.digest},
  ],
};

/// How the shipped format policy reads the evidence of [sealReleaseReceipt].
const ChildReceipts releaseReceipts = (
  read: _readReleaseReceipt,
  validateParent: _validateReleasedParent,
  incomplete: _missingReleasedChildren,
  pendingKey: 'releasePending',
  pendingLabel: 'Release',
);

/// Reads the first map under the key, even an invalid one, so that a later
/// event cannot replace it.
ChildReceipt? _readReleaseReceipt(String id, List<ChildEvidence> events) {
  for (final event in events) {
    if (event.value case final Map<String, Object?> release) {
      return _parseReleaseReceipt(id, event, release);
    }
  }
  return null;
}

ChildReceipt _parseReleaseReceipt(
  String id,
  ChildEvidence event,
  Fields release,
) {
  final (:value, :person, :agent, at: eventAt) = event;
  final at = release['at'];
  final children = release['children'];
  final ids = children is! List
      ? null
      : [
          for (final entry in children)
            if (entry case {'id': final String childId}) childId,
        ];
  final entries = <({String id, String digest})>[];
  final diagnostics = <Diagnostic>[];
  void report(String rule, String reason) => diagnostics.add(
    Diagnostic(
      location: id,
      field: releaseReceiptKey,
      rule: rule,
      reason: reason,
      repair: 'Restore the unmodified sealed root from a trusted checkout before retrying.',
    ),
  );
  ChildReceipt result(ActorPair? actor) => (
    ids: ids,
    entries: entries,
    diagnostics: diagnostics,
    origin: actor == null
        ? null
        : (actor: actor, at: at as String, eventAt: eventAt),
  );

  if (person is! String ||
      person.isEmpty ||
      agent is! String? ||
      at is! String ||
      at.isEmpty ||
      children is! List) {
    report(
      'release.invalid_receipt',
      'Root "$id" has a malformed release receipt.',
    );
    return result(null);
  }
  final seen = <String>{};
  for (final entry in children) {
    if (entry case {'id': final String childId, 'digest': final String digest}
        when childId.isNotEmpty && digest.isNotEmpty) {
      if (seen.add(childId)) {
        entries.add((id: childId, digest: digest));
      } else {
        report(
          'release.duplicate_id',
          'Release receipt on "$id" lists duplicate generated child ID "$childId".',
        );
      }
    } else {
      report(
        'release.invalid_receipt',
        'Root "$id" has a malformed child entry in its release receipt.',
      );
      return result(null);
    }
  }
  return result(ActorPair(person, agent));
}

List<Diagnostic> _validateReleasedParent({
  required String id,
  required String kind,
  required String? status,
  required Set<String> childStatuses,
  required List<String> children,
  required List<String>? ids,
}) => [
  if (ids == null) ...[
    if (childStatuses.contains(status) || children.isNotEmpty)
      Diagnostic(
        location: id,
        field: 'history',
        rule: 'release.missing_receipt',
        reason:
            '"$kind" "$id" has released scope without a sealed release receipt in history.',
        repair: 'Restore the release event that generated the child tasks.',
      ),
  ] else
    for (final child in children)
      if (!ids.contains(child))
        Diagnostic(
          location: child,
          field: 'parent',
          rule: 'release.unexpected_child',
          reason:
              'Child "$child" under "$id" is not listed in the sealed release receipt.',
          repair: 'Remove manual children under a generated-task root.',
        ),
];

Diagnostic _missingReleasedChildren({
  required String id,
  required String kind,
  required String action,
  required List<String> missing,
}) => Diagnostic(
  location: id,
  field: 'status',
  rule: 'graph.missing_released_child',
  reason:
      '"$kind" "$id" is missing released child task(s): ${missing.join(', ')}.',
  repair:
      'Recover the missing released children before running "$action" on "$id".',
);
