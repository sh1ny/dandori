/// Shipped `default` module plan review packet read step and acceptance advice
/// prompt augmentation.
library;

import '../../core/checks.dart';
import '../../integrity.dart';
import '../../triage.dart';
import '../../types.dart';
import 'plan_review_verdict.dart';
import 'proposal_policy.dart';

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

  final replay = ctx.graph.replays[ctx.id];
  final submitPosition =
      replay?.currentStatusPosition ??
      activeSubmitPosition(
        (stored.item.fields['history'] as List).cast<Fields>(),
        status,
      );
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

  final prior =
      (replay?.state[reviewStateKey] as ReviewHistoryState?) ??
      ReviewHistoryState();
  final round = prior.completedRounds + 1;
  final snapshot = buildReviewSnapshot(stored.item, ctx.graph.codec);
  final newUnits = expandSnapshotUnits(snapshot, kindSpec, ctx.graph.codec);

  if (round == 1) {
    final policyState = proposalPolicyStateOf(ctx.graph, ctx.id);
    final linesPayload = <Map<String, Object?>>[
      for (final unit in newUnits)
        for (var i = 0; i < unit.lines.length; i++)
          {'unit': unit.name, 'line': i + 1, 'text': unit.lines[i]},
    ];

    final payload = <String, Object?>{
      'id': ctx.id,
      'revision': stored.revision,
      'submit': submitPosition,
      'round': 1,
      if (policyState?.maxLevel != null) 'risk': policyState!.maxLevel,
      if (policyState != null && policyState.maxRank > 0)
        'rank': policyState.maxRank,
      if (policyState != null && policyState.levelSources.isNotEmpty)
        'levelSources': policyState.levelSources,
      if (policyState?.pinnedPolicy != null)
        'acceptancePolicy': policyState!.pinnedPolicy,
      'lines': linesPayload,
      'findings': const <Map<String, Object?>>[],
    };

    final buffer = StringBuffer()
      ..writeln('ID: ${ctx.id}')
      ..writeln('Revision: ${stored.revision}')
      ..writeln('Submit: $submitPosition')
      ..writeln('Round: 1');
    if (policyState?.maxLevel != null) {
      buffer.writeln('Risk: ${policyState!.maxLevel}');
    }
    if (policyState?.pinnedPolicy != null) {
      final ap = policyState!.pinnedPolicy!;
      buffer.writeln(
        'Acceptance minimum: ${ap['acceptanceMinimum']} (rank ${ap['acceptanceMinimumRank']})',
      );
    }
    buffer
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

  final oldUnits = expandSnapshotUnits(
    prior.lastSnapshot!,
    kindSpec,
    ctx.graph.codec,
  );
  final diffResult = diffReviewUnits(oldUnits, newUnits);
  final sortedFindings = prior.sortedFindings();
  final findingsPayload = [for (final f in sortedFindings) f.toPacketJson()];
  final policyState = proposalPolicyStateOf(ctx.graph, ctx.id);

  final payload = <String, Object?>{
    'id': ctx.id,
    'revision': stored.revision,
    'submit': submitPosition,
    'round': round,
    if (policyState?.maxLevel != null) 'risk': policyState!.maxLevel,
    if (policyState != null && policyState.maxRank > 0)
      'rank': policyState.maxRank,
    if (policyState != null && policyState.levelSources.isNotEmpty)
      'levelSources': policyState.levelSources,
    if (policyState?.pinnedPolicy != null)
      'acceptancePolicy': policyState!.pinnedPolicy,
    'diff': diffResult.diff,
    'findings': findingsPayload,
  };

  final buffer = StringBuffer()
    ..writeln('ID: ${ctx.id}')
    ..writeln('Revision: ${stored.revision}')
    ..writeln('Submit: $submitPosition')
    ..writeln('Round: $round');
  if (policyState?.maxLevel != null) {
    buffer.writeln('Risk: ${policyState!.maxLevel}');
  }
  if (policyState?.pinnedPolicy != null) {
    final ap = policyState!.pinnedPolicy!;
    buffer.writeln(
      'Acceptance minimum: ${ap['acceptanceMinimum']} (rank ${ap['acceptanceMinimumRank']})',
    );
  }
  buffer
    ..writeln()
    ..writeln('Diff:');
  if (diffResult.diff.isEmpty) {
    buffer.writeln('(none)');
  } else {
    for (final row in diffResult.diff) {
      final side = row['side'] as String;
      final unit = row['unit'] as String;
      final line = row['line'] as int;
      final text = escapeControlChars(row['text'] as String);
      buffer.writeln('$side $unit:$line: $text');
    }
  }

  buffer
    ..writeln()
    ..writeln('Findings:');
  if (sortedFindings.isEmpty) {
    buffer.writeln('(none)');
  } else {
    for (final f in sortedFindings) {
      final at = f.at;
      buffer.writeln(
        '- ${f.id} [${f.disposition}] (${f.severity} ${f.findingClass}, '
        'round ${f.round}, ${at['side']} ${at['unit']}:${at['line']})',
      );
      buffer.writeln('  likelihood: ${escapeControlChars(f.likelihood)}');
      buffer.writeln('  trigger: ${escapeControlChars(f.trigger)}');
      buffer.writeln('  effect: ${escapeControlChars(f.effect)}');
      for (final d in f.decisions) {
        buffer.writeln(
          '  decision (round ${d['round']}, ${d['result']}): '
          '${escapeControlChars(d['reason'] as String)}',
        );
      }
    }
  }

  return (
    data: payload,
    plain: buffer.toString(),
    diagnostics: const <Diagnostic>[],
  );
}

/// Prompt-augment hook `reviewAdvice`: derives all advice from review history
/// (never editable Notes), formats escaped scenarios for confirmation on
/// stderr, and attaches `advice` to preview and acceptance JSON output.
PromptAugmentResult augmentAcceptWithReviewAdvice(PromptAugmentContext ctx) {
  final replay = ctx.graph.replays[ctx.id];
  final prior =
      (replay?.state[reviewStateKey] as ReviewHistoryState?) ??
      ReviewHistoryState();
  final adviceRecords = prior.sortedAdvice();
  final adviceJson = [for (final f in adviceRecords) f.toAdviceJson()];

  final buffer = StringBuffer();
  if (adviceRecords.isEmpty) {
    buffer.writeln('Advice: none');
  } else {
    buffer.writeln('Advice:');
    for (final f in adviceRecords) {
      final at = f.at;
      buffer.writeln(
        '- ${f.id} (round ${f.round}, ${f.severity} ${f.findingClass}, '
        '${at['side']} ${at['unit']}:${at['line']})',
      );
      buffer.writeln('  likelihood: ${escapeControlChars(f.likelihood)}');
      buffer.writeln('  trigger: ${escapeControlChars(f.trigger)}');
      buffer.writeln('  effect: ${escapeControlChars(f.effect)}');
      if (f.adviceReason != null) {
        buffer.writeln('  reason: ${escapeControlChars(f.adviceReason!)}');
      }
    }
  }

  return (
    promptSection: buffer.toString(),
    extraResultData: {'advice': adviceJson},
  );
}
