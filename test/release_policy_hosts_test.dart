@Timeout(Duration(minutes: 5))
library;

import 'dart:collection' show ListBase;

import 'package:dandori/src/codec.dart' show SectionDiagnosticException;
import 'package:dandori/src/core/checks.dart'
    show
        CheckRegistry,
        ChildProduction,
        FormatPolicy,
        InternalWorkflowModule,
        RegisteredCheck,
        buildRegistryForModules;
import 'package:dandori/src/graph.dart' show analyzeGraph;
import 'package:dandori/src/guarded_commit.dart'
    show buildGeneratedChildren, reconstructPendingChildren;
import 'package:dandori/src/integrity.dart'
    show ActorPair, Diagnostic, assertRecordIntegrity, inspectRecordIntegrity;
import 'package:dandori/src/triage.dart' show evaluateItemTriage;
import 'package:dandori/src/workflow.dart' show KindSpec, SectionSpec;

import 'support/guard.dart' show command, publish;
import 'support/seam_release_binding.dart' show limited;
import 'support/seam_release_codec.dart' show FaultCodec, faulty, located;
import 'support/seam_release_press.dart';
import 'support/seam_review_host.dart' show host;

final _rated =
    chapter
        .replaceFirst(
          'initial: writing',
          'initial: writing\n        designProfile: standard',
        )
        .replaceFirst(
          'shape: prose}',
          '''shape: ratedBulletList, ratingScale: complexity}
          - {id: design, name: Outline, shape: designBlocks}''',
        ) +
    profiles;

KindSpec _chapter(
  KindSpec k,
  int? number,
  String? formatId, {
  Map<int, KindSpec> versions = const {},
  List<SectionSpec>? sections,
  Set<String>? children,
}) => KindSpec(
  name: k.name,
  prefix: k.prefix,
  isRoot: k.isRoot,
  allowedChildren: children ?? k.allowedChildren,
  directoryName: k.directoryName,
  initialStatus: k.initialStatus,
  bootstrapInitialStatuses: k.bootstrapInitialStatuses,
  liveStatuses: k.liveStatuses,
  closedStatuses: k.closedStatuses,
  canHaveChildrenIn: k.canHaveChildrenIn,
  sections: sections ?? k.sections,
  formatId: formatId,
  formatNumber: number,
  editRules: k.editRules,
  transitions: k.transitions,
  versions: versions,
);

/// A host codec whose own registry may disagree with that of the runner.
class _HostCodec extends MarkdownCodec {
  const _HostCodec(Workflow workflow, this.defaultRegistry)
    : super(workflow: workflow);

  @override
  final CheckRegistry defaultRegistry;
}

/// Cannot hash a proof the second time.
class _HashCodec extends FaultCodec {
  _HashCodec(ConfiguredWorkflowRunner runner)
    : super(runner, (item, n, text) => text);
  final _hashed = <String>{};

  @override
  String sha256Hex(String value) =>
      value.contains('kind: "proof"') && !_hashed.add(value)
      ? throw StateError('unavailable')
      : super.sha256Hex(value);
}

/// Loses its items when they are read.
class _ReadOnce extends ListBase<Item> {
  _ReadOnce(this._items);
  final List<Item> _items;

  @override
  int get length => _items.length;
  @override
  set length(int value) => _items.length = value;
  @override
  Item operator [](int index) => _items[index];
  @override
  void operator []=(int index, Item value) => _items[index] = value;
  @override
  Iterator<Item> get iterator {
    _items.clear();
    return _items.iterator;
  }
}

class _Stamp {
  int value = 1;
  Object toJson() => value;
}

/// Allows one scene and otherwise releases like [bound].
CheckRegistry _oneScene(ConfiguredWorkflowRunner bound) =>
    buildRegistryForModules([
      InternalWorkflowModule(
        id: 'one-scene',
        internalFormatPolicy: (view, kind, version) => (
          limits: {'scenes': (min: null, max: 1)},
          production: bound.registry
              .formatPolicyFor(bound.codec.workflow, kind, version)!
              .production,
        ),
      ),
    ]);

ChildProduction _with(
  ChildProduction p, {
  int? targetFormat,
  ({Diagnostic? error, List<Item> drafts}) Function(
    Item,
    ActorPair,
    DocumentCodec,
  )?
  derive,
  Fields Function(ActorPair?, String, List<({String id, String digest})>)? seal,
}) => (
  targetKind: p.targetKind,
  targetFormat: targetFormat ?? p.targetFormat,
  evidenceKey: p.evidenceKey,
  sourceField: p.sourceField,
  requiresEvidence: p.requiresEvidence,
  derive: derive ?? p.derive,
  seal: seal ?? p.seal,
  receipts: p.receipts,
);

/// The registry of [bound] with another producer.
CheckRegistry _changed(
  ConfiguredWorkflowRunner bound,
  ChildProduction Function(ChildProduction) change,
) => buildRegistryForModules([
  InternalWorkflowModule(
    id: 'changed',
    internalFormatPolicy: (view, kind, version) {
      final policy = bound.registry.formatPolicyFor(
        bound.codec.workflow,
        kind,
        version,
      )!;
      final production = policy.production;
      return (
        limits: policy.limits,
        production: production == null ? null : change(production),
      );
    },
  ),
]);

Future<void> _refusesRelease(
  Book b,
  ConfiguredWorkflow runner, {
  String? ordinary,
  String field = 'release',
  String reason = '',
}) async {
  final before = b.s.snapshot(), writes = b.s.store.writes;
  final result = await command(runner, b.s.store, b.s, [
    'issue', b.id, '--revision', b.s.revision(b.id), //
    '--person', owner, '--agent', author,
  ]);
  if (ordinary == null) {
    final error = located(result, b.id, 'record.format', field);
    expect(error['reason'], contains(reason));
  } else {
    final errors = rows(jsonDecode(result.out) as Fields, 'errors');
    expect(errors.map((e) => e['rule']), [ordinary], reason: result.out);
  }
  expect(b.s.store.writes, writes);
  expect(b.s.snapshot(), before);
}

({List<Item> children, Fields receipt, int? drafted, Diagnostic? error}) _build(
  Item source,
  ConfiguredWorkflowRunner runner, {
  DocumentCodec? codec,
  ChildProduction Function(ChildProduction)? change,
}) {
  final w = runner.codec.workflow, kind = w.resolveKindForItem(source.fields)!;
  final production = runner.registry.childProductionFor(
    w,
    kind,
    source.fields,
  )!;
  return buildGeneratedChildren(
    workflow: w,
    codec: codec ?? runner.codec,
    sourceKind: kind,
    production: change?.call(production) ?? production,
    source: source,
    sourceId: idOf(source),
    actor: const ActorPair(owner, author),
    sourceAuthor: null,
    timestamp: '2026-01-02T03:04:05.000Z',
    childIds: (_, count) => [for (var i = 1; i <= count; i++) 'f-${'$i' * 32}'],
  );
}

void main() {
  test('a limit path shared by two format versions is refused', () async {
    final r = await compileBook(yaml: _rated) as ConfiguredWorkflowRunner;
    final w = r.codec.workflow;
    final k = w.kinds['chapter']!;
    void validate(String second) => r.registry.validateWorkflow(
      host(
        w,
        kinds: {
          'chapter': _chapter(
            k,
            1,
            'chapter-v1',
            versions: {2: _chapter(k, 2, second)},
          ),
        },
        slots: {
          'default': {
            'maxWork': {v1Path: 1},
          },
        },
      ),
    );
    validate('chapter-v2');
    expect(
      () => validate('chapter-v1'),
      configError('modules.invalid_value', [v1Path, 'maxWork']),
    );
  });

  test('a registry passed next to an unbound codec sets the limits', () async {
    final b = Book(await compileBook(yaml: _rated));
    await b.run(
      createChapter(),
      text:
          '# Crossing\n\n## Story\n\n- simple | Leave.\n- simple | Arrive.\n\n'
          '## Outline\n\n${design()}\n\n## Notes\n\nNone.\n',
    );
    final codec = MarkdownCodec(workflow: b.runner.codec.workflow);
    final press = buildRegistryForModules([limited('press')]);

    expect(evaluateItemTriage(b.item, codec)?.ratedBullets, hasLength(2));
    assertRecordIntegrity(b.item, codec);
    expect(inspectRecordIntegrity(b.item, codec).diagnostics, isEmpty);

    expect(
      () => evaluateItemTriage(b.item, codec, registry: press),
      throwsFormatException,
    );
    expect(
      () => assertRecordIntegrity(b.item, codec, registry: press),
      throwsFormatException,
    );
    expect(
      inspectRecordIntegrity(
        b.item,
        codec,
        registry: press,
      ).diagnostics.map((d) => d.rule),
      ['record.format'],
    );
  });

  for (final strict in ['codec', 'runner']) {
    test('the stricter $strict refuses two scenes before any write', () async {
      final bound =
          await compileBook(yaml: press()) as ConfiguredWorkflowRunner;
      final oneScene = _oneScene(bound);
      final runner = ConfiguredWorkflowRunner(
        codec: _HostCodec(
          bound.codec.workflow,
          strict == 'codec' ? oneScene : bound.registry,
        ),
        registry: strict == 'codec' ? bound.registry : oneScene,
      );

      Future<void> refused(
        Book b,
        List<String> args, {
        String? text,
        String? after,
      }) async {
        final before = b.s.snapshot(), writes = b.s.store.writes;
        final result = await runner.run(
          [...args, '--person', owner, '--agent', author, '--json'],
          store: b.s.store,
          now: () => b.s.now,
          terminal: b.s,
          readText: (_) async => utf8.encode(text ?? ''),
        );
        expect(result.code, 1, reason: result.out);
        final errors = rows(jsonDecode(result.out) as Fields, 'errors');
        expect(errors.first['rule'], 'record.format', reason: result.out);
        expect(errors.first['location'], isNotEmpty);
        expect(errors.first['reason'], contains('Scenes'));
        expect(b.s.snapshot(), after ?? before);
        if (after == null) expect(b.s.store.writes, writes);
      }

      List<String> move(Book b, String command) => [
        command, b.id, '--revision', b.s.revision(b.id), //
      ];

      final b = await manuscript(runner: bound);
      await refused(
        Book(bound),
        [
          'create',
          '--kind',
          'chapter',
          '--summary',
          'Edition',
          '--text-file',
          '-',
        ],
        text:
            '# ${b.item.title}\n\n'
            '${b.item.sections.entries.map((s) => '## ${s.key}\n\n${s.value}\n').join('\n')}',
      );
      await refused(b, move(b, 'issue'));
      await b.move('issue');
      final whole = b.s.snapshot();
      b.s.store.rows.removeLast();
      // Repair needs no new text for the parent, so a strict codec still
      // completes the release before it refuses the move itself.
      await refused(
        b,
        move(b, 'pause'),
        after: strict == 'codec' ? whole : null,
      );
    });
  }

  test('a runner without limits decides for a codec that allows one', () async {
    final bound = await compileBook(yaml: press()) as ConfiguredWorkflowRunner;
    final codec = _HostCodec(bound.codec.workflow, _oneScene(bound));
    final b = await manuscript(runner: bound);

    final built = _build(b.item, bound, codec: codec);
    expect(built.error?.toJson(), isNull);
    expect(built.children.map((c) => c.title), ['First.', 'Last.']);

    await b.move('issue');
    b.s.store.rows.removeLast();
    final repaired = reconstructPendingChildren(
      analyzeGraph(b.s.store.rows, codec, registry: bound.registry),
      b.id,
    );
    expect(repaired.errors.map((d) => d.toJson()), isEmpty);
    expect(repaired.missingChildren.map((c) => c.title), ['Last.']);
  });

  test('a module cannot change a receipt after it returns it', () async {
    final b = await manuscript();
    final nested = <Object?>['kept'];
    final stamp = _Stamp();
    final kept = <String, Object?>{'children': nested, 'stamp': stamp};
    final built = _build(
      b.item,
      b.runner as ConfiguredWorkflowRunner,
      change: (p) => _with(p, seal: (creator, at, entries) => kept),
    );
    nested.clear();
    kept.clear();
    stamp.value = 2;
    expect(jsonDecode(jsonEncode(built.receipt)), {
      'children': ['kept'],
      'stamp': 1,
    });
  });

  for (final (label, rule, listed) in [
    ('no children', 'release.missing_receipt', (List<Fields> all) => null),
    ('another order', null, (List<Fields> all) => all.reversed.toList()),
  ]) {
    test('a receipt with $label stops the release before any write', () async {
      final bound =
          await compileBook(yaml: press()) as ConfiguredWorkflowRunner;
      final runner = ConfiguredWorkflowRunner(
        codec: _HostCodec(bound.codec.workflow, bound.registry),
        registry: _changed(
          bound,
          (p) => _with(
            p,
            seal: (creator, at, entries) => {
              'at': at,
              'children': ?listed([
                for (final e in entries) {'id': e.id, 'digest': e.digest},
              ]),
            },
          ),
        ),
      );
      final b = await manuscript(runner: bound);
      await _refusesRelease(b, runner, ordinary: rule);
    });
  }

  test('a replay check cannot change the stored receipt', () async {
    final kept = <Fields>[];
    final b = await manuscript(
      runner: await loadWorkflow(
        project: source(
          '${press(actions: '    guards: [{id: audit, name: audit}]\n')}'
          'modules: [cycles, default, audit]\n',
        ),
        modules: [
          InternalWorkflowModule(
            id: 'audit',
            internalChecks: {
              'audit': RegisteredCheck(
                replay: (ctx) {
                  if (ctx.event['release'] case final Fields receipt) {
                    kept.add(receipt);
                  }
                  return null;
                },
              ),
            },
          ),
        ],
      ),
    );
    await b.move('issue');
    String stored() => b.runner.codec.encode(b.s.store.rows.first.item);
    final before = stored();
    expect(kept, isNotEmpty);
    for (final receipt in kept) {
      final children = receipt['children'] as List;
      for (final change in [
        (children.first as Map).clear,
        children.clear,
        receipt.clear,
      ]) {
        try {
          change();
        } on UnsupportedError {
          // A frozen value refuses the change.
        }
      }
    }
    expect(stored(), before);
  });

  for (final (label, field, reason, change)
      in <(String, String, String, ChildProduction Function(ChildProduction))>[
        (
          'a draft list that empties itself',
          'Scenes',
          '',
          (p) => _with(
            p,
            derive: (source, actor, codec) => (
              error: null,
              drafts: _ReadOnce([...p.derive(source, actor, codec).drafts]),
            ),
          ),
        ),
        (
          'an unknown target format',
          'Scenes',
          '"proof" records of format 999',
          (p) => _with(p, targetFormat: 999),
        ),
        (
          'a receipt of Dart records',
          'release',
          '',
          (p) => _with(
            p,
            seal: (creator, at, entries) => {'at': at, 'children': entries},
          ),
        ),
        (
          'a structured error from the receipt',
          'release',
          'No ink.',
          (p) => _with(
            p,
            seal: (creator, at, entries) => throw SectionDiagnosticException(
              const Diagnostic(
                location: 'elsewhere',
                field: 'x',
                rule: 'x',
                reason: 'No ink.',
                repair: 'x',
              ),
            ),
          ),
        ),
      ]) {
    test('$label stops the release', () async {
      final bound =
          await compileBook(yaml: press()) as ConfiguredWorkflowRunner;
      await _refusesRelease(
        await manuscript(runner: bound),
        ConfiguredWorkflowRunner(
          codec: _HostCodec(bound.codec.workflow, bound.registry),
          registry: _changed(bound, change),
        ),
        field: field,
        reason: reason,
      );
    });
  }

  for (final (failing, fault) in [
    ([2], 'throws'),
    ([3], 'throws'),
    ([4], 'throws'),
    ([5], 'throws'),
    ([5], 'changes its output'),
    ([2, 5], 'changes its output'),
  ]) {
    test('a codec that $fault at encode $failing stops the release', () async {
      final bound = await compileBook(yaml: press());
      final runner = faulty(bound, (item, n, text) {
        if (item.fields['kind'] == 'proof' && failing.contains(n)) {
          return fault == 'throws'
              ? throw StateError('unavailable')
              : '$text\n';
        }
        return text;
      });
      final second = fault == 'throws' && failing.first == 2;
      await _refusesRelease(
        await manuscript(runner: bound),
        runner,
        field: second ? 'Scenes' : 'release',
        reason: second ? 'Generated record 1: ' : '',
      );
    });
  }

  test('a codec that cannot hash a record again stops the release', () async {
    final bound = await compileBook(yaml: press()) as ConfiguredWorkflowRunner;
    await _refusesRelease(
      await manuscript(runner: bound),
      ConfiguredWorkflowRunner(
        codec: _HashCodec(bound),
        registry: bound.registry,
      ),
      field: 'Scenes',
      reason: 'Generated record 1: ',
    );
  });

  for (final fault in ['a long bullet', 'a missing target setting']) {
    for (final count in [1, 2, 3]) {
      test('repair of two records from $count bullets with $fault', () async {
        final b = await manuscript();
        await b.move('issue');
        final parent = b.s.store.rows.first;
        final long = fault == 'a long bullet';
        parent.item.sections['Scenes'] = [
          for (var i = 1; i <= count; i++)
            '- simple | ${long && i == 1 ? 'x' * 241 : 'Scene $i.'}',
        ].join('\n');
        final yaml = press();
        final runner = await compileBook(
          yaml: long
              ? yaml
              : yaml.replaceFirst('        ratingField: weight\n', ''),
        ) as ConfiguredWorkflowRunner;
        final repaired = reconstructPendingChildren(
          analyzeGraph([parent], runner.codec, registry: runner.registry),
          b.id,
        );
        expect(repaired.missingChildren, isEmpty);
        expect(repaired.errors.first.rule, switch (count) {
          2 => 'release.derivation_failed',
          _ => 'release.count_mismatch',
        });
        if (count != 2) {
          expect(
            repaired.errors.first.reason,
            endsWith(
              'records 2 children, but the workflow generated $count drafts.',
            ),
          );
        }
      });
    }
  }

  test('the registry of the runner checks the repair', () async {
    final bound = await compileBook(yaml: press()) as ConfiguredWorkflowRunner;
    final plain = buildRegistryForModules([
      InternalWorkflowModule(
        id: 'plain',
        internalFormatPolicy: (view, kind, version) =>
            (limits: const {}, production: null),
      ),
    ]);
    final b = await manuscript(
      runner: ConfiguredWorkflowRunner(
        codec: _HostCodec(bound.codec.workflow, plain),
        registry: bound.registry,
      ),
    );
    await b.move('issue');
    expect(b.s.store.rows, hasLength(3));
  });

  for (final count in [0, 1, 3]) {
    test('repair refuses a producer that now drafts $count of two', () async {
      final bound =
          await compileBook(yaml: press()) as ConfiguredWorkflowRunner;
      final b = await manuscript(runner: bound);
      await b.move('issue');
      final registry = _changed(
        bound,
        (p) => _with(
          p,
          derive: (source, actor, codec) {
            final drafts = p.derive(source, actor, codec).drafts;
            return (
              error: count > 0
                  ? null
                  : const Diagnostic(
                      location: 'x',
                      rule: 'record.format',
                      reason: 'No ink.',
                      repair: 'x',
                    ),
              drafts: [...drafts, ...drafts].take(count).toList(),
            );
          },
        ),
      );
      final repaired = reconstructPendingChildren(
        analyzeGraph(
          [b.s.store.rows.first],
          MarkdownCodec(workflow: bound.codec.workflow),
          registry: registry,
        ),
        b.id,
      );
      expect(repaired.missingChildren, isEmpty);
      expect(repaired.errors.map((d) => d.rule), [
        count > 0 ? 'release.count_mismatch' : 'release.derivation_failed',
      ]);
    });
  }

  test(
    'a refused section names the source and the number of the record',
    () async {
      final b = await manuscript(
        runner: faulty(await compileBook(yaml: press()), (item, n, text) {
          if (item.title != 'Last.') return text;
          throw SectionDiagnosticException(
            Diagnostic(
              location: idOf(item),
              field: 'Desk',
              rule: 'desk.closed',
              reason: 'The desk is closed.',
              repair: 'Open the desk.',
              extra: const {'line': 3},
            ),
          );
        }),
      );
      final result = await b.move('issue', code: 1);
      expect(rows(jsonDecode(result.out) as Fields, 'errors'), [
        {
          'location': b.id,
          'field': 'Desk',
          'rule': 'desk.closed',
          'reason': 'Generated record 2: The desk is closed.',
          'repair': 'Open the desk.',
          'line': 3,
        },
      ]);
    },
  );

  for (final preview in [true, false]) {
    test('an accepted plan reports why a task cannot be encoded, '
        'preview=$preview', () async {
      final c = await proposalScene(input: brief(hit: 'components'));
      await releaseWork(c);
      expect(c.status, 'passed');
      var ready = preview;
      c.s.answer = 'accept ${c.id}';
      c.s.duringPrompt = () => ready = true;
      final runner = faulty(c.s.runner, (item, n, text) {
        if (!ready || item.fields['kind'] != 'task') return text;
        throw const FormatException('unavailable');
      });
      final before = c.s.snapshot();
      final result = await command(runner, c.s.store, c.s, [
        ...publish(c, accept: true),
        if (preview) '--dry-run',
      ]);
      expect(ready, isTrue);
      expect(c.s.snapshot(), before);
      final errors = rows(jsonDecode(result.out) as Fields, 'errors');
      expect(errors, hasLength(1), reason: result.out);
      expect(
        errors.single,
        allOf(
          containsPair('location', c.id),
          containsPair('rule', 'record.format'),
          containsPair('reason', 'Generated record 1: unavailable'),
        ),
      );
    });
  }

  // A default text would release tasks that earlier versions cannot repair.
  test('a default text does not replace criteria of the source', () async {
    final b = await manuscript(
      yaml: press()
          .replaceFirst(
            'name: Checks, shape: bulletList, role: criteria',
            'name: Checks, shape: bulletList',
          )
          .replaceFirst(
            'name: QA, shape: bulletList, role: criteria',
            'name: QA, shape: bulletList, role: criteria, defaultText: "- Ask."',
          ),
    );
    final result = await b.move('issue', code: 1);
    expect(
      rows(jsonDecode(result.out) as Fields, 'errors').single,
      allOf(
        containsPair('location', b.id),
        containsPair('field', 'Scenes'),
        containsPair('rule', 'record.format'),
        containsPair('missing', 'criteria'),
      ),
    );
    expect(b.s.store.rows, hasLength(1));
  });

  group('a Dart format path', () {
    late ConfiguredWorkflowRunner r;
    late KindSpec k;
    setUp(() async {
      r = await compileBook(yaml: _rated) as ConfiguredWorkflowRunner;
      k = r.codec.workflow.kinds['chapter']!;
    });
    Workflow book(
      KindSpec chapter,
      Map<String, Map<String, Object?>> settings,
    ) => host(
      r.codec.workflow,
      kinds: {'chapter': chapter},
      slots: {'default': settings},
    );

    test('is refused when a base shares the ID and number of an override', () {
      final prose = [
        for (final s in k.sections)
          if (s.id != 'story') s,
      ];
      final chapter = _chapter(
        k,
        2,
        'chapter-v1',
        sections: prose,
        versions: {2: _chapter(k, 2, 'chapter-v1')},
      );
      r.registry.validateWorkflow(book(chapter, {}));
      expect(
        () => r.registry.validateWorkflow(
          book(chapter, {
            'maxWork': {v1Path: 1},
          }),
        ),
        configError('modules.invalid_value', [v1Path, 'maxWork']),
      );
    });

    test('names one reachable format, in validation and in use', () {
      const ids = [null, '', ' ', 'null', 'chapter-v1', 'chapter-v2'];
      var accepted = 0;
      for (final baseId in ids) {
        for (final overrideId in ids) {
          for (final baseNumber in [null, 1, 2]) {
            for (final key in [1, 2]) {
              for (final id in ids.nonNulls) {
                final w = book(
                  _chapter(
                    k,
                    baseNumber,
                    baseId,
                    versions: {key: _chapter(k, key, overrideId)},
                  ),
                  {
                    'maxWork': {'kinds[id=chapter].formats[id=$id]': 1},
                  },
                );
                final named = [
                  for (final version in [1, 2])
                    if (w.resolveKind('chapter', version)?.formatId == id)
                      version,
                ];
                final reason =
                    'base=$baseId/$baseNumber override=$overrideId/$key path=$id';
                if (id.trim().isEmpty || named.length != 1) {
                  expect(
                    () => r.registry.validateWorkflow(w),
                    configError('modules.invalid_value', ['maxWork']),
                    reason: reason,
                  );
                  continue;
                }
                accepted++;
                r.registry.validateWorkflow(w);
                expect(
                  [
                    for (final version in [1, 2])
                      if (w.resolveKind('chapter', version) case final kind?
                          when r.registry
                              .formatPolicyFor(w, kind, version)!
                              .limits
                              .isNotEmpty)
                        version,
                  ],
                  named,
                  reason: reason,
                );
              }
            }
          }
        }
      }
      expect(accepted, greaterThan(0));
    });

    test('names the setting when the format has no rated section', () {
      final w = book(_chapter(k, 1, 'chapter-v1', sections: const []), {
        'generatedChildKind': {v1Path: 'chapter'},
        'generatedChildFormat': {v1Path: 1},
      });
      final derived = r.registry
          .formatPolicyFor(w, w.kinds['chapter']!, 1)!
          .production!
          .derive(
            (fields: {'id': first}, title: '', sections: const {}),
            const ActorPair(owner, null),
            MarkdownCodec(workflow: w),
          );
      expect(derived.drafts, isEmpty);
      expect(
        derived.error!.toJson(),
        allOf(
          containsPair('location', first),
          containsPair('field', 'generatedChildKind'),
          containsPair('rule', 'record.format'),
          containsPair('missing', 'ratedBulletList'),
        ),
      );
    });

    test('gives a format without an ID no settings', () {
      for (final id in [null, '', ' ']) {
        final w = book(
          _chapter(k, 1, id, versions: {2: _chapter(k, 2, 'null')}),
          {
            'maxWork': {'kinds[id=chapter].formats[id=null]': 1},
          },
        );
        r.registry.validateWorkflow(w);
        FormatPolicy? policy(int version) => r.registry.formatPolicyFor(
          w,
          w.resolveKind('chapter', version)!,
          version,
        );
        expect(policy(1)!.limits, isEmpty);
        expect(policy(2)!.limits['story'], (min: null, max: 1));
      }
    });

    test('cannot generate a kind with a blank name', () {
      final w = host(
        r.codec.workflow,
        kinds: {
          'chapter': _chapter(k, 1, 'chapter-v1', children: {' '}),
          ' ': _chapter(k, 1, 'blank-v1', sections: const []),
        },
        slots: {
          'default': {
            'generatedChildKind': {v1Path: ' '},
            'generatedChildFormat': {v1Path: 1},
          },
        },
      );
      expect(
        () => r.registry.validateWorkflow(w),
        configError('modules.invalid_value', [v1Path, 'generatedChildKind']),
      );
    });
  });
}
