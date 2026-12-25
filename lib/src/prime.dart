import 'dart:convert';

import 'codec.dart';
import 'core/checks.dart';
import 'core/modules.dart';
import 'discovery.dart'
    show
        ActiveReadOption,
        ModuleProjectionException,
        NextTransitionCandidate,
        RequiredInputSpec,
        appendPlainModuleDescriptions,
        applyModuleDescriptions,
        approvalChannelArguments,
        approvalRefPlaceholder,
        buildStepSkillPayload,
        describeCreator,
        safeShellTokenPattern,
        selectNextGuidanceChoice;
import 'graph.dart';
import 'integrity.dart';
import 'store.dart';
import 'types.dart';
import 'core/workflow.dart';

/// Stable rule IDs emitted by `dandori prime`.
const List<String> primeRuleIds = [
  'cli_only_writes',
  'text_via_file_or_stdin',
  'no_manual_edits_or_seals',
  'identify_delegated_writes',
  'follow_skill_and_checks',
  'stop_on_refusal',
  'never_act_for_person_only',
  'reads_are_not_approval',
  'revision_is_snapshot',
];

const Map<String, String> _primeRuleDescriptions = {
  'cli_only_writes': 'Use the dandori CLI for every record change.',
  'text_via_file_or_stdin': 'Pass record bodies through a file or stdin.',
  'no_manual_edits_or_seals':
      'Never edit record files by hand or recompute seals.',
  'identify_delegated_writes':
      'Pass --person <NAME> and your own --agent <AGENT> on delegated writes.',
  'follow_skill_and_checks':
      'Follow the indicated step skill and workflow checks.',
  'stop_on_refusal':
      'Stop and report refusals to the person instead of bypassing them.',
  'never_act_for_person_only': 'Never run or confirm a person-only decision; hand the command to the person.',
  'reads_are_not_approval':
      'Never treat a read command or saved person name as approval.',
  'revision_is_snapshot':
      'A revision is a snapshot, not a reservation; refresh after changes.',
};

/// Fixed single-line stdout fallback for `dandori prime --session` failures.
const String primeSessionFallbackLine =
    'Dandori briefing unavailable. Run dandori prime manually before acting.';

/// Hard UTF-8 byte cap for `dandori prime --session` stdout.
const int primeSessionMaxBytes = 8192;

const Set<String> _isolatedReleaseRules = {
  'release.digest_mismatch',
  'release.pending',
  'graph.missing_released_child',
};

/// Runs `dandori prime` from a single workflow configuration and at most one
/// read-only `Store.locked` snapshot.
Future<Result> runPrime({
  required DocumentCodec codec,
  required CheckRegistry registry,
  required Store? store,
  required String? person,
  required String personSource,
  List<Diagnostic> warnings = const [],
  bool json = false,
  bool session = false,
}) async {
  final workflow = codec.workflow;
  final restrictedActions = _deriveRestrictedActions(workflow, registry);
  final rootKinds = [
    for (final kind in workflow.kinds.values)
      if (kind.isRoot) kind.name,
  ];
  final createGuidance = <String, Object?>{
    'command': workflow.createAction,
    'rootKinds': rootKinds,
  };

  final List<({String id, String text})> effectiveRules;
  try {
    effectiveRules = _resolvePrimeRules(workflow, registry);
  } on ModuleProjectionException catch (error) {
    return _primeErrors(code: 1, json: json, diagnostics: [error.diagnostic]);
  }

  if (store == null) {
    return _formatPrimeResult(
      storeState: 'absent',
      person: person,
      personSource: personSource,
      rules: effectiveRules,
      restrictedActions: restrictedActions,
      createGuidance: createGuidance,
      warnings: warnings,
      agent: const [],
      personOnly: const [],
      waiting: const [],
      registry: registry,
      json: json,
      session: session,
    );
  }

  final GraphSnapshot graph = await store.locked((snapshot) async {
    final extra = snapshot is DiagnosticSnapshot
        ? snapshot.storeDiagnostics
        : const <Diagnostic>[];
    return analyzeGraph(
      snapshot.list(),
      codec,
      registry: registry,
      extraDiagnostics: extra,
    );
  });

  if (graph.diagnostics.isNotEmpty) {
    final globalErrors = <Diagnostic>[];
    for (final diag in graph.diagnostics) {
      final isIsolated =
          graph.byId.containsKey(diag.location) &&
          _isolatedReleaseRules.contains(diag.rule);
      if (!isIsolated) {
        globalErrors.add(diag);
      }
    }
    if (globalErrors.isNotEmpty) {
      return _primeErrors(code: 1, json: json, diagnostics: globalErrors);
    }
  }

  final agent = <Map<String, Object?>>[];
  final personOnly = <Map<String, Object?>>[];
  final waiting = <Map<String, Object?>>[];

  for (final id in graph.orderedIds) {
    final kindSpec = graph.kindOf(id);
    final status = graph.statusOf(id);
    if (!kindSpec.isLive(status)) continue;

    final stored = graph.byId[id]!;
    final skill = buildStepSkillPayload(graph, id);
    final baseRow = <String, Object?>{
      'id': id,
      'revision': stored.revision,
      'kind': kindSpec.name,
      'status': status,
      'title': stored.item.title,
      'skill': skill,
    };

    final subtreeDiagnostics = graph.diagnosticsAffecting(id);
    if (subtreeDiagnostics.isNotEmpty) {
      waiting.add({
        ...baseRow,
        'next': <String, Object?>{
          'mode': 'unavailable',
          'command': null,
          'argv': const <String>[],
          'actorRole': null,
          'requiredPerson': null,
          'requiredAgent': null,
          'terminal': false,
          'missingInputs': const <Object?>[],
          'diagnosticCodes': [for (final d in subtreeDiagnostics) d.rule],
          'reason': subtreeDiagnostics.first.reason,
        },
      });
      continue;
    }

    final routed = _projectLiveItem(
      graph: graph,
      id: id,
      person: person,
      plainRow: json ? null : baseRow,
    );
    try {
      applyModuleDescriptions(
        payload: routed.next,
        graph: graph,
        item: stored.item,
        id: id,
        target: ModuleTarget.prime,
      );
    } on ModuleProjectionException catch (error) {
      return _primeErrors(code: 1, json: json, diagnostics: [error.diagnostic]);
    }
    final fullRow = {...baseRow, 'next': routed.next};
    switch (routed.group) {
      case _PrimeGroup.agent:
        agent.add(fullRow);
      case _PrimeGroup.personOnly:
        personOnly.add(fullRow);
      case _PrimeGroup.waiting:
        waiting.add(fullRow);
    }
  }

  return _formatPrimeResult(
    storeState: 'present',
    person: person,
    personSource: personSource,
    rules: effectiveRules,
    restrictedActions: restrictedActions,
    createGuidance: createGuidance,
    warnings: warnings,
    agent: agent,
    personOnly: personOnly,
    waiting: waiting,
    registry: registry,
    json: json,
    session: session,
  );
}

enum _PrimeGroup { agent, personOnly, waiting }

({_PrimeGroup group, Map<String, Object?> next}) _projectLiveItem({
  required GraphSnapshot graph,
  required String id,
  required String? person,
  required Map<String, Object?>? plainRow,
}) {
  final stored = graph.byId[id]!;
  final kindSpec = graph.kindOf(id);
  final status = graph.statusOf(id);
  final choice = selectNextGuidanceChoice(graph, id);

  // 1. Prefer applicable workflow read steps for the current format and state.
  if (choice.activeReads.isNotEmpty) {
    final primary = choice.activeReads.first;
    final argv = _buildReadArgv(id, primary);
    final missingInputs = <Map<String, Object?>>[
      if (primary.choiceValues.length > 1 && primary.choiceOption != null)
        {
          'field': primary.choiceOption,
          'option': '--${primary.choiceOption}',
          'placeholder':
              primary.choicePlaceholder ?? '<${primary.choiceOption}>',
          'choices': primary.choiceValues,
        },
    ];
    return (
      group: _PrimeGroup.agent,
      next: {
        'mode': 'read',
        'command': primary.command,
        'argv': argv,
        'actorRole': primary.actorRole,
        'requiredPerson': null,
        'requiredAgent': null,
        'terminal': false,
        'missingInputs': missingInputs,
        'diagnosticCodes': const <String>[],
        if (choice.activeReads.length > 1)
          'alternatives': [
            for (final alt in choice.activeReads.skip(1))
              {'command': alt.command, 'argv': _buildReadArgv(id, alt)},
          ],
      },
    );
  }

  // 2. Otherwise consider the first viable suggested outgoing transition.
  final viable = choice.firstViable;
  if (viable != null) {
    plainRow?['creator'] = graph.exactCreatorFor(id, viable.transition);
    final route = _routeViableTransition(
      graph: graph,
      id: id,
      revision: stored.revision,
      candidate: viable,
      person: person,
    );
    final warning = viable.undeclaredRead;
    if (warning == null) return route;
    // A reason explains the first code, so it stays out behind another one.
    final codes = route.next['diagnosticCodes'] as List;
    return (
      group: route.group,
      next: {
        ...route.next,
        'diagnosticCodes': [...codes, warning.rule],
        if (codes.isEmpty) 'reason': warning.reason,
      },
    );
  }

  // 3. If completion alone is blocked for lack of children and child creation
  // is permitted now (and not generated release children), point to breakdown.
  final firstBlocked = choice.firstBlocked;
  if (firstBlocked != null && firstBlocked.blockedForMissingChildren) {
    final allowed = kindSpec.allowedChildren.toList();
    if (person == null) {
      return (
        group: _PrimeGroup.waiting,
        next: {
          'mode': 'waiting',
          'command': 'show',
          'argv': [id],
          'actorRole': graph.workflow.createRole?.label,
          'requiredPerson': null,
          'requiredAgent': null,
          'terminal': false,
          'missingInputs': [
            {
              'field': 'person',
              'option': '--person',
              'placeholder': '<person>',
            },
          ],
          'diagnosticCodes': const ['identity.required'],
          'allowedChildren': allowed,
        },
      );
    }
    final kindToken = allowed.length == 1
        ? allowed.single
        : '<${allowed.join('|')}>';
    return (
      group: _PrimeGroup.agent,
      next: {
        'mode': 'breakdown',
        'command': graph.workflow.createAction,
        'argv': [
          '--kind',
          kindToken,
          '--parent',
          id,
          '--summary',
          '<SUMMARY>',
          '--text-file',
          '<FILE>',
          '--person',
          person,
          '--agent',
          '<agent>',
        ],
        'actorRole': graph.workflow.createRole?.label,
        'requiredPerson': person,
        'requiredAgent': null,
        'terminal': false,
        'missingInputs': [
          if (allowed.length > 1)
            {
              'field': 'kind',
              'option': '--kind',
              'placeholder': kindToken,
              'choices': allowed,
            },
          {
            'field': graph.workflow.summaryFieldName,
            'option': '--summary',
            'placeholder': '<SUMMARY>',
          },
          {'field': 'text', 'option': '--text-file', 'placeholder': '<FILE>'},
          {'field': 'agent', 'option': '--agent', 'placeholder': '<agent>'},
        ],
        'diagnosticCodes': const <String>[],
        'allowedChildren': allowed,
      },
    );
  }

  // 4. Otherwise keep the item in waiting with a show lookup (never a blocked mutation).
  return (
    group: _PrimeGroup.waiting,
    next: {
      'mode': 'waiting',
      'command': 'show',
      'argv': [id],
      'actorRole': firstBlocked != null
          ? firstBlocked.transition.actor.label
          : null,
      'requiredPerson': null,
      'requiredAgent': null,
      'terminal': false,
      'missingInputs': const <Object?>[],
      'diagnosticCodes': [
        if (firstBlocked?.unmet != null)
          firstBlocked!.unmet!.rule
        else
          'workflow.no_suggestion',
      ],
      'reason':
          firstBlocked?.unmet?.reason ??
          'No suggested transition is available from status "$status".',
    },
  );
}

List<String> _buildReadArgv(String id, ActiveReadOption option) {
  if (option.choiceValues.isNotEmpty && option.choiceOption != null) {
    final roleArg = option.choiceValues.length == 1
        ? option.choiceValues.single
        : (option.choicePlaceholder ?? '<${option.choiceOption}>');
    return [id, '--${option.choiceOption}', roleArg, '--json'];
  }
  return [id, '--json'];
}

({_PrimeGroup group, Map<String, Object?> next}) _routeViableTransition({
  required GraphSnapshot graph,
  required String id,
  required String revision,
  required NextTransitionCandidate candidate,
  required String? person,
}) {
  final transition = candidate.transition;
  final role = transition.actor;
  final allowsAgent = role.identity.allowsAgent;
  final hasApprovals = transition.approvals.isNotEmpty;
  final needsTerminal = candidate.needsTerminal;
  final planOwner = graph.effectiveOwnerOf(id);
  final effectiveAssignee = graph.effectiveAssigneeOf(id);
  final createAuthor = graph.replays[id]?.createAuthor;
  final missingInputs = _formatRequiredInputs(candidate.requiredInputs);
  final exactCreator = graph.exactCreatorFor(id, transition);

  // Direct-only or approval/terminal-gated transitions always belong in personOnly.
  if (!allowsAgent || needsTerminal || hasApprovals) {
    final channel = graph.hintedChannelFor(id, transition);
    final inspect = <String, Object?>{
      if (hasApprovals)
        'inspect': {
          'command': 'approval-request',
          'argv': [
            id,
            if (channel != null) ...['--approval-channel', channel],
          ],
        },
    };
    if (exactCreator != null && exactCreator.agent != null) {
      final waiting = _waitingForCreator(id, role, exactCreator);
      return (group: waiting.group, next: {...waiting.next, ...inspect});
    }
    final String? requiredPerson = switch (role.identity) {
      ActorIdentity.rootOwner => planOwner,
      ActorIdentity.creatorOrOwner => planOwner ?? exactCreator?.person,
      ActorIdentity.effectiveAssignee => effectiveAssignee,
      ActorIdentity.creatorPair => createAuthor?.person,
      ActorIdentity.any || ActorIdentity.directPerson =>
        graph.terminalApproverFor(id, transition) ?? person,
    };
    final argv = <String>[
      id,
      '--person',
      requiredPerson ?? '<person>',
      '--revision',
      revision,
      for (final input in candidate.requiredInputs)
        if (input.cliOption != null) ...[
          '--${input.cliOption}',
          input.placeholder ?? input.field.toUpperCase(),
        ],
      if (channel != null) ...approvalChannelArguments(channel),
    ];
    return (
      group: _PrimeGroup.personOnly,
      next: {
        'mode': candidate.conditional ? 'conditional_handoff' : 'handoff',
        'command': transition.action,
        'argv': argv,
        'actorRole': role.label,
        'requiredPerson': requiredPerson,
        'requiredAgent': null,
        'terminal': needsTerminal,
        'missingInputs': [
          ...missingInputs,
          if (channel != null)
            {
              'field': 'approval-ref',
              'option': '--approval-ref',
              'placeholder': approvalRefPlaceholder,
            },
        ],
        'diagnosticCodes': const <String>[],
        ...inspect,
      },
    );
  }

  // Exact creator pair: never suggest changing agent identity to impersonate.
  if (role.identity == ActorIdentity.creatorPair || exactCreator != null) {
    if (createAuthor != null) {
      if (createAuthor.agent == null && person == createAuthor.person) {
        return (
          group: _PrimeGroup.personOnly,
          next: {
            'mode': candidate.conditional ? 'conditional_handoff' : 'handoff',
            'command': transition.action,
            'argv': [
              id,
              '--person',
              createAuthor.person,
              '--revision',
              revision,
              for (final input in candidate.requiredInputs)
                if (input.cliOption != null) ...[
                  '--${input.cliOption}',
                  input.placeholder ?? input.field.toUpperCase(),
                ],
            ],
            'actorRole': role.label,
            'requiredPerson': createAuthor.person,
            'requiredAgent': null,
            'terminal': false,
            'missingInputs': missingInputs,
            'diagnosticCodes': const <String>[],
          },
        );
      }
      return _waitingForCreator(id, role, createAuthor);
    }
  }

  // Creator or root owner: keep the creator route and the direct owner route.
  if (role.identity == ActorIdentity.creatorOrOwner) {
    if (person == null) {
      return _waitingForIdentity(id, role, requiredPerson: planOwner);
    }
    if (createAuthor != null &&
        createAuthor.agent == null &&
        person == createAuthor.person) {
      return (
        group: _PrimeGroup.personOnly,
        next: {
          'mode': candidate.conditional ? 'conditional_handoff' : 'handoff',
          'command': transition.action,
          'argv': [
            id,
            '--person',
            person,
            '--revision',
            revision,
            for (final input in candidate.requiredInputs)
              if (input.cliOption != null) ...[
                '--${input.cliOption}',
                input.placeholder ?? input.field.toUpperCase(),
              ],
          ],
          'actorRole': role.label,
          'requiredPerson': person,
          'requiredAgent': null,
          'terminal': false,
          'missingInputs': missingInputs,
          'diagnosticCodes': const <String>[],
        },
      );
    }
    if (person == planOwner) {
      return (
        group: _PrimeGroup.personOnly,
        next: {
          'mode': candidate.conditional ? 'conditional_handoff' : 'handoff',
          'command': transition.action,
          'argv': [
            id,
            '--person',
            planOwner,
            '--revision',
            revision,
            for (final input in candidate.requiredInputs)
              if (input.cliOption != null) ...[
                '--${input.cliOption}',
                input.placeholder ?? input.field.toUpperCase(),
              ],
          ],
          'actorRole': role.label,
          'requiredPerson': planOwner,
          'requiredAgent': null,
          'terminal': false,
          'missingInputs': missingInputs,
          'diagnosticCodes': const <String>[],
        },
      );
    }
    return (
      group: _PrimeGroup.waiting,
      next: {
        'mode': 'waiting',
        'command': 'show',
        'argv': [id],
        'actorRole': role.label,
        'requiredPerson': createAuthor?.person ?? planOwner,
        'requiredAgent': createAuthor?.agent,
        'terminal': false,
        'missingInputs': const <Object?>[],
        'diagnosticCodes': [role.mismatchCode],
      },
    );
  }

  // The person must match the effective assignee.
  if (role.identity == ActorIdentity.effectiveAssignee) {
    if (person == null) {
      return _waitingForIdentity(id, role, requiredPerson: effectiveAssignee);
    }
    if (person != effectiveAssignee) {
      return (
        group: _PrimeGroup.waiting,
        next: {
          'mode': 'waiting',
          'command': 'show',
          'argv': [id],
          'actorRole': role.label,
          'requiredPerson': effectiveAssignee,
          'requiredAgent': null,
          'terminal': false,
          'missingInputs': const <Object?>[],
          'diagnosticCodes': [role.mismatchCode],
        },
      );
    }
  } else {
    // Any actor may write, but a delegated write needs a known person.
    if (person == null) {
      return _waitingForIdentity(id, role);
    }
  }

  final argv = <String>[
    id,
    '--person',
    person,
    '--agent',
    '<agent>',
    '--revision',
    revision,
    for (final input in candidate.requiredInputs)
      if (input.cliOption != null) ...[
        '--${input.cliOption}',
        input.placeholder ?? input.field.toUpperCase(),
      ],
  ];
  return (
    group: _PrimeGroup.agent,
    next: {
      'mode': candidate.conditional ? 'conditional_delegated' : 'delegated',
      'command': transition.action,
      'argv': argv,
      'actorRole': role.label,
      'requiredPerson': role.identity == ActorIdentity.effectiveAssignee
          ? effectiveAssignee
          : null,
      'requiredAgent': null,
      'terminal': false,
      'missingInputs': [
        {'field': 'agent', 'option': '--agent', 'placeholder': '<agent>'},
        ...missingInputs,
      ],
      'diagnosticCodes': const <String>[],
    },
  );
}

({_PrimeGroup group, Map<String, Object?> next}) _waitingForCreator(
  String id,
  ActingRole role,
  ActorPair creator,
) => (
  group: _PrimeGroup.waiting,
  next: {
    'mode': 'waiting',
    'command': 'show',
    'argv': [id],
    'actorRole': role.label,
    'requiredPerson': creator.person,
    'requiredAgent': creator.agent,
    'terminal': false,
    'missingInputs': const <Object?>[],
    'diagnosticCodes': [role.mismatchCode],
  },
);

({_PrimeGroup group, Map<String, Object?> next}) _waitingForIdentity(
  String id,
  ActingRole role, {
  String? requiredPerson,
}) => (
  group: _PrimeGroup.waiting,
  next: {
    'mode': 'waiting',
    'command': 'show',
    'argv': [id],
    'actorRole': role.label,
    'requiredPerson': requiredPerson,
    'requiredAgent': null,
    'terminal': false,
    'missingInputs': [
      {'field': 'person', 'option': '--person', 'placeholder': '<person>'},
    ],
    'diagnosticCodes': const ['identity.required'],
  },
);

List<Map<String, Object?>> _formatRequiredInputs(
  List<RequiredInputSpec> inputs,
) => [
  for (final input in inputs)
    {
      'field': input.field,
      'kind': input.kind.name,
      if (input.cliOption != null) 'option': '--${input.cliOption}',
      'placeholder': input.placeholder ?? input.field.toUpperCase(),
    },
];

List<Map<String, Object?>> _deriveRestrictedActions(
  Workflow workflow,
  CheckRegistry registry,
) {
  final restricted = <Map<String, Object?>>[];
  final seen = <String>{};

  void addEntry({
    required String command,
    required String kind,
    required int format,
    required List<String> from,
    required ActingRole actor,
    required List<String> approvalChannels,
    required bool terminal,
  }) {
    final key =
        '$command|$kind|$format|${from.join(',')}|${actor.id}|${approvalChannels.join(',')}|$terminal';
    if (!seen.add(key)) return;
    restricted.add({
      'command': command,
      'kind': kind,
      'format': format,
      'from': from,
      'actor': actor.label,
      'allowsAgent': actor.identity.allowsAgent,
      'terminal': terminal,
      'approvalChannels': approvalChannels,
    });
  }

  for (final kindName in workflow.kinds.keys) {
    for (final spec in workflow.allKindVersions(kindName)) {
      final formatNum = spec.formatNumber ?? workflow.formatVersion;
      for (final transition in spec.effectiveTransitions) {
        final allowsAgent = transition.actor.identity.allowsAgent;
        final requiresApproval = transition.approvals.isNotEmpty;
        if (!allowsAgent || requiresApproval) {
          final terminal = _transitionRequiresTerminal(transition, workflow);
          addEntry(
            command: transition.action,
            kind: spec.name,
            format: formatNum,
            from: transition.from.toList(),
            actor: transition.actor,
            approvalChannels: [for (final a in transition.approvals) a.id],
            terminal: terminal,
          );
        }
      }
      if (spec.importableStatuses.isNotEmpty &&
          spec.importActor != null &&
          !spec.importActor!.identity.allowsAgent) {
        addEntry(
          command: workflow.importAction,
          kind: spec.name,
          format: formatNum,
          from: spec.importableStatuses.toList(),
          actor: spec.importActor!,
          approvalChannels: const [],
          terminal: false,
        );
      }
      for (final editRule in spec.editRules) {
        if (!editRule.actor.identity.allowsAgent) {
          addEntry(
            command: workflow.editAction,
            kind: spec.name,
            format: formatNum,
            from: editRule.statuses.toList(),
            actor: editRule.actor,
            approvalChannels: const [],
            terminal: false,
          );
        }
      }
    }
  }

  return restricted;
}

bool _transitionRequiresTerminal(TransitionSpec transition, Workflow workflow) {
  for (final channel in transition.approvals) {
    if (channel.provider == workflow.terminalApprovalProvider) {
      return true;
    }
  }
  return false;
}

List<({String id, String text})> _resolvePrimeRules(
  Workflow workflow,
  CheckRegistry registry,
) {
  final result = <({String id, String text})>[
    for (final id in primeRuleIds) (id: id, text: _primeRuleDescriptions[id]!),
  ];
  if (registry.primeRules.isEmpty) return result;
  final byAnchor = <String, List<({String id, String text})>>{};
  for (final rule in registry.primeRules) {
    final bool matched;
    try {
      matched = rule.applies(workflow);
    } catch (error) {
      throw ModuleProjectionException(
        Diagnostic(
          location: ModuleTarget.prime.name,
          field: rule.id,
          rule: 'modules.projection_failed',
          reason:
              'Module "${rule.moduleId}" prime rule "${rule.id}" failed for target "${ModuleTarget.prime.name}": $error',
          repair: moduleCallbackRepair(
            error,
            'Fix the module prime rule predicate.',
          ),
        ),
      );
    }
    if (!matched) continue;
    byAnchor.putIfAbsent(rule.after, () => <({String id, String text})>[]).add((
      id: rule.id,
      text: rule.text,
    ));
  }
  if (byAnchor.isEmpty) return result;
  final ordered = <({String id, String text})>[];
  for (final base in result) {
    ordered.add(base);
    final added = byAnchor[base.id];
    if (added != null) {
      ordered.addAll(added);
    }
  }
  return ordered;
}

Result _formatPrimeResult({
  required String storeState,
  required String? person,
  required String personSource,
  required List<({String id, String text})> rules,
  required List<Map<String, Object?>> restrictedActions,
  required Map<String, Object?> createGuidance,
  required List<Diagnostic> warnings,
  required List<Map<String, Object?>> agent,
  required List<Map<String, Object?>> personOnly,
  required List<Map<String, Object?>> waiting,
  required CheckRegistry registry,
  required bool json,
  required bool session,
}) {
  final ruleIds = [for (final r in rules) r.id];
  final data = <String, Object?>{
    'store': storeState,
    'person': person,
    'personSource': personSource,
    'rules': ruleIds,
    'restrictedActions': restrictedActions,
    'createGuidance': createGuidance,
    if (warnings.isNotEmpty) 'warnings': [for (final w in warnings) w.toJson()],
    'agent': agent,
    'personOnly': personOnly,
    'waiting': waiting,
  };

  if (json) {
    return (
      code: 0,
      out:
          '${jsonEncode({'ok': true, 'data': data, 'errors': const <Object?>[]})}\n',
      err: '',
    );
  }

  if (session) {
    return (
      code: 0,
      out: _renderSessionBrief(
        storeState: storeState,
        person: person,
        personSource: personSource,
        ruleIds: ruleIds,
        createGuidance: createGuidance,
        agent: agent,
        personOnly: personOnly,
        waiting: waiting,
      ),
      err: '',
    );
  }

  final buffer = StringBuffer()
    ..writeln('Dandori briefing')
    ..writeln('Store: $storeState')
    ..writeln(
      person == null
          ? 'Person: ask (ask the person which name to use; pass --person <NAME>)'
          : 'Person: ${_formatSafeValue(person)} (source: $personSource)',
    );

  if (warnings.isNotEmpty) {
    buffer.writeln('Warnings:');
    for (final warning in warnings) {
      buffer.writeln('- ${warning.toPlainLine()}');
    }
  }

  buffer.writeln('Rules:');
  for (final rule in rules) {
    buffer.writeln('- [${rule.id}] ${rule.text}');
  }

  if (restrictedActions.isNotEmpty) {
    buffer.writeln('Restricted actions (person-only or approval-gated):');
    for (final entry in restrictedActions) {
      final fromList = (entry['from'] as List).join('|');
      final terminalNote = entry['terminal'] == true ? ', terminal' : '';
      buffer.writeln(
        '- ${entry['command']} (${entry['kind']} from $fromList, actor: ${entry['actor']}$terminalNote)',
      );
    }
  }

  void writeGroup(String label, List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return;
    buffer
      ..writeln()
      ..writeln('$label (${rows.length}):');
    for (final row in rows) {
      final title = _escapeControls(row['title'] as String);
      buffer.writeln(
        '- ${row['id']} (${row['kind']}, ${row['status']}) $title',
      );
      final skill = row['skill'] as Map<String, Object?>?;
      if (skill != null) {
        buffer.writeln('  Skill: ${skill['id']}@${skill['version']}');
      } else {
        buffer.writeln('  Skill: none');
      }
      final next = row['next'] as Map<String, Object?>;
      final command = next['command'] as String?;
      final argv = (next['argv'] as List).cast<String>();
      if (row['creator'] case final ActorPair creator) {
        final who = _escapeControls(describeCreator(creator));
        buffer.writeln('  Actor: ${next['actorRole']} only ($who)');
      }
      final inspect = next['inspect'] as Map<String, Object?>?;
      if (inspect != null) {
        final inspectCmd = inspect['command'] as String;
        final inspectArgv = (inspect['argv'] as List).cast<String>();
        buffer.writeln('  Inspect: ${_renderCommand(inspectCmd, inspectArgv)}');
      }
      if (command != null) {
        buffer.writeln(
          '  Next (${next['mode']}): ${_renderCommand(command, argv)}',
        );
      } else {
        buffer.writeln(
          '  Next (${next['mode']}): ${next['reason'] ?? 'unavailable'}',
        );
      }
      appendPlainModuleDescriptions(
        buffer: buffer,
        payload: next,
        descriptions: registry.descriptionsFor(ModuleTarget.prime),
        indent: '  ',
      );
    }
  }

  writeGroup('Agent work', agent);
  writeGroup('Person-only decisions', personOnly);
  writeGroup('Waiting', waiting);

  if (storeState == 'absent' ||
      (agent.isEmpty && personOnly.isEmpty && waiting.isEmpty)) {
    final rootKinds = (createGuidance['rootKinds'] as List).join(', ');
    buffer.writeln(
      'No live items. Start with: dandori ${createGuidance['command']} --root <DIR> --kind <$rootKinds> ...',
    );
  }

  return (code: 0, out: buffer.toString(), err: '');
}

String _renderCommand(String command, List<String> argv) {
  final allSafe =
      safeShellTokenPattern.hasMatch(command) &&
      argv.every(safeShellTokenPattern.hasMatch);
  if (allSafe) {
    return argv.isEmpty
        ? 'dandori $command'
        : 'dandori $command ${argv.join(' ')}';
  }
  return 'command=${jsonEncode(command)} args=${jsonEncode(argv)}';
}

String _formatSafeValue(String value) =>
    safeShellTokenPattern.hasMatch(value) ? value : jsonEncode(value);

String _escapeControls(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    if (rune <= 0x1F || (rune >= 0x7F && rune <= 0x9F)) {
      buffer.write(r'\u');
      buffer.write(rune.toRadixString(16).padLeft(4, '0'));
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

String _sanitizeSessionToken(String value, {int maxRunes = 48}) {
  final escaped = _escapeControls(value);
  final truncated = escaped.runes.length <= maxRunes
      ? escaped
      : '${String.fromCharCodes(escaped.runes.take(maxRunes))}...';
  return safeShellTokenPattern.hasMatch(truncated)
      ? truncated
      : jsonEncode(truncated);
}

String _compactId(String id) {
  final escaped = _escapeControls(id);
  if (escaped.length <= 10) return _sanitizeSessionToken(escaped);
  return _sanitizeSessionToken(escaped.substring(0, 10));
}

String _renderSessionBrief({
  required String storeState,
  required String? person,
  required String personSource,
  required List<String> ruleIds,
  required Map<String, Object?> createGuidance,
  required List<Map<String, Object?>> agent,
  required List<Map<String, Object?>> personOnly,
  required List<Map<String, Object?>> waiting,
}) {
  final personLine = person == null
      ? 'Person: ask (source=ask)'
      : 'Person: ${_sanitizeSessionToken(person)} (source=${_sanitizeSessionToken(personSource)})';
  final headerLines = <String>[
    'Dandori session briefing',
    'Store: $storeState',
    personLine,
    'Rules: ${ruleIds.join(', ')}',
    'Counts: agent=${agent.length} personOnly=${personOnly.length} waiting=${waiting.length}',
  ];

  final footerBase = 'Run "dandori prime" for full details.\n';

  if (storeState == 'absent' ||
      (agent.isEmpty && personOnly.isEmpty && waiting.isEmpty)) {
    final cmd = _sanitizeSessionToken(createGuidance['command'] as String);
    final kinds = (createGuidance['rootKinds'] as List)
        .cast<String>()
        .map(_sanitizeSessionToken)
        .join(',');
    final emptyText =
        '${headerLines.join('\n')}\nNo live items (create=$cmd kinds=$kinds).\n$footerBase';
    return _fitSessionBytes(emptyText);
  }

  // Round-robin across nonempty groups so every nonempty group gets
  // representative complete rows before more rows of any single group.
  final groups = <({String label, List<Map<String, Object?>> rows})>[
    (label: 'personOnly', rows: personOnly),
    (label: 'agent', rows: agent),
    (label: 'waiting', rows: waiting),
  ];
  final shownCounts = <String, int>{'personOnly': 0, 'agent': 0, 'waiting': 0};
  final selectedLines = <String>[];

  final headerText = '${headerLines.join('\n')}\nItems:\n';
  final headerBytes = utf8.encode(headerText).length;

  String buildOmittedFooter() {
    final omitted = <String>[];
    for (final g in groups) {
      final rem = g.rows.length - shownCounts[g.label]!;
      if (rem > 0) {
        omitted.add('${g.label}=$rem');
      }
    }
    if (omitted.isEmpty) return footerBase;
    return 'Omitted: ${omitted.join(' ')}\n$footerBase';
  }

  // Reserve worst-case omitted line bytes up front.
  final maxOmittedLine =
      'Omitted: personOnly=${personOnly.length} agent=${agent.length} waiting=${waiting.length}\n';
  final reservedFooterBytes = utf8.encode('$maxOmittedLine$footerBase').length;
  var usedBytes = headerBytes;

  var round = 0;
  var addedInRound = true;
  while (addedInRound) {
    addedInRound = false;
    for (final g in groups) {
      if (round >= g.rows.length) continue;
      final row = g.rows[round];
      final line = _formatCompactSessionRow(g.label, row);
      final lineBytes = utf8.encode('$line\n').length;
      if (usedBytes + lineBytes + reservedFooterBytes <= primeSessionMaxBytes) {
        selectedLines.add(line);
        shownCounts[g.label] = shownCounts[g.label]! + 1;
        usedBytes += lineBytes;
        addedInRound = true;
      }
    }
    round++;
  }

  final body = selectedLines.isEmpty ? '' : '${selectedLines.join('\n')}\n';
  final out = '$headerText$body${buildOmittedFooter()}';
  return _fitSessionBytes(out);
}

String _formatCompactSessionRow(String groupLabel, Map<String, Object?> row) {
  final id = _compactId(row['id'] as String);
  final kind = _sanitizeSessionToken(row['kind'] as String);
  final status = _sanitizeSessionToken(row['status'] as String);
  final next = row['next'] as Map<String, Object?>;
  final mode = _sanitizeSessionToken(next['mode'] as String);
  final cmd = next['command'] as String?;
  final cmdPart = cmd == null ? 'none' : _sanitizeSessionToken(cmd);
  final skill = row['skill'] as Map<String, Object?>?;
  final skillPart = skill == null
      ? ''
      : ' skill=${_sanitizeSessionToken(skill['id'] as String)}';
  return '- [$groupLabel] $id kind=$kind status=$status next=$mode:$cmdPart$skillPart';
}

String _fitSessionBytes(String text) {
  if (utf8.encode(text).length <= primeSessionMaxBytes) {
    return text;
  }
  return '$primeSessionFallbackLine\n';
}

Result _primeErrors({
  required int code,
  required bool json,
  required List<Diagnostic> diagnostics,
}) {
  if (json) {
    return (
      code: code,
      out:
          '${jsonEncode({
            'ok': false,
            'data': null,
            'errors': [for (final d in diagnostics) d.toJson()],
          })}\n',
      err: '',
    );
  }
  final buffer = StringBuffer();
  for (final d in diagnostics) {
    buffer.writeln(d.toPlainLine());
  }
  return (code: code, out: '', err: buffer.toString());
}
