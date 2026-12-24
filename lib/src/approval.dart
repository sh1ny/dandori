import 'dart:convert';

import 'codec.dart';
import 'graph.dart';
import 'integrity.dart';
import 'types.dart';
import 'core/workflow.dart';

const Set<String> _providerReplyKeys = {
  'subject',
  'channel',
  'reference',
  'approved',
  'owner',
  'decisionId',
};

const Set<String> _subjectKeys = {
  'workflow',
  'transition',
  'id',
  'owner',
  'revision',
  'pass',
  'lockDigest',
};

/// Computes a deterministic SHA-256 digest of [locks] with keys sorted.
String computeLockDigest(DocumentCodec codec, Map<String, String> locks) {
  final keys = locks.keys.toList()..sort();
  final sorted = <String, String>{for (final k in keys) k: locks[k]!};
  return codec.sha256Hex(jsonEncode(sorted));
}

/// Builds the exact approval subject for [id] and [transition].
Fields buildApprovalSubject({
  required GraphSnapshot graph,
  required String id,
  required TransitionSpec transition,
}) {
  final stored = graph.byId[id]!;
  final replay = graph.replays[id]!;
  final passPos = replay.latestPassPosition;
  final passLocks = replay.latestPassLocks;
  if (passPos == null || passLocks == null) {
    throw FormatException(
      'Item "$id" has no active pass with locks to approve.',
    );
  }
  return <String, Object?>{
    'workflow': graph.workflow.id ?? 'default',
    'transition': transition.id ?? transition.action,
    'id': id,
    'owner': transition.approvalPurpose == null
        ? graph.effectiveOwnerOf(id)
        : stored.item.fields['owner'],
    'revision': stored.revision,
    'pass': passPos,
    'lockDigest': computeLockDigest(graph.codec, passLocks),
  };
}

/// Validates a one-shot approval provider's `approve` reply against the exact
/// expected subject, channel, reference, and owner. Returns the verified
/// nonblank `decisionId` or throws [FormatException].
String validateApprovalProviderReply({
  required Fields reply,
  required Fields expectedSubject,
  required String expectedChannel,
  required String expectedRef,
  required String? expectedOwner,
}) {
  for (final key in reply.keys) {
    if (!_providerReplyKeys.contains(key)) {
      throw FormatException(
        'Approval provider reply contains unknown key "$key".',
      );
    }
  }
  for (final key in _providerReplyKeys) {
    if (!reply.containsKey(key)) {
      throw FormatException(
        'Approval provider reply is missing required key "$key".',
      );
    }
  }
  if (reply['approved'] != true) {
    throw const FormatException(
      'Approval provider did not report an affirmative decision.',
    );
  }
  if (reply['channel'] != expectedChannel) {
    throw FormatException(
      'Approval provider channel "${reply['channel']}" does not match "$expectedChannel".',
    );
  }
  if (reply['reference'] != expectedRef) {
    throw FormatException(
      'Approval provider reference "${reply['reference']}" does not match "$expectedRef".',
    );
  }
  if (expectedOwner == null || reply['owner'] != expectedOwner) {
    throw FormatException(
      'Approval provider owner "${reply['owner']}" does not match "$expectedOwner".',
    );
  }
  final decisionId = reply['decisionId'];
  if (decisionId is! String || decisionId.trim().isEmpty) {
    throw const FormatException(
      'Approval provider reply must include a nonblank string "decisionId".',
    );
  }
  final returnedSubject = reply['subject'];
  if (returnedSubject is! Map<String, Object?>) {
    throw const FormatException(
      'Approval provider reply "subject" must be an object.',
    );
  }
  if (!_mapsEqual(returnedSubject, expectedSubject)) {
    throw const FormatException(
      'Approval provider reply "subject" does not match the requested approval subject.',
    );
  }
  return decisionId;
}

/// Validates an approval-bearing history event during offline replay.
Diagnostic? validateApprovalReplay({
  required Workflow workflow,
  required DocumentCodec codec,
  required TransitionSpec transition,
  required Item item,
  required String id,
  required Fields event,
  required int? latestPassPosition,
  required Map<String, String>? latestPassLocks,
  required int position,
  String? expectedOwner,
  bool awaitingRoot = false,
}) {
  final fieldLabel = 'history[$position]';
  final channel = event['channel'];
  if (channel is! String) {
    return Diagnostic(
      location: id,
      field: '$fieldLabel.channel',
      rule: 'history.approval_channel',
      reason: 'History event channel must be a string.',
      repair: 'Restore a valid approval channel.',
    );
  }

  final isLegacyChannel =
      channel == workflow.cliChannel || channel == workflow.bootstrapChannel;
  if (isLegacyChannel) {
    if (event.containsKey('approval')) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval',
        rule: 'history.approval_legacy',
        reason: 'Legacy channel "$channel" cannot carry an approval receipt.',
        repair: 'Remove the invalid approval receipt or use a declared approval channel.',
      );
    }
    return null;
  }

  ApprovalChannelSpec? binding;
  for (final b in transition.approvals) {
    if (b.id == channel) {
      binding = b;
      break;
    }
  }
  if (binding == null) {
    return Diagnostic(
      location: id,
      field: '$fieldLabel.channel',
      rule: 'history.approval_channel',
      reason:
          'Channel "$channel" is not an allowed approval channel for "${transition.action}".',
      repair: 'Restore the workflow approval binding or a valid history event.',
    );
  }

  final receipt = event['approval'];
  if (receipt is! Map<String, Object?>) {
    return Diagnostic(
      location: id,
      field: '$fieldLabel.approval',
      rule: 'history.approval_receipt',
      reason:
          'Event on approval channel "$channel" is missing a valid "approval" receipt.',
      repair: 'Restore the protected approval receipt.',
    );
  }

  final isTerminal = binding.provider == workflow.terminalApprovalProvider;
  final allowedReceiptKeys = isTerminal
      ? const {'provider', 'subject'}
      : const {'provider', 'subject', 'reference', 'decisionId'};
  for (final key in receipt.keys) {
    if (!allowedReceiptKeys.contains(key)) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.$key',
        rule: 'history.approval_receipt',
        reason: 'Unexpected key "$key" in approval receipt for "$channel".',
        repair: 'Restore the protected approval receipt.',
      );
    }
  }
  for (final key in allowedReceiptKeys) {
    if (!receipt.containsKey(key)) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.$key',
        rule: 'history.approval_receipt',
        reason:
            'Missing required key "$key" in approval receipt for "$channel".',
        repair: 'Restore the protected approval receipt.',
      );
    }
  }

  if (receipt['provider'] != binding.provider) {
    return Diagnostic(
      location: id,
      field: '$fieldLabel.approval.provider',
      rule: 'history.approval_receipt',
      reason:
          'Approval receipt provider "${receipt['provider']}" does not match declared "${binding.provider}".',
      repair: 'Restore the matching approval provider.',
    );
  }

  if (!isTerminal) {
    final ref = receipt['reference'];
    final decisionId = receipt['decisionId'];
    if (ref is! String || ref.trim().isEmpty) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.reference',
        rule: 'history.approval_receipt',
        reason: 'External approval receipt must have a nonblank "reference".',
        repair: 'Restore the approval receipt reference.',
      );
    }
    if (decisionId is! String || decisionId.trim().isEmpty) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.decisionId',
        rule: 'history.approval_receipt',
        reason: 'External approval receipt must have a nonblank "decisionId".',
        repair: 'Restore the approval receipt decisionId.',
      );
    }
  }

  final subject = receipt['subject'];
  if (subject is! Map<String, Object?>) {
    return Diagnostic(
      location: id,
      field: '$fieldLabel.approval.subject',
      rule: 'history.approval_receipt',
      reason: 'Approval receipt "subject" must be an object.',
      repair: 'Restore the approval receipt subject.',
    );
  }

  if (transition.approvalPurpose != null) {
    if (subject['workflow'] != (workflow.id ?? 'default') ||
        subject['transition'] != (transition.id ?? transition.action) ||
        subject['purpose'] != transition.approvalPurpose ||
        subject['id'] != id) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.subject',
        rule: 'history.approval_subject',
        reason: 'Approval receipt subject identity does not match "$id".',
        repair: 'Restore the matching approval receipt.',
      );
    }
    final subjOwner = subject['owner'];
    if (subjOwner is! String ||
        subjOwner.trim().isEmpty ||
        (expectedOwner == null ? !awaitingRoot : subjOwner != expectedOwner) ||
        subjOwner != event['person']) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.subject.owner',
        rule: 'history.approval_subject',
        reason: 'Approval receipt subject owner does not match "$id".',
        repair: 'Restore the matching approval receipt.',
      );
    }
    final rev = subject['revision'];
    if (rev is! String || !digestHexPattern.hasMatch(rev)) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.subject.revision',
        rule: 'history.approval_subject',
        reason: 'Approval receipt subject revision must be a 64-hex digest.',
        repair: 'Restore the matching approval receipt.',
      );
    }
    return null;
  }

  for (final key in subject.keys) {
    if (!_subjectKeys.contains(key)) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.subject.$key',
        rule: 'history.approval_receipt',
        reason: 'Unknown key "$key" in approval receipt subject.',
        repair: 'Restore the approval receipt subject.',
      );
    }
  }
  for (final key in _subjectKeys) {
    if (!subject.containsKey(key)) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.subject.$key',
        rule: 'history.approval_receipt',
        reason: 'Missing required key "$key" in approval receipt subject.',
        repair: 'Restore the approval receipt subject.',
      );
    }
  }

  // Older receipts name the record's own owner, or null when it has none.
  final subjectOwner = subject['owner'];
  final ownerMatches =
      subjectOwner == item.fields['owner'] ||
      (expectedOwner == null
          ? awaitingRoot && subjectOwner is String
          : subjectOwner == expectedOwner);
  if (subject['workflow'] != (workflow.id ?? 'default') ||
      subject['transition'] != (transition.id ?? transition.action) ||
      subject['id'] != id ||
      !ownerMatches) {
    return Diagnostic(
      location: id,
      field: '$fieldLabel.approval.subject',
      rule: 'history.approval_subject',
      reason: 'Approval receipt subject identity does not match "$id".',
      repair: 'Restore the matching approval receipt.',
    );
  }

  final rev = subject['revision'];
  if (rev is! String || !digestHexPattern.hasMatch(rev)) {
    return Diagnostic(
      location: id,
      field: '$fieldLabel.approval.subject.revision',
      rule: 'history.approval_subject',
      reason: 'Approval receipt subject revision must be a 64-hex digest.',
      repair: 'Restore the matching approval receipt.',
    );
  }
  if (latestPassPosition != null && subject['pass'] != latestPassPosition) {
    return Diagnostic(
      location: id,
      field: '$fieldLabel.approval.subject.pass',
      rule: 'history.approval_subject',
      reason:
          'Approval receipt pass ${subject['pass']} does not match latest pass $latestPassPosition.',
      repair: 'Restore the matching approval receipt.',
    );
  }
  if (latestPassLocks != null) {
    final expectedDigest = computeLockDigest(codec, latestPassLocks);
    if (subject['lockDigest'] != expectedDigest) {
      return Diagnostic(
        location: id,
        field: '$fieldLabel.approval.subject.lockDigest',
        rule: 'history.approval_subject',
        reason:
            'Approval receipt lockDigest does not match the latest pass locks.',
        repair: 'Restore the matching approval receipt.',
      );
    }
  }
  return null;
}

bool _mapsEqual(Map<String, Object?> a, Map<String, Object?> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key)) return false;
    final av = entry.value;
    final bv = b[entry.key];
    if (av is Map<String, Object?> && bv is Map<String, Object?>) {
      if (!_mapsEqual(av, bv)) return false;
    } else if (av != bv) {
      return false;
    }
  }
  return true;
}
