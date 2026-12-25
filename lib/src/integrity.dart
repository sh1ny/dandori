import 'approval.dart';
import 'core/checks.dart';
import 'codec.dart';
import 'graph_eval.dart' show matchEdgeForHistoryEvent;
import 'types.dart';
import 'core/workflow.dart';

final RegExp _utcTimestampPattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})Z$',
);

class Diagnostic {
  const Diagnostic({
    required this.location,
    required this.rule,
    required this.reason,
    required this.repair,
    this.field,
    this.extra = const {},
  });

  final String location;
  final String? field;
  final String rule;
  final String reason;
  final String repair;
  final Map<String, Object?> extra;

  Map<String, Object?> toJson() => {
    'location': location,
    if (field != null) 'field': field,
    'rule': rule,
    'reason': reason,
    'repair': repair,
    ...extra,
  };

  String toPlainLine() {
    final where = field == null ? location : '$location ($field)';
    return '$where [$rule]: $reason Repair: $repair';
  }
}

class ActorPair {
  const ActorPair(this.person, this.agent);

  final String person;
  final String? agent;

  @override
  bool operator ==(Object other) =>
      other is ActorPair && other.person == person && other.agent == agent;

  @override
  int get hashCode => Object.hash(person, agent);
}

/// A replay state value that knows which workflow sources its record was
/// pinned to, so that a failed reconstruction can name what changed.
abstract interface class PinnedWorkflowSources {
  /// The pinned sources in their recorded order, duplicates included.
  List<({String name, String sha256})> get pinnedWorkflowSources;
}

class ReplayResult {
  const ReplayResult({
    required this.status,
    required this.createAuthor,
    required this.lastAuthor,
    required this.hasActiveLocks,
    required this.activeLocks,
    required this.latestPassPosition,
    required this.latestPassLocks,
    required this.latestPassReview,
    required this.hasGrantedChildren,
    required this.statusBeforeLatestBlock,
    required this.diagnostics,
    this.currentStatusPosition,
    this.state = const {},
  });

  final String status;
  final ActorPair? createAuthor;
  final ActorPair? lastAuthor;
  final bool hasActiveLocks;
  final Map<String, String>? activeLocks;
  final int? latestPassPosition;
  final Map<String, String>? latestPassLocks;
  final String? latestPassReview;
  final bool hasGrantedChildren;
  final String? statusBeforeLatestBlock;
  final List<Diagnostic> diagnostics;
  final int? currentStatusPosition;
  final Map<String, Object?> state;
}

/// Validates record fields, section shapes, history replay, and locks,
/// throwing a [FormatException] on the first violation.
void assertRecordIntegrity(
  Item item,
  DocumentCodec codec, {
  String? planOwner,
  CheckRegistry? registry,
}) {
  final effectiveRegistry = resolveRegistryForCodec(codec, registry);
  effectiveRegistry.validateWorkflow(codec.workflow);
  validateRecordFieldsAndShapes(
    item,
    codec,
    sectionValidators: effectiveRegistry.sectionValidators,
    registry: effectiveRegistry,
  );
  final result = replayRecordHistory(
    item,
    codec,
    planOwner: planOwner,
    registry: effectiveRegistry,
  );
  if (result.diagnostics.isNotEmpty) {
    final first = result.diagnostics.first;
    if (first is UnreadableReceiptDiagnostic) {
      throw SectionDiagnosticException(first);
    }
    throw FormatException('${first.reason} (${first.rule})');
  }
}

/// Validates fields, shapes, history replay, and locks, returning structured
/// diagnostics without throwing.
ReplayResult inspectRecordIntegrity(
  Item item,
  DocumentCodec codec, {
  String? planOwner,
  bool rootLoaded = false,
  CheckRegistry? registry,
}) {
  final effectiveRegistry = resolveRegistryForCodec(codec, registry);
  final location = item.fields['id'] is String
      ? item.fields['id'] as String
      : '<record>';
  try {
    effectiveRegistry.validateWorkflow(codec.workflow);
    validateRecordFieldsAndShapes(
      item,
      codec,
      sectionValidators: effectiveRegistry.sectionValidators,
      registry: effectiveRegistry,
    );
  } on SectionDiagnosticException catch (error) {
    return ReplayResult(
      status: item.fields['status'] is String
          ? item.fields['status'] as String
          : '',
      createAuthor: null,
      lastAuthor: null,
      hasActiveLocks: false,
      activeLocks: null,
      latestPassPosition: null,
      latestPassLocks: null,
      latestPassReview: null,
      hasGrantedChildren: false,
      statusBeforeLatestBlock: null,
      diagnostics: [error.diagnostic],
    );
  } on FormatException catch (error) {
    return ReplayResult(
      status: item.fields['status'] is String
          ? item.fields['status'] as String
          : '',
      createAuthor: null,
      lastAuthor: null,
      hasActiveLocks: false,
      activeLocks: null,
      latestPassPosition: null,
      latestPassLocks: null,
      latestPassReview: null,
      hasGrantedChildren: false,
      statusBeforeLatestBlock: null,
      diagnostics: [
        Diagnostic(
          location: location,
          field: extractSectionErrorField(
            error.message,
            codec.workflow.resolveKindForItem(item.fields),
          ),
          rule: 'record.format',
          reason: error.message,
          repair: 'Fix the record fields or Markdown structure and re-save through the CLI.',
        ),
      ],
    );
  }
  return replayRecordHistory(
    item,
    codec,
    planOwner: planOwner,
    rootLoaded: rootLoaded,
    registry: effectiveRegistry,
  );
}

/// Replays the history of a structurally valid [item] using the rules in
/// [codec.workflow] and [registry]. Pass [rootLoaded] once the root of a child
/// is known, so a missing root owner refuses instead of waiting.
ReplayResult replayRecordHistory(
  Item item,
  DocumentCodec codec, {
  String? planOwner,
  bool rootLoaded = false,
  CheckRegistry? registry,
}) {
  final effectiveRegistry = resolveRegistryForCodec(codec, registry);
  final workflow = codec.workflow;
  effectiveRegistry.validateWorkflow(workflow);

  final kindName = item.fields['kind'] as String;
  final kindSpec = workflow.resolveKindForItem(item.fields)!;
  final id = item.fields['id'] as String;
  // A child's own owner is not its root owner, so a child decoded alone waits.
  final rootOwner = kindSpec.isRoot
      ? item.fields['owner'] as String?
      : planOwner;
  final effectiveAssignee = resolveEffectiveAssignee(item.fields, rootOwner);
  final awaitingRoot = !kindSpec.isRoot && !rootLoaded;
  final production = effectiveRegistry.childProductionFor(
    workflow,
    kindSpec,
    item.fields,
  );

  final diagnostics = <Diagnostic>[];
  final rawHistory = (item.fields['history'] as List).cast<Fields>();

  String? currentStatus;
  int? currentStatusPosition;
  ActorPair? createAuthor;
  ActorPair? lastAuthor;
  var hasActiveLocks = false;
  Map<String, String>? activeLocks;
  int? latestPassPosition;
  Map<String, String>? latestPassLocks;
  String? latestPassReview;
  var hasGrantedChildren = false;
  String? statusBeforeLatestBlock;
  var seenNonBootstrapChannel = false;
  final replayState = <String, Object?>{};
  final loopCounts = <String, int>{};

  void fail(String rule, String reason, String repair, {String? field}) {
    diagnostics.add(
      Diagnostic(
        location: id,
        field: field,
        rule: rule,
        reason: reason,
        repair: repair,
      ),
    );
  }

  const baseKeys = {'action', 'to', 'person', 'agent', 'channel', 'at'};

  for (var i = 0; i < rawHistory.length; i++) {
    final pos = i + 1;
    final event = rawHistory[i];
    final fieldLabel = 'history[$pos]';

    final action = event['action'];
    final to = event['to'];
    final person = event['person'];
    final agent = event['agent'];
    final channel = event['channel'];
    final at = event['at'];

    if (!baseKeys.every(event.containsKey)) {
      fail(
        'evidence.fields',
        'Event $pos is missing one or more required base fields.',
        'Restore the valid history event from a known good revision.',
        field: fieldLabel,
      );
      break;
    }

    if (action is! String || action.trim().isEmpty) {
      fail(
        'evidence.action',
        'Event $pos has a missing or blank action.',
        'Restore a valid action name in history.',
        field: fieldLabel,
      );
      break;
    }
    if (to is! String || !kindSpec.allStatuses.contains(to)) {
      fail(
        'evidence.to',
        'Event $pos has invalid resulting status "$to" for kind "$kindName".',
        'Restore a valid status transition in history.',
        field: fieldLabel,
      );
      break;
    }
    if (person is! String || person.trim().isEmpty) {
      fail(
        'evidence.person',
        'Event $pos has a blank or non-string person.',
        'Record a nonblank person ID on the event.',
        field: fieldLabel,
      );
      break;
    }
    if (agent != null && (agent is! String || agent.trim().isEmpty)) {
      fail(
        'evidence.agent',
        'Event $pos has an invalid agent value "$agent".',
        'Set agent to null or a nonblank agent ID string.',
        field: fieldLabel,
      );
      break;
    }
    final actionTransition =
        (currentStatus != null
            ? kindSpec.transitionFor(action, currentStatus)
            : null) ??
        kindSpec.transitions[action];
    final allowedChannelsForEvent =
        actionTransition != null && actionTransition.approvals.isNotEmpty
        ? <String>{
            ...workflow.allowedChannels,
            for (final a in actionTransition.approvals) a.id,
          }
        : workflow.allowedChannels;
    if (channel is! String || !allowedChannelsForEvent.contains(channel)) {
      fail(
        'evidence.channel',
        'Event $pos has invalid channel "$channel".',
        'Use one of: ${allowedChannelsForEvent.join(', ')}.',
        field: fieldLabel,
      );
      break;
    }
    if (channel == workflow.bootstrapChannel && seenNonBootstrapChannel) {
      fail(
        'evidence.bootstrap_after_cli',
        'Event $pos uses "${workflow.bootstrapChannel}" after a "${workflow.cliChannel}" event.',
        'Bootstrap events may appear only before the first CLI event.',
        field: fieldLabel,
      );
      break;
    }
    if (channel != workflow.bootstrapChannel) {
      seenNonBootstrapChannel = true;
    }
    if (at is! String || !isValidUtcTimestamp(at)) {
      fail(
        'evidence.timestamp',
        'Event $pos has invalid UTC timestamp "$at".',
        'Record a valid UTC timestamp in YYYY-MM-DDTHH:MM:SSZ format.',
        field: fieldLabel,
      );
      break;
    }

    final actor = ActorPair(person, agent as String?);

    if (i == 0) {
      if (action != workflow.createAction) {
        fail(
          'states.create',
          'Event 1 must be "${workflow.createAction}", found "$action".',
          'Restore the creation event at history[1].',
          field: fieldLabel,
        );
        break;
      }
      if (!_hasExactKeys(event, baseKeys)) {
        fail(
          'evidence.extra_fields',
          'Create event 1 contains unexpected fields.',
          'Remove fields not specified for "${workflow.createAction}".',
          field: fieldLabel,
        );
        break;
      }
      final allowedInitial = channel == workflow.bootstrapChannel
          ? kindSpec.bootstrapInitialStatuses
          : {kindSpec.initialStatus};
      if (!allowedInitial.contains(to)) {
        fail(
          'states.create',
          'Create event with channel "$channel" cannot start at status "$to".',
          'Start at "${kindSpec.initialStatus}" for "${workflow.cliChannel}" creation.',
          field: fieldLabel,
        );
        break;
      }
      currentStatus = to;
      currentStatusPosition = pos;
      createAuthor = actor;
      lastAuthor = actor;
      if (kindSpec.isRoot && kindSpec.canHaveChildrenIn.contains(to)) {
        hasGrantedChildren = true;
      }
      continue;
    }

    if (action == workflow.createAction) {
      fail(
        'states.create',
        'Duplicate "${workflow.createAction}" event at position $pos.',
        'Remove duplicate creation events from history.',
        field: fieldLabel,
      );
      break;
    }

    if (action == workflow.editAction) {
      final sectionField = workflow.editSectionField;
      if (!_hasExactKeys(event, {...baseKeys, sectionField})) {
        fail(
          'evidence.fields',
          'Edit event $pos must contain only base fields plus "$sectionField".',
          'Record the exact edited target and remove extra fields.',
          field: fieldLabel,
        );
        break;
      }
      if (to != currentStatus) {
        fail(
          'states.edit',
          'Edit event $pos changed status from "$currentStatus" to "$to".',
          'Keep status unchanged on "${workflow.editAction}" events.',
          field: fieldLabel,
        );
        break;
      }
      final sectionError = _validateEvidenceField(
        fieldName: sectionField,
        value: event[sectionField],
        workflow: workflow,
        kindSpec: kindSpec,
        id: id,
        fieldLabel: fieldLabel,
        position: pos,
      );
      if (sectionError != null) {
        diagnostics.add(sectionError);
        break;
      }
      final section = event[sectionField] as String;

      final matchedRule = matchEditRuleForWrite(
        workflow: workflow,
        kindSpec: kindSpec,
        status: currentStatus!,
        section: section,
      );
      if (matchedRule == null) {
        fail(
          'states.edit',
          'Target "$section" is not editable on "$kindName" in status "$currentStatus" at event $pos.',
          'Restore the record from before the unauthorized edit.',
          field: fieldLabel,
        );
        break;
      }

      final actorError = checkActorRole(
        role: matchedRule.actor,
        actor: actor,
        createAuthor: createAuthor,
        planOwner: rootOwner,
        effectiveAssignee: effectiveAssignee,
        awaitingRoot: awaitingRoot,
      );
      if (actorError != null) {
        fail(
          'states.actor',
          'Unauthorized edit at event $pos: $actorError',
          'Only an authorized actor may edit "$section" in status "$currentStatus".',
          field: fieldLabel,
        );
        break;
      }

      lastAuthor = actor;
      continue;
    }

    if (action == workflow.importAction) {
      final expectedKeys = {...baseKeys, ...kindSpec.importRequiredFields};
      if (!_hasExactKeys(event, expectedKeys)) {
        fail(
          'evidence.fields',
          'Import event $pos fields do not match ${expectedKeys.toList()}.',
          'Record only the fields specified for "${workflow.importAction}".',
          field: fieldLabel,
        );
        break;
      }
      if (!kindSpec.importableStatuses.contains(currentStatus) ||
          kindSpec.importActor == null) {
        fail(
          'states.import',
          'Import is not allowed on "$kindName" in status "$currentStatus" at event $pos.',
          'Import applies only in workflow-defined importable statuses.',
          field: fieldLabel,
        );
        break;
      }
      final actorError = checkActorRole(
        role: kindSpec.importActor!,
        actor: actor,
        createAuthor: createAuthor,
        planOwner: rootOwner,
        effectiveAssignee: effectiveAssignee,
        awaitingRoot: awaitingRoot,
      );
      if (actorError != null) {
        fail(
          'states.actor',
          'Unauthorized import at event $pos: $actorError',
          'Perform "${workflow.importAction}" as an authorized actor.',
          field: fieldLabel,
        );
        break;
      }
      if (to != currentStatus) {
        fail(
          'states.import',
          'Import event $pos changed status from "$currentStatus" to "$to".',
          'Keep status unchanged on "${workflow.importAction}".',
          field: fieldLabel,
        );
        break;
      }
      var evidenceFailed = false;
      for (final fieldName in kindSpec.importRequiredFields) {
        final err = _validateEvidenceField(
          fieldName: fieldName,
          value: event[fieldName],
          workflow: workflow,
          kindSpec: kindSpec,
          id: id,
          fieldLabel: fieldLabel,
          position: pos,
        );
        if (err != null) {
          diagnostics.add(err);
          evidenceFailed = true;
          break;
        }
      }
      if (evidenceFailed) break;
      lastAuthor = actor;
      continue;
    }

    final transition =
        (currentStatus != null
            ? kindSpec.transitionFor(action, currentStatus)
            : null) ??
        kindSpec.transitions[action];
    if (transition == null) {
      fail(
        'states.transition',
        'Unknown action "$action" for kind "$kindName" at event $pos.',
        'Use only actions defined by the workflow for "$kindName".',
        field: fieldLabel,
      );
      break;
    }

    final requiredForEvent = <String>{
      ...transition.requiredFields,
      if (channel == workflow.bootstrapChannel)
        ...transition.bootstrapExtraFields,
    };
    final isApprovalChannelEvent =
        transition.approvals.isNotEmpty &&
        channel != workflow.cliChannel &&
        channel != workflow.bootstrapChannel;
    final expectedKeys = <String>{
      ...baseKeys,
      ...requiredForEvent,
      if (isApprovalChannelEvent) 'approval',
      if (production != null && production.requiresEvidence(currentStatus!, to))
        production.evidenceKey,
    };
    final hasAllExpected = expectedKeys.every(event.containsKey);
    final hasOnlyAllowed = event.keys.every(
      (k) => expectedKeys.contains(k) || transition.optionalFields.contains(k),
    );
    if (!hasAllExpected || !hasOnlyAllowed) {
      fail(
        'evidence.fields',
        'Event $pos ("$action") fields do not match required fields ${expectedKeys.toList()}.',
        'Record only the fields specified for "$action".',
        field: fieldLabel,
      );
      break;
    }

    if (!transition.from.contains(currentStatus)) {
      fail(
        'states.transition',
        'Action "$action" is illegal from status "$currentStatus" at event $pos.',
        'Apply only transitions permitted from "$currentStatus".',
        field: fieldLabel,
      );
      break;
    }

    EdgeSpec? matchedEdge;
    if (transition.edges.isNotEmpty) {
      matchedEdge = matchEdgeForHistoryEvent(
        transition: transition,
        fromStatus: currentStatus!,
        toStatus: to,
      );
      if (matchedEdge == null) {
        fail(
          'states.transition',
          'Action "$action" at event $pos has no edge from "$currentStatus" to "$to".',
          'Correct the transition target in history.',
          field: fieldLabel,
        );
        break;
      }
      if (matchedEdge.restoreBeforeBlock) {
        if (statusBeforeLatestBlock == null || to != statusBeforeLatestBlock) {
          fail(
            'states.transition',
            'Action "$action" at event $pos must restore status "$statusBeforeLatestBlock", found "$to".',
            'Correct the restored status in history.',
            field: fieldLabel,
          );
          break;
        }
      }
      if (matchedEdge.loop != null) {
        final loopSpec = workflow.loops[matchedEdge.loop!]!;
        final nextCount = (loopCounts[loopSpec.id] ?? 0) + 1;
        loopCounts[loopSpec.id] = nextCount;
        if (nextCount > loopSpec.limit) {
          diagnostics.add(
            Diagnostic(
              location: id,
              field: fieldLabel,
              rule: 'workflow.loop_limit',
              reason:
                  'History event $pos exceeds loop "${loopSpec.id}" limit ($nextCount/${loopSpec.limit}).',
              repair: 'Restore history within the loop limit or raise the limit by workflow patch.',
              extra: {
                'loop': loopSpec.id,
                'count': nextCount,
                'limit': loopSpec.limit,
              },
            ),
          );
          break;
        }
      }
    } else {
      final expectedTo = transition.restoreBeforeBlock
          ? statusBeforeLatestBlock
          : transition.to;
      if (expectedTo == null || to != expectedTo) {
        fail(
          'states.transition',
          'Action "$action" at event $pos must transition to "$expectedTo", found "$to".',
          'Correct the transition target in history.',
          field: fieldLabel,
        );
        break;
      }
    }

    final actorError = checkActorRole(
      role: transition.actor,
      actor: actor,
      createAuthor: createAuthor,
      planOwner: rootOwner,
      effectiveAssignee: effectiveAssignee,
      awaitingRoot: awaitingRoot,
    );
    if (actorError != null) {
      fail(
        'states.actor',
        'Unauthorized "$action" at event $pos: $actorError',
        'Only an authorized actor may perform "$action".',
        field: fieldLabel,
      );
      break;
    }

    // Validate all required evidence fields from Workflow.evidenceFields.
    Map<String, String>? eventLocks;
    String? eventReviewText;
    var evidenceFailed = false;
    for (final fieldName in requiredForEvent) {
      final err = _validateEvidenceField(
        fieldName: fieldName,
        value: event[fieldName],
        workflow: workflow,
        kindSpec: kindSpec,
        id: id,
        fieldLabel: fieldLabel,
        position: pos,
      );
      if (err != null) {
        diagnostics.add(err);
        evidenceFailed = true;
        break;
      }
      final spec = workflow.evidenceFields[fieldName];
      if (spec != null) {
        if (spec.kind == EvidenceKind.locksMap) {
          eventLocks = parseLocksMap(event[fieldName], kindSpec, workflow);
        } else if (spec.kind == EvidenceKind.nonblankText &&
            transition.lockEffect == LockEffect.computeAndSet) {
          eventReviewText ??= event[fieldName] as String;
        }
      }
    }
    if (!evidenceFailed) {
      for (final fieldName in transition.optionalFields) {
        if (!event.containsKey(fieldName)) continue;
        final err = _validateEvidenceField(
          fieldName: fieldName,
          value: event[fieldName],
          workflow: workflow,
          kindSpec: kindSpec,
          id: id,
          fieldLabel: fieldLabel,
          position: pos,
        );
        if (err != null) {
          diagnostics.add(err);
          evidenceFailed = true;
          break;
        }
      }
    }
    if (evidenceFailed) break;

    // Run every registered replay check named on the transition.
    var checkFailed = false;
    if (transition.approvals.isNotEmpty) {
      final approvalDiag = validateApprovalReplay(
        workflow: workflow,
        codec: codec,
        transition: transition,
        item: item,
        id: id,
        event: event,
        latestPassPosition: latestPassPosition,
        latestPassLocks: latestPassLocks,
        position: pos,
        expectedOwner: rootOwner,
        awaitingRoot: awaitingRoot,
      );
      if (approvalDiag != null) {
        diagnostics.add(approvalDiag);
        break;
      }
    }

    for (final checkName in transition.checks) {
      final registered = effectiveRegistry.lookup(checkName);
      if (registered.replay != null) {
        final diag = registered.replay!(
          ReplayCheckContext(
            id: id,
            position: pos,
            fieldLabel: fieldLabel,
            action: action,
            actor: actor,
            event: event,
            lastAuthor: lastAuthor,
            latestPassPosition: latestPassPosition,
            latestPassLocks: latestPassLocks,
            workflow: workflow,
            item: item,
            codec: codec,
            kindSpec: kindSpec,
            transition: transition,
            statusEntryPosition: currentStatusPosition,
            state: replayState,
            statusBeforeLatestBlock: statusBeforeLatestBlock,
            registry: effectiveRegistry,
          ),
        );
        if (diag != null) {
          diagnostics.add(diag);
          checkFailed = true;
          break;
        }
      }
    }
    if (checkFailed) break;

    final toStep = kindSpec.stepsByStatus[to];
    if (transition.setsBlocked || toStep?.role == StepRole.blocked) {
      statusBeforeLatestBlock = currentStatus;
    } else if (transition.restoreBeforeBlock ||
        (matchedEdge?.restoreBeforeBlock ?? false)) {
      statusBeforeLatestBlock = null;
    }

    if (transition.recordsAuthorship) {
      lastAuthor = actor;
    }
    if (transition.grantsChildren ||
        (kindSpec.isRoot && kindSpec.canHaveChildrenIn.contains(to))) {
      hasGrantedChildren = true;
    }

    switch (transition.lockEffect) {
      case LockEffect.computeAndSet:
        hasActiveLocks = true;
        activeLocks = eventLocks;
        latestPassPosition = pos;
        latestPassLocks = eventLocks;
        latestPassReview = eventReviewText;
      case LockEffect.clear:
        hasActiveLocks = false;
        activeLocks = null;
      case LockEffect.retain:
      case LockEffect.none:
        break;
    }

    if (to != currentStatus) {
      currentStatusPosition = pos;
    }
    currentStatus = to;
  }

  if (diagnostics.isEmpty) {
    final finalStatus = item.fields['status'] as String;
    if (currentStatus != finalStatus) {
      fail(
        'states.drift',
        'Recorded status "$finalStatus" does not match replayed status "$currentStatus".',
        'Restore status or history from a consistent revision.',
        field: 'status',
      );
    }

    if (hasActiveLocks) {
      if (!item.fields.containsKey('locks')) {
        fail(
          'digests.missing_locks',
          'Locked "$kindName" in status "$finalStatus" is missing front matter locks.',
          'Restore the locks map from the passing review or revise the plan.',
          field: 'locks',
        );
      } else {
        final storedLocks = parseLocksMap(
          item.fields['locks'],
          kindSpec,
          workflow,
        );
        if (storedLocks == null) {
          fail(
            'digests.invalid_locks',
            'Front matter locks map is malformed.',
            'Restore valid locks from the passing review.',
            field: 'locks',
          );
        } else {
          if (activeLocks == null || !lockMapsEqual(storedLocks, activeLocks)) {
            fail(
              'digests.pass_mismatch',
              'Front matter locks do not match the latest pass event locks.',
              'Restore the reviewed revision or revise to start a fresh review.',
              field: 'locks',
            );
          }
          final computed = codec.computeLocks(item);
          if (!lockMapsEqual(storedLocks, computed)) {
            final drifted = [
              for (final key in computed.keys)
                if (storedLocks[key] != computed[key]) key,
            ];
            fail(
              'digests.content_mismatch',
              'Locked content does not match digests for: ${drifted.join(', ')}.',
              'Restore the reviewed content or revise before making changes.',
              field: 'locks',
            );
          }
        }
      }

      for (final lockedCheck in effectiveRegistry.lockedRecordChecks) {
        final diag = lockedCheck(
          LockedRecordCheckContext(
            id: id,
            item: item,
            kindSpec: kindSpec,
            codec: codec,
          ),
        );
        if (diag != null) {
          diagnostics.add(diag);
        }
      }
    } else if (item.fields.containsKey('locks')) {
      fail(
        'digests.unexpected_locks',
        'Record in status "$finalStatus" must not carry locks.',
        'Remove locks when the record is unlocked.',
        field: 'locks',
      );
    }
  }

  return ReplayResult(
    status: currentStatus ?? (item.fields['status'] as String),
    createAuthor: createAuthor,
    lastAuthor: lastAuthor,
    hasActiveLocks: hasActiveLocks,
    activeLocks: activeLocks,
    latestPassPosition: latestPassPosition,
    latestPassLocks: latestPassLocks,
    latestPassReview: latestPassReview,
    hasGrantedChildren: hasGrantedChildren,
    statusBeforeLatestBlock: statusBeforeLatestBlock,
    diagnostics: List<Diagnostic>.unmodifiable(diagnostics),
    currentStatusPosition: currentStatusPosition,
    state: Map<String, Object?>.unmodifiable(replayState),
  );
}

Diagnostic? _validateEvidenceField({
  required String fieldName,
  required Object? value,
  required Workflow workflow,
  required KindSpec kindSpec,
  required String id,
  required String fieldLabel,
  required int position,
}) {
  final spec = workflow.evidenceFields[fieldName];
  if (spec == null) {
    return Diagnostic(
      location: id,
      field: fieldLabel,
      rule: 'workflow.unknown_evidence',
      reason: 'Workflow references unknown evidence field "$fieldName".',
      repair: 'Define "$fieldName" in Workflow.evidenceFields.',
    );
  }
  switch (spec.kind) {
    case EvidenceKind.nonblankText:
      if (value is! String || value.trim().isEmpty) {
        return Diagnostic(
          location: id,
          field: fieldLabel,
          rule: 'evidence.$fieldName',
          reason:
              'Event $position requires a nonblank string for "$fieldName".',
          repair: 'Provide a nonblank value for "$fieldName".',
        );
      }
      return null;
    case EvidenceKind.constantString:
      if (value != spec.constantValue) {
        return Diagnostic(
          location: id,
          field: fieldLabel,
          rule: 'evidence.$fieldName',
          reason:
              'Event $position requires "$fieldName" to equal "${spec.constantValue}".',
          repair: 'Set "$fieldName" to "${spec.constantValue}".',
        );
      }
      return null;
    case EvidenceKind.passPosition:
      if (value is! int || value < 1) {
        return Diagnostic(
          location: id,
          field: fieldLabel,
          rule: 'evidence.$fieldName',
          reason:
              'Event $position requires a positive integer for "$fieldName".',
          repair: 'Record the one-based integer position of the passing event.',
        );
      }
      return null;
    case EvidenceKind.locksMap:
      if (parseLocksMap(value, kindSpec, workflow) == null) {
        return Diagnostic(
          location: id,
          field: fieldLabel,
          rule: 'digests.locks',
          reason: 'Event $position has an invalid locks map in "$fieldName".',
          repair: 'Record valid 64-hex SHA-256 digests for all locked fields.',
        );
      }
      return null;
    case EvidenceKind.orderedSectionList:
      if (!_isOrderedSectionSubset(value, kindSpec.sectionNames)) {
        return Diagnostic(
          location: id,
          field: fieldLabel,
          rule: 'evidence.$fieldName',
          reason: 'Event $position has invalid or out-of-order "$fieldName".',
          repair: 'List distinct level-two section names in document order.',
        );
      }
      return null;
    case EvidenceKind.editSectionTarget:
      if (value is! String || value.trim().isEmpty) {
        return Diagnostic(
          location: id,
          field: fieldLabel,
          rule: 'evidence.$fieldName',
          reason: 'Event $position has an invalid "$fieldName" value.',
          repair: 'Provide a valid section name, block address, or summary.',
        );
      }
      return null;
    case EvidenceKind.structuredJson:
      if (value is! Map<String, Object?>) {
        return Diagnostic(
          location: id,
          field: fieldLabel,
          rule: 'evidence.$fieldName',
          reason: 'Event $position requires a JSON object for "$fieldName".',
          repair: 'Restore valid structured evidence for "$fieldName".',
        );
      }
      return null;
  }
}

bool isValidUtcTimestamp(String value) {
  final match = _utcTimestampPattern.firstMatch(value);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final hour = int.parse(match.group(4)!);
  final minute = int.parse(match.group(5)!);
  final second = int.parse(match.group(6)!);
  if (month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    return false;
  }
  final parsed = DateTime.utc(year, month, day, hour, minute, second);
  return parsed.year == year &&
      parsed.month == month &&
      parsed.day == day &&
      parsed.hour == hour &&
      parsed.minute == minute &&
      parsed.second == second;
}

String formatUtcTimestamp(DateTime dt) {
  final utc = dt.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  String four(int n) => n.toString().padLeft(4, '0');
  return '${four(utc.year)}-${two(utc.month)}-${two(utc.day)}'
      'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}Z';
}

/// Finds the first [EditRule] in [kindSpec] that allows editing [section] in
/// [status].
EditRule? matchEditRuleForWrite({
  required Workflow workflow,
  required KindSpec kindSpec,
  required String status,
  required String section,
}) {
  for (final rule in kindSpec.editRules) {
    if (!rule.statuses.contains(status)) continue;
    if (rule.allowSummary && section == workflow.summaryFieldName) {
      return rule;
    }
    if (rule.allowAnySection && kindSpec.sectionByName(section) != null) {
      return rule;
    }
    if (rule.sections != null && rule.sections!.contains(section)) {
      return rule;
    }
    if (rule.allowDesignBlock &&
        _isValidDesignBlockSectionName(kindSpec, section)) {
      return rule;
    }
  }
  return null;
}

bool _isValidDesignBlockSectionName(KindSpec kindSpec, String section) {
  final designSpec = kindSpec.designSection;
  if (designSpec == null) return false;
  final prefix = '${designSpec.name}#';
  if (!section.startsWith(prefix)) return false;
  final key = section.substring(prefix.length);
  return designKeyPattern.hasMatch(key);
}

/// Resolves the person assigned to a record: its explicit assignee, then its own
/// owner, then [rootOwner]. Guidance, live writes and replay share this rule.
///
/// The codec refuses either field on a kind that does not allow it. The result
/// is null when the root record is not loaded yet, or has no owner.
String? resolveEffectiveAssignee(Fields fields, String? rootOwner) =>
    (fields['assignee'] ?? fields['owner'] ?? rootOwner) as String?;

/// Checks whether [actor] satisfies the identity bound to [role]. Live writes
/// and replay share this decision.
///
/// When a child record is decoded alone, [planOwner] is null because the root
/// record is not loaded, even if the child stores an owner of its own.
/// [effectiveAssignee] is null then too, unless the child names an assignee or
/// owner. [awaitingRoot] defers those checks until graph validation. Once the
/// root is loaded, an owner or assignee that does not exist refuses everyone.
String? checkActorRole({
  required ActingRole role,
  required ActorPair actor,
  required ActorPair? createAuthor,
  required String? planOwner,
  required String? effectiveAssignee,
  bool awaitingRoot = false,
}) {
  final pair = '(${actor.person}, ${actor.agent})';
  switch (role.identity) {
    case ActorIdentity.any:
      return null;
    case ActorIdentity.creatorPair:
      if (createAuthor != null && actor != createAuthor) {
        return 'actor $pair is not the item ${role.label} (${createAuthor.person}, ${createAuthor.agent}).';
      }
      return null;
    case ActorIdentity.directPerson:
      if (actor.agent != null) {
        return 'this action must be performed directly by a person (agent: null).';
      }
      return null;
    case ActorIdentity.rootOwner:
      if (actor.agent != null) {
        return '${role.label} actions require agent to be null.';
      }
      if (planOwner == null) {
        return awaitingRoot ? null : 'the root record has no ${role.label}.';
      }
      if (actor.person != planOwner) {
        return 'person "${actor.person}" is not the ${role.label} "$planOwner".';
      }
      return null;
    case ActorIdentity.effectiveAssignee:
      if (effectiveAssignee == null) {
        return awaitingRoot
            ? null
            : 'the record has no effective ${role.label}.';
      }
      if (actor.person != effectiveAssignee) {
        return 'person "${actor.person}" is not the effective ${role.label} "$effectiveAssignee".';
      }
      return null;
    case ActorIdentity.creatorOrOwner:
      final isCreator = createAuthor != null && actor == createAuthor;
      final isOwner =
          actor.agent == null &&
          (planOwner == null ? awaitingRoot : actor.person == planOwner);
      if (!isCreator && !isOwner) {
        final ending = planOwner != null
            ? ' "$planOwner".'
            : awaitingRoot
            ? '.'
            : ': the root record has no owner.';
        return 'actor $pair ${role.neitherText}$ending';
      }
      return null;
  }
}

Map<String, String>? parseLocksMap(
  Object? raw,
  KindSpec kindSpec,
  Workflow workflow,
) {
  if (raw is! Map<String, Object?>) return null;
  final expectedKeys = workflow.expectedLockKeys(kindSpec);
  if (raw.length != expectedKeys.length ||
      !raw.keys.every(expectedKeys.contains)) {
    return null;
  }
  final parsed = <String, String>{};
  for (final entry in raw.entries) {
    final value = entry.value;
    if (value is! String || !digestHexPattern.hasMatch(value)) {
      return null;
    }
    parsed[entry.key] = value;
  }
  return parsed;
}

bool lockMapsEqual(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

bool _isOrderedSectionSubset(Object? raw, List<String> sectionNames) {
  if (raw is! List || raw.isEmpty) return false;
  var prevIndex = -1;
  for (final entry in raw) {
    if (entry is! String) return false;
    final idx = sectionNames.indexOf(entry);
    if (idx <= prevIndex) return false;
    prevIndex = idx;
  }
  return true;
}

bool _hasExactKeys(Map<String, Object?> map, Set<String> expected) =>
    map.length == expected.length && map.keys.every(expected.contains);
