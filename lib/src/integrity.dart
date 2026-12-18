import '../dandori.dart';
import 'codec.dart';
import 'workflow.dart';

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
  });

  final String location;
  final String? field;
  final String rule;
  final String reason;
  final String repair;

  Map<String, Object?> toJson() => {
    'location': location,
    if (field != null) 'field': field,
    'rule': rule,
    'reason': reason,
    'repair': repair,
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
    required this.hasAcceptedEvent,
    required this.statusBeforeLatestBlock,
    required this.diagnostics,
  });

  final String status;
  final ActorPair? createAuthor;
  final ActorPair? lastAuthor;
  final bool hasActiveLocks;
  final Map<String, String>? activeLocks;
  final int? latestPassPosition;
  final Map<String, String>? latestPassLocks;
  final String? latestPassReview;
  final bool hasAcceptedEvent;
  final String? statusBeforeLatestBlock;
  final List<Diagnostic> diagnostics;
}

/// Validates record fields, section shapes, history replay, and locks,
/// throwing a [FormatException] on the first violation.
void assertRecordIntegrity(
  Item item,
  DocumentCodec codec, {
  String? planOwner,
}) {
  validateRecordFieldsAndShapes(item, codec);
  final result = replayRecordHistory(item, codec, planOwner: planOwner);
  if (result.diagnostics.isNotEmpty) {
    final first = result.diagnostics.first;
    throw FormatException('${first.reason} (${first.rule})');
  }
}

/// Validates fields, shapes, history replay, and locks, returning structured
/// diagnostics without throwing.
ReplayResult inspectRecordIntegrity(
  Item item,
  DocumentCodec codec, {
  String? planOwner,
}) {
  final location = item.fields['id'] is String
      ? item.fields['id'] as String
      : '<record>';
  try {
    validateRecordFieldsAndShapes(item, codec);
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
      hasAcceptedEvent: false,
      statusBeforeLatestBlock: null,
      diagnostics: [
        Diagnostic(
          location: location,
          rule: 'record.format',
          reason: error.message,
          repair: 'Fix the record fields or Markdown structure and re-save through the CLI.',
        ),
      ],
    );
  }
  return replayRecordHistory(item, codec, planOwner: planOwner);
}

/// Replays the history of a structurally valid [item] using the rules in
/// [codec.workflow].
ReplayResult replayRecordHistory(
  Item item,
  DocumentCodec codec, {
  String? planOwner,
}) {
  final workflow = codec.workflow;
  final kindName = item.fields['kind'] as String;
  final kindSpec = workflow.kinds[kindName]!;
  final id = item.fields['id'] as String;
  final effectiveOwner = kindSpec.hasOwner
      ? item.fields['owner'] as String
      : planOwner;
  final effectiveAssignee = kindSpec.allowsAssignee
      ? (item.fields['assignee'] as String?) ?? planOwner
      : null;

  final diagnostics = <Diagnostic>[];
  final rawHistory = (item.fields['history'] as List).cast<Fields>();

  String? currentStatus;
  ActorPair? createAuthor;
  ActorPair? lastAuthor;
  var hasActiveLocks = false;
  Map<String, String>? activeLocks;
  int? latestPassPosition;
  Map<String, String>? latestPassLocks;
  String? latestPassReview;
  var hasAcceptedEvent = false;
  String? statusBeforeLatestBlock;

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
    if (channel is! String || !workflow.allowedChannels.contains(channel)) {
      fail(
        'evidence.channel',
        'Event $pos has invalid channel "$channel".',
        'Use channel "cli" or "bootstrap".',
        field: fieldLabel,
      );
      break;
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
      if (action != 'create') {
        fail(
          'states.create',
          'Event 1 must be "create", found "$action".',
          'Restore the creation event at history[1].',
          field: fieldLabel,
        );
        break;
      }
      if (!_hasExactKeys(event, baseKeys)) {
        fail(
          'evidence.extra_fields',
          'Create event 1 contains unexpected fields.',
          'Remove fields not specified for create.',
          field: fieldLabel,
        );
        break;
      }
      final allowedInitial = channel == 'bootstrap'
          ? kindSpec.bootstrapInitialStatuses
          : {kindSpec.initialStatus};
      if (!allowedInitial.contains(to)) {
        fail(
          'states.create',
          'Create event with channel "$channel" cannot start at status "$to".',
          'Start at "${kindSpec.initialStatus}" for CLI creation.',
          field: fieldLabel,
        );
        break;
      }
      currentStatus = to;
      createAuthor = actor;
      lastAuthor = actor;
      continue;
    }

    if (action == 'create') {
      fail(
        'states.create',
        'Duplicate create event at position $pos.',
        'Remove duplicate create events from history.',
        field: fieldLabel,
      );
      break;
    }

    if (action == 'edit') {
      if (!_hasExactKeys(event, {...baseKeys, 'section'})) {
        fail(
          'evidence.fields',
          'Edit event $pos must contain only base fields plus "section".',
          'Record the exact edited section name and remove extra fields.',
          field: fieldLabel,
        );
        break;
      }
      if (to != currentStatus) {
        fail(
          'states.edit',
          'Edit event $pos changed status from "$currentStatus" to "$to".',
          'Keep status unchanged on edit events.',
          field: fieldLabel,
        );
        break;
      }
      final section = event['section'];
      if (section is! String || section.trim().isEmpty) {
        fail(
          'evidence.section',
          'Edit event $pos has invalid "section" value.',
          'Provide a valid section name, Design#<key>, or summary.',
          field: fieldLabel,
        );
        break;
      }

      final matchedRule = _matchEditRule(
        kindSpec: kindSpec,
        status: currentStatus!,
        section: section,
      );
      if (matchedRule == null) {
        fail(
          'states.edit',
          'Section "$section" is not editable on "$kindName" in status "$currentStatus" at event $pos.',
          'Restore the record from before the unauthorized edit.',
          field: fieldLabel,
        );
        break;
      }

      final actorError = checkActorRole(
        role: matchedRule.actor,
        actor: actor,
        createAuthor: createAuthor,
        planOwner: effectiveOwner,
        effectiveAssignee: effectiveAssignee,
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

    if (action == 'import') {
      if (!_hasExactKeys(event, {...baseKeys, 'reason', 'sections'})) {
        fail(
          'evidence.fields',
          'Import event $pos must contain only base fields plus "reason" and "sections".',
          'Record reason and changed section names on import.',
          field: fieldLabel,
        );
        break;
      }
      if (!kindSpec.importableStatuses.contains(currentStatus)) {
        fail(
          'states.import',
          'Import is not allowed on "$kindName" in status "$currentStatus" at event $pos.',
          'Import applies only to draft plans.',
          field: fieldLabel,
        );
        break;
      }
      if (actor.agent != null) {
        fail(
          'states.actor',
          'Import event $pos must be performed directly by a person (agent: null).',
          'Run import directly as a person without --agent.',
          field: fieldLabel,
        );
        break;
      }
      if (to != currentStatus) {
        fail(
          'states.import',
          'Import event $pos changed status from "$currentStatus" to "$to".',
          'Keep status unchanged on import.',
          field: fieldLabel,
        );
        break;
      }
      final reason = event['reason'];
      if (reason is! String || reason.trim().isEmpty) {
        fail(
          'evidence.reason',
          'Import event $pos requires a nonblank reason.',
          'Supply a nonblank reason for the import.',
          field: fieldLabel,
        );
        break;
      }
      final rawSections = event['sections'];
      if (!_isOrderedSectionSubset(rawSections, kindSpec.sectionNames)) {
        fail(
          'evidence.sections',
          'Import event $pos has invalid or out-of-order "sections".',
          'List distinct level-two section names in document order.',
          field: fieldLabel,
        );
        break;
      }
      lastAuthor = actor;
      continue;
    }

    final transition = kindSpec.transitions[action];
    if (transition == null) {
      fail(
        'states.transition',
        'Unknown action "$action" for kind "$kindName" at event $pos.',
        'Use only actions defined by the workflow for "$kindName".',
        field: fieldLabel,
      );
      break;
    }

    final expectedKeys = <String>{
      ...baseKeys,
      ...transition.requiredFields,
      if (channel == 'bootstrap') ...transition.bootstrapExtraFields,
    };
    if (!_hasExactKeys(event, expectedKeys)) {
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

    final actorError = checkActorRole(
      role: transition.actor,
      actor: actor,
      createAuthor: createAuthor,
      planOwner: effectiveOwner,
      effectiveAssignee: effectiveAssignee,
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

    // Validate required evidence field values.
    if (transition.requiredFields.contains('reason')) {
      final reason = event['reason'];
      if (reason is! String || reason.trim().isEmpty) {
        fail(
          'evidence.reason',
          'Action "$action" at event $pos requires a nonblank reason.',
          'Provide a nonblank reason string.',
          field: fieldLabel,
        );
        break;
      }
    }
    if (transition.requiredFields.contains('review')) {
      final review = event['review'];
      if (review is! String || review.trim().isEmpty) {
        fail(
          'evidence.review',
          'Action "$action" at event $pos requires a nonblank review reference.',
          'Provide a nonblank review string.',
          field: fieldLabel,
        );
        break;
      }
    }
    if (transition.requiredFields.contains('assurance')) {
      if (event['assurance'] != 'attested') {
        fail(
          'evidence.assurance',
          'Action "$action" at event $pos requires assurance "attested".',
          'Set assurance to "attested".',
          field: fieldLabel,
        );
        break;
      }
    }
    if (channel == 'bootstrap' &&
        transition.bootstrapExtraFields.contains('decision')) {
      final decision = event['decision'];
      if (decision is! String || decision.trim().isEmpty) {
        fail(
          'evidence.decision',
          'Bootstrap "$action" at event $pos requires a nonblank decision reference.',
          'Provide a nonblank decision reference.',
          field: fieldLabel,
        );
        break;
      }
    }

    Map<String, String>? eventLocks;
    if (transition.requiredFields.contains('locks')) {
      eventLocks = parseLocksMap(event['locks'], kindSpec);
      if (eventLocks == null) {
        fail(
          'digests.locks',
          'Action "$action" at event $pos has an invalid locks map.',
          'Record valid 64-hex SHA-256 digests for all locked fields.',
          field: fieldLabel,
        );
        break;
      }
    }

    // Execute replay-time named checks referenced by the workflow transition.
    var checkFailed = false;
    for (final checkName in transition.checks) {
      switch (checkName) {
        case 'distinctReviewer':
          if (lastAuthor != null && actor == lastAuthor) {
            fail(
              'evidence.self_review',
              'Reviewer (${actor.person}, ${actor.agent}) matches latest author at event $pos.',
              'Have a distinct person or agent review and pass the proposal.',
              field: fieldLabel,
            );
            checkFailed = true;
          }
        case 'immediatelyAfterPass':
          if (latestPassPosition == null || pos != latestPassPosition + 1) {
            fail(
              'evidence.pass_order',
              'Action "$action" at event $pos must immediately follow the latest pass event.',
              'Re-submit and obtain a fresh pass before accepting.',
              field: fieldLabel,
            );
            checkFailed = true;
          }
        case 'locksMatchLatestPass':
          final passRef = event['pass'];
          if (passRef is! int ||
              latestPassPosition == null ||
              passRef != latestPassPosition) {
            fail(
              'evidence.pass_ref',
              'Action "$action" at event $pos references pass "$passRef", expected $latestPassPosition.',
              'Reference the exact one-based position of the immediately preceding pass.',
              field: fieldLabel,
            );
            checkFailed = true;
          }
        default:
          // Checks like noBlockingQuestions, parentChildrenComplete,
          // noLiveChildren, noBlockedAncestor, allDependenciesDone,
          // noLiveDependants, structuralValid, and terminalConfirm are
          // enforced on final state, graph validation, or write time.
          break;
      }
      if (checkFailed) break;
    }
    if (checkFailed) break;

    if (kindSpec.blockedStatus != null && to == kindSpec.blockedStatus) {
      statusBeforeLatestBlock = currentStatus;
    } else if (transition.restoreBeforeBlock) {
      statusBeforeLatestBlock = null;
    }

    if (action == 'submit') {
      lastAuthor = actor;
    }
    if (action == 'accept') {
      hasAcceptedEvent = true;
    }

    switch (transition.lockEffect) {
      case LockEffect.computeAndSet:
        hasActiveLocks = true;
        activeLocks = eventLocks;
        latestPassPosition = pos;
        latestPassLocks = eventLocks;
        latestPassReview = event['review'] as String?;
      case LockEffect.clear:
        hasActiveLocks = false;
        activeLocks = null;
      case LockEffect.retain:
      case LockEffect.none:
        break;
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
        final storedLocks = parseLocksMap(item.fields['locks'], kindSpec);
        if (storedLocks == null) {
          fail(
            'digests.invalid_locks',
            'Front matter locks map is malformed.',
            'Restore valid locks from the passing review.',
            field: 'locks',
          );
        } else {
          if (activeLocks == null || !_mapsEqual(storedLocks, activeLocks)) {
            fail(
              'digests.pass_mismatch',
              'Front matter locks do not match the latest pass event locks.',
              'Restore the reviewed revision or revise to start a fresh review.',
              field: 'locks',
            );
          }
          final computed = codec.computeLocks(item);
          if (!_mapsEqual(storedLocks, computed)) {
            final drifted = [
              for (final key in computed.keys)
                if (storedLocks[key] != computed[key]) key,
            ];
            fail(
              'digests.content_mismatch',
              'Locked content does not match digests for: ${drifted.join(', ')}.',
              'Restore the reviewed content or run revise before making changes.',
              field: 'locks',
            );
          }
        }
      }

      final questionsSpec = kindSpec.openQuestionsSection;
      if (questionsSpec != null) {
        final hasBlocking = validateOpenQuestions(
          item.sections[questionsSpec.name]!,
        );
        if (hasBlocking) {
          fail(
            'digests.blocking_questions',
            'A locked plan cannot contain blocking open questions.',
            'Revise the plan, resolve all blocking questions, and obtain a fresh pass.',
            field: questionsSpec.name,
          );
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
    hasAcceptedEvent: hasAcceptedEvent,
    statusBeforeLatestBlock: statusBeforeLatestBlock,
    diagnostics: List<Diagnostic>.unmodifiable(diagnostics),
  );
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

EditRule? _matchEditRule({
  required KindSpec kindSpec,
  required String status,
  required String section,
}) {
  for (final rule in kindSpec.editRules) {
    if (!rule.statuses.contains(status)) continue;
    if (rule.allowSummary && section == 'summary') {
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

/// Exposed for the write engine to find the edit rule for a section edit.
EditRule? matchEditRuleForWrite({
  required KindSpec kindSpec,
  required String status,
  required String section,
}) => _matchEditRule(kindSpec: kindSpec, status: status, section: section);

bool _isValidDesignBlockSectionName(KindSpec kindSpec, String section) {
  final designSpec = kindSpec.designSection;
  if (designSpec == null) return false;
  final prefix = '${designSpec.name}#';
  if (!section.startsWith(prefix)) return false;
  final key = section.substring(prefix.length);
  return designKeyPattern.hasMatch(key);
}

String? checkActorRole({
  required ActorRole role,
  required ActorPair actor,
  required ActorPair? createAuthor,
  required String? planOwner,
  required String? effectiveAssignee,
}) {
  switch (role) {
    case ActorRole.author:
      return null;
    case ActorRole.reviewer:
      return null;
    case ActorRole.owner:
      if (actor.agent != null) {
        return 'owner actions require agent to be null.';
      }
      if (planOwner != null && actor.person != planOwner) {
        return 'person "${actor.person}" is not the plan owner "$planOwner".';
      }
      return null;
    case ActorRole.assignee:
      if (effectiveAssignee != null && actor.person != effectiveAssignee) {
        return 'person "${actor.person}" is not the effective assignee "$effectiveAssignee".';
      }
      return null;
    case ActorRole.authorOrOwner:
      final isAuthor = createAuthor != null && actor == createAuthor;
      final isOwner =
          actor.agent == null &&
          (planOwner == null || actor.person == planOwner);
      if (!isAuthor && !isOwner) {
        return 'actor (${actor.person}, ${actor.agent}) is neither the author nor the plan owner "$planOwner".';
      }
      return null;
  }
}

Map<String, String>? parseLocksMap(Object? raw, KindSpec kindSpec) {
  if (raw is! Map<String, Object?>) return null;
  final expectedKeys = <String>{
    ...kindSpec.lockedSections,
    'title',
    'summary',
    'identity',
  };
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

bool _mapsEqual(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}
