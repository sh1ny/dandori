import 'dart:convert';
import 'dart:math';

import '../dandori.dart';
import 'codec.dart'
    show
        DesignBlock,
        ParsedBody,
        validateDesignBlockBody,
        validateOpenQuestions,
        validateSectionBody;
import 'discovery.dart';
import 'graph.dart';
import 'integrity.dart';
import 'workflow.dart' show LockEffect, TransitionSpec;

/// Storage-level failure mapped to exit code 3 by the engine.
class StorageException implements Exception {
  const StorageException(this.message, {this.location = 'store'});

  final String location;
  final String message;

  @override
  String toString() => message;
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
  const DandoriEngine({required this.codec});

  final DocumentCodec codec;

  Workflow get workflow => codec.workflow;

  Future<Result> run(
    List<String> arguments, {
    required Store store,
    required DateTime Function() now,
    required Terminal terminal,
    required Future<List<int>> Function(String path) readText,
  }) async {
    final jsonRequested = arguments.contains('--json');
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

    try {
      switch (parsed.command) {
        case 'check':
          return await _runCheck(parsed, store);
        case 'list':
          return await _runList(parsed, store);
        case 'show':
          return await _runShow(parsed, store);
        case 'create':
          return await _runCreate(parsed, store, now, readText);
        case 'replace':
          return await _runReplace(parsed, store, now, readText);
        case 'import':
          return await _runImport(parsed, store, now);
        case 'submit':
        case 'withdraw':
          return await _runTransition(
            parsed.command,
            parsed,
            store,
            now,
            terminal,
          );
        default:
          return _errorResult(
            code: 2,
            json: parsed.json,
            diagnostics: [
              Diagnostic(
                location: 'cli',
                rule: 'cli.unknown_command',
                reason: 'Unknown or unimplemented command "${parsed.command}".',
                repair: 'Use a supported dandori command.',
              ),
            ],
          );
      }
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

    final graph = await store.locked((snapshot) async {
      return analyzeGraph(snapshot.list(), codec);
    });

    if (!graph.isValid) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: graph.diagnostics,
      );
    }

    if (args.json) {
      return _okJson({'counts': graph.kindCounts});
    }
    final summary = [
      for (final entry in graph.kindCounts.entries)
        '${entry.key}: ${entry.value}',
    ].join(', ');
    return (code: 0, out: 'OK ($summary)\n', err: '');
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
      return analyzeGraph(snapshot.list(), codec);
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
              reason: 'Item "$candidate" is not a plan.',
              repair: 'Pass a plan ID or unique plan prefix to --plan.',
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
    );

    if (args.json) {
      return _okJson({'items': items});
    }
    return (code: 0, out: renderListPlain(items), err: '');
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
      return analyzeGraph(snapshot.list(), codec);
    });
    if (!graph.isValid) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: graph.diagnostics,
      );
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
      return _errorResult(
        code: resolved.failure!.code,
        json: args.json,
        diagnostics: [resolved.failure!.diagnostic],
      );
    }

    final payload = buildItemPayload(graph, resolved.id!);
    if (args.json) {
      return _okJson(payload);
    }
    return (code: 0, out: renderItemPlain(payload, graph), err: '');
  }

  Future<Result> _runCreate(
    _ParsedArgs args,
    Store store,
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
    const allowedMulti = {'design', 'depends'};
    if (args.positionals.isNotEmpty ||
        args.options.keys.any((k) => !allowedOptions.contains(k)) ||
        args.multiOptions.keys.any((k) => !allowedMulti.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'create',
            rule: 'cli.usage',
            reason: 'Unsupported positional argument or option for create.',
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
        diagnostics: const [
          Diagnostic(
            location: 'create',
            rule: 'cli.usage',
            reason:
                'create requires --kind, --summary, --text-file, and --person.',
            repair: 'Supply all required flags for create.',
          ),
        ],
      );
    }
    if (person.trim().isEmpty || (agent != null && agent.trim().isEmpty)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'create',
            field: 'person',
            rule: 'cli.usage',
            reason: '--person and optional --agent must be nonblank strings.',
            repair: 'Pass nonblank identifiers for --person and --agent.',
          ),
        ],
      );
    }

    final kindSpec = workflow.kinds[kindName];
    if (kindSpec == null) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: 'create',
            field: 'kind',
            rule: 'cli.usage',
            reason: 'Unknown kind "$kindName".',
            repair: 'Use one of: ${workflow.kinds.keys.join(', ')}.',
          ),
        ],
      );
    }

    final decodedText = await _readUtf8Text(
      textFile,
      readText,
      location: 'create',
    );
    if (decodedText.error != null) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [decodedText.error!],
      );
    }

    final String bodyText = decodedText.text!;
    if (bodyText.trim().isEmpty) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'create',
            field: 'text-file',
            rule: 'record.body',
            reason: 'Document body input must not be empty.',
            repair: 'Provide a Markdown body starting with "# Title" and all required sections.',
          ),
        ],
      );
    }

    final parsedBodyResult = _tryParseBody(kindSpec.name, bodyText);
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
              location: 'create',
              rule: 'records.root_links',
              reason:
                  'Root kind "${kindSpec.name}" does not allow --parent, --assignee, --design, or --depends.',
              repair: 'Remove work-item link flags when creating a plan.',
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
              location: 'create',
              field: 'parent',
              rule: 'cli.usage',
              reason: 'Creating a "${kindSpec.name}" requires --parent.',
              repair: 'Pass --parent <ID> for work item creation.',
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
              location: 'create',
              field: 'depends',
              rule: 'records.depends_kind',
              reason: 'Kind "${kindSpec.name}" cannot have dependencies.',
              repair: 'Use --depends only when creating a task.',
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
              location: 'create',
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
          diagnostics: const [
            Diagnostic(
              location: 'create',
              field: 'assignee',
              rule: 'records.assignee',
              reason: 'Invalid or blank --assignee value.',
              repair: 'Pass a nonblank person ID for --assignee.',
            ),
          ],
        );
      }
    }

    return await store.locked((snapshot) async {
      final existingRecords = snapshot.list().toList();
      final graph = analyzeGraph(existingRecords, codec);
      if (!graph.isValid) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: graph.diagnostics,
        );
      }

      String? resolvedParent;
      String? rootPlanId;
      if (!kindSpec.isRoot) {
        final parentRes = resolveGlobalId(graph, rawParent!, field: 'parent');
        if (!parentRes.isOk) {
          return _errorResult(
            code: parentRes.failure!.code,
            json: args.json,
            diagnostics: [parentRes.failure!.diagnostic],
          );
        }
        resolvedParent = parentRes.id!;
        final parentKind = graph.kindOf(resolvedParent);
        final parentStatus = graph.statusOf(resolvedParent);
        if (!parentKind.allowedChildren.contains(kindSpec.name)) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: resolvedParent,
                field: 'parent',
                rule: 'graph.parent_kind',
                reason:
                    'Parent "$resolvedParent" (${parentKind.name}) cannot own a "${kindSpec.name}".',
                repair: 'Choose a parent kind that permits "${kindSpec.name}".',
              ),
            ],
          );
        }
        if (!parentKind.canHaveChildrenIn.contains(parentStatus)) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: resolvedParent,
                field: 'parent',
                rule: 'states.parent_state',
                reason:
                    'Parent "$resolvedParent" (${parentKind.name}) in status "$parentStatus" cannot accept new children.',
                repair: 'Accept the plan or choose a live parent before adding children.',
              ),
            ],
          );
        }
        rootPlanId = graph.rootPlanById[resolvedParent]!;
        final rootKind = graph.kindOf(rootPlanId);
        final rootStatus = graph.statusOf(rootPlanId);
        if (!rootKind.canHaveChildrenIn.contains(rootStatus)) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: rootPlanId,
                field: 'parent',
                rule: 'states.plan_not_accepted',
                reason:
                    'Owning plan "$rootPlanId" is "$rootStatus" and cannot accept new children.',
                repair: 'Accept plan "$rootPlanId" before creating child work.',
              ),
            ],
          );
        }
      }

      final resolvedDeps = <String>[];
      final seenDeps = <String>{};
      for (final rawDep in rawDepends) {
        final depRes = resolveGlobalId(graph, rawDep, field: 'depends');
        if (!depRes.isOk) {
          return _errorResult(
            code: depRes.failure!.code,
            json: args.json,
            diagnostics: [depRes.failure!.diagnostic],
          );
        }
        final depId = depRes.id!;
        if (!seenDeps.add(depId)) {
          return _errorResult(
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
          );
        }
        final depKind = graph.kindOf(depId);
        if (!depKind.allowsDepends) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: depId,
                field: 'depends',
                rule: 'graph.dependency_kind',
                reason: 'Cannot depend on "$depId" of kind "${depKind.name}".',
                repair: 'Depend only on tasks.',
              ),
            ],
          );
        }
        if (graph.rootPlanById[depId] != rootPlanId) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: depId,
                field: 'depends',
                rule: 'graph.foreign_dependency',
                reason:
                    'Dependency "$depId" does not belong to plan "$rootPlanId".',
                repair: 'Depend only on tasks in the same plan.',
              ),
            ],
          );
        }
        if (graph.statusOf(depId) == depKind.droppedStatus) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: depId,
                field: 'depends',
                rule: 'graph.dropped_dependency',
                reason: 'Cannot depend on dropped task "$depId".',
                repair: 'Remove the dropped task from --depends.',
              ),
            ],
          );
        }
        resolvedDeps.add(depId);
      }

      final resolvedDesigns = <String>[];
      final seenDesigns = <String>{};
      for (final rawRef in rawDesigns) {
        final refRes = resolveDesignAddress(graph, rawRef, field: 'design');
        if (!refRes.isOk) {
          return _errorResult(
            code: refRes.failure!.code,
            json: args.json,
            diagnostics: [refRes.failure!.diagnostic],
          );
        }
        if (refRes.planId != rootPlanId) {
          return _errorResult(
            code: 1,
            json: args.json,
            diagnostics: [
              Diagnostic(
                location: refRes.address!,
                field: 'design',
                rule: 'graph.foreign_design_ref',
                reason:
                    'Design reference "${refRes.address}" points outside plan "$rootPlanId".',
                repair: 'Reference only design blocks from plan "$rootPlanId".',
              ),
            ],
          );
        }
        if (!seenDesigns.add(refRes.address!)) {
          return _errorResult(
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
          );
        }
        resolvedDesigns.add(refRes.address!);
      }

      final id = _generateUniqueId(kindSpec.prefix, graph.byId.keys.toSet());
      final timestamp = formatUtcTimestamp(now());
      final initialStatus = kindSpec.initialStatus;
      final fields = <String, Object?>{
        'format': workflow.formatVersion,
        'id': id,
        'kind': kindSpec.name,
        'status': initialStatus,
        'summary': summary,
        if (kindSpec.hasOwner) 'owner': person,
        if (rawAssignee != null) 'assignee': rawAssignee,
        'parent': resolvedParent,
        'depends': resolvedDeps,
        'design': resolvedDesigns,
        'history': <Fields>[
          {
            'action': 'create',
            'to': initialStatus,
            'person': person,
            'agent': agent,
            'channel': 'cli',
            'at': timestamp,
          },
        ],
      };

      final Item candidate = (
        fields: fields,
        title: parsedBody.title,
        sections: parsedBody.sections,
      );

      final validation = _validateCandidateInGraph(
        candidate: candidate,
        existingRecords: existingRecords,
        replaceId: null,
      );
      if (validation.diagnostics.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: validation.diagnostics,
        );
      }

      if (args.dryRun) {
        return _writeSuccessResult(
          json: args.json,
          id: id,
          status: initialStatus,
          revision: validation.revision!,
          preview: true,
        );
      }

      final stored = await snapshot.create(candidate);
      return _writeSuccessResult(
        json: args.json,
        id: id,
        status: initialStatus,
        revision: stored.revision,
        preview: false,
      );
    });
  }

  Future<Result> _runReplace(
    _ParsedArgs args,
    Store store,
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

    return await store.locked((snapshot) async {
      final existingRecords = snapshot.list().toList();
      final graph = analyzeGraph(existingRecords, codec);
      if (!graph.isValid) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: graph.diagnostics,
        );
      }

      final resolved = resolveGlobalId(graph, args.positionals.single);
      if (!resolved.isOk) {
        return _errorResult(
          code: resolved.failure!.code,
          json: args.json,
          diagnostics: [resolved.failure!.diagnostic],
        );
      }
      final id = resolved.id!;
      final stored = graph.byId[id]!;
      if (stored.revision != expectedRevision) {
        return _errorResult(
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
        );
      }

      final kindSpec = graph.kindOf(id);
      final status = graph.statusOf(id);
      final replay = graph.replays[id]!;
      final rule = matchEditRuleForWrite(
        kindSpec: kindSpec,
        status: status,
        section: section,
      );
      if (rule == null) {
        return _errorResult(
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
        return _errorResult(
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
        );
      }

      final newFields = _cloneFields(stored.item.fields);
      final newSections = Map<String, String>.from(stored.item.sections);
      final designSpec = kindSpec.designSection;

      try {
        if (section == 'summary') {
          if (replacement.contains('\n') ||
              replacement.runes.length > workflow.summaryMaxScalarLength) {
            throw FormatException(
              'Summary must be a single line of at most ${workflow.summaryMaxScalarLength} scalar values.',
            );
          }
          newFields['summary'] = replacement;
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
            return _errorResult(
              code: 1,
              json: args.json,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'section',
                  rule: 'discovery.missing_design_block',
                  reason:
                      'Design block "$blockKey" does not exist in plan "$id".',
                  repair: 'Target an existing block key or replace the full Design section.',
                ),
              ],
            );
          }
          newSections[designSpec.name] = codec.renderDesignBlocks(updated);
        } else {
          final sectionSpec = kindSpec.sectionByName(section)!;
          validateSectionBody(sectionSpec, replacement, codec);
          newSections[section] = replacement;
        }
      } on FormatException catch (error) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: id,
              field: 'section',
              rule: 'record.section_shape',
              reason: error.message,
              repair: 'Provide valid Markdown for "$section".',
            ),
          ],
        );
      }

      final events = (newFields['history'] as List).cast<Fields>();
      events.add({
        'action': 'edit',
        'to': status,
        'person': person,
        'agent': agent,
        'channel': 'cli',
        'at': formatUtcTimestamp(now()),
        'section': section,
      });

      final Item candidate = (
        fields: newFields,
        title: stored.item.title,
        sections: newSections,
      );

      final validation = _validateCandidateInGraph(
        candidate: candidate,
        existingRecords: existingRecords,
        replaceId: id,
      );
      if (validation.diagnostics.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: validation.diagnostics,
        );
      }

      if (args.dryRun) {
        return _writeSuccessResult(
          json: args.json,
          id: id,
          status: status,
          revision: validation.revision!,
          preview: true,
        );
      }

      final saved = await snapshot.replace(id, expectedRevision, candidate);
      return _writeSuccessResult(
        json: args.json,
        id: id,
        status: status,
        revision: saved.revision,
        preview: false,
      );
    });
  }

  Future<Result> _runImport(
    _ParsedArgs args,
    Store store,
    DateTime Function() now,
  ) async {
    const allowedOptions = {'person', 'agent', 'reason'};
    if (args.positionals.length != 1 ||
        args.multiOptions.isNotEmpty ||
        args.options.keys.any((k) => !allowedOptions.contains(k))) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'import',
            rule: 'cli.usage',
            reason: 'import requires one ID, --person, and --reason.',
            repair:
                'Run "dandori import <ID> --person <person> --reason <text>".',
          ),
        ],
      );
    }

    final person = args.options['person'];
    final agent = args.options['agent'];
    final reason = args.options['reason'];
    if (person == null || reason == null) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'import',
            rule: 'cli.usage',
            reason: 'import requires --person and --reason.',
            repair: 'Pass --person and --reason to import.',
          ),
        ],
      );
    }
    if (person.trim().isEmpty || reason.trim().isEmpty) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'import',
            rule: 'cli.usage',
            reason: '--person and --reason must be nonblank.',
            repair: 'Supply nonblank values for --person and --reason.',
          ),
        ],
      );
    }
    if (agent != null) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: const [
          Diagnostic(
            location: 'import',
            field: 'agent',
            rule: 'states.actor',
            reason: 'Only a person acting directly may import hand edits.',
            repair: 'Re-run import without --agent.',
          ),
        ],
      );
    }

    return await store.locked((snapshot) async {
      final existingRecords = snapshot.list().toList();
      final graph = analyzeGraph(existingRecords, codec);
      final resolved = resolveGlobalId(graph, args.positionals.single);
      if (!resolved.isOk) {
        return _errorResult(
          code: resolved.failure!.code,
          json: args.json,
          diagnostics: [resolved.failure!.diagnostic],
        );
      }
      final id = resolved.id!;
      final target = graph.byId[id]!;

      // Reject any store errors other than unimported edits on this exact target.
      final otherDiagnostics = [
        for (final d in graph.diagnostics)
          if (!(d.location == id && d.rule == 'seal.unimported_edits')) d,
      ];
      if (otherDiagnostics.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: otherDiagnostics,
        );
      }

      final kindSpec = graph.kindOf(id);
      final status = graph.statusOf(id);
      if (!kindSpec.importableStatuses.contains(status) ||
          target.item.fields.containsKey('locks')) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: id,
              field: 'status',
              rule: 'states.import',
              reason:
                  'Cannot import edits on "${kindSpec.name}" "$id" in status "$status".',
              repair: 'Import applies only to unlocked draft plans.',
            ),
          ],
        );
      }

      if (target.changed.isEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: id,
              field: 'seal',
              rule: 'seal.no_changes',
              reason: 'No changed sections found to import on "$id".',
              repair: 'Edit a draft section before running import.',
            ),
          ],
        );
      }

      final orderedChanged = [
        for (final name in kindSpec.sectionNames)
          if (target.changed.contains(name)) name,
      ];

      final newFields = _cloneFields(target.item.fields);
      final events = (newFields['history'] as List).cast<Fields>();
      events.add({
        'action': 'import',
        'to': status,
        'person': person,
        'agent': null,
        'channel': 'cli',
        'at': formatUtcTimestamp(now()),
        'reason': reason,
        'sections': orderedChanged,
      });

      final Item candidate = (
        fields: newFields,
        title: target.item.title,
        sections: Map<String, String>.from(target.item.sections),
      );

      final validation = _validateCandidateInGraph(
        candidate: candidate,
        existingRecords: existingRecords,
        replaceId: id,
      );
      if (validation.diagnostics.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: validation.diagnostics,
        );
      }

      if (args.dryRun) {
        return _writeSuccessResult(
          json: args.json,
          id: id,
          status: status,
          revision: validation.revision!,
          preview: true,
        );
      }

      final saved = await snapshot.replace(id, target.revision, candidate);
      return _writeSuccessResult(
        json: args.json,
        id: id,
        status: status,
        revision: saved.revision,
        preview: false,
      );
    });
  }

  /// Generic table-driven transition runner. Reads transition definitions,
  /// target states, actor roles, required evidence fields, lock effects, and
  /// named checks directly from [workflow].
  Future<Result> _runTransition(
    String action,
    _ParsedArgs args,
    Store store,
    DateTime Function() now,
    Terminal terminal,
  ) async {
    const allowedOptions = {'person', 'agent', 'revision', 'reason', 'review'};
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
    final reason = args.options['reason'];
    final review = args.options['review'];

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

    // Check workflow-level required CLI options for this action name.
    final matchingTransitions = [
      for (final kind in workflow.kinds.values)
        if (kind.transitions.containsKey(action)) kind.transitions[action]!,
    ];
    final requiresReasonEverywhere =
        matchingTransitions.isNotEmpty &&
        matchingTransitions.every((t) => t.requiredFields.contains('reason'));
    final requiresReviewEverywhere =
        matchingTransitions.isNotEmpty &&
        matchingTransitions.every((t) => t.requiredFields.contains('review'));

    if (requiresReasonEverywhere && (reason == null || reason.trim().isEmpty)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: action,
            field: 'reason',
            rule: 'cli.usage',
            reason: '"$action" requires a nonblank --reason.',
            repair: 'Provide --reason "<text>" when running "$action".',
          ),
        ],
      );
    }
    if (requiresReviewEverywhere && (review == null || review.trim().isEmpty)) {
      return _errorResult(
        code: 2,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: action,
            field: 'review',
            rule: 'cli.usage',
            reason: '"$action" requires a nonblank --review.',
            repair: 'Provide --review "<ref>" when running "$action".',
          ),
        ],
      );
    }

    final actor = ActorPair(person, agent);
    final targetInput = args.positionals.single;

    // Evaluate pre-checks inside lock; if transition requires terminalConfirm,
    // release the lock before prompting, then reacquire and recheck.
    final precheck = await store.locked((snapshot) async {
      final existingRecords = snapshot.list().toList();
      final graph = analyzeGraph(existingRecords, codec);
      if (!graph.isValid) {
        return (
          error: _errorResult(
            code: 1,
            json: args.json,
            diagnostics: graph.diagnostics,
          ),
          prompt: null,
          applied: null,
        );
      }

      final resolved = resolveGlobalId(graph, targetInput);
      if (!resolved.isOk) {
        return (
          error: _errorResult(
            code: resolved.failure!.code,
            json: args.json,
            diagnostics: [resolved.failure!.diagnostic],
          ),
          prompt: null,
          applied: null,
        );
      }

      final id = resolved.id!;
      final stored = graph.byId[id]!;
      final kindSpec = graph.kindOf(id);
      final transition = kindSpec.transitions[action];
      if (transition == null) {
        return (
          error: _errorResult(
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
          prompt: null,
          applied: null,
        );
      }

      final checkError = _checkTransitionPreconditions(
        graph: graph,
        id: id,
        expectedRevision: expectedRevision,
        transition: transition,
        actor: actor,
        reason: reason,
        review: review,
        terminal: terminal,
      );
      if (checkError != null) {
        return (
          error: _errorResult(
            code: checkError.code,
            json: args.json,
            diagnostics: checkError.diagnostics,
          ),
          prompt: null,
          applied: null,
        );
      }

      if (transition.checks.contains('terminalConfirm')) {
        if (args.dryRun) {
          final candidate = _buildTransitionCandidate(
            graph: graph,
            id: id,
            transition: transition,
            actor: actor,
            reason: reason,
            review: review,
            timestamp: formatUtcTimestamp(now()),
          );
          final validation = _validateCandidateInGraph(
            candidate: candidate.item,
            existingRecords: existingRecords,
            replaceId: id,
          );
          if (validation.diagnostics.isNotEmpty) {
            return (
              error: _errorResult(
                code: 1,
                json: args.json,
                diagnostics: validation.diagnostics,
              ),
              prompt: null,
              applied: null,
            );
          }
          return (
            error: null,
            prompt: null,
            applied: _writeSuccessResult(
              json: args.json,
              id: id,
              status: candidate.targetStatus,
              revision: validation.revision!,
              preview: true,
              note: 'Local acceptance is attested, not verified.',
            ),
          );
        }

        final replay = graph.replays[id]!;
        final promptText =
            'Confirm acceptance of "${stored.item.title}" ($id)\n'
            'Revision: ${stored.revision}\n'
            'Review: ${replay.latestPassReview}\n'
            'Type "accept $id" (or a unique prefix of at least 8 hex digits) to confirm: ';
        return (error: null, prompt: (id: id, text: promptText), applied: null);
      }

      final candidate = _buildTransitionCandidate(
        graph: graph,
        id: id,
        transition: transition,
        actor: actor,
        reason: reason,
        review: review,
        timestamp: formatUtcTimestamp(now()),
      );
      final validation = _validateCandidateInGraph(
        candidate: candidate.item,
        existingRecords: existingRecords,
        replaceId: id,
      );
      if (validation.diagnostics.isNotEmpty) {
        return (
          error: _errorResult(
            code: 1,
            json: args.json,
            diagnostics: validation.diagnostics,
          ),
          prompt: null,
          applied: null,
        );
      }

      if (args.dryRun) {
        return (
          error: null,
          prompt: null,
          applied: _writeSuccessResult(
            json: args.json,
            id: id,
            status: candidate.targetStatus,
            revision: validation.revision!,
            preview: true,
          ),
        );
      }

      final saved = await snapshot.replace(
        id,
        expectedRevision,
        candidate.item,
      );
      return (
        error: null,
        prompt: null,
        applied: _writeSuccessResult(
          json: args.json,
          id: id,
          status: candidate.targetStatus,
          revision: saved.revision,
          preview: false,
        ),
      );
    });

    if (precheck.error != null) return precheck.error!;
    if (precheck.applied != null) return precheck.applied!;

    // Prompt outside project lock, then reacquire and recheck.
    final promptInfo = precheck.prompt!;
    final answer = await terminal.confirm(promptInfo.text);
    if (answer == null) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: promptInfo.id,
            rule: 'commands.accept_eof',
            reason: 'Confirmation aborted by EOF; no acceptance recorded.',
            repair:
                'Re-run accept interactively and type "accept ${promptInfo.id}".',
          ),
        ],
      );
    }

    final trimmedAnswer = answer.replaceAll('\r', '');
    if (!trimmedAnswer.startsWith('accept ')) {
      return _errorResult(
        code: 1,
        json: args.json,
        diagnostics: [
          Diagnostic(
            location: promptInfo.id,
            rule: 'commands.accept_confirmation',
            reason:
                'Confirmation "$trimmedAnswer" did not match "accept <plan-id>".',
            repair: 'Type "accept ${promptInfo.id}" to confirm acceptance.',
          ),
        ],
      );
    }
    final typedRef = trimmedAnswer.substring('accept '.length);

    return await store.locked((snapshot) async {
      final existingRecords = snapshot.list().toList();
      final graph = analyzeGraph(existingRecords, codec);
      if (!graph.isValid) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: graph.diagnostics,
        );
      }

      final typedResolved = resolveGlobalId(graph, typedRef, field: 'confirm');
      if (!typedResolved.isOk) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [typedResolved.failure!.diagnostic],
        );
      }
      if (typedResolved.id != promptInfo.id) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: [
            Diagnostic(
              location: promptInfo.id,
              rule: 'commands.accept_mismatch',
              reason:
                  'Typed confirmation "$typedRef" resolved to "${typedResolved.id}", not "${promptInfo.id}".',
              repair:
                  'Type "accept ${promptInfo.id}" to confirm the intended plan.',
            ),
          ],
        );
      }

      final id = promptInfo.id;
      final kindSpec = graph.kindOf(id);
      final transition = kindSpec.transitions[action]!;
      final recheckError = _checkTransitionPreconditions(
        graph: graph,
        id: id,
        expectedRevision: expectedRevision,
        transition: transition,
        actor: actor,
        reason: reason,
        review: review,
        terminal: terminal,
      );
      if (recheckError != null) {
        return _errorResult(
          code: recheckError.code,
          json: args.json,
          diagnostics: recheckError.diagnostics,
        );
      }

      final candidate = _buildTransitionCandidate(
        graph: graph,
        id: id,
        transition: transition,
        actor: actor,
        reason: reason,
        review: review,
        timestamp: formatUtcTimestamp(now()),
      );
      final validation = _validateCandidateInGraph(
        candidate: candidate.item,
        existingRecords: existingRecords,
        replaceId: id,
      );
      if (validation.diagnostics.isNotEmpty) {
        return _errorResult(
          code: 1,
          json: args.json,
          diagnostics: validation.diagnostics,
        );
      }

      final saved = await snapshot.replace(
        id,
        expectedRevision,
        candidate.item,
      );
      return _writeSuccessResult(
        json: args.json,
        id: id,
        status: candidate.targetStatus,
        revision: saved.revision,
        preview: false,
        note: 'Local acceptance is attested, not verified.',
      );
    });
  }

  ({int code, List<Diagnostic> diagnostics})? _checkTransitionPreconditions({
    required GraphSnapshot graph,
    required String id,
    required String expectedRevision,
    required TransitionSpec transition,
    required ActorPair actor,
    required String? reason,
    required String? review,
    required Terminal terminal,
  }) {
    final stored = graph.byId[id]!;
    if (stored.revision != expectedRevision) {
      return (
        code: 1,
        diagnostics: [
          Diagnostic(
            location: id,
            field: 'revision',
            rule: 'store.stale_revision',
            reason:
                'Expected revision "$expectedRevision" does not match current revision "${stored.revision}".',
            repair: 'Re-read the item and retry with its current revision.',
          ),
        ],
      );
    }

    final kindSpec = graph.kindOf(id);
    final status = graph.statusOf(id);
    final replay = graph.replays[id]!;

    if (!transition.from.contains(status)) {
      return (
        code: 1,
        diagnostics: [
          Diagnostic(
            location: id,
            field: 'status',
            rule: 'states.transition',
            reason:
                'Action "${transition.action}" is not allowed on "${kindSpec.name}" "$id" in status "$status".',
            repair:
                'Transition "${transition.action}" requires status in: ${transition.from.join(', ')}.',
          ),
        ],
      );
    }

    if (transition.restoreBeforeBlock &&
        replay.statusBeforeLatestBlock == null) {
      return (
        code: 1,
        diagnostics: [
          Diagnostic(
            location: id,
            field: 'history',
            rule: 'states.resume',
            reason: 'No prior block event found to restore status for "$id".',
            repair: 'Inspect history for "$id".',
          ),
        ],
      );
    }

    final actorError = checkActorRole(
      role: transition.actor,
      actor: actor,
      createAuthor: replay.createAuthor,
      planOwner: graph.effectiveOwnerOf(id),
      effectiveAssignee: graph.effectiveAssigneeOf(id),
    );
    if (actorError != null) {
      return (
        code: 1,
        diagnostics: [
          Diagnostic(
            location: id,
            field: 'person',
            rule: 'states.actor',
            reason: 'Unauthorized "${transition.action}": $actorError',
            repair: 'Run "${transition.action}" as an authorized actor.',
          ),
        ],
      );
    }

    if (transition.requiredFields.contains('reason') &&
        (reason == null || reason.trim().isEmpty)) {
      return (
        code: 2,
        diagnostics: [
          Diagnostic(
            location: id,
            field: 'reason',
            rule: 'cli.usage',
            reason: '"${transition.action}" requires a nonblank --reason.',
            repair: 'Supply --reason "<text>".',
          ),
        ],
      );
    }

    if (transition.requiredFields.contains('review') &&
        (review == null || review.trim().isEmpty)) {
      return (
        code: 2,
        diagnostics: [
          Diagnostic(
            location: id,
            field: 'review',
            rule: 'cli.usage',
            reason: '"${transition.action}" requires a nonblank --review.',
            repair: 'Supply --review "<ref>".',
          ),
        ],
      );
    }

    // Named workflow checks.
    for (final checkName in transition.checks) {
      switch (checkName) {
        case 'structuralValid':
          final check = inspectRecordIntegrity(
            stored.item,
            codec,
            planOwner: graph.effectiveOwnerOf(id),
          );
          if (check.diagnostics.isNotEmpty) {
            return (code: 1, diagnostics: check.diagnostics);
          }
        case 'distinctReviewer':
          if (replay.lastAuthor != null && actor == replay.lastAuthor) {
            return (
              code: 1,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'person',
                  rule: 'evidence.self_review',
                  reason:
                      'Self-review refused: actor (${actor.person}, ${actor.agent}) authored or submitted the latest revision.',
                  repair: 'Have another person or agent review and pass the proposal.',
                ),
              ],
            );
          }
        case 'noBlockingQuestions':
          final qSpec = kindSpec.openQuestionsSection;
          if (qSpec != null &&
              validateOpenQuestions(stored.item.sections[qSpec.name]!)) {
            return (
              code: 1,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: qSpec.name,
                  rule: 'states.blocking_questions',
                  reason:
                      'Cannot pass "$id" while blocking open questions remain.',
                  repair: 'Resolve and remove all [blocking] questions before passing.',
                ),
              ],
            );
          }
        case 'locksMatchLatestPass':
          final currentLocks = parseLocksMap(
            stored.item.fields['locks'],
            kindSpec,
          );
          final computed = codec.computeLocks(stored.item);
          if (currentLocks == null ||
              replay.latestPassLocks == null ||
              !_mapsEqual(currentLocks, replay.latestPassLocks!) ||
              !_mapsEqual(currentLocks, computed)) {
            return (
              code: 1,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'locks',
                  rule: 'digests.pass_mismatch',
                  reason: 'Plan locks do not match the latest passing review.',
                  repair: 'Revise the plan and obtain a fresh pass.',
                ),
              ],
            );
          }
        case 'immediatelyAfterPass':
          final historyLen = (stored.item.fields['history'] as List).length;
          if (replay.latestPassPosition == null ||
              replay.latestPassPosition != historyLen) {
            return (
              code: 1,
              diagnostics: [
                Diagnostic(
                  location: id,
                  field: 'history',
                  rule: 'evidence.pass_order',
                  reason:
                      'Cannot accept "$id" because events occurred after the latest pass.',
                  repair: 'Obtain a fresh pass before accepting.',
                ),
              ],
            );
          }
        case 'terminalConfirm':
          if (!terminal.interactive) {
            return (
              code: 1,
              diagnostics: [
                Diagnostic(
                  location: id,
                  rule: 'commands.terminal_required',
                  reason: 'Acceptance requires an interactive terminal; non-terminal stdin is refused.',
                  repair:
                      'Run "dandori accept $id" interactively at a terminal.',
                ),
              ],
            );
          }
        case 'noBlockedAncestor':
          if (graph.hasBlockedAncestor(id)) {
            return (
              code: 1,
              diagnostics: [
                Diagnostic(
                  location: id,
                  rule: 'states.blocked_ancestor',
                  reason:
                      'Cannot run "${transition.action}" on "$id" while an ancestor is blocked.',
                  repair: 'Resume the blocked ancestor before continuing.',
                ),
              ],
            );
          }
        case 'allDependenciesDone':
          final depError = graph.checkAllDependenciesDone(id);
          if (depError != null) {
            return (code: 1, diagnostics: [depError]);
          }
        case 'parentChildrenComplete':
          final childError = graph.checkParentChildrenComplete(id);
          if (childError != null) {
            return (code: 1, diagnostics: [childError]);
          }
        case 'noLiveChildren':
          final liveChildError = graph.checkNoLiveChildren(id);
          if (liveChildError != null) {
            return (code: 1, diagnostics: [liveChildError]);
          }
        case 'noLiveDependants':
          final depError = graph.checkNoLiveDependants(id);
          if (depError != null) {
            return (code: 1, diagnostics: [depError]);
          }
        default:
          return (
            code: 1,
            diagnostics: [
              Diagnostic(
                location: id,
                rule: 'workflow.unknown_check',
                reason: 'Unknown workflow check "$checkName".',
                repair: 'Register check "$checkName" in the engine.',
              ),
            ],
          );
      }
    }

    return null;
  }

  ({Item item, String targetStatus}) _buildTransitionCandidate({
    required GraphSnapshot graph,
    required String id,
    required TransitionSpec transition,
    required ActorPair actor,
    required String? reason,
    required String? review,
    required String timestamp,
  }) {
    final stored = graph.byId[id]!;
    final replay = graph.replays[id]!;
    final targetStatus = transition.restoreBeforeBlock
        ? replay.statusBeforeLatestBlock!
        : transition.to!;

    final newFields = _cloneFields(stored.item.fields);
    newFields['status'] = targetStatus;

    final event = <String, Object?>{
      'action': transition.action,
      'to': targetStatus,
      'person': actor.person,
      'agent': actor.agent,
      'channel': 'cli',
      'at': timestamp,
    };

    if (transition.requiredFields.contains('reason')) {
      event['reason'] = reason!;
    }
    if (transition.requiredFields.contains('review')) {
      event['review'] = review!;
    }
    if (transition.requiredFields.contains('pass')) {
      event['pass'] = replay.latestPassPosition!;
    }
    if (transition.requiredFields.contains('assurance')) {
      event['assurance'] = 'attested';
    }

    switch (transition.lockEffect) {
      case LockEffect.computeAndSet:
        final computedLocks = codec.computeLocks(stored.item);
        event['locks'] = computedLocks;
        newFields['locks'] = Map<String, String>.from(computedLocks);
      case LockEffect.clear:
        newFields.remove('locks');
      case LockEffect.retain:
      case LockEffect.none:
        break;
    }

    final events = (newFields['history'] as List).cast<Fields>();
    events.add(event);

    final Item candidate = (
      fields: newFields,
      title: stored.item.title,
      sections: Map<String, String>.from(stored.item.sections),
    );
    return (item: candidate, targetStatus: targetStatus);
  }

  ({String? revision, List<Diagnostic> diagnostics}) _validateCandidateInGraph({
    required Item candidate,
    required List<Stored> existingRecords,
    required String? replaceId,
  }) {
    final String encoded;
    try {
      encoded = codec.encode(candidate);
    } on FormatException catch (error) {
      return (
        revision: null,
        diagnostics: [
          Diagnostic(
            location: candidate.fields['id']?.toString() ?? '<candidate>',
            rule: 'record.format',
            reason: error.message,
            repair: 'Fix the record content and retry.',
          ),
        ],
      );
    }
    final revision = codec.sha256Hex(encoded);
    final Stored candidateStored = (
      item: candidate,
      revision: revision,
      changed: const [],
    );

    final nextRecords = <Stored>[
      for (final r in existingRecords)
        if (replaceId == null || r.item.fields['id'] != replaceId) r,
      candidateStored,
    ];
    final nextGraph = analyzeGraph(nextRecords, codec);
    return (revision: revision, diagnostics: nextGraph.diagnostics);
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

  ({ParsedBody? body, Diagnostic? error}) _tryParseBody(
    String kind,
    String text,
  ) {
    try {
      return (body: codec.parseBody(kind, text), error: null);
    } on FormatException catch (error) {
      return (
        body: null,
        error: Diagnostic(
          location: 'create',
          field: 'text-file',
          rule: 'markdown.body',
          reason: error.message,
          repair:
              'Provide a valid Markdown body matching all fixed headings for "$kind".',
        ),
      );
    }
  }

  String _generateUniqueId(String prefix, Set<String> existingIds) {
    final random = Random.secure();
    while (true) {
      final buffer = StringBuffer('$prefix-');
      for (var i = 0; i < 16; i++) {
        buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
      }
      final candidate = buffer.toString();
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

  bool _mapsEqual(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  Result _writeSuccessResult({
    required bool json,
    required String id,
    required String status,
    required String revision,
    required bool preview,
    String? note,
  }) {
    if (json) {
      return _okJson({
        'id': id,
        'status': status,
        'revision': revision,
        if (preview) 'preview': true,
        if (note != null) 'note': note,
      });
    }
    final buffer = StringBuffer();
    if (preview) {
      buffer.writeln('Preview (no changes written)');
    }
    buffer.writeln('ID: $id');
    buffer.writeln('Status: $status');
    buffer.writeln('Revision: $revision');
    if (note != null) {
      buffer.writeln(note);
    }
    return (code: 0, out: buffer.toString(), err: '');
  }

  Result _okJson(Map<String, Object?> data) => (
    code: 0,
    out: '${jsonEncode({'ok': true, 'data': data, 'errors': const []})}\n',
    err: '',
  );

  Result _errorResult({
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

  _ParsedArgs _parseArguments(List<String> args) {
    if (args.isEmpty) {
      throw const _UsageError('Missing command.');
    }

    const booleanFlags = {'json', 'dry-run'};
    const singleValueOptions = {
      'kind',
      'status',
      'plan',
      'match',
      'person',
      'agent',
      'revision',
      'reason',
      'review',
      'section',
      'summary',
      'text-file',
      'parent',
      'assignee',
    };
    const multiValueOptions = {'design', 'depends'};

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
