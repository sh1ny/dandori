/// Verdict role of a review transition, and the transition type a Dart host
/// uses to set one without a workflow file.
library;

import '../../core/workflow.dart' as core;

enum VerdictRole { pass, request }

/// A [core.TransitionSpec] with an optional typed [verdictRole].
///
/// The compiled `verdictRole` setting of a transition ID wins over this value.
class TransitionSpec extends core.TransitionSpec {
  const TransitionSpec({
    super.id,
    required super.action,
    required super.from,
    super.to,
    super.restoreBeforeBlock,
    super.setsBlocked,
    super.recordsAuthorship,
    super.grantsChildren,
    super.suggest,
    super.successNote,
    required super.actor,
    super.requiredFields,
    super.optionalFields,
    super.bootstrapExtraFields,
    super.lockEffect,
    this.verdictRole,
    super.writesSections,
    super.adviceSection,
    super.checks,
    super.edges,
    super.guards,
    super.triggers,
    super.approvals,
    super.approvalPurpose,
  });

  final VerdictRole? verdictRole;
}
