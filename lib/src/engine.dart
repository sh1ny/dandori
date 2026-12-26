import 'dart:convert';
import 'dart:math';

import 'approval.dart';
import 'core/checks.dart';
import 'codec.dart';
import 'core/configuration_types.dart' show ComparisonSource, WorkflowSource;
import 'core/modules.dart' show ModuleTarget;
import 'discovery.dart';
import 'graph.dart';
import 'graph_eval.dart';
import 'guarded_commit.dart';
import 'integrity.dart';
import 'json_strict.dart';
import 'prime.dart' show runPrime;
import 'store.dart';
import 'types.dart';
import 'core/workflow.dart';

/// Storage-level failure mapped to exit code 3 by the engine.
///
/// Engine-owned base history event keys that workflow prepare checks cannot overwrite.
const Set<String> _engineEventBaseKeys = {
  'action',
  'to',
  'person',
  'agent',
  'channel',
  'at',
};

/// Engine-owned result payload keys that workflow check hooks cannot overwrite.
const Set<String> _engineResultBaseKeys = {
  'id',
  'status',
  'revision',
  'preview',
  'note',
  'parent',
};

/// Single-value CLI options accepted by [DandoriEngine].
const Set<String> engineSingleValueOptions = {
  'kind',
  'status',
  'plan',
  'match',
  'person',
  'agent',
  'revision',
  'section',
  'summary',
  'text-file',
  'parent',
  'assignee',
  'approval-channel',
  'approval-ref',
};

/// Repeatable CLI options accepted by [DandoriEngine].
const Set<String> engineMultiValueOptions = {'design', 'depends', 'field'};

/// All CLI option names that consume a following argument value for [workflow].
Set<String> engineValueOptions(Workflow workflow) => {
  ...engineSingleValueOptions,
  ...engineMultiValueOptions,
  for (final spec in workflow.evidenceFields.values)
    if (spec.cliOption != null) spec.cliOption!,
};

/// Returns true when `--help` or `-h` appears in flag position (not as the
/// value of a value-taking option).
bool isHelpRequested(List<String> args, Workflow workflow) {
  final valueOptions = engineValueOptions(workflow);
  var i = 0;
  while (i < args.length) {
    final token = args[i];
    if (token == '--help' || token == '-h') {
      return true;
    }
    if (token.startsWith('--') &&
        token.length > 2 &&
        valueOptions.contains(token.substring(2)) &&
        i + 1 < args.length) {
      i += 2;
      continue;
    }
    i++;
  }
  return false;
}

/// Renders command help strictly from [workflow] and [registry] without
/// hard-coding default kind, action, or option names.
String renderWorkflowHelp(
  Workflow workflow,
  CheckRegistry registry, {
  List<String> hostCommands = const [],
}) {
  final buffer = StringBuffer()
    ..writeln('Usage: dandori [--root <DIR>] <command> [options]')
    ..writeln()
    ..writeln('Global options:')
    ..writeln('  --root <DIR>        Store directory')
    ..writeln('  --patch <FILE>      Apply a workflow patch file (repeatable)')
    ..writeln(
      '  --plugin <ID=PATH>  Grant an external plugin executable (repeatable)',
    )
    ..writeln('  --json              Emit JSON output')
    ..writeln('  --dry-run           Validate without writing')
    ..writeln('  --help              Show this help')
    ..writeln()
    ..writeln('Kinds:');

  for (final kindName in workflow.kinds.keys) {
    final base = workflow.kinds[kindName]!;
    final statuses = <String>{
      for (final spec in workflow.allKindVersions(kindName))
        ...spec.allStatuses,
    }.toList();
    final role = base.isRoot ? 'root' : 'child';
    buffer.writeln(
      '  ${base.name} (prefix: ${base.prefix}, $role, statuses: ${statuses.join(', ')})',
    );
  }

  final anyChildKind = workflow.kinds.values.any((k) => !k.isRoot);
  final anyAssignee = workflow.allKindSpecs.any((k) => k.allowsAssignee);
  final anyDesign = workflow.allKindSpecs.any((k) => k.allowsDesignRefs);
  final anyDepends = workflow.allKindSpecs.any((k) => k.allowsDepends);
  final anyCustomFields = workflow.allKindSpecs.any(
    (k) => k.customFields.isNotEmpty,
  );
  final createExtras = <String>[
    if (anyChildKind) '[--parent <ID>]',
    if (anyAssignee) '[--assignee <PERSON>]',
    if (anyDesign) '[--design <REF>]',
    if (anyDepends) '[--depends <ID>]',
    if (anyCustomFields) '[--field <KEY=JSON>]',
  ];
  final createExtraText = createExtras.isEmpty
      ? ''
      : ' ${createExtras.join(' ')}';

  final replaceAllowsAgent = workflow.allKindSpecs.any(
    (k) => k.editRules.any((r) => r.actor.identity.allowsAgent),
  );
  final replaceAgentFlag = replaceAllowsAgent ? ' [--agent <AGENT>]' : '';

  buffer
    ..writeln()
    ..writeln('Commands:');
  for (final line in hostCommands) {
    buffer.writeln(line);
  }
  buffer
    ..writeln('  check          Validate all records in the store [--json]')
    ..writeln(
      '  list           List records as an aligned table (ID, KIND, STATUS, TITLE) or JSON '
      '[--kind <KIND>] [--status <STATUS>] [--plan <ID>] [--match <QUERY>] [--json]',
    )
    ..writeln('  show <ID>      Show a record or design block [--json]')
    ..writeln(
      '  next           Show the next ready item [--plan <ID>] '
      '[--person <PERSON>] [--json]',
    )
    ..writeln(
      '  ${workflow.createAction}  Create a record --kind <KIND> '
      '--summary <TEXT> --text-file <FILE> --person <PERSON> '
      '[--agent <AGENT>]$createExtraText',
    )
    ..writeln(
      '  replace <ID>   Replace a section --section <SECTION> '
      '--text-file <FILE> --person <PERSON>$replaceAgentFlag --revision <REV>',
    )
    ..writeln(
      '  reindex        Regenerate .dandori/INDEX.md [--person <PERSON>] '
      '[--agent <AGENT>] [--dry-run] [--json]',
    )
    ..writeln(
      '  migrate-store  Migrate legacy store paths to readable stems '
      '[--person <PERSON>] [--agent <AGENT>] [--dry-run] [--json]',
    );

  final importableKinds = [
    for (final kind in workflow.allKindSpecs)
      if (kind.importableStatuses.isNotEmpty) kind,
  ];
  if (importableKinds.isNotEmpty) {
    final importRoles = <String>{
      for (final kind in importableKinds)
        if (kind.importActor != null) kind.importActor!.label,
    };
    final importAllowsAgent = importableKinds.any(
      (kind) =>
          kind.importActor != null && kind.importActor!.identity.allowsAgent,
    );
    final importOptions = <String>[];
    final seenOpt = <String>{};
    for (final kind in importableKinds) {
      for (final fieldName in kind.importRequiredFields) {
        final spec = workflow.evidenceFields[fieldName];
        if (spec != null &&
            spec.cliOption != null &&
            seenOpt.add(spec.cliOption!)) {
          importOptions.add(
            '--${spec.cliOption} <${spec.placeholder ?? fieldName.toUpperCase()}>',
          );
        }
      }
    }
    final roleParts = <String>[
      if (importRoles.isNotEmpty) 'actor: ${importRoles.join(', ')}',
      if (!importAllowsAgent) '--agent forbidden',
    ];
    final roleText = roleParts.isEmpty ? '' : ' (${roleParts.join(', ')})';
    final agentFlag = importAllowsAgent ? ' [--agent <AGENT>]' : '';
    final optText = importOptions.isEmpty ? '' : ' ${importOptions.join(' ')}';
    buffer.writeln(
      '  ${workflow.importAction} <ID>  Import edited sections$roleText '
      '--person <PERSON>$agentFlag$optText',
    );
  }

  if (workflow.readCommands.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('Read commands:');
    for (final entry in workflow.readCommands.entries) {
      final step = registry.readStep(entry.value);
      final desc = step?.description ?? entry.value;
      final opts = workflow.readCommandOptions[entry.key] ?? const <String>[];
      final optText = opts.isEmpty
          ? ''
          : ' ${opts.map((o) => '[--$o <${o.toUpperCase()}>]').join(' ')}';
      buffer.writeln('  ${entry.key} <ID>$optText  $desc [--json]');
    }
  }

  buffer
    ..writeln()
    ..writeln('Actions:');
  for (final kindName in workflow.kinds.keys) {
    final versions = workflow.allKindVersions(kindName).toList();
    final actionOrder = <String>[];
    final transitionsByAction = <String, List<TransitionSpec>>{};
    for (final spec in versions) {
      for (final transition in spec.effectiveTransitions) {
        if (!transitionsByAction.containsKey(transition.action)) {
          actionOrder.add(transition.action);
          transitionsByAction[transition.action] = <TransitionSpec>[];
        }
        transitionsByAction[transition.action]!.add(transition);
      }
    }

    for (final actionName in actionOrder) {
      final group = transitionsByAction[actionName]!;
      final first = group.first;
      final fromStatuses = <String>{for (final t in group) ...t.from}.join('|');
      final target = first.restoreBeforeBlock
          ? 'previous status'
          : (first.to ?? '');
      final roles = <String>{for (final t in group) t.actor.label}.join(', ');
      final allowsAgent = group.any((t) => t.actor.identity.allowsAgent);
      final agentNote = allowsAgent ? '' : ', --agent forbidden';
      final agentFlag = allowsAgent ? ' [--agent <AGENT>]' : '';
      final optionFlags = <String>[];
      final seenOpt = <String>{};
      for (final t in group) {
        for (final fieldName in t.requiredFields) {
          final spec = workflow.evidenceFields[fieldName];
          if (spec != null &&
              spec.cliOption != null &&
              seenOpt.add(spec.cliOption!)) {
            optionFlags.add(
              '--${spec.cliOption} <${spec.placeholder ?? fieldName.toUpperCase()}>',
            );
          }
        }
      }
      final optText = optionFlags.isEmpty ? '' : ' ${optionFlags.join(' ')}';
      buffer.writeln(
        '  $actionName <ID>  ($kindName: $fromStatuses -> $target, '
        'actor: $roles$agentNote)  --person <PERSON>$agentFlag --revision <REV>$optText',
      );
    }
  }

  return buffer.toString();
}

class _ParsedArgs {
  const _ParsedArgs({
    required this.command,
    required this.positionals,
    required this.options,
    required this.multiOptions,
    required this.flags,
  });

  final String command;
  final List<String> positionals;
  final Map<String, String> options;
  final Map<String, List<String>> multiOptions;
  final Set<String> flags;

  bool get json => flags.contains('json');
  bool get dryRun => flags.contains('dry-run');
}

class _UsageError implements Exception {
  const _UsageError(this.message, {this.field});

  final String message;
  final String? field;
}

class DandoriEngine {
  DandoriEngine({
    required this.codec,
    CheckRegistry? registry,
    this.comparison,
    this.initialSourceDigests,
    this.rereadSources,
    this.warnings = const [],
    this.publicationStore,
    this.nextId,
  }) : registry = resolveRegistryForCodec(codec, registry) {
    _guard = GuardedCommit(
      codec: codec,
      registry: this.registry,
      initialSourceDigests: initialSourceDigests,
      rereadSources: rereadSources,
      errorResult: _errorResult,
    );
  }

  final DocumentCodec codec;
  final CheckRegistry registry;
  final ComparisonSource? comparison;
  final List<({String name, String digest})>? initialSourceDigests;
  final Future<List<WorkflowSource>> Function()? rereadSources;
  final List<Fields> warnings;
  final Store? publicationStore;
  final String Function(String prefix)? nextId;
  late final GuardedCommit _guard;

  Workflow get workflow => codec.workflow;

  Future<Result> run(
    List<String> arguments, {
    required Store store,
    required DateTime Function() now,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
    bool skipTerminalConfirm = false,
  }) async {
    final jsonRequested = arguments.contains('--json');
    try {
      registry.validateWorkflow(workflow);
    } on FormatException catch (error) {
      return _errorResult(
        code: 1,
        json: jsonRequested,
        diagnostics: [
          Diagnostic(
            location: 'workflow',
            rule: 'workflow.invalid',
            reason: error.message,
            repair: 'Fix the workflow check definitions.',
          ),
        ],
      );
    }

    if (isHelpRequested(arguments, workflow)) {
      return (code: 0, out: renderWorkflowHelp(workflow, registry), err: '');
    }

    final _ParsedArgs parsed;
    try {
      parsed = _parseArguments(arguments);
    } on _UsageError catch (error) {
      return _errorResult(
        code: 2,
        json: jsonRequested,
        diagnostics: [
          Diagnostic(
            location: 'cli',
            field: error.field,
            rule: 'cli.usage',
            reason: error.message,
            repair: 'Pass a valid dandori command and required arguments.',
          ),
        ],
      );
    }

    final dispatchStore = publicationStore == null
        ? ReadOnlyStore(store)
        : store;
    final writeSession = _guard.bind(
      readStore: store,
      publicationStore: publicationStore ?? store,
    );

    try {
      final cmd = parsed.command;
      if (parsed.flags.contains('session') && cmd != 'prime') {
        return _errorResult(
          code: 2,
          json: parsed.json,
          diagnostics: const [
            Diagnostic(
              location: 'cli',
              rule: 'cli.usage',
              reason:
                  'Option "--session" is only valid for the "prime" command.',
              repair: 'Remove "--session" or run "dandori prime --session".',
            ),
          ],
        );
      }
      if (cmd == 'check') {
        return await _runCheck(parsed, dispatchStore);
      }
      if (cmd == 'list') {
        return await _runList(parsed, dispatchStore);
      }
      if (cmd == 'show') {
        return await _runShow(parsed, dispatchStore);
      }
      if (cmd == 'next') {
        return await _runNext(parsed, dispatchStore);
      }
      if (cmd == 'prime') {
        final person = parsed.options['person']?.trim();
        return await runPrime(
          codec: codec,
          registry: registry,
          store: dispatchStore,
          person: (person == null || person.isEmpty) ? null : person,
          personSource: (person == null || person.isEmpty) ? 'ask' : 'flag',
          json: parsed.json,
          session: parsed.flags.contains('session'),
        );
      }
      if (cmd == workflow.createAction) {
        return await _runCreate(parsed, writeSession, now, readText);
      }
      if (cmd == 'replace') {
        return await _runReplace(parsed, writeSession, now, readText);
      }
      if (cmd == workflow.importAction) {
        return await _runImport(parsed, writeSession, now);
      }
      if (cmd == 'approval-request') {
        return await _runApprovalRequest(parsed, dispatchStore);
      }
      if (cmd == 'reindex') {
        return await _runReindex(parsed, writeSession);
      }
      if (cmd == 'migrate-store') {
        return await _runMigrateStore(parsed, writeSession);
      }
      final readStepName = workflow.readCommands[cmd];
      if (readStepName != null) {
        return await _runReadStep(cmd, readStepName, parsed, dispatchStore);
      }
      if (workflow.transitionActions.contains(cmd)) {
        return await _runTransition(
          cmd,
          parsed,
          writeSession,
          now,
          terminal,
          readText,
        );
      }
      return _errorResult(
        code: 2,
        json: parsed.json,
        diagnostics: [
          Diagnostic(
            location: 'cli',
            rule: 'cli.unknown_command',
            reason: 'Unknown or unimplemented command "$cmd".',
            repair: 'Use a supported dandori command.',
          ),
        ],
      );
    } on ModuleCheckFailure catch (error) {
      return _errorResult(
        code: 1,
        json: parsed.json,
        diagnostics: [error.diagnostic],
      );
    } on ModuleProjectionException catch (error) {
      return _errorResult(
        code: 1,
        json: parsed.json,
        diagnostics: [error.diagnostic],
      );
    } on StaleRevisionException catch (error) {
      return _errorResult(
        code: 1,
        json: parsed.json,
        diagnostics: [
          Diagnostic(
            location: error.location,
            rule: 'store.stale_revision',
            reason: error.message,
            repair: 'Re-read the item and retry with its latest revision.',
          ),
        ],
      );
    } on StorageException catch (error) {
      return _errorResult(
        code: 3,
        json: parsed.json,
        diagnostics: [
          Diagnostic(
            location: error.location,
            rule: 'store.io',
            reason: error.message,
            repair: 'Retry once the lock or file conflict clears.',
          ),
        ],
      );
    }
  }

  Future<Result> _runCheck(_ParsedArgs args, Store store) async {
    if (args.positionals.isNotEmpty ||
        args.options.isNotEmpty ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json')) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'check',
            rule: 'cli.usage',
            reason: 'check takes no positional arguments or extra options.',
            repair: 'Run "dandori check" optionally with "--json".',
          ),
        ],
      );
    }

    final checked = await store.locked((snapshot) async {
      final graph = _analyzeSnapshot(snapshot);
      final indexStatus = snapshot is IndexReadSnapshot
          ? snapshot.inspectIndexFreshness(graph)
          : (errors: const <Diagnostic>[], warnings: const <Diagnostic>[]);
      return (graph: graph, index: indexStatus);
    });
    final graph = checked.graph;
    final allErrors = <Diagnostic>[
      ...graph.diagnostics,
      ...checked.index.errors,
    ];

    if (allErrors.isNotEmpty) {
      return _errorResult(code: 1, json: args.json, diagnostics: allErrors);
    }

    final indexWarnings = checked.index.warnings;
    final extraWarnings = [for (final w in indexWarnings) w.toJson()];
    final index = indexChildClaims(graph);
    if (index.failures.isNotEmpty) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: index.failures,
      );
    }
    final pending = pendingParents(index);
    if (args.json) {
      return _okJson({
        'counts': graph.kindCounts,
        ..._pendingRows(pending),
      }, extraWarnings: extraWarnings);
    }
    final summary = [
      for (final entry in graph.kindCounts.entries)
        '${entry.key}: ${entry.value}',
    ].join(', ');
    final pendingSuffix = pending.isEmpty
        ? ''
        : ' (${pending.first.pendingLabel.toLowerCase()} pending: ${_pendingList(pending)})';
    final errBuf = StringBuffer(_plainWarnings());
    for (final warning in indexWarnings) {
      errBuf.writeln(
        'Warning: ${warning.location} [${warning.rule}]: ${warning.reason} ${warning.repair}',
      );
    }
    return (
      code: 0,
      out: 'OK ($summary)$pendingSuffix\n',
      err: errBuf.toString(),
    );
  }

  Future<Result> _runReindex(
    _ParsedArgs args,
    GuardedCommitSession writeSession,
  ) async {
    const allowedOptions = {'person', 'agent'};
    if (args.positionals.isNotEmpty ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json' && f != 'dry-run') ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'reindex',
            rule: 'cli.usage',
            reason: 'reindex accepts only [--person <PERSON>] [--agent <AGENT>] [--dry-run] [--json].',
            repair: 'Remove unsupported arguments from reindex.',
          ),
        ],
      );
    }
    final person = args.options['person']?.trim();
    final agent = args.options['agent']?.trim();
    if (agent != null &&
        agent.isNotEmpty &&
        (person == null || person.isEmpty)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'reindex',
            field: 'person',
            rule: 'cli.usage',
            reason: '--agent requires --person.',
            repair: 'Pass --person <PERSON> alongside --agent.',
          ),
        ],
      );
    }
    return writeSession.reindex(
      dryRun: args.dryRun,
      json: args.json,
      onSuccess: (payload, plain) {
        if (args.json) {
          return _okJson(payload);
        }
        return (code: 0, out: plain, err: _plainWarnings());
      },
    );
  }

  Future<Result> _runMigrateStore(
    _ParsedArgs args,
    GuardedCommitSession writeSession,
  ) async {
    const allowedOptions = {'person', 'agent'};
    if (args.positionals.isNotEmpty ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json' && f != 'dry-run') ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'migrate-store',
            rule: 'cli.usage',
            reason: 'migrate-store accepts only [--person <PERSON>] [--agent <AGENT>] [--dry-run] [--json].',
            repair: 'Remove unsupported arguments from migrate-store.',
          ),
        ],
      );
    }
    final person = args.options['person']?.trim();
    final agent = args.options['agent']?.trim();
    if (agent != null &&
        agent.isNotEmpty &&
        (person == null || person.isEmpty)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'migrate-store',
            field: 'person',
            rule: 'cli.usage',
            reason: '--agent requires --person.',
            repair: 'Pass --person <PERSON> alongside --agent.',
          ),
        ],
      );
    }
    return writeSession.migrateStore(
      dryRun: args.dryRun,
      json: args.json,
      onSuccess: (payload, plain) {
        if (args.json) {
          return _okJson(payload);
        }
        return (code: 0, out: plain, err: _plainWarnings());
      },
    );
  }

  Future<Result> _runList(_ParsedArgs args, Store store) async {
    const allowedOptions = {'kind', 'status', 'plan', 'match'};
    if (args.positionals.isNotEmpty ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json') ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'list',
            rule: 'cli.usage',
            reason: 'list accepts only --kind, --status, --plan, --match, and --json.',
            repair: 'Remove unsupported arguments from list.',
          ),
        ],
      );
    }

    final kind = args.options['kind'];
    if (kind != null && !workflow.kinds.containsKey(kind)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: 'list',
            field: 'kind',
            rule: 'cli.usage',
            reason: 'Unknown kind "$kind".',
            repair: 'Use one of: ${workflow.kinds.keys.join(', ')}.',
          ),
        ],
      );
    }

    final status = args.options['status'];
    if (status != null && !workflow.allStatuses.contains(status)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: 'list',
            field: 'status',
            rule: 'cli.usage',
            reason: 'Unknown status "$status".',
            repair: 'Use one of: ${workflow.allStatuses.join(', ')}.',
          ),
        ],
      );
    }

    final rawMatch = args.options['match'];
    List<String>? matchWords;
    if (rawMatch != null) {
      matchWords = extractMatchWords(rawMatch);
      if (matchWords.isEmpty) {
        return _errorResult(
          code: 2,
          json: args.json,
          diagnostics: const [
            Diagnostic(
              location: 'list',
              field: 'match',
              rule: 'discovery.match_words',
              reason: 'The --match query must contain at least one letter or digit word.',
              repair: 'Provide one or more words to match against titles and summaries.',
            ),
          ],
        );
      }
    }

    final graph = await store.locked((snapshot) async {
      return _analyzeSnapshot(snapshot);
    });
    final missingStore = _missingStoreDiagnostics(graph);
    if (missingStore.isNotEmpty) {
      return _errorResult(code: 1, json: args.json, diagnostics: missingStore);
    }

    String? resolvedPlanId;
    final rawPlan = args.options['plan'];
    if (rawPlan != null) {
      final resolved = resolveGlobalId(graph, rawPlan, field: 'plan');
      if (!resolved.isOk) {
        final directErrors = _diagnosticsForUnresolvedTarget(
          graph,
          rawPlan,
          resolved.failure!,
        );
        if (directErrors.isNotEmpty) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: directErrors,
          );
        }
        return _errorResult(
          code: resolved.failure!.code,
          json: args.json,
          diagnostics: [resolved.failure!.diagnostic],
        );
      }
      final candidate = resolved.id!;
      if (!graph.kindOf(candidate).isRoot) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: candidate,
              field: 'plan',
              rule: 'discovery.not_a_plan',
              reason: 'Item "$candidate" is not a root item.',
              repair: 'Pass a root ID or unique prefix to --plan.',
            ),
          ],
        );
      }
      resolvedPlanId = candidate;
    }

    final items = filterTreeItems(
      graph,
      planId: resolvedPlanId,
      kind: kind,
      status: status,
      matchWords: matchWords,
      includeDiagnostics: !graph.isValid,
    );

    final index = graph.isValid ? indexChildClaims(graph) : null;
    final errors = index == null ? graph.diagnostics : index.failures;
    if (index == null || errors.isNotEmpty) {
      if (args.json) {
        return (
          code: 1,
          out:
              '${jsonEncode({
                'ok': false,
                'data': {'items': items},
                'errors': [for (final d in errors) d.toJson()],
                if (warnings.isNotEmpty) 'warnings': warnings,
              })}\n',
          err: '',
        );
      }
      final errBuf = StringBuffer(_plainWarnings());
      for (final d in errors) {
        errBuf.writeln(d.toPlainLine());
      }
      return (code: 1, out: renderListPlain(items), err: errBuf.toString());
    }

    final pending = pendingParents(index);
    if (args.json) {
      return _okJson({'items': items, ..._pendingRows(pending)});
    }
    final listOut = StringBuffer(renderListPlain(items));
    if (pending.isNotEmpty) {
      listOut.writeln(
        '${pending.first.pendingLabel} pending: ${_pendingList(pending)}',
      );
    }
    return (code: 0, out: listOut.toString(), err: _plainWarnings());
  }

  Future<Result> _runShow(_ParsedArgs args, Store store) async {
    if (args.positionals.length != 1 ||
        args.options.isNotEmpty ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json')) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'show',
            rule: 'cli.usage',
            reason: 'show requires exactly one ID or PLAN_ID#key argument.',
            repair: 'Run "dandori show <ID>" or "dandori show <PLAN_ID#key>".',
          ),
        ],
      );
    }

    final graph = await store.locked((snapshot) async {
      return _analyzeSnapshot(snapshot);
    });
    final missingStore = _missingStoreDiagnostics(graph);
    if (missingStore.isNotEmpty) {
      return _errorResult(code: 1, json: args.json, diagnostics: missingStore);
    }

    final target = args.positionals.single;
    if (target.contains('#')) {
      final resolved = resolveDesignAddress(graph, target, field: 'id');
      if (!resolved.isOk) {
        return _errorResult(
          code: resolved.failure!.code,
          json: args.json,
          diagnostics: [resolved.failure!.diagnostic],
        );
      }
      final planErrors = graph.diagnosticsFor(resolved.planId!);
      if (planErrors.isNotEmpty) {
        return _errorResult(code: 1, json: args.json, diagnostics: planErrors);
      }
      final blockText =
          '${resolved.block!.heading}\n\n${resolved.block!.body}\n';
      if (args.json) {
        return _okJson({
          'id': resolved.address!,
          'revision': resolved.stored!.revision,
          'text': blockText,
          'context': null,
          'next': null,
        });
      }
      return (
        code: 0,
        out: 'Address: ${resolved.address!}\n\n$blockText',
        err: '',
      );
    }

    final resolved = resolveGlobalId(graph, target, field: 'id');
    if (!resolved.isOk) {
      final directErrors = _diagnosticsForUnresolvedTarget(
        graph,
        target,
        resolved.failure!,
      );
      if (directErrors.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: directErrors,
        );
      }
      return _errorResult(
        code: resolved.failure!.code,
        json: args.json,
        diagnostics: [resolved.failure!.diagnostic],
      );
    }

    final id = resolved.id!;
    final affecting = graph.diagnosticsAffecting(id);
    if (affecting.isNotEmpty) {
      return _errorResult(code: 1, json: args.json, diagnostics: affecting);
    }

    final (:payload, :warnings) = buildItemPayload(graph, id);
    final index = indexChildClaims(graph);
    final failures = graph.affecting(id, index.failures);
    if (failures.isNotEmpty) {
      return _errorResult(code: 1, json: args.json, diagnostics: failures);
    }
    final pending = pendingParents(index)
        .where((p) => p.rootId == id)
        .firstOrNull;
    final missing = [
      for (final entry in pending?.missing ?? const []) entry.id,
    ];
    if (pending != null) {
      final slot = pending.pendingKey;
      // Loading a workflow refuses this. A direct host can skip that check.
      if (payload.containsKey(slot)) {
        throw ModuleProjectionException(
          Diagnostic(
            location: ModuleTarget.show.name,
            field: slot,
            rule: 'modules.undeclared_slot',
            reason:
                'A module description already emitted the pending output key "$slot".',
            repair: 'Rename the top-level slot on the ModuleDescription.',
          ),
        );
      }
      payload[slot] = missing;
    }
    if (args.json) {
      return _okJson(payload, extraWarnings: warnings);
    }
    final plain = StringBuffer(renderItemPlain(payload, graph));
    if (pending != null) {
      plain.writeln(
        '${pending.pendingLabel} pending: missing generated children: ${missing.join(', ')}',
      );
    }
    return (code: 0, out: plain.toString(), err: _warningLines(warnings));
  }

  Future<Result> _runApprovalRequest(_ParsedArgs args, Store store) async {
    const allowedOptions = {'approval-channel'};
    if (args.positionals.length != 1 ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json') ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'approval-request',
            rule: 'cli.usage',
            reason: 'approval-request expects <id> with optional --approval-channel and --json.',
            repair: 'Run "dandori approval-request <id> [--approval-channel <channel>] [--json]".',
          ),
        ],
      );
    }

    final graph = await store.locked(
      (snapshot) async => _analyzeSnapshot(snapshot),
    );
    final resolved = resolveGlobalId(graph, args.positionals.single);
    if (!resolved.isOk) {
      final directErrors = _diagnosticsForUnresolvedTarget(
        graph,
        args.positionals.single,
        resolved.failure!,
      );
      if (directErrors.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: directErrors,
        );
      }
      return _errorResult(
        code: resolved.failure!.code,
        json: args.json,
        diagnostics: [resolved.failure!.diagnostic],
      );
    }

    final id = resolved.id!;
    final affecting = graph.diagnosticsAffecting(id);
    if (affecting.isNotEmpty) {
      return _errorResult(code: 1, json: args.json, diagnostics: affecting);
    }

    final kindSpec = graph.kindOf(id);
    final status = graph.statusOf(id);
    final matching = graph.runnable(id, [
      for (final t in kindSpec.effectiveTransitions)
        if (t.from.contains(status) && t.approvals.isNotEmpty) t,
    ]);
    if (matching.length != 1) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: id,
            rule: 'approval.unavailable',
            reason:
                'Item "$id" in status "$status" has no single approval-bearing transition available.',
            repair: 'Advance the item to an approval step before requesting approval.',
          ),
        ],
      );
    }

    final transition = matching.single;
    final nobody = graph.refusalForEveryone(id, transition);
    if (nobody != null) {
      return _errorResult(code: 1, json: args.json, diagnostics: [nobody]);
    }
    final requestedChannel = args.options['approval-channel'];
    final binding = requestedChannel != null
        ? transition.approvalById(requestedChannel)
        : (workflow.terminalApprovalProvider == null
              ? null
              : transition.approvalByProvider(
                  workflow.terminalApprovalProvider!,
                ));
    if (binding == null) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: id,
            field: 'approval-channel',
            rule: 'approval.channel',
            reason: requestedChannel == null
                ? 'Transition "${transition.action}" requires an explicit --approval-channel.'
                : 'Approval channel "$requestedChannel" is not allowed for "${transition.action}".',
            repair:
                'Use one of: ${transition.approvals.map((a) => a.id).join(', ')}.',
          ),
        ],
      );
    }

    final Fields subject;
    try {
      subject = buildApprovalSubject(
        graph: graph,
        id: id,
        transition: transition,
      );
    } on FormatException catch (error) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: id,
            rule: 'approval.subject',
            reason: error.message,
            repair: 'Ensure the item has a current passing review with locks.',
          ),
        ],
      );
    }

    final extraData = <String, Object?>{};
    final promptSections = <String>[];
    for (final checkName in transition.checks) {
      final registered = registry.lookup(checkName);
      if (registered.augmentPrompt != null) {
        final aug = registered.augmentPrompt!(
          PromptAugmentContext(graph: graph, id: id, transition: transition),
        );
        if (aug.promptSection != null && aug.promptSection!.isNotEmpty) {
          promptSections.add(aug.promptSection!);
        }
        extraData.addAll(aug.extraResultData);
      }
    }

    final payload = <String, Object?>{
      'id': id,
      'channel': binding.id,
      'provider': binding.provider,
      'subject': subject,
      ...extraData,
      if (!extraData.containsKey('advice')) 'advice': const <Object>[],
    };
    if (args.json) {
      return _okJson(payload);
    }
    final buffer = StringBuffer()
      ..writeln('Approval request for $id')
      ..writeln('Channel: ${binding.id} (${binding.provider})')
      ..writeln('Transition: ${subject['transition']}')
      ..writeln('Owner: ${subject['owner']}')
      ..writeln('Revision: ${subject['revision']}')
      ..writeln('Pass: ${subject['pass']}')
      ..writeln('Lock digest: ${subject['lockDigest']}');
    for (final section in promptSections) {
      buffer.writeln(section);
    }
    return (code: 0, out: buffer.toString(), err: '');
  }

  Future<Result> _runNext(_ParsedArgs args, Store store) async {
    const allowedOptions = {'plan', 'person'};
    if (args.positionals.isNotEmpty ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json') ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'next',
            rule: 'cli.usage',
            reason: 'next accepts only --plan, --person, and --json.',
            repair: 'Remove unsupported arguments from next.',
          ),
        ],
      );
    }

    final person = args.options['person'];
    if (person != null && person.trim().isEmpty) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'next',
            field: 'person',
            rule: 'cli.usage',
            reason: '--person must be a nonblank string.',
            repair: 'Pass a nonblank person ID to --person.',
          ),
        ],
      );
    }

    final graph = await store.locked((snapshot) async {
      return _analyzeSnapshot(snapshot);
    });
    if (!graph.isValid) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: graph.diagnostics,
      );
    }

    String? resolvedPlanId;
    final rawPlan = args.options['plan'];
    if (rawPlan != null) {
      final resolved = resolveGlobalId(graph, rawPlan, field: 'plan');
      if (!resolved.isOk) {
        final directErrors = _diagnosticsForUnresolvedTarget(
          graph,
          rawPlan,
          resolved.failure!,
        );
        if (directErrors.isNotEmpty) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: directErrors,
          );
        }
        return _errorResult(
          code: resolved.failure!.code,
          json: args.json,
          diagnostics: [resolved.failure!.diagnostic],
        );
      }
      final candidate = resolved.id!;
      if (!graph.kindOf(candidate).isRoot) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: candidate,
              field: 'plan',
              rule: 'discovery.not_a_plan',
              reason: 'Item "$candidate" is not a root item.',
              repair: 'Pass a root ID or unique prefix to --plan.',
            ),
          ],
        );
      }
      resolvedPlanId = candidate;
    }

    final ready = await selectNextReadyTaskAsync(
      graph,
      planId: resolvedPlanId,
      person: person,
    );
    if (ready.error != null) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [ready.error!],
      );
    }
    final selected = ready.id;
    if (selected != null) {
      final (:payload, :warnings) = buildItemPayload(
        graph,
        selected,
        target: ModuleTarget.next,
      );
      if (args.json) {
        return _okJson(payload, extraWarnings: warnings);
      }
      return (
        code: 0,
        out: renderItemPlain(
          payload,
          graph,
          includeDesignBodies: false,
          target: ModuleTarget.next,
        ),
        err: _warningLines(warnings),
      );
    }

    final noReady = buildNoReadyDetails(
      graph,
      planId: resolvedPlanId,
      person: person,
      previewSummary: ready.noReadySummary,
    );
    if (args.json) {
      return _okJson(noReady.payload, extraWarnings: noReady.warnings);
    }
    return (
      code: 0,
      out: renderNoReadyPlain(
        noReady.payload,
        parents: noReady.parents,
        registry: graph.registry,
      ),
      err: _warningLines(noReady.warnings),
    );
  }

  Future<Result> _runCreate(
    _ParsedArgs args,
    GuardedCommitSession session,
    DateTime Function() now,
    Future<List<int>> Function(String path) readText,
  ) async {
    const allowedOptions = {
      'kind',
      'summary',
      'text-file',
      'person',
      'agent',
      'parent',
      'assignee',
    };
    const allowedMulti = {'design', 'depends', 'field'};
    final createCmd = workflow.createAction;
    if (args.positionals.isNotEmpty ||
        args.options.keys.any((k) => !allowedOptions.contains(k)) ||
        args.multiOptions.keys.any((k) => !allowedMulti.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: createCmd,
            rule: 'cli.usage',
            reason: 'Unsupported positional argument or option for $createCmd.',
            repair: 'Use --kind, --summary, --text-file, --person, and optional link flags.',
          ),
        ],
      );
    }

    final kindName = args.options['kind'];
    final summary = args.options['summary'];
    final textFile = args.options['text-file'];
    final person = args.options['person'];
    final agent = args.options['agent'];
    if (kindName == null ||
        summary == null ||
        textFile == null ||
        person == null) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: createCmd,
            rule: 'cli.usage',
            reason:
                '$createCmd requires --kind, --summary, --text-file, and --person.',
            repair: 'Supply all required flags for $createCmd.',
          ),
        ],
      );
    }
    if (person.trim().isEmpty || (agent != null && agent.trim().isEmpty)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: createCmd,
            field: 'person',
            rule: 'cli.usage',
            reason: '--person and optional --agent must be nonblank strings.',
            repair: 'Pass nonblank identifiers for --person and --agent.',
          ),
        ],
      );
    }

    final baseKindSpec = workflow.kinds[kindName];
    if (baseKindSpec == null) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: createCmd,
            field: 'kind',
            rule: 'cli.usage',
            reason: 'Unknown kind "$kindName".',
            repair: 'Use one of: ${workflow.kinds.keys.join(', ')}.',
          ),
        ],
      );
    }
    final creationFormat = workflow.creationFormatFor(kindName);
    final kindSpec = workflow.resolveKind(kindName, creationFormat)!;

    final decodedText = await _readUtf8Text(
      textFile,
      readText,
      location: createCmd,
    );
    if (decodedText.error != null) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [decodedText.error!],
      );
    }

    final bodyText = decodedText.text!;
    if (bodyText.trim().isEmpty) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: createCmd,
            field: 'text-file',
            rule: 'record.body',
            reason: 'Document body input must not be empty.',
            repair: 'Provide a Markdown body starting with "# Title" and all required sections.',
          ),
        ],
      );
    }

    final parsedBodyResult = _tryParseBody(
      kindSpec.name,
      bodyText,
      format: creationFormat,
    );
    if (parsedBodyResult.error != null) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [parsedBodyResult.error!],
      );
    }
    final parsedBody = parsedBodyResult.body!;

    final rawParent = args.options['parent'];
    final rawAssignee = args.options['assignee'];
    final rawDesigns = args.multiOptions['design'] ?? const <String>[];
    final rawDepends = args.multiOptions['depends'] ?? const <String>[];
    final rawFields = args.multiOptions['field'] ?? const <String>[];

    final parsedCustomFields = <String, Object?>{};
    final reservedFieldKeys = {
      ...workflow.fieldOrder,
      'title',
      'revision',
      'seal',
    };
    for (final entry in rawFields) {
      final eq = entry.indexOf('=');
      if (eq <= 0) {
        return _errorResult(
          code: 2,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: createCmd,
              field: 'field',
              rule: 'cli.usage',
              reason: 'Invalid --field "$entry"; expected KEY=JSON.',
              repair:
                  'Pass --field KEY=JSON with a nonblank key and JSON value.',
            ),
          ],
        );
      }
      final key = entry.substring(0, eq);
      final rawJson = entry.substring(eq + 1);
      if (parsedCustomFields.containsKey(key)) {
        return _errorResult(
          code: 2,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: createCmd,
              field: key,
              rule: 'records.duplicate_field',
              reason: 'Duplicate --field "$key".',
              repair: 'Supply each custom field at most once.',
            ),
          ],
        );
      }
      if (reservedFieldKeys.contains(key)) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: createCmd,
              field: key,
              rule: 'records.reserved_field',
              reason: 'Field "$key" is reserved and cannot be set via --field.',
              repair: 'Use --field only for workflow-declared custom fields.',
            ),
          ],
        );
      }
      final spec = kindSpec.customFieldById(key);
      if (spec == null) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: createCmd,
              field: key,
              rule: 'records.unknown_field',
              reason:
                  'Unknown custom field "$key" for kind "${kindSpec.name}".',
              repair:
                  'Supply only custom fields declared by the workflow format.',
            ),
          ],
        );
      }
      final Object? decodedValue;
      try {
        decodedValue = strictJsonDecode(rawJson);
      } on FormatException catch (error) {
        return _errorResult(
          code: 2,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: createCmd,
              field: key,
              rule: 'cli.usage',
              reason: 'Invalid JSON value for --field "$key": ${error.message}',
              repair: 'Provide a valid JSON literal for --field "$key".',
            ),
          ],
        );
      }
      final typeOk = switch (spec.type) {
        CustomFieldType.string => decodedValue is String,
        CustomFieldType.integer => decodedValue is int,
        CustomFieldType.boolean => decodedValue is bool,
      };
      if (!typeOk) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: createCmd,
              field: key,
              rule: 'records.field_type',
              reason:
                  'Custom field "$key" expects ${spec.type.name}, got ${decodedValue.runtimeType}.',
              repair: 'Provide a JSON ${spec.type.name} for --field "$key".',
            ),
          ],
        );
      }
      parsedCustomFields[key] = decodedValue;
    }
    for (final cf in kindSpec.customFields) {
      if (cf.required && !parsedCustomFields.containsKey(cf.id)) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: createCmd,
              field: cf.id,
              rule: 'records.missing_field',
              reason:
                  'Missing required custom field "${cf.id}" for kind "${kindSpec.name}".',
              repair:
                  'Pass --field ${cf.id}=<${cf.type.name}> when creating "${kindSpec.name}".',
            ),
          ],
        );
      }
    }

    if (kindSpec.isRoot) {
      if (rawParent != null ||
          rawAssignee != null ||
          rawDesigns.isNotEmpty ||
          rawDepends.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: workflow.createAction,
              rule: 'records.root_links',
              reason:
                  'Root kind "${kindSpec.name}" does not allow --parent, --assignee, --design, or --depends.',
              repair: 'Remove child link flags when creating a root item.',
            ),
          ],
        );
      }
    } else {
      if (rawParent == null) {
        return _errorResult(
          code: 2,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: workflow.createAction,
              field: 'parent',
              rule: 'cli.usage',
              reason: 'Creating a "${kindSpec.name}" requires --parent.',
              repair: 'Pass --parent <ID> for child creation.',
            ),
          ],
        );
      }
      if (!kindSpec.allowsDepends && rawDepends.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: workflow.createAction,
              field: 'depends',
              rule: 'records.depends_kind',
              reason: 'Kind "${kindSpec.name}" cannot have dependencies.',
              repair: 'Use --depends only on kinds that allow dependencies.',
            ),
          ],
        );
      }
      if (!kindSpec.allowsDesignRefs && rawDesigns.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: workflow.createAction,
              field: 'design',
              rule: 'records.design_kind',
              reason: 'Kind "${kindSpec.name}" cannot reference design blocks.',
              repair: 'Remove --design when creating "${kindSpec.name}".',
            ),
          ],
        );
      }
      if (rawAssignee != null &&
          (!kindSpec.allowsAssignee || rawAssignee.trim().isEmpty)) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: createCmd,
              field: 'assignee',
              rule: 'records.assignee',
              reason: 'Invalid or blank --assignee value.',
              repair: 'Pass a nonblank person ID for --assignee.',
            ),
          ],
        );
      }
    }

    return await session.execute(
      mode: kindSpec.isRoot ? GuardedMode.createRoot : GuardedMode.standard,
      dryRun: args.dryRun,
      json: args.json,
      location: createCmd,
      decide: (view) async {
        final graph = view.graph;

        String? resolvedParent;
        String? rootPlanId;
        if (!kindSpec.isRoot) {
          final parentRes = resolveGlobalId(
            graph,
            rawParent!,
            field: 'parent',
            extraIds: view.childIndex.reservedMissingIds,
          );
          if (!parentRes.isOk) {
            final directErrors = _diagnosticsForUnresolvedTarget(
              graph,
              rawParent,
              parentRes.failure!,
            );
            if (directErrors.isNotEmpty) {
              return GuardedDone(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: directErrors,
                ),
              );
            }
            return GuardedDone(
              _errorResult(
                code: parentRes.failure!.code,
                json: args.json,
                diagnostics: [parentRes.failure!.diagnostic],
              ),
            );
          }
          resolvedParent = parentRes.id!;
          final blockedParent = view.blockedDiagnosticsFor(resolvedParent);
          if (blockedParent != null) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: blockedParent,
              ),
            );
          }
          final parentKind = graph.kindOf(resolvedParent);
          final parentStatus = graph.statusOf(resolvedParent);
          if (!parentKind.allowedChildren.contains(kindSpec.name)) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: resolvedParent,
                    field: 'parent',
                    rule: 'graph.parent_kind',
                    reason:
                        'Parent "$resolvedParent" (${parentKind.name}) cannot own a "${kindSpec.name}".',
                    repair:
                        'Choose a parent kind that permits "${kindSpec.name}".',
                  ),
                ],
              ),
            );
          }
          if (registry.childProductionFor(
                workflow,
                parentKind,
                graph.byId[resolvedParent]!.item.fields,
              ) !=
              null) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: resolvedParent,
                    field: 'parent',
                    rule: 'graph.generated_children_only',
                    reason:
                        'Parent "$resolvedParent" (${parentKind.name}) generates its own children; manual child creation is forbidden.',
                    repair:
                        'Use the workflow transition that generates children for "$resolvedParent" instead of creating them by hand.',
                  ),
                ],
              ),
            );
          }
          if (!parentKind.canHaveChildrenIn.contains(parentStatus)) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: resolvedParent,
                    field: 'parent',
                    rule: 'states.parent_state',
                    reason:
                        'Parent "$resolvedParent" (${parentKind.name}) in status "$parentStatus" cannot accept new children.',
                    repair: 'Choose an eligible parent before adding children.',
                  ),
                ],
              ),
            );
          }
          rootPlanId = graph.rootPlanById[resolvedParent]!;
          final rootKind = graph.kindOf(rootPlanId);
          final rootStatus = graph.statusOf(rootPlanId);
          if (!rootKind.canHaveChildrenIn.contains(rootStatus)) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: rootPlanId,
                    field: 'parent',
                    rule: 'states.plan_not_accepted',
                    reason:
                        'Owning root "$rootPlanId" is "$rootStatus" and cannot accept new children.',
                    repair:
                        'Advance "$rootPlanId" to an eligible status first.',
                  ),
                ],
              ),
            );
          }
        }

        final resolvedDeps = <String>[];
        final seenDeps = <String>{};
        for (final rawDep in rawDepends) {
          final depRes = resolveGlobalId(
            graph,
            rawDep,
            field: 'depends',
            extraIds: view.childIndex.reservedMissingIds,
          );
          if (!depRes.isOk) {
            return GuardedDone(
              _errorResult(
                code: depRes.failure!.code,
                json: args.json,
                diagnostics: [depRes.failure!.diagnostic],
              ),
            );
          }
          final depId = depRes.id!;
          if (!graph.byId.containsKey(depId)) {
            final blockedDep = view.blockedDiagnosticsFor(depId);
            if (blockedDep != null) {
              return GuardedDone(
                _errorResult(code: 1, json: args.json, diagnostics: blockedDep),
              );
            }
          }
          if (!seenDeps.add(depId)) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: depId,
                    field: 'depends',
                    rule: 'graph.duplicate_dependency',
                    reason: 'Duplicate dependency "$depId".',
                    repair: 'List each dependency at most once.',
                  ),
                ],
              ),
            );
          }
          final depKind = graph.kindOf(depId);
          if (!depKind.allowsDependencyTarget) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: depId,
                    field: 'depends',
                    rule: 'graph.dependency_kind',
                    reason:
                        'Cannot depend on "$depId" of kind "${depKind.name}".',
                    repair: 'Depend only on allowed dependency target kinds.',
                  ),
                ],
              ),
            );
          }
          if (graph.rootPlanById[depId] != rootPlanId) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: depId,
                    field: 'depends',
                    rule: 'graph.foreign_dependency',
                    reason:
                        'Dependency "$depId" does not belong to "$rootPlanId".',
                    repair: 'Depend only on items in the same root.',
                  ),
                ],
              ),
            );
          }
          if (depKind.droppedStatus != null &&
              graph.statusOf(depId) == depKind.droppedStatus) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: depId,
                    field: 'depends',
                    rule: 'graph.dropped_dependency',
                    reason: 'Cannot depend on dropped item "$depId".',
                    repair: 'Remove the dropped item from --depends.',
                  ),
                ],
              ),
            );
          }
          resolvedDeps.add(depId);
        }

        final resolvedDesigns = <String>[];
        final seenDesigns = <String>{};
        for (final rawRef in rawDesigns) {
          final refRes = resolveDesignAddress(graph, rawRef, field: 'design');
          if (!refRes.isOk) {
            return GuardedDone(
              _errorResult(
                code: refRes.failure!.code,
                json: args.json,
                diagnostics: [refRes.failure!.diagnostic],
              ),
            );
          }
          if (refRes.planId != rootPlanId) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: refRes.address!,
                    field: 'design',
                    rule: 'graph.foreign_design_ref',
                    reason:
                        'Design reference "${refRes.address}" points outside "$rootPlanId".',
                    repair: 'Reference only design blocks from "$rootPlanId".',
                  ),
                ],
              ),
            );
          }
          if (!seenDesigns.add(refRes.address!)) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: refRes.address!,
                    field: 'design',
                    rule: 'graph.duplicate_design_ref',
                    reason: 'Duplicate design reference "${refRes.address}".',
                    repair: 'List each design reference at most once.',
                  ),
                ],
              ),
            );
          }
          resolvedDesigns.add(refRes.address!);
        }

        final id = _generateUniqueId(kindSpec.prefix, view.reservedIds);
        final timestamp = formatUtcTimestamp(now());
        final initialStatus = kindSpec.initialStatus;
        final fields = <String, Object?>{
          'format': creationFormat,
          'id': id,
          'kind': kindSpec.name,
          'status': initialStatus,
          workflow.summaryFieldName: summary,
          if (kindSpec.hasOwner) 'owner': person,
          if (rawAssignee != null)
            'assignee': rawAssignee
          else if (kindSpec.hasOwner && kindSpec.allowsAssignee)
            'assignee': person,
          'parent': resolvedParent,
          'depends': resolvedDeps,
          'design': resolvedDesigns,
          'history': <Fields>[
            {
              'action': workflow.createAction,
              'to': initialStatus,
              'person': person,
              'agent': agent,
              'channel': workflow.cliChannel,
              'at': timestamp,
            },
          ],
          ...parsedCustomFields,
        };

        final candidateSections = Map<String, String>.from(parsedBody.sections);
        final Item initialCandidate = (
          fields: fields,
          title: parsedBody.title,
          sections: candidateSections,
        );

        final initialStep = kindSpec.stepsByStatus[initialStatus];
        final enterTriggers = [
          for (final t in initialStep?.triggers ?? const <TriggerSpec>[])
            if (t.on == TriggerPhase.enter) t,
        ];
        if (enterTriggers.isNotEmpty) {
          return GuardedStage(
            location: id,
            commandLabel: workflow.createAction,
            run: () async {
              // Phase 2: execute enter trigger actions outside the store lock.
              final triggerResult = await executeTriggerActions(
                workflow: workflow,
                codec: codec,
                registry: registry,
                kindSpec: kindSpec,
                item: initialCandidate,
                id: id,
                revision: null,
                command: workflow.createAction,
                actor: ActorPair(person, agent),
                sourceStepId: null,
                destinationStepId: initialStep?.id,
                inputEvidence: const {},
                preview: args.dryRun,
                triggers: enterTriggers,
              );
              if (triggerResult.error != null) {
                return GuardedStageContinuation.done(
                  _errorResult(
                    code: 1,
                    json: args.json,
                    diagnostics: [triggerResult.error!],
                  ),
                );
              }

              final editedSections = Map<String, String>.from(
                initialCandidate.sections,
              )..addAll(triggerResult.sectionEdits);
              final Item candidate = (
                fields: initialCandidate.fields,
                title: initialCandidate.title,
                sections: editedSections,
              );

              GuardedPublish buildPublish() => GuardedPublish(
                id: id,
                candidate: candidate,
                onCommitted: (committed) => _writeSuccessResult(
                  json: args.json,
                  id: id,
                  status: initialStatus,
                  revision: committed.revision,
                  preview: committed.preview,
                  extraWarnings: committed.warnings,
                ),
              );

              return GuardedStageContinuation.proceed(
                onPreview: (_) => buildPublish(),
                onFreshGraph: (_) => buildPublish(),
              );
            },
          );
        }

        return GuardedPublish(
          id: id,
          candidate: initialCandidate,
          onCommitted: (committed) => _writeSuccessResult(
            json: args.json,
            id: id,
            status: initialStatus,
            revision: committed.revision,
            preview: committed.preview,
            extraWarnings: committed.warnings,
          ),
        );
      },
    );
  }

  Future<Result> _runReplace(
    _ParsedArgs args,
    GuardedCommitSession session,
    DateTime Function() now,
    Future<List<int>> Function(String path) readText,
  ) async {
    const allowedOptions = {
      'section',
      'text-file',
      'person',
      'agent',
      'revision',
    };
    if (args.positionals.length != 1 ||
        args.multiOptions.isNotEmpty ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'replace',
            rule: 'cli.usage',
            reason: 'replace requires one ID, --section, --text-file, --person, and --revision.',
            repair: 'Pass the required flags for replace.',
          ),
        ],
      );
    }

    final section = args.options['section'];
    final textFile = args.options['text-file'];
    final person = args.options['person'];
    final agent = args.options['agent'];
    final expectedRevision = args.options['revision'];
    if (section == null ||
        textFile == null ||
        person == null ||
        expectedRevision == null) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'replace',
            rule: 'cli.usage',
            reason: 'replace requires --section, --text-file, --person, and --revision.',
            repair: 'Supply all required flags for replace.',
          ),
        ],
      );
    }
    if (person.trim().isEmpty ||
        section.trim().isEmpty ||
        expectedRevision.trim().isEmpty ||
        (agent != null && agent.trim().isEmpty)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'replace',
            rule: 'cli.usage',
            reason: 'Required flag values for replace must be nonblank.',
            repair: 'Provide nonblank values for --section, --person, and --revision.',
          ),
        ],
      );
    }

    final decodedText = await _readUtf8Text(
      textFile,
      readText,
      location: 'replace',
    );
    if (decodedText.error != null) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [decodedText.error!],
      );
    }
    var replacement = decodedText.text!;
    if (replacement.endsWith('\n')) {
      replacement = replacement.substring(0, replacement.length - 1);
    }
    if (section != workflow.summaryFieldName) {
      final lines = replacement.split('\n');
      var start = 0;
      while (start < lines.length && lines[start].isEmpty) {
        start++;
      }
      var end = lines.length;
      while (end > start && lines[end - 1].isEmpty) {
        end--;
      }
      replacement = lines.sublist(start, end).join('\n');
    }
    if (replacement.trim().isEmpty) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'replace',
            field: 'text-file',
            rule: 'record.body',
            reason: 'Replacement text must not be empty.',
            repair: 'Provide nonblank replacement text.',
          ),
        ],
      );
    }

    return await session.execute(
      mode: GuardedMode.standard,
      dryRun: args.dryRun,
      json: args.json,
      location: 'replace',
      decide: (view) {
        final graph = view.graph;

        final resolved = resolveGlobalId(
          graph,
          args.positionals.single,
          extraIds: view.childIndex.reservedMissingIds,
        );
        if (!resolved.isOk) {
          final directErrors = _diagnosticsForUnresolvedTarget(
            graph,
            args.positionals.single,
            resolved.failure!,
          );
          if (directErrors.isNotEmpty) {
            return GuardedDone(
              _errorResult(code: 1, json: args.json, diagnostics: directErrors),
            );
          }
          return GuardedDone(
            _errorResult(
              code: resolved.failure!.code,
              json: args.json,
              diagnostics: [resolved.failure!.diagnostic],
            ),
          );
        }
        final id = resolved.id!;
        final blocked = view.blockedDiagnosticsFor(id);
        if (blocked != null) {
          return GuardedDone(
            _errorResult(code: 1, json: args.json, diagnostics: blocked),
          );
        }
        final stored = graph.byId[id]!;
        if (stored.revision != expectedRevision) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'revision',
                  rule: 'store.stale_revision',
                  reason:
                      'Expected revision "$expectedRevision" does not match current revision "${stored.revision}".',
                  repair: 'Re-read the item with show and retry with its latest revision.',
                ),
              ],
            ),
          );
        }

        final kindSpec = graph.kindOf(id);
        final status = graph.statusOf(id);
        final replay = graph.replays[id]!;
        final rule = matchEditRuleForWrite(
          workflow: workflow,
          kindSpec: kindSpec,
          status: status,
          section: section,
        );
        if (rule == null) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'section',
                  rule: 'states.edit',
                  reason:
                      'Section "$section" cannot be edited on "${kindSpec.name}" in status "$status".',
                  repair: 'Check the workflow edit rules or transition the item before editing.',
                ),
              ],
            ),
          );
        }

        final actorError = checkActorRole(
          role: rule.actor,
          actor: ActorPair(person, agent),
          createAuthor: replay.createAuthor,
          planOwner: graph.effectiveOwnerOf(id),
          effectiveAssignee: graph.effectiveAssigneeOf(id),
        );
        if (actorError != null) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'person',
                  rule: 'states.actor',
                  reason: 'Unauthorized edit: $actorError',
                  repair: 'Run replace as an authorized actor for "$section".',
                ),
              ],
            ),
          );
        }

        final newFields = _cloneFields(stored.item.fields);
        final newSections = Map<String, String>.from(stored.item.sections);
        final designSpec = kindSpec.designSection;

        try {
          if (section == workflow.summaryFieldName) {
            if (replacement.contains('\n') ||
                replacement.runes.length > workflow.summaryMaxScalarLength) {
              throw FormatException(
                'Summary must be a single line of at most ${workflow.summaryMaxScalarLength} scalar values.',
              );
            }
            newFields[workflow.summaryFieldName] = replacement;
          } else if (designSpec != null &&
              section.startsWith('${designSpec.name}#')) {
            final blockKey = section.substring('${designSpec.name}#'.length);
            validateDesignBlockBody(blockKey, replacement);
            final blocks = codec.parseDesignBlocks(
              stored.item.sections[designSpec.name]!,
            );
            var found = false;
            final updated = <DesignBlock>[];
            for (final block in blocks) {
              if (block.key == blockKey) {
                found = true;
                updated.add(
                  DesignBlock(
                    key: block.key,
                    heading: block.heading,
                    title: block.title,
                    body: replacement,
                  ),
                );
              } else {
                updated.add(block);
              }
            }
            if (!found) {
              return GuardedDone(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: 'section',
                      rule: 'discovery.missing_design_block',
                      reason:
                          'Design block "$blockKey" does not exist in "$id".',
                      repair: 'Target an existing block key or replace the full Design section.',
                    ),
                  ],
                ),
              );
            }
            newSections[designSpec.name] = codec.renderDesignBlocks(updated);
          } else {
            final sectionSpec = kindSpec.sectionByName(section)!;
            validateSectionBody(
              sectionSpec,
              replacement,
              codec,
              kindSpec: kindSpec,
              formatVersion: stored.item.fields['format'] as int,
              location: id,
              sectionValidators: registry.sectionValidators,
              registry: registry,
            );
            newSections[section] = replacement;
          }
        } on SectionDiagnosticException catch (error) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [error.diagnostic],
            ),
          );
        } on FormatException catch (error) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field:
                      extractSectionErrorField(error.message, kindSpec) ??
                      section,
                  rule: 'record.section_shape',
                  reason: error.message,
                  repair: 'Provide valid Markdown for "$section".',
                ),
              ],
            ),
          );
        }

        final events = (newFields['history'] as List).cast<Fields>();
        events.add({
          'action': workflow.editAction,
          'to': status,
          'person': person,
          'agent': agent,
          'channel': workflow.cliChannel,
          'at': formatUtcTimestamp(now()),
          workflow.editSectionField: section,
        });

        final Item candidate = (
          fields: newFields,
          title: stored.item.title,
          sections: newSections,
        );

        return GuardedPublish(
          id: id,
          candidate: candidate,
          replaceId: id,
          expectedRevision: expectedRevision,
          onCommitted: (committed) => _writeSuccessResult(
            json: args.json,
            id: id,
            status: status,
            revision: committed.revision,
            preview: committed.preview,
            extraWarnings: committed.warnings,
          ),
        );
      },
    );
  }

  Future<Result> _runImport(
    _ParsedArgs args,
    GuardedCommitSession session,
    DateTime Function() now,
  ) async {
    final importableKinds = [
      for (final kind in workflow.allKindSpecs)
        if (kind.importableStatuses.isNotEmpty) kind,
    ];
    final cliImportOptions = <String>{
      for (final kind in importableKinds)
        for (final fieldName in kind.importRequiredFields)
          if (workflow.evidenceFields[fieldName]?.cliOption != null)
            workflow.evidenceFields[fieldName]!.cliOption!,
    };
    final allowedOptions = {'person', 'agent', ...cliImportOptions};
    if (args.positionals.length != 1 ||
        args.multiOptions.isNotEmpty ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: workflow.importAction,
            rule: 'cli.usage',
            reason: 'Invalid arguments for ${workflow.importAction}.',
            repair:
                'Run "dandori ${workflow.importAction} <ID> --person <person> [required options]".',
          ),
        ],
      );
    }

    final person = args.options['person'];
    final agent = args.options['agent'];
    if (person == null || person.trim().isEmpty) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: workflow.importAction,
            field: 'person',
            rule: 'cli.usage',
            reason: '${workflow.importAction} requires a nonblank --person.',
            repair: 'Pass --person <person> to ${workflow.importAction}.',
          ),
        ],
      );
    }
    if (agent != null && agent.trim().isEmpty) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: workflow.importAction,
            field: 'agent',
            rule: 'cli.usage',
            reason: '--agent must be nonblank when provided.',
            repair: 'Pass a nonblank --agent or omit it.',
          ),
        ],
      );
    }

    // Check workflow-level required CLI options shared by all importable kinds.
    for (final entry in workflow.evidenceFields.entries) {
      final optionName = entry.value.cliOption;
      if (optionName == null) continue;
      final requiredEverywhere =
          importableKinds.isNotEmpty &&
          importableKinds.every(
            (k) => k.importRequiredFields.contains(entry.key),
          );
      if (requiredEverywhere) {
        final supplied = args.options[optionName];
        if (supplied == null || supplied.trim().isEmpty) {
          return _errorResult(
            code: 2,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: workflow.importAction,
                field: optionName,
                rule: 'cli.usage',
                reason:
                    '${workflow.importAction} requires a nonblank --$optionName.',
                repair:
                    'Pass --$optionName "<text>" to ${workflow.importAction}.',
              ),
            ],
          );
        }
      }
    }

    return await session.execute(
      mode: GuardedMode.importRecord,
      dryRun: args.dryRun,
      json: args.json,
      location: workflow.importAction,
      importTarget: args.positionals.single,
      decide: (view) {
        final graph = view.graph;
        final resolved = resolveGlobalId(
          graph,
          args.positionals.single,
          extraIds: view.childIndex.reservedMissingIds,
        );
        if (!resolved.isOk) {
          final directErrors = _diagnosticsForUnresolvedTarget(
            graph,
            args.positionals.single,
            resolved.failure!,
          );
          if (directErrors.isNotEmpty) {
            return GuardedDone(
              _errorResult(code: 1, json: args.json, diagnostics: directErrors),
            );
          }
          return GuardedDone(
            _errorResult(
              code: resolved.failure!.code,
              json: args.json,
              diagnostics: [resolved.failure!.diagnostic],
            ),
          );
        }
        final id = resolved.id!;
        final blocked = view.blockedDiagnosticsFor(id);
        if (blocked != null) {
          return GuardedDone(
            _errorResult(code: 1, json: args.json, diagnostics: blocked),
          );
        }
        final target = graph.byId[id]!;

        final otherDiagnostics = [
          for (final d in graph.diagnostics)
            if (!(d.rule == 'seal.unimported_edits' &&
                (d.location == id ||
                    view.isolatedEditedPendingRoots.contains(d.location))))
              d,
        ];
        if (otherDiagnostics.isNotEmpty) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: otherDiagnostics,
            ),
          );
        }

        final kindSpec = graph.kindOf(id);
        final status = graph.statusOf(id);
        if (!kindSpec.importableStatuses.contains(status) ||
            kindSpec.importActor == null ||
            target.item.fields.containsKey('locks')) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'status',
                  rule: 'states.import',
                  reason:
                      'Cannot import edits on "${kindSpec.name}" "$id" in status "$status".',
                  repair: 'Import applies only to unlocked importable records.',
                ),
              ],
            ),
          );
        }

        for (final fieldName in kindSpec.importRequiredFields) {
          final spec = workflow.evidenceFields[fieldName];
          if (spec != null && spec.cliOption != null) {
            final supplied = args.options[spec.cliOption!];
            if (supplied == null || supplied.trim().isEmpty) {
              return GuardedDone(
                _errorResult(
                  code: 2,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: spec.cliOption,
                      rule: 'cli.usage',
                      reason:
                          '${workflow.importAction} requires a nonblank --${spec.cliOption}.',
                      repair:
                          'Pass --${spec.cliOption} "<text>" to ${workflow.importAction}.',
                    ),
                  ],
                ),
              );
            }
          }
        }

        final actorError = checkActorRole(
          role: kindSpec.importActor!,
          actor: ActorPair(person, agent),
          createAuthor: graph.replays[id]?.createAuthor,
          planOwner: graph.effectiveOwnerOf(id),
          effectiveAssignee: graph.effectiveAssigneeOf(id),
        );
        if (actorError != null) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'agent',
                  rule: 'states.actor',
                  reason: 'Unauthorized import: $actorError',
                  repair:
                      'Re-run ${workflow.importAction} as an authorized actor.',
                ),
              ],
            ),
          );
        }

        if (target.changed.isEmpty) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'seal',
                  rule: 'seal.no_changes',
                  reason: 'No changed sections found to import on "$id".',
                  repair:
                      'Edit a draft section before running ${workflow.importAction}.',
                ),
              ],
            ),
          );
        }

        final orderedChanged = [
          for (final name in kindSpec.sectionNames)
            if (target.changed.contains(name)) name,
        ];

        final newFields = _cloneFields(target.item.fields);
        final event = <String, Object?>{
          'action': workflow.importAction,
          'to': status,
          'person': person,
          'agent': agent,
          'channel': workflow.cliChannel,
          'at': formatUtcTimestamp(now()),
        };
        for (final fieldName in kindSpec.importRequiredFields) {
          final spec = workflow.evidenceFields[fieldName];
          if (spec == null) continue;
          switch (spec.kind) {
            case EvidenceKind.nonblankText:
              if (spec.cliOption != null) {
                event[fieldName] = args.options[spec.cliOption!]!;
              }
            case EvidenceKind.constantString:
              event[fieldName] = spec.constantValue!;
            case EvidenceKind.orderedSectionList:
              event[fieldName] = orderedChanged;
            case EvidenceKind.passPosition:
            case EvidenceKind.locksMap:
            case EvidenceKind.editSectionTarget:
            case EvidenceKind.structuredJson:
              break;
          }
        }

        final events = (newFields['history'] as List).cast<Fields>();
        events.add(event);

        final Item candidate = (
          fields: newFields,
          title: target.item.title,
          sections: Map<String, String>.from(target.item.sections),
        );

        return GuardedPublish(
          id: id,
          candidate: candidate,
          replaceId: id,
          expectedRevision: target.revision,
          onCommitted: (committed) => _writeSuccessResult(
            json: args.json,
            id: id,
            status: status,
            revision: committed.revision,
            preview: committed.preview,
            extraWarnings: committed.warnings,
          ),
        );
      },
    );
  }

  /// Generic table-driven transition runner. Reads transition definitions,
  /// target states, actor roles, required evidence options, lock effects, and
  /// named checks directly from [workflow] and [registry].
  Future<Result> _runTransition(
    String action,
    _ParsedArgs args,
    GuardedCommitSession session,
    DateTime Function() now,
    Terminal terminal,
    Future<List<int>> Function(String path) readText,
  ) async {
    final cliEvidenceOptions = <String>{
      for (final spec in workflow.evidenceFields.values)
        if (spec.cliOption != null) spec.cliOption!,
    };
    final allowedOptions = {
      'person',
      'agent',
      'revision',
      'approval-channel',
      'approval-ref',
      ...cliEvidenceOptions,
    };
    if (args.positionals.length != 1 ||
        args.multiOptions.isNotEmpty ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: action,
            rule: 'cli.usage',
            reason: 'Invalid arguments for "$action".',
            repair:
                'Run "dandori $action <ID> --person <person> --revision <rev>".',
          ),
        ],
      );
    }

    final person = args.options['person'];
    final agent = args.options['agent'];
    final expectedRevision = args.options['revision'];

    if (person == null || expectedRevision == null) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: action,
            rule: 'cli.usage',
            reason: '"$action" requires --person and --revision.',
            repair: 'Supply --person and --revision for "$action".',
          ),
        ],
      );
    }
    if (person.trim().isEmpty ||
        expectedRevision.trim().isEmpty ||
        (agent != null && agent.trim().isEmpty)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: action,
            rule: 'cli.usage',
            reason:
                '--person, --revision, and optional --agent must be nonblank.',
            repair: 'Pass nonblank values for actor and revision flags.',
          ),
        ],
      );
    }

    // Check workflow-level required CLI options shared by every kind that
    // defines this action.
    final matchingTransitions = [
      for (final kind in workflow.allKindSpecs)
        ...kind.transitionsForAction(action),
    ];
    for (final entry in workflow.evidenceFields.entries) {
      final optionName = entry.value.cliOption;
      if (optionName == null) continue;
      final requiredEverywhere =
          matchingTransitions.isNotEmpty &&
          matchingTransitions.every(
            (t) => t.requiredFields.contains(entry.key),
          );
      if (requiredEverywhere) {
        final supplied = args.options[optionName];
        if (supplied == null || supplied.trim().isEmpty) {
          return _errorResult(
            code: 2,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: action,
                field: optionName,
                rule: 'cli.usage',
                reason: '"$action" requires a nonblank --$optionName.',
                repair:
                    'Provide --$optionName "<value>" when running "$action".',
              ),
            ],
          );
        }
      }
    }

    final actor = ActorPair(person, agent);
    final targetInput = args.positionals.single;

    return await session.execute(
      mode: GuardedMode.standard,
      dryRun: args.dryRun,
      json: args.json,
      location: action,
      decide: (view) async {
        final graph = view.graph;

        final resolved = resolveGlobalId(
          graph,
          targetInput,
          extraIds: view.childIndex.reservedMissingIds,
        );
        if (!resolved.isOk) {
          final directErrors = _diagnosticsForUnresolvedTarget(
            graph,
            targetInput,
            resolved.failure!,
          );
          if (directErrors.isNotEmpty) {
            return GuardedDone(
              _errorResult(code: 1, json: args.json, diagnostics: directErrors),
            );
          }
          return GuardedDone(
            _errorResult(
              code: resolved.failure!.code,
              json: args.json,
              diagnostics: [resolved.failure!.diagnostic],
            ),
          );
        }

        final id = resolved.id!;
        final blocked = view.blockedDiagnosticsFor(id);
        if (blocked != null) {
          return GuardedDone(
            _errorResult(code: 1, json: args.json, diagnostics: blocked),
          );
        }
        final stored = graph.byId[id]!;
        final kindSpec = graph.kindOf(id);
        final currentStatus = graph.statusOf(id);
        final transition =
            kindSpec.transitionFor(action, currentStatus) ??
            kindSpec.transitions[action];
        if (transition == null) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  rule: 'states.transition',
                  reason:
                      'Action "$action" is not defined for kind "${kindSpec.name}".',
                  repair: 'Choose an action valid for "${kindSpec.name}".',
                ),
              ],
            ),
          );
        }

        final requestedChannel = args.options['approval-channel'];
        final requestedRef = args.options['approval-ref'];
        ApprovalChannelSpec? approvalBinding;
        if (transition.approvals.isNotEmpty) {
          final found = requestedChannel != null
              ? transition.approvalById(requestedChannel)
              : (workflow.terminalApprovalProvider == null
                    ? null
                    : transition.approvalByProvider(
                        workflow.terminalApprovalProvider!,
                      ));
          if (found == null) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: id,
                    field: 'approval-channel',
                    rule: 'approval.channel',
                    reason: requestedChannel == null
                        ? '"$action" requires an explicit --approval-channel.'
                        : 'Approval channel "$requestedChannel" is not allowed for "$action".',
                    repair:
                        'Use one of: ${transition.approvals.map((a) => a.id).join(', ')}.',
                  ),
                ],
              ),
            );
          }
          if (found.provider == workflow.terminalApprovalProvider) {
            if (requestedRef != null) {
              return GuardedDone(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: 'approval-ref',
                      rule: 'approval.mixed_input',
                      reason: 'Terminal approval channel does not accept --approval-ref.',
                      repair:
                          'Omit --approval-ref when approving at a terminal.',
                    ),
                  ],
                ),
              );
            }
          } else {
            if (requestedRef == null || requestedRef.trim().isEmpty) {
              return GuardedDone(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: 'approval-ref',
                      rule: 'approval.missing_ref',
                      reason:
                          'External approval channel "${found.id}" requires a nonblank --approval-ref.',
                      repair:
                          'Pass --approval-ref <reference> for channel "${found.id}".',
                    ),
                  ],
                ),
              );
            }
          }
          approvalBinding = found;
        } else if (requestedChannel != null || requestedRef != null) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: requestedChannel != null
                      ? 'approval-channel'
                      : 'approval-ref',
                  rule: 'approval.unsupported',
                  reason:
                      'Action "$action" does not declare approval channels.',
                  repair: 'Omit --approval-channel and --approval-ref.',
                ),
              ],
            ),
          );
        }

        final skipTerminalConfirm =
            approvalBinding != null &&
            approvalBinding.provider != workflow.terminalApprovalProvider;

        final checkError = await _checkTransitionSyncPreconditions(
          graph: graph,
          id: id,
          expectedRevision: expectedRevision,
          transition: transition,
          actor: actor,
          cliOptions: args.options,
          terminal: terminal,
          readText: readText,
          skipTerminalConfirm: skipTerminalConfirm,
        );
        if (checkError.error != null) {
          return GuardedDone(
            _errorResult(
              code: checkError.error!.code,
              json: args.json,
              diagnostics: checkError.error!.diagnostics,
            ),
          );
        }

        final extraEventFields = Map<String, Object?>.from(
          checkError.eventFields,
        );
        final sectionEdits = Map<String, String>.from(checkError.sectionEdits);
        final extraResultData = Map<String, Object?>.from(
          checkError.extraResultData,
        );
        final promptSections = <String>[];
        for (final checkName in transition.checks) {
          final registered = registry.lookup(checkName);
          if (registered.augmentPrompt != null) {
            final aug = registered.augmentPrompt!(
              PromptAugmentContext(
                graph: graph,
                id: id,
                transition: transition,
              ),
            );
            if (aug.promptSection != null && aug.promptSection!.isNotEmpty) {
              promptSections.add(aug.promptSection!);
            }
            final mergeError = _mergeExtraResultData(
              target: extraResultData,
              incoming: aug.extraResultData,
              id: id,
              checkName: checkName,
              action: transition.action,
            );
            if (mergeError != null) {
              return GuardedDone(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [mergeError],
                ),
              );
            }
          }
        }

        final needsInteractivePrompt =
            !skipTerminalConfirm &&
            (transition.checks.any(
                  (name) => registry.lookup(name).requiresInteractiveTerminal,
                ) ||
                (approvalBinding != null &&
                    approvalBinding.provider ==
                        workflow.terminalApprovalProvider));
        final replay = graph.replays[id]!;
        final hasAsyncHandlers = _transitionHasAsyncHandlers(
          kindSpec,
          transition,
          currentStatus,
          replay.statusBeforeLatestBlock,
        );
        final hasAsyncPrepare = transition.checks.any((name) {
          final reg = registry.lookup(name);
          return reg.prepareAsync != null || reg.prepareApprovalAsync != null;
        });
        final hasApprovalPrepare = transition.checks.any(
          (name) => registry.lookup(name).prepareApprovalAsync != null,
        );

        Fields? approvalSubject;
        if (approvalBinding != null && !hasApprovalPrepare) {
          try {
            approvalSubject = buildApprovalSubject(
              graph: graph,
              id: id,
              transition: transition,
            );
          } on FormatException catch (error) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [
                  Diagnostic(
                    location: id,
                    rule: 'approval.subject',
                    reason: error.message,
                    repair: 'Ensure the item has a current passing review with locks.',
                  ),
                ],
              ),
            );
          }
        }

        if (hasAsyncHandlers ||
            hasAsyncPrepare ||
            needsInteractivePrompt ||
            approvalBinding != null) {
          String? promptText;
          if (needsInteractivePrompt && !args.dryRun && !hasApprovalPrepare) {
            final promptBuffer = StringBuffer()
              ..writeln('Confirm $action of "${stored.item.title}" ($id)')
              ..writeln('Revision: ${stored.revision}')
              ..writeln('Review: ${replay.latestPassReview}');
            for (final section in promptSections) {
              promptBuffer.write(section);
              if (!section.endsWith('\n')) {
                promptBuffer.writeln();
              }
            }
            promptBuffer.write(
              'Type "$action $id" (or a unique prefix of at least 8 hex digits) to confirm: ',
            );
            promptText = promptBuffer.toString();
          }
          return _buildStagedTransition(
            action: action,
            args: args,
            now: now,
            terminal: terminal,
            readText: readText,
            actor: actor,
            expectedRevision: expectedRevision,
            id: id,
            kindSpec: kindSpec,
            transition: transition,
            currentStatus: currentStatus,
            initialGraph: graph,
            initialEventFields: extraEventFields,
            initialSectionEdits: sectionEdits,
            initialExtraResultData: extraResultData,
            initialPromptSections: promptSections,
            needsInteractivePrompt: needsInteractivePrompt,
            initialPromptText: promptText,
            hasAsyncHandlers: hasAsyncHandlers,
            hasAsyncPrepare: hasAsyncPrepare,
            rawInput: checkError.rawInput,
            approvalBinding: approvalBinding,
            approvalRef: requestedRef,
            initialApprovalSubject: approvalSubject,
            skipTerminalConfirm: skipTerminalConfirm,
          );
        }

        // Fast path: purely synchronous built-in gates, no triggers, no prompt.
        String? selectedTargetStatus;
        if (transition.edges.isNotEmpty) {
          final inputEvidence = _collectCliInputEvidence(
            transition,
            args.options,
          );
          final selection = await selectTransitionEdge(
            graph: graph,
            id: id,
            transition: transition,
            currentStatus: currentStatus,
            actor: actor,
            terminal: terminal,
            inputEvidence: inputEvidence,
            preview: args.dryRun,
          );
          if (selection.error != null) {
            return GuardedDone(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [selection.error!],
              ),
            );
          }
          selectedTargetStatus = selection.targetStatus;
        }

        final timestamp = formatUtcTimestamp(now());
        final effectiveTargetStatus =
            selectedTargetStatus ??
            (transition.restoreBeforeBlock
                ? replay.statusBeforeLatestBlock!
                : transition.to!);
        final prepared = _prepareGeneratedChildren(
          graph: graph,
          id: id,
          kindSpec: kindSpec,
          targetStatus: effectiveTargetStatus,
          actor: actor,
          timestamp: timestamp,
          eventFields: extraEventFields,
          reservedIds: view.childIndex.reservedMissingIds,
        );
        if (prepared.error != null) {
          return GuardedDone(
            _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [prepared.error!],
            ),
          );
        }
        final candidate = _buildTransitionCandidate(
          graph: graph,
          id: id,
          transition: transition,
          actor: actor,
          cliOptions: args.options,
          timestamp: timestamp,
          extraEventFields: extraEventFields,
          evidenceKey: prepared.evidenceKey,
          sectionEdits: sectionEdits,
          overrideTargetStatus: selectedTargetStatus,
        );

        final needAfterGraph =
            !kindSpec.isClosed(currentStatus) &&
            kindSpec.isClosed(candidate.targetStatus) &&
            candidate.item.fields['parent'] != null;

        return GuardedPublish(
          id: id,
          candidate: candidate.item,
          replaceId: id,
          expectedRevision: expectedRevision,
          generatedChildren: prepared.children,
          needAfterGraph: needAfterGraph,
          onCommitted: (committed) {
            final hint = committed.preview || committed.afterGraph == null
                ? null
                : _computeClosedParentHint(
                    afterGraph: committed.afterGraph!,
                    kindSpec: kindSpec,
                    previousStatus: currentStatus,
                    newStatus: candidate.targetStatus,
                    savedItem: committed.stored!.item,
                  );
            return _writeSuccessResult(
              json: args.json,
              id: id,
              status: candidate.targetStatus,
              revision: committed.revision,
              preview: committed.preview,
              note: transition.successNote,
              extraData: extraResultData,
              parentHint: hint?.parent,
              extraWarnings: [...committed.warnings, ...?hint?.warnings],
            );
          },
        );
      },
    );
  }

  GuardedStage _buildStagedTransition({
    required String action,
    required _ParsedArgs args,
    required DateTime Function() now,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
    required ActorPair actor,
    required String expectedRevision,
    required String id,
    required KindSpec kindSpec,
    required TransitionSpec transition,
    required String currentStatus,
    required GraphSnapshot initialGraph,
    required Map<String, Object?> initialEventFields,
    required Map<String, String> initialSectionEdits,
    required Map<String, Object?> initialExtraResultData,
    required List<String> initialPromptSections,
    required bool needsInteractivePrompt,
    required String? initialPromptText,
    required bool hasAsyncHandlers,
    required bool hasAsyncPrepare,
    required String? rawInput,
    required ApprovalChannelSpec? approvalBinding,
    required String? approvalRef,
    required Fields? initialApprovalSubject,
    required bool skipTerminalConfirm,
  }) {
    return GuardedStage(
      location: id,
      commandLabel: action,
      run: () async {
        // Phase 2: evaluate gates, trigger actions, and optional terminal
        // confirmation strictly outside the store lock.
        final stored = initialGraph.byId[id]!;
        final replay = initialGraph.replays[id]!;
        final eventFields = Map<String, Object?>.from(initialEventFields);
        final sectionEdits = Map<String, String>.from(initialSectionEdits);
        final extraResultData = Map<String, Object?>.from(
          initialExtraResultData,
        );
        final promptSections = List<String>.from(initialPromptSections);
        var approvalSubject = initialApprovalSubject;
        Future<Diagnostic?> Function()? approvalRecheck;
        var promptText = initialPromptText;
        final inputEvidence = _collectCliInputEvidence(
          transition,
          args.options,
        );

        if (hasAsyncPrepare) {
          final allowedStructuredFields = <String>{
            for (final fieldName in [
              ...transition.requiredFields,
              ...transition.optionalFields,
            ])
              if (workflow.evidenceFields[fieldName]?.kind ==
                  EvidenceKind.structuredJson)
                fieldName,
          };
          for (final checkName in transition.checks) {
            final registered = registry.lookup(checkName);
            if (registered.prepareAsync == null &&
                registered.prepareApprovalAsync == null) {
              continue;
            }
            final asyncCtx = TransitionAsyncPrepareContext(
              graph: initialGraph,
              id: id,
              transition: transition,
              actor: actor,
              cliOptions: args.options,
              rawInput: rawInput,
              comparison: comparison,
            );
            final Map<String, Object?> prepEventFields;
            final Map<String, String> prepSectionEdits;
            final Map<String, Object?> prepExtraData;
            final List<Diagnostic> prepDiagnostics;
            if (registered.prepareApprovalAsync != null) {
              final prepared = await registered.prepareApprovalAsync!(asyncCtx);
              prepEventFields = prepared.eventFields;
              prepSectionEdits = prepared.sectionEdits;
              prepExtraData = prepared.extraResultData;
              prepDiagnostics = prepared.diagnostics;
              if (prepared.approvalSubject != null) {
                approvalSubject = prepared.approvalSubject;
                approvalRecheck = prepared.recheck;
              }
              if (prepared.promptSection != null &&
                  prepared.promptSection!.isNotEmpty) {
                promptSections.add(prepared.promptSection!);
              }
            } else {
              final prepared = await registered.prepareAsync!(asyncCtx);
              prepEventFields = prepared.eventFields;
              prepSectionEdits = prepared.sectionEdits;
              prepExtraData = prepared.extraResultData;
              prepDiagnostics = prepared.diagnostics;
            }
            if (prepDiagnostics.isNotEmpty) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: prepDiagnostics,
                ),
              );
            }
            for (final entry in prepEventFields.entries) {
              final key = entry.key;
              if (_engineEventBaseKeys.contains(key) ||
                  !allowedStructuredFields.contains(key) ||
                  eventFields.containsKey(key)) {
                return GuardedStageContinuation.done(
                  _errorResult(
                    code: 1,
                    json: args.json,
                    diagnostics: [
                      Diagnostic(
                        location: id,
                        field: key,
                        rule: 'workflow.prepare_event_field',
                        reason:
                            'Check "$checkName" cannot write event field "$key" on "${transition.action}".',
                        repair: 'Allow prepare checks to populate only the transition\'s declared structuredJson evidence field.',
                      ),
                    ],
                  ),
                );
              }
              eventFields[key] = entry.value;
            }
            for (final entry in prepSectionEdits.entries) {
              final sectionName = entry.key;
              if (!transition.writesSections.contains(sectionName) ||
                  kindSpec.lockedSections.contains(sectionName) ||
                  kindSpec.sectionByName(sectionName) == null) {
                return GuardedStageContinuation.done(
                  _errorResult(
                    code: 1,
                    json: args.json,
                    diagnostics: [
                      Diagnostic(
                        location: id,
                        field: sectionName,
                        rule: 'workflow.prepare_section_edit',
                        reason:
                            'Check "$checkName" cannot edit section "$sectionName" on "${transition.action}".',
                        repair: 'Declare unlocked writable sections in transition.writesSections.',
                      ),
                    ],
                  ),
                );
              }
              sectionEdits[sectionName] = entry.value;
            }
            final mergeError = _mergeExtraResultData(
              target: extraResultData,
              incoming: prepExtraData,
              id: id,
              checkName: checkName,
              action: transition.action,
            );
            if (mergeError != null) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [mergeError],
                ),
              );
            }
          }
          if (needsInteractivePrompt && !args.dryRun && promptText == null) {
            final promptBuffer = StringBuffer()
              ..writeln('Confirm $action of "${stored.item.title}" ($id)')
              ..writeln('Revision: ${stored.revision}');
            if (replay.latestPassReview != null) {
              promptBuffer.writeln('Review: ${replay.latestPassReview}');
            }
            for (final section in promptSections) {
              promptBuffer.write(section);
              if (!section.endsWith('\n')) {
                promptBuffer.writeln();
              }
            }
            promptBuffer.write(
              'Type "$action $id" (or a unique prefix of at least 8 hex digits) to confirm: ',
            );
            promptText = promptBuffer.toString();
          }
        }

        String? selectedTargetStatus;
        if (transition.edges.isNotEmpty) {
          final selection = await selectTransitionEdge(
            graph: initialGraph,
            id: id,
            transition: transition,
            currentStatus: currentStatus,
            actor: actor,
            terminal: terminal,
            inputEvidence: eventFields.isEmpty
                ? inputEvidence
                : <String, Object?>{...inputEvidence, ...eventFields},
            preview: args.dryRun,
          );
          if (selection.error != null) {
            return GuardedStageContinuation.done(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [selection.error!],
              ),
            );
          }
          selectedTargetStatus = selection.targetStatus;
        }

        final resolvedTargetStatus =
            selectedTargetStatus ??
            (transition.restoreBeforeBlock
                ? replay.statusBeforeLatestBlock!
                : transition.to!);
        final fromStep = kindSpec.stepsByStatus[currentStatus];
        final toStep = kindSpec.stepsByStatus[resolvedTargetStatus];
        final orderedTriggers = <TriggerSpec>[
          for (final t in fromStep?.triggers ?? const <TriggerSpec>[])
            if (t.on == TriggerPhase.leave) t,
          for (final t in transition.triggers)
            if (t.on == TriggerPhase.transition) t,
          for (final t in toStep?.triggers ?? const <TriggerSpec>[])
            if (t.on == TriggerPhase.enter) t,
        ];
        if (orderedTriggers.isNotEmpty) {
          final triggerResult = await executeTriggerActions(
            workflow: workflow,
            codec: codec,
            registry: registry,
            kindSpec: kindSpec,
            item: stored.item,
            id: id,
            revision: stored.revision,
            command: transition.action,
            actor: actor,
            sourceStepId: fromStep?.id,
            destinationStepId: toStep?.id,
            inputEvidence: inputEvidence,
            preview: args.dryRun,
            triggers: orderedTriggers,
          );
          if (triggerResult.error != null) {
            return GuardedStageContinuation.done(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [triggerResult.error!],
              ),
            );
          }
          for (final entry in triggerResult.sectionEdits.entries) {
            if (sectionEdits.containsKey(entry.key)) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: entry.key,
                      rule: 'workflow.conflicting_output',
                      reason:
                          'Conflicting write to section "${entry.key}" on "${transition.action}".',
                      repair:
                          'Ensure at most one handler edits "${entry.key}".',
                    ),
                  ],
                ),
              );
            }
            sectionEdits[entry.key] = entry.value;
          }
          for (final entry in triggerResult.evidenceFields.entries) {
            if (eventFields.containsKey(entry.key)) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: entry.key,
                      rule: 'workflow.conflicting_output',
                      reason:
                          'Conflicting write to evidence "${entry.key}" on "${transition.action}".',
                      repair:
                          'Ensure at most one handler produces "${entry.key}".',
                    ),
                  ],
                ),
              );
            }
            eventFields[entry.key] = entry.value;
          }
        }

        String? typedRef;
        Fields? approvalReceipt;
        if (!args.dryRun) {
          if (approvalBinding != null &&
              approvalBinding.provider != workflow.terminalApprovalProvider) {
            final handler = registry.handler(approvalBinding.provider);
            if (handler == null || handler.kind != 'approval') {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: 'approval-channel',
                      rule: 'approval.provider_missing',
                      reason:
                          'Approval provider "${approvalBinding.provider}" is not registered.',
                      repair: 'Grant the provider executable with --plugin and retry.',
                    ),
                  ],
                ),
              );
            }
            final Fields rawReply;
            try {
              rawReply = await handler.invoke({
                'channel': approvalBinding.id,
                'reference': approvalRef!,
                // A copy, so a handler cannot edit the subject checked below.
                'subject': <String, Object?>{...approvalSubject!},
              }, const {});
            } on PluginCallException catch (error) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: 'approval-channel',
                      rule: 'approval.provider_error',
                      reason:
                          'Approval provider "${approvalBinding.provider}" failed: ${error.message}',
                      repair: 'Check the approval provider and decision reference, then retry.',
                    ),
                  ],
                ),
              );
            } catch (error) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: 'approval-channel',
                      rule: 'approval.provider_error',
                      reason:
                          'Approval provider "${approvalBinding.provider}" failed: $error',
                      repair: 'Check the approval provider and decision reference, then retry.',
                    ),
                  ],
                ),
              );
            }
            final String decisionId;
            try {
              decisionId = validateApprovalProviderReply(
                reply: rawReply,
                expectedSubject: approvalSubject,
                expectedChannel: approvalBinding.id,
                expectedRef: approvalRef,
                expectedOwner: initialGraph.effectiveOwnerOf(id),
              );
            } on FormatException catch (error) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      field: 'approval-channel',
                      rule: 'approval.rejected',
                      reason: error.message,
                      repair: 'Ensure an affirmative owner decision exists for this exact subject.',
                    ),
                  ],
                ),
              );
            }
            approvalReceipt = <String, Object?>{
              'provider': approvalBinding.provider,
              'subject': approvalSubject,
              'reference': approvalRef,
              'decisionId': decisionId,
            };
          } else if (needsInteractivePrompt) {
            final answer = await terminal.confirm(promptText!);
            if (answer == null) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      rule: 'commands.confirm_eof',
                      reason:
                          'Confirmation aborted by EOF; no changes recorded.',
                      repair:
                          'Re-run $action interactively and type "$action $id".',
                    ),
                  ],
                ),
              );
            }
            final expectedPrefix = '$action ';
            final trimmedAnswer = answer.replaceAll('\r', '');
            if (!trimmedAnswer.startsWith(expectedPrefix)) {
              return GuardedStageContinuation.done(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [
                    Diagnostic(
                      location: id,
                      rule: 'commands.confirm_text',
                      reason:
                          'Confirmation "$trimmedAnswer" did not match "$action <id>".',
                      repair: 'Type "$action $id" to confirm.',
                    ),
                  ],
                ),
              );
            }
            typedRef = trimmedAnswer.substring(expectedPrefix.length);
            if (approvalBinding != null &&
                approvalBinding.provider == workflow.terminalApprovalProvider) {
              approvalReceipt = <String, Object?>{
                'provider': workflow.terminalApprovalProvider,
                'subject': approvalSubject!,
              };
            }
          }

          // The preparer may recheck its own subject now that the wait for the
          // approval is over.
          final recheckError = await approvalRecheck?.call();
          if (recheckError != null) {
            return GuardedStageContinuation.done(
              _errorResult(
                code: 1,
                json: args.json,
                diagnostics: [recheckError],
              ),
            );
          }
        }

        return GuardedStageContinuation.proceed(
          onPreview: (initialView) {
            Fields? previewReceipt;
            if (approvalBinding != null && approvalSubject != null) {
              previewReceipt =
                  approvalBinding.provider == workflow.terminalApprovalProvider
                  ? <String, Object?>{
                      'provider': approvalBinding.provider,
                      'subject': approvalSubject,
                    }
                  : <String, Object?>{
                      'provider': approvalBinding.provider,
                      'subject': approvalSubject,
                      'reference': approvalRef ?? 'preview',
                      'decisionId': 'preview',
                    };
            }
            final previewTimestamp = formatUtcTimestamp(now());
            final previewTargetStatus =
                selectedTargetStatus ??
                (transition.restoreBeforeBlock
                    ? replay.statusBeforeLatestBlock!
                    : transition.to!);
            final previewEventFields = Map<String, Object?>.from(eventFields);
            final prepared = _prepareGeneratedChildren(
              graph: initialView.graph,
              id: id,
              kindSpec: kindSpec,
              targetStatus: previewTargetStatus,
              actor: actor,
              timestamp: previewTimestamp,
              eventFields: previewEventFields,
              reservedIds: initialView.childIndex.reservedMissingIds,
            );
            if (prepared.error != null) {
              return GuardedDone(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [prepared.error!],
                ),
              );
            }
            final candidate = _buildTransitionCandidate(
              graph: initialView.graph,
              id: id,
              transition: transition,
              actor: actor,
              cliOptions: args.options,
              timestamp: previewTimestamp,
              extraEventFields: previewEventFields,
              evidenceKey: prepared.evidenceKey,
              sectionEdits: sectionEdits,
              overrideTargetStatus: selectedTargetStatus,
              overrideChannel: previewReceipt != null
                  ? approvalBinding!.id
                  : null,
              approvalReceipt: previewReceipt,
            );
            return GuardedPublish(
              id: id,
              candidate: candidate.item,
              replaceId: id,
              expectedRevision: expectedRevision,
              generatedChildren: prepared.children,
              onCommitted: (committed) => _writeSuccessResult(
                json: args.json,
                id: id,
                status: candidate.targetStatus,
                revision: committed.revision,
                preview: true,
                note: transition.successNote,
                extraData: extraResultData,
                extraPlain: needsInteractivePrompt
                    ? promptSections.join('\n')
                    : null,
                extraWarnings: committed.warnings,
              ),
            );
          },
          onFreshGraph: (freshView) async {
            final graph = freshView.graph;
            if (typedRef != null) {
              final typedResolved = resolveGlobalId(
                graph,
                typedRef,
                field: 'confirm',
              );
              if (!typedResolved.isOk) {
                return GuardedDone(
                  _errorResult(
                    code: 1,
                    json: args.json,
                    diagnostics: [typedResolved.failure!.diagnostic],
                  ),
                );
              }
              if (typedResolved.id != id) {
                return GuardedDone(
                  _errorResult(
                    code: 1,
                    json: args.json,
                    diagnostics: [
                      Diagnostic(
                        location: id,
                        rule: 'commands.confirm_mismatch',
                        reason:
                            'Typed confirmation "$typedRef" resolved to "${typedResolved.id}", not "$id".',
                        repair:
                            'Type "$action $id" to confirm the intended item.',
                      ),
                    ],
                  ),
                );
              }
            }

            var finalEventFields = eventFields;
            var finalSectionEdits = sectionEdits;
            var finalExtraResultData = extraResultData;
            final freshKindSpec = graph.kindOf(id);
            final freshTransition =
                freshKindSpec.transitionFor(action, graph.statusOf(id)) ??
                freshKindSpec.transitions[action]!;
            if (!hasAsyncHandlers && !hasAsyncPrepare) {
              final recheckError = await _checkTransitionSyncPreconditions(
                graph: graph,
                id: id,
                expectedRevision: expectedRevision,
                transition: freshTransition,
                actor: actor,
                cliOptions: args.options,
                terminal: terminal,
                readText: readText,
                skipTerminalConfirm: skipTerminalConfirm,
              );
              if (recheckError.error != null) {
                return GuardedDone(
                  _errorResult(
                    code: recheckError.error!.code,
                    json: args.json,
                    diagnostics: recheckError.error!.diagnostics,
                  ),
                );
              }
              finalEventFields = Map<String, Object?>.from(
                recheckError.eventFields,
              );
              finalSectionEdits = Map<String, String>.from(
                recheckError.sectionEdits,
              );
              finalExtraResultData = Map<String, Object?>.from(
                recheckError.extraResultData,
              );
              for (final checkName in freshTransition.checks) {
                final registered = registry.lookup(checkName);
                if (registered.augmentPrompt != null) {
                  final aug = registered.augmentPrompt!(
                    PromptAugmentContext(
                      graph: graph,
                      id: id,
                      transition: freshTransition,
                    ),
                  );
                  final mergeError = _mergeExtraResultData(
                    target: finalExtraResultData,
                    incoming: aug.extraResultData,
                    id: id,
                    checkName: checkName,
                    action: freshTransition.action,
                  );
                  if (mergeError != null) {
                    return GuardedDone(
                      _errorResult(
                        code: 1,
                        json: args.json,
                        diagnostics: [mergeError],
                      ),
                    );
                  }
                }
              }
            }

            if (approvalReceipt != null) {
              finalExtraResultData = {
                ...finalExtraResultData,
                'approval': approvalReceipt,
              };
            }

            final timestamp = formatUtcTimestamp(now());
            final effectiveTargetStatus =
                selectedTargetStatus ??
                (freshTransition.restoreBeforeBlock
                    ? graph.replays[id]!.statusBeforeLatestBlock!
                    : freshTransition.to!);
            final mutableEventFields = Map<String, Object?>.from(
              finalEventFields,
            );
            final prepared = _prepareGeneratedChildren(
              graph: graph,
              id: id,
              kindSpec: freshKindSpec,
              targetStatus: effectiveTargetStatus,
              actor: actor,
              timestamp: timestamp,
              eventFields: mutableEventFields,
              reservedIds: freshView.childIndex.reservedMissingIds,
            );
            if (prepared.error != null) {
              return GuardedDone(
                _errorResult(
                  code: 1,
                  json: args.json,
                  diagnostics: [prepared.error!],
                ),
              );
            }

            final candidate = _buildTransitionCandidate(
              graph: graph,
              id: id,
              transition: freshTransition,
              actor: actor,
              cliOptions: args.options,
              timestamp: timestamp,
              extraEventFields: mutableEventFields,
              evidenceKey: prepared.evidenceKey,
              sectionEdits: finalSectionEdits,
              overrideTargetStatus: selectedTargetStatus,
              overrideChannel: approvalBinding?.id,
              approvalReceipt: approvalReceipt,
            );

            final previousStatus = graph.statusOf(id);
            final needAfterGraph =
                !freshKindSpec.isClosed(previousStatus) &&
                freshKindSpec.isClosed(candidate.targetStatus) &&
                candidate.item.fields['parent'] != null;

            return GuardedPublish(
              id: id,
              candidate: candidate.item,
              replaceId: id,
              expectedRevision: expectedRevision,
              generatedChildren: prepared.children,
              needAfterGraph: needAfterGraph,
              onCommitted: (committed) {
                final hint = committed.afterGraph == null
                    ? null
                    : _computeClosedParentHint(
                        afterGraph: committed.afterGraph!,
                        kindSpec: freshKindSpec,
                        previousStatus: previousStatus,
                        newStatus: candidate.targetStatus,
                        savedItem: committed.stored!.item,
                      );
                return _writeSuccessResult(
                  json: args.json,
                  id: id,
                  status: candidate.targetStatus,
                  revision: committed.revision,
                  preview: false,
                  note: freshTransition.successNote,
                  extraData: finalExtraResultData,
                  parentHint: hint?.parent,
                  extraWarnings: [...committed.warnings, ...?hint?.warnings],
                );
              },
            );
          },
        );
      },
    );
  }

  Map<String, Object?> _collectCliInputEvidence(
    TransitionSpec transition,
    Map<String, String> cliOptions,
  ) {
    final inputEvidence = <String, Object?>{};
    for (final fieldName in transition.requiredFields) {
      final spec = workflow.evidenceFields[fieldName];
      if (spec != null &&
          spec.cliOption != null &&
          cliOptions.containsKey(spec.cliOption!)) {
        inputEvidence[fieldName] = cliOptions[spec.cliOption!]!;
      }
    }
    return inputEvidence;
  }

  bool _transitionHasAsyncHandlers(
    KindSpec kindSpec,
    TransitionSpec transition,
    String currentStatus,
    String? statusBeforeLatestBlock,
  ) {
    final matchingEdges = transition.edgesFromStatus(currentStatus);
    for (final edge in matchingEdges) {
      for (final gateId in edge.gates) {
        final gate = workflow.gates[gateId];
        if (gate == null) continue;
        for (final check in gate.checks) {
          if (registry[check.name] == null) {
            return true;
          }
        }
      }
    }
    final fromStep = kindSpec.stepsByStatus[currentStatus];
    if (fromStep != null &&
        fromStep.triggers.any((t) => t.on == TriggerPhase.leave)) {
      return true;
    }
    if (transition.triggers.any((t) => t.on == TriggerPhase.transition)) {
      return true;
    }
    final destStatuses = <String>{
      if (matchingEdges.isNotEmpty)
        for (final edge in matchingEdges)
          if (edge.restoreBeforeBlock)
            ?statusBeforeLatestBlock
          else
            ?edge.toStatus
      else if (transition.restoreBeforeBlock)
        ?statusBeforeLatestBlock
      else
        ?transition.to,
    };
    for (final dest in destStatuses) {
      final step = kindSpec.stepsByStatus[dest];
      if (step != null &&
          step.triggers.any((t) => t.on == TriggerPhase.enter)) {
        return true;
      }
    }
    return false;
  }

  Future<
    ({
      ({int code, List<Diagnostic> diagnostics})? error,
      Map<String, Object?> eventFields,
      Map<String, String> sectionEdits,
      Map<String, Object?> extraResultData,
      String? rawInput,
    })
  >
  _checkTransitionSyncPreconditions({
    required GraphSnapshot graph,
    required String id,
    required String expectedRevision,
    required TransitionSpec transition,
    required ActorPair actor,
    required Map<String, String> cliOptions,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
    bool skipTerminalConfirm = false,
  }) async {
    ({
      ({int code, List<Diagnostic> diagnostics})? error,
      Map<String, Object?> eventFields,
      Map<String, String> sectionEdits,
      Map<String, Object?> extraResultData,
      String? rawInput,
    })
    fail(int code, List<Diagnostic> diagnostics) => (
      error: (code: code, diagnostics: diagnostics),
      eventFields: const {},
      sectionEdits: const {},
      extraResultData: const {},
      rawInput: null,
    );

    final stored = graph.byId[id]!;
    if (stored.revision != expectedRevision) {
      return fail(1, [
        Diagnostic(
          location: id,
          field: 'revision',
          rule: 'store.stale_revision',
          reason:
              'Expected revision "$expectedRevision" does not match current revision "${stored.revision}".',
          repair: 'Re-read the item and retry with its current revision.',
        ),
      ]);
    }

    final kindSpec = graph.kindOf(id);
    final status = graph.statusOf(id);
    final replay = graph.replays[id]!;

    if (!transition.from.contains(status)) {
      return fail(1, [
        Diagnostic(
          location: id,
          field: 'status',
          rule: 'states.transition',
          reason:
              'Action "${transition.action}" is not allowed on "${kindSpec.name}" "$id" in status "$status".',
          repair:
              'Transition "${transition.action}" requires status in: ${transition.from.join(', ')}.',
        ),
      ]);
    }

    if (transition.restoreBeforeBlock &&
        replay.statusBeforeLatestBlock == null) {
      return fail(1, [
        Diagnostic(
          location: id,
          field: 'history',
          rule: 'states.resume',
          reason: 'No prior block event found to restore status for "$id".',
          repair: 'Inspect history for "$id".',
        ),
      ]);
    }

    final nobody = graph.refusalForEveryone(id, transition);
    final actorError = checkActorRole(
      role: transition.actor,
      actor: actor,
      createAuthor: replay.createAuthor,
      planOwner: graph.effectiveOwnerOf(id),
      effectiveAssignee: graph.effectiveAssigneeOf(id),
    );
    if (actorError != null) {
      return fail(1, [
        Diagnostic(
          location: id,
          field: 'person',
          rule: 'states.actor',
          reason: 'Unauthorized "${transition.action}": $actorError',
          repair:
              nobody?.repair ??
              'Run "${transition.action}" as an authorized actor.',
        ),
      ]);
    }

    final approver = skipTerminalConfirm
        ? null
        : graph.terminalApproverFor(id, transition);
    if (approver != null && actor.person != approver) {
      final channel = graph.hintedChannelFor(id, transition);
      return fail(1, [
        Diagnostic(
          location: id,
          field: 'person',
          rule: 'approval.rejected',
          reason:
              'Only the root owner "$approver" may approve "${transition.action}" at a terminal, not "${actor.person}".',
          repair:
              nobody?.repair ??
              (channel == null
                  ? 'Ask "$approver" to run "${transition.action}".'
                  : 'Use the external approval channel "$channel".'),
        ),
      ]);
    }
    if (nobody != null) return fail(1, [nobody]);

    String? structuredInputOption;
    for (final fieldName in transition.requiredFields) {
      final spec = workflow.evidenceFields[fieldName];
      if (spec != null && spec.cliOption != null) {
        final supplied = cliOptions[spec.cliOption!];
        if (supplied == null || supplied.trim().isEmpty) {
          return fail(2, [
            Diagnostic(
              location: id,
              field: spec.cliOption,
              rule: 'cli.usage',
              reason:
                  '"${transition.action}" requires a nonblank --${spec.cliOption}.',
              repair: 'Supply --${spec.cliOption} "<value>".',
            ),
          ]);
        }
        if (spec.kind == EvidenceKind.structuredJson) {
          structuredInputOption = spec.cliOption!;
        }
      }
    }

    String? rawInput;
    if (structuredInputOption != null) {
      final readRes = await _readUtf8Text(
        cliOptions[structuredInputOption]!,
        readText,
        location: transition.action,
      );
      if (readRes.error != null) {
        return fail(1, [readRes.error!]);
      }
      rawInput = readRes.text!;
    }

    final allowedStructuredFields = <String>{
      for (final fieldName in [
        ...transition.requiredFields,
        ...transition.optionalFields,
      ])
        if (workflow.evidenceFields[fieldName]?.kind ==
            EvidenceKind.structuredJson)
          fieldName,
    };

    final eventFields = <String, Object?>{};
    final sectionEdits = <String, String>{};
    final extraResultData = <String, Object?>{};

    for (final checkName in transition.checks) {
      final registered = registry.lookup(checkName);
      if (skipTerminalConfirm && registered.requiresInteractiveTerminal) {
        continue;
      }
      if (registered.snapshot != null) {
        Diagnostic? diag;
        try {
          diag = registered.snapshot!(
            SnapshotCheckContext(
              graph: graph,
              id: id,
              action: transition.action,
              actor: actor,
              terminal: terminal,
            ),
          );
        } on ModuleCheckFailure catch (failure) {
          diag = failure.diagnostic;
        }
        if (diag != null) {
          return fail(1, [diag]);
        }
      }
      if (registered.prepare != null) {
        final prepared = registered.prepare!(
          TransitionPrepareContext(
            graph: graph,
            id: id,
            transition: transition,
            actor: actor,
            cliOptions: cliOptions,
            rawInput: rawInput,
          ),
        );
        if (prepared.diagnostics.isNotEmpty) {
          return fail(1, prepared.diagnostics);
        }
        for (final entry in prepared.eventFields.entries) {
          final key = entry.key;
          if (_engineEventBaseKeys.contains(key) ||
              !allowedStructuredFields.contains(key) ||
              eventFields.containsKey(key)) {
            return fail(1, [
              Diagnostic(
                location: id,
                field: key,
                rule: 'workflow.prepare_event_field',
                reason:
                    'Check "$checkName" cannot write event field "$key" on "${transition.action}".',
                repair: 'Allow prepare checks to populate only the transition\'s declared structuredJson evidence field.',
              ),
            ]);
          }
          eventFields[key] = entry.value;
        }
        for (final entry in prepared.sectionEdits.entries) {
          final sectionName = entry.key;
          if (!transition.writesSections.contains(sectionName) ||
              kindSpec.lockedSections.contains(sectionName) ||
              kindSpec.sectionByName(sectionName) == null) {
            return fail(1, [
              Diagnostic(
                location: id,
                field: sectionName,
                rule: 'workflow.prepare_section_edit',
                reason:
                    'Check "$checkName" cannot edit section "$sectionName" on "${transition.action}".',
                repair: 'Declare unlocked writable sections in transition.writesSections.',
              ),
            ]);
          }
          sectionEdits[sectionName] = entry.value;
        }
        final mergeError = _mergeExtraResultData(
          target: extraResultData,
          incoming: prepared.extraResultData,
          id: id,
          checkName: checkName,
          action: transition.action,
        );
        if (mergeError != null) {
          return fail(1, [mergeError]);
        }
      }
    }

    return (
      error: null,
      eventFields: eventFields,
      sectionEdits: sectionEdits,
      extraResultData: extraResultData,
      rawInput: rawInput,
    );
  }

  ({Item item, String targetStatus}) _buildTransitionCandidate({
    required GraphSnapshot graph,
    required String id,
    required TransitionSpec transition,
    required ActorPair actor,
    required Map<String, String> cliOptions,
    required String timestamp,
    Map<String, Object?> extraEventFields = const {},
    String? evidenceKey,
    Map<String, String> sectionEdits = const {},
    String? overrideTargetStatus,
    String? overrideChannel,
    Fields? approvalReceipt,
  }) {
    final stored = graph.byId[id]!;
    final replay = graph.replays[id]!;
    final targetStatus =
        overrideTargetStatus ??
        (transition.restoreBeforeBlock
            ? replay.statusBeforeLatestBlock!
            : transition.to!);

    final newFields = _cloneFields(stored.item.fields);
    newFields['status'] = targetStatus;

    final event = <String, Object?>{
      'action': transition.action,
      'to': targetStatus,
      'person': actor.person,
      'agent': actor.agent,
      'channel': overrideChannel ?? workflow.cliChannel,
      'at': timestamp,
      if (approvalReceipt != null) 'approval': approvalReceipt,
    };

    for (final fieldName in transition.requiredFields) {
      final spec = workflow.evidenceFields[fieldName];
      if (spec == null) continue;
      switch (spec.kind) {
        case EvidenceKind.nonblankText:
          if (spec.cliOption != null) {
            event[fieldName] = cliOptions[spec.cliOption!]!;
          } else if (extraEventFields.containsKey(fieldName)) {
            event[fieldName] = extraEventFields[fieldName];
          }
        case EvidenceKind.constantString:
          event[fieldName] = spec.constantValue!;
        case EvidenceKind.passPosition:
          event[fieldName] = replay.latestPassPosition!;
        case EvidenceKind.locksMap:
          // Populated below when LockEffect.computeAndSet runs.
          break;
        case EvidenceKind.orderedSectionList:
        case EvidenceKind.editSectionTarget:
          break;
        case EvidenceKind.structuredJson:
          if (extraEventFields.containsKey(fieldName)) {
            event[fieldName] = extraEventFields[fieldName];
          }
      }
    }
    for (final fieldName in transition.optionalFields) {
      if (extraEventFields.containsKey(fieldName)) {
        event[fieldName] = extraEventFields[fieldName];
      }
    }
    if (evidenceKey != null && extraEventFields.containsKey(evidenceKey)) {
      event[evidenceKey] = extraEventFields[evidenceKey];
    }

    switch (transition.lockEffect) {
      case LockEffect.computeAndSet:
        final computedLocks = codec.computeLocks(stored.item);
        for (final fieldName in transition.requiredFields) {
          if (workflow.evidenceFields[fieldName]?.kind ==
              EvidenceKind.locksMap) {
            event[fieldName] = computedLocks;
          }
        }
        newFields['locks'] = Map<String, String>.from(computedLocks);
      case LockEffect.clear:
        newFields.remove('locks');
      case LockEffect.retain:
      case LockEffect.none:
        break;
    }

    final events = (newFields['history'] as List).cast<Fields>();
    events.add(event);

    final newSections = Map<String, String>.from(stored.item.sections);
    final activeLocks = stored.item.fields['locks'] is Map
        ? stored.item.fields['locks'] as Map
        : null;
    for (final entry in sectionEdits.entries) {
      if (transition.writesSections.contains(entry.key) &&
          !(activeLocks != null && activeLocks.containsKey(entry.key)) &&
          newSections.containsKey(entry.key)) {
        newSections[entry.key] = entry.value;
      }
    }
    final Item candidate = (
      fields: newFields,
      title: stored.item.title,
      sections: newSections,
    );
    return (item: candidate, targetStatus: targetStatus);
  }

  /// Prepares the children that the move of [id] to [targetStatus] creates, and
  /// puts the evidence for them in [eventFields] under the returned key.
  ///
  /// A generating format returns its key on every move, so that a value another
  /// check or trigger supplies reaches the event and replay judges it.
  ({List<Item> children, String? evidenceKey, Diagnostic? error})
  _prepareGeneratedChildren({
    required GraphSnapshot graph,
    required String id,
    required KindSpec kindSpec,
    required String targetStatus,
    required ActorPair actor,
    required String timestamp,
    required Map<String, Object?> eventFields,
    Set<String> reservedIds = const {},
  }) {
    final stored = graph.byId[id]!;
    final ({ChildProduction production, ChildReceipt? receipt})? bound;
    try {
      bound = readChildReceipt(registry, workflow, kindSpec, stored.item);
    } on ChildReceiptFailure catch (failure) {
      return (children: const [], evidenceKey: null, error: failure.diagnostic);
    }
    final production = bound?.production;
    if (production == null ||
        !production.requiresEvidence(graph.statusOf(id), targetStatus) ||
        bound?.receipt != null) {
      return (
        children: const [],
        evidenceKey: production?.evidenceKey,
        error: null,
      );
    }

    if (eventFields.containsKey(production.evidenceKey)) {
      return (
        children: const [],
        evidenceKey: production.evidenceKey,
        error: Diagnostic(
          location: id,
          field: production.evidenceKey,
          rule: 'workflow.conflicting_output',
          reason:
              'A check or trigger supplied "${production.evidenceKey}", but Dandori writes that evidence itself when "$id" moves to "$targetStatus".',
          repair:
              'Remove "${production.evidenceKey}" from the output of the check or trigger.',
        ),
      );
    }

    final derived = buildGeneratedChildren(
      workflow: workflow,
      codec: codec,
      sourceKind: kindSpec,
      production: production,
      source: stored.item,
      sourceId: id,
      actor: actor,
      sourceAuthor: graph.replays[id]?.createAuthor,
      timestamp: timestamp,
      childIds: (target, count) {
        final taken = {...graph.byId.keys, ...reservedIds};
        final ids = <String>[];
        for (var i = 0; i < count; i++) {
          ids.add(_generateUniqueId(target.prefix, taken));
          taken.add(ids.last);
        }
        return ids;
      },
    );
    if (derived.error == null) {
      eventFields[production.evidenceKey] = derived.receipt;
    }
    return (
      children: derived.children,
      evidenceKey: production.evidenceKey,
      error: derived.error,
    );
  }

  Future<({String? text, Diagnostic? error})> _readUtf8Text(
    String path,
    Future<List<int>> Function(String path) readText, {
    required String location,
  }) async {
    final List<int> bytes;
    try {
      bytes = await readText(path);
    } catch (error) {
      return (
        text: null,
        error: Diagnostic(
          location: location,
          field: 'text-file',
          rule: 'commands.read_text',
          reason: 'Could not read text input "$path": $error',
          repair: 'Provide a readable UTF-8 text file path or "-" for stdin.',
        ),
      );
    }
    final String raw;
    try {
      raw = utf8.decode(bytes, allowMalformed: false);
    } on FormatException catch (error) {
      return (
        text: null,
        error: Diagnostic(
          location: location,
          field: 'text-file',
          rule: 'commands.utf8',
          reason: 'Invalid UTF-8 in text input "$path": ${error.message}',
          repair: 'Encode the text input as valid UTF-8 without a BOM.',
        ),
      );
    }
    if (raw.startsWith('\uFEFF')) {
      return (
        text: null,
        error: Diagnostic(
          location: location,
          field: 'text-file',
          rule: 'markdown.bom',
          reason: 'UTF-8 BOM is not allowed in text input.',
          repair: 'Remove the leading UTF-8 BOM.',
        ),
      );
    }
    if (raw.contains('\x00')) {
      return (
        text: null,
        error: Diagnostic(
          location: location,
          field: 'text-file',
          rule: 'markdown.nul',
          reason: 'NUL byte is not allowed in text input.',
          repair: 'Remove NUL bytes from text input.',
        ),
      );
    }
    final normalized = raw.replaceAll('\r\n', '\n');
    if (normalized.contains('\r')) {
      return (
        text: null,
        error: Diagnostic(
          location: location,
          field: 'text-file',
          rule: 'markdown.cr',
          reason: 'Bare carriage return is not allowed in text input.',
          repair: 'Use LF or CRLF line endings.',
        ),
      );
    }
    return (text: normalized, error: null);
  }

  Future<Result> _runReadStep(
    String command,
    String stepName,
    _ParsedArgs args,
    Store store,
  ) async {
    final allowedOptions =
        (workflow.readCommandOptions[command] ?? const <String>[]).toSet();
    if (args.positionals.length != 1 ||
        args.options.keys.any((k) => !allowedOptions.contains(k)) ||
        args.multiOptions.isNotEmpty ||
        args.flags.any((f) => f != 'json')) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: command,
            rule: 'cli.usage',
            reason: '$command requires exactly one ID argument.',
            repair: 'Run "dandori $command <ID>" optionally with "--json".',
          ),
        ],
      );
    }

    final graph = await store.locked((snapshot) async {
      return _analyzeSnapshot(snapshot);
    });
    final missingStore = _missingStoreDiagnostics(graph);
    if (missingStore.isNotEmpty) {
      return _errorResult(code: 1, json: args.json, diagnostics: missingStore);
    }

    final target = args.positionals.single;
    final resolved = resolveGlobalId(graph, target, field: 'id');
    if (!resolved.isOk) {
      final directErrors = _diagnosticsForUnresolvedTarget(
        graph,
        target,
        resolved.failure!,
      );
      if (directErrors.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: directErrors,
        );
      }
      return _errorResult(
        code: resolved.failure!.code,
        json: args.json,
        diagnostics: [resolved.failure!.diagnostic],
      );
    }

    final id = resolved.id!;
    final affecting = graph.diagnosticsAffecting(id);
    if (affecting.isNotEmpty) {
      return _errorResult(code: 1, json: args.json, diagnostics: affecting);
    }

    final step = registry.lookupReadStep(stepName);
    final result = await step.run(
      ReadStepContext(
        graph: graph,
        id: id,
        command: command,
        stepName: stepName,
        options: args.options,
        comparison: comparison,
      ),
    );
    if (result.diagnostics.isNotEmpty) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: result.diagnostics,
      );
    }
    if (args.json) {
      return _okJson(result.data!);
    }
    final plain =
        result.plain ??
        '${const JsonEncoder.withIndent('  ').convert(result.data)}\n';
    return (code: 0, out: plain, err: '');
  }

  ({ParsedBody? body, Diagnostic? error}) _tryParseBody(
    String kind,
    String text, {
    int? format,
  }) {
    try {
      return (body: codec.parseBody(kind, text, format: format), error: null);
    } on FormatException catch (error) {
      final kindSpec = workflow.resolveKind(
        kind,
        format ?? workflow.creationFormatFor(kind),
      );
      return (
        body: null,
        error: Diagnostic(
          location: workflow.createAction,
          field:
              extractSectionErrorField(error.message, kindSpec) ?? 'text-file',
          rule: 'markdown.body',
          reason: error.message,
          repair:
              'Provide a valid Markdown body matching all fixed headings for "$kind".',
        ),
      );
    }
  }

  String _defaultNextId(String prefix) {
    final random = Random.secure();
    final buffer = StringBuffer('$prefix-');
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  String _generateUniqueId(String prefix, Set<String> existingIds) {
    final generator = nextId ?? _defaultNextId;
    while (true) {
      final candidate = generator(prefix);
      if (!existingIds.contains(candidate)) {
        return candidate;
      }
    }
  }

  Fields _cloneFields(Fields original) {
    final copy = <String, Object?>{};
    for (final entry in original.entries) {
      final value = entry.value;
      if (value is List) {
        copy[entry.key] = [
          for (final element in value)
            if (element is Map<String, Object?>)
              _cloneFields(element)
            else if (element is List)
              List<Object?>.from(element)
            else
              element,
        ];
      } else if (value is Map<String, Object?>) {
        copy[entry.key] = _cloneFields(value);
      } else {
        copy[entry.key] = value;
      }
    }
    return copy;
  }

  List<Diagnostic> _missingStoreDiagnostics(GraphSnapshot graph) => [
    for (final d in graph.diagnostics)
      if (d.rule == 'store.not_found') d,
  ];

  GraphSnapshot _analyzeSnapshot(
    Snapshot snapshot, {
    bool requireStoreExists = true,
  }) {
    final extra = <Diagnostic>[];
    if (snapshot is DiagnosticSnapshot) {
      if (requireStoreExists && !snapshot.storeExists) {
        extra.add(
          Diagnostic(
            location: snapshot.storeRoot,
            rule: 'store.not_found',
            reason: 'No ".dandori" store exists under "${snapshot.storeRoot}".',
            repair:
                'Check the --root path or run "${workflow.createAction}" with --root to initialize a new store.',
          ),
        );
      }
      extra.addAll(snapshot.storeDiagnostics);
    }
    return analyzeGraph(
      snapshot.list(),
      codec,
      registry: registry,
      extraDiagnostics: extra,
    );
  }

  Diagnostic? _mergeExtraResultData({
    required Map<String, Object?> target,
    required Map<String, Object?> incoming,
    required String id,
    required String checkName,
    required String action,
  }) {
    for (final entry in incoming.entries) {
      final key = entry.key;
      if (_engineResultBaseKeys.contains(key) || target.containsKey(key)) {
        return Diagnostic(
          location: id,
          field: key,
          rule: 'workflow.result_field',
          reason:
              'Check "$checkName" cannot write reserved or duplicate result field "$key" on "$action".',
          repair: 'Use a distinct result key outside the engine result fields (id, status, revision, preview, note).',
        );
      }
      target[key] = entry.value;
    }
    return null;
  }

  /// The hint for a parent whose last child just closed, and its warnings.
  ({ParentGuidance? parent, List<Fields> warnings}) _computeClosedParentHint({
    required GraphSnapshot afterGraph,
    required KindSpec kindSpec,
    required String previousStatus,
    required String newStatus,
    required Item savedItem,
  }) {
    const none = (parent: null, warnings: <Fields>[]);
    if (kindSpec.isClosed(previousStatus) || !kindSpec.isClosed(newStatus)) {
      return none;
    }
    final parentId = savedItem.fields['parent'] as String?;
    if (parentId == null) return none;
    if (!afterGraph.byId.containsKey(parentId)) return none;
    // The commit already warns about a parent it could not read.
    final unread = unreadableReceipts(afterGraph.diagnostics);
    if (unread.any((d) => d.location == parentId)) return none;
    try {
      final parent = buildWaitingParentGuidanceDetails(afterGraph, parentId);
      return (parent: parent, warnings: [?parent?.warning?.toJson()]);
    } on ChildReceiptFailure catch (failure) {
      // The write has already committed here too.
      return (parent: null, warnings: [failure.diagnostic.toJson()]);
    } on ModuleProjectionException catch (error) {
      // The write has already committed; do not fail a committed write due to
      // an optional post-commit parent hint projection error.
      if (!isUndeclaredRead(error.diagnostic)) return none;
      return (parent: null, warnings: [error.diagnostic.toJson()]);
    }
  }

  Result _writeSuccessResult({
    required bool json,
    required String id,
    required String status,
    required String revision,
    required bool preview,
    String? note,
    Map<String, Object?> extraData = const {},
    String? extraPlain,
    ParentGuidance? parentHint,
    List<Fields> extraWarnings = const [],
  }) {
    if (json) {
      return _okJson({
        'id': id,
        'status': status,
        'revision': revision,
        if (preview) 'preview': true,
        if (note != null) 'note': note,
        if (parentHint != null) 'parent': parentHint.data,
        for (final entry in extraData.entries)
          if (!_engineResultBaseKeys.contains(entry.key))
            entry.key: entry.value,
      }, extraWarnings: extraWarnings);
    }
    final buffer = StringBuffer();
    if (preview) {
      buffer.writeln('Preview (no changes written)');
    }
    buffer.writeln('ID: $id');
    buffer.writeln('Status: $status');
    buffer.writeln('Revision: $revision');
    if (extraPlain != null && extraPlain.isNotEmpty) {
      buffer.write(extraPlain);
      if (!extraPlain.endsWith('\n')) {
        buffer.writeln();
      }
    }
    final alwaysRun = extraData['alwaysRun'];
    if (alwaysRun is List && alwaysRun.isNotEmpty) {
      buffer.writeln('Always-run (pre-existing): ${alwaysRun.join(', ')}');
    }
    final notice = extraData['notice'];
    if (notice is String && notice.isNotEmpty) {
      buffer.writeln(notice);
    }
    if (note != null) {
      buffer.writeln(note);
    }
    if (parentHint != null) {
      buffer.writeln();
      buffer.writeln('Parent awaiting completion:');
      buffer.write(renderParentGuidancePlain(parentHint, registry: registry));
    }
    return (
      code: 0,
      out: buffer.toString(),
      err: _plainWarnings(extraWarnings: extraWarnings),
    );
  }

  String _plainWarnings({List<Fields> extraWarnings = const []}) =>
      _warningLines([...warnings, ...extraWarnings]);

  String _warningLines(List<Fields> all) {
    if (all.isEmpty) return '';
    final buffer = StringBuffer();
    for (final w in all) {
      final rule = w['rule'] ?? 'warning';
      final reason = w['reason'] ?? w['path'] ?? '';
      buffer.writeln('WARNING [$rule]: $reason');
    }
    return buffer.toString();
  }

  Result _okJson(
    Map<String, Object?> data, {
    List<Fields> extraWarnings = const [],
  }) {
    final allWarnings = [...warnings, ...extraWarnings];
    return (
      code: 0,
      out:
          '${jsonEncode({'ok': true, 'data': data, 'errors': const [], if (allWarnings.isNotEmpty) 'warnings': allWarnings})}\n',
      err: '',
    );
  }

  Result _errorResult({
    required int code,
    required bool json,
    required List<Diagnostic> diagnostics,
    Object? data,
  }) {
    if (json) {
      return (
        code: code,
        out:
            '${jsonEncode({
              'ok': false,
              'data': data,
              'errors': [for (final d in diagnostics) d.toJson()],
              if (warnings.isNotEmpty) 'warnings': warnings,
            })}\n',
        err: '',
      );
    }
    final buffer = StringBuffer(_plainWarnings());
    for (final d in diagnostics) {
      buffer.writeln(d.toPlainLine());
    }
    return (code: code, out: '', err: buffer.toString());
  }

  _ParsedArgs _parseArguments(List<String> args) {
    if (args.isEmpty) {
      throw const _UsageError('Missing command.');
    }

    const booleanFlags = {'json', 'dry-run', 'session'};
    final singleValueOptions = <String>{
      ...engineSingleValueOptions,
      for (final spec in workflow.evidenceFields.values)
        if (spec.cliOption != null) spec.cliOption!,
      for (final opts in workflow.readCommandOptions.values) ...opts,
    };
    const multiValueOptions = engineMultiValueOptions;

    String? command;
    final positionals = <String>[];
    final options = <String, String>{};
    final multiOptions = <String, List<String>>{};
    final flags = <String>{};

    var i = 0;
    while (i < args.length) {
      final token = args[i];
      if (token.startsWith('--') && token.length > 2) {
        final name = token.substring(2);
        if (booleanFlags.contains(name)) {
          flags.add(name);
          i++;
          continue;
        }
        if (singleValueOptions.contains(name)) {
          if (i + 1 >= args.length) {
            throw _UsageError(
              'Option "--$name" requires a value.',
              field: name,
            );
          }
          if (options.containsKey(name)) {
            throw _UsageError(
              'Option "--$name" cannot be repeated.',
              field: name,
            );
          }
          options[name] = args[i + 1];
          i += 2;
          continue;
        }
        if (multiValueOptions.contains(name)) {
          if (i + 1 >= args.length) {
            throw _UsageError(
              'Option "--$name" requires a value.',
              field: name,
            );
          }
          multiOptions.putIfAbsent(name, () => <String>[]).add(args[i + 1]);
          i += 2;
          continue;
        }
        throw _UsageError('Unknown option "$token".');
      }
      if (command == null) {
        command = token;
      } else {
        positionals.add(token);
      }
      i++;
    }

    if (command == null) {
      throw const _UsageError('Missing command.');
    }
    return _ParsedArgs(
      command: command,
      positionals: positionals,
      options: options,
      multiOptions: multiOptions,
      flags: flags,
    );
  }
}

List<Diagnostic> _diagnosticsForUnresolvedTarget(
  GraphSnapshot graph,
  String target,
  ResolutionFailure failure,
) {
  if (failure.diagnostic.rule != 'discovery.not_found') return const [];
  final exact = graph.diagnosticsFor(target);
  if (exact.isNotEmpty) return exact;
  if (target.isEmpty) return const [];
  final hasMarker = target.contains('-');
  final matchingLocations = <String>{
    for (final d in graph.diagnostics)
      if (hasMarker
          ? d.location.startsWith(target)
          : (d.location.startsWith(target) ||
                (d.location.contains('-') &&
                    d.location
                        .substring(d.location.indexOf('-') + 1)
                        .startsWith(target))))
        d.location,
  };
  if (matchingLocations.length == 1) {
    return graph.diagnosticsFor(matchingLocations.single);
  }
  return const [];
}

/// The output field for unfinished parents, or nothing when none is.
Map<String, Object?> _pendingRows(List<IndexedParent> pending) => {
  if (pending.isNotEmpty)
    pending.first.pendingKey: [
      for (final parent in pending)
        {
          'root': parent.rootId,
          'missing': [for (final entry in parent.missing) entry.id],
        },
    ],
};

String _pendingList(List<IndexedParent> pending) => [
  for (final parent in pending)
    '${parent.rootId} missing ${parent.missing.map((entry) => entry.id).join(', ')}',
].join('; ');
