import 'dart:convert';

import 'checks.dart';
import 'codec.dart';
import 'discovery.dart' show actorRoleAllowsAgent, actorRoleLabel;
import 'graph.dart';
import 'integrity.dart';
import 'store.dart';
import 'types.dart';
import 'workflow.dart';

/// Stable rule IDs emitted by `dandori prime`.
const List<String> primeRuleIds = [
  'cli_only_writes',
  'text_via_file_or_stdin',
  'no_manual_edits_or_seals',
  'identify_delegated_writes',
  'follow_skill_and_checks',
  'seek_independent_review',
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
  'seek_independent_review':
      'Seek an independent reviewer; never review or pass your own work.',
  'stop_on_refusal':
      'Stop and report refusals to the person instead of bypassing them.',
  'never_act_for_person_only':
      'Never run or confirm a person-only decision; hand the command to the person.',
  'reads_are_not_approval':
      'Never treat a read command or saved person name as approval.',
  'revision_is_snapshot':
      'A revision is a snapshot, not a reservation; refresh after changes.',
};

/// Fixed single-line stdout fallback for `dandori prime --session` failures.
const String primeSessionFallbackLine =
    'Dandori briefing unavailable. Run dandori prime manually before acting.';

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

  if (store == null) {
    return _formatPrimeResult(
      storeState: 'absent',
      person: person,
      personSource: personSource,
      restrictedActions: restrictedActions,
      createGuidance: createGuidance,
      warnings: warnings,
      agent: const [],
      personOnly: const [],
      waiting: const [],
      json: json,
      session: session,
    );
  }

  final ({GraphSnapshot graph, List<Diagnostic> errors}) snapshotResult =
      await store.locked((snapshot) async {
        final extra = snapshot is DiagnosticSnapshot
            ? snapshot.storeDiagnostics
            : const <Diagnostic>[];
        final graph = analyzeGraph(
          snapshot.list(),
          codec,
          registry: registry,
          extraDiagnostics: extra,
        );
        return (graph: graph, errors: graph.diagnostics);
      });

  if (snapshotResult.errors.isNotEmpty) {
    return _primeErrors(
      code: 1,
      json: json,
      diagnostics: snapshotResult.errors,
    );
  }

  return _formatPrimeResult(
    storeState: 'present',
    person: person,
    personSource: personSource,
    restrictedActions: restrictedActions,
    createGuidance: createGuidance,
    warnings: warnings,
    agent: const [],
    personOnly: const [],
    waiting: const [],
    json: json,
    session: session,
  );
}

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
    required ActorRole actor,
    required List<String> approvalChannels,
    required bool terminal,
  }) {
    final key =
        '$command|$kind|$format|${from.join(',')}|${actor.name}|${approvalChannels.join(',')}|$terminal';
    if (!seen.add(key)) return;
    restricted.add({
      'command': command,
      'kind': kind,
      'format': format,
      'from': from,
      'actor': actorRoleLabel(actor),
      'allowsAgent': actorRoleAllowsAgent(actor),
      'terminal': terminal,
      'approvalChannels': approvalChannels,
    });
  }

  for (final kindName in workflow.kinds.keys) {
    for (final spec in workflow.allKindVersions(kindName)) {
      final formatNum = spec.formatNumber ?? workflow.formatVersion;
      for (final transition in spec.effectiveTransitions) {
        final allowsAgent = actorRoleAllowsAgent(transition.actor);
        final requiresApproval = transition.approvals.isNotEmpty;
        if (!allowsAgent || requiresApproval) {
          final terminal = _transitionRequiresTerminal(
            transition,
            workflow,
          );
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
          !actorRoleAllowsAgent(spec.importActor!)) {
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
        if (!actorRoleAllowsAgent(editRule.actor)) {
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

bool _transitionRequiresTerminal(
  TransitionSpec transition,
  Workflow workflow,
) {
  for (final channel in transition.approvals) {
    if (channel.provider == workflow.terminalApprovalProvider) {
      return true;
    }
  }
  return false;
}

Result _formatPrimeResult({
  required String storeState,
  required String? person,
  required String personSource,
  required List<Map<String, Object?>> restrictedActions,
  required Map<String, Object?> createGuidance,
  required List<Diagnostic> warnings,
  required List<Map<String, Object?>> agent,
  required List<Map<String, Object?>> personOnly,
  required List<Map<String, Object?>> waiting,
  required bool json,
  required bool session,
}) {
  final data = <String, Object?>{
    'store': storeState,
    'person': person,
    'personSource': personSource,
    'rules': primeRuleIds,
    'restrictedActions': restrictedActions,
    'createGuidance': createGuidance,
    if (warnings.isNotEmpty)
      'warnings': [for (final w in warnings) w.toJson()],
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

  final buffer = StringBuffer()
    ..writeln('Dandori briefing')
    ..writeln('Store: $storeState')
    ..writeln(
      person == null
          ? 'Person: ask (ask the person which name to use; pass --person <NAME>)'
          : 'Person: $person (source: $personSource)',
    );

  if (warnings.isNotEmpty) {
    buffer.writeln('Warnings:');
    for (final warning in warnings) {
      buffer.writeln('- ${warning.toPlainLine()}');
    }
  }

  buffer.writeln('Rules:');
  for (final id in primeRuleIds) {
    buffer.writeln('- [$id] ${_primeRuleDescriptions[id]}');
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

  if (storeState == 'absent' ||
      (agent.isEmpty && personOnly.isEmpty && waiting.isEmpty)) {
    final rootKinds = (createGuidance['rootKinds'] as List).join(', ');
    buffer.writeln(
      'No live items. Start with: dandori ${createGuidance['command']} --root <DIR> --kind <$rootKinds> ...',
    );
  }

  return (code: 0, out: buffer.toString(), err: '');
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
