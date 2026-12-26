@Timeout(Duration(minutes: 5))
library;

import 'dart:collection' show MapView;
import 'dart:io' show Directory;

import 'package:dandori/src/cli.dart' show runCli;
import 'package:dandori/src/code_review.dart' show replayCodeReviewAcceptance;
import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;
import 'package:dandori/src/core/checks.dart'
    show
        CheckRegistry,
        FormatPolicy,
        InternalWorkflowModule,
        ReplayCheckContext,
        SnapshotCheckContext,
        buildRegistryForModules;
import 'package:dandori/src/core/workflow.dart' show KindSpec;
import 'package:dandori/src/graph.dart' show analyzeGraph, indexChildClaims;
import 'package:dandori/src/guarded_commit.dart'
    show guardedCommands, reconstructPendingChildren;
import 'package:dandori/src/integrity.dart' show assertRecordIntegrity;
import 'package:dandori/src/modules/default/shipped_modules.dart'
    show shippedCyclesModule, shippedDefaultModule;
import 'package:dandori/src/prime.dart' show primeSessionFallbackLine;
import 'package:dandori/src/store.dart' show MarkdownStore;

import 'support/readable_store.dart' show inStore, plans;
import 'support/seam_receipts.dart';

const _draftId = 'c-22222222222222222222222222222222';
const _editedId = 'c-33333333333333333333333333333333';
const _otherId = 'c-44444444444444444444444444444444';

/// Counts the reads of receipts and makes chosen ones throw.
class _Reads {
  _Reads({this.failAt, this.permanent = false, this.only});
  final int? failAt;
  final bool permanent;

  /// Count and fail the reads of this parent alone.
  final String? only;
  int count = 0;
  final failed = <String>{};
  void Function()? onFailure;

  void add(String id) {
    if (only != null && id != only) return;
    count++;
    final at = failAt;
    if (at == null || (permanent ? count < at : count != at)) return;
    if (failed.isEmpty) onFailure?.call();
    failed.add(id);
    throw StateError('reader unavailable');
  }
}

/// [of] with the same producer, but every read of a receipt goes through
/// [reads] first. [evidence] renames the key that holds the receipt.
ConfiguredWorkflowRunner _watched(
  ConfiguredWorkflow of,
  _Reads reads, {
  bool shipped = false,
  String? evidence,
}) {
  final runner = of as ConfiguredWorkflowRunner;
  final w = runner.codec.workflow;
  FormatPolicy policyOf(ModuleWorkflowView _, KindSpec kind, int version) {
    final policy = runner.registry.formatPolicyFor(w, kind, version)!;
    final p = policy.production;
    if (p == null) return policy;
    return (
      limits: policy.limits,
      production: (
        targetKind: p.targetKind,
        targetFormat: p.targetFormat,
        evidenceKey: evidence ?? p.evidenceKey,
        sourceField: p.sourceField,
        requiresEvidence: p.requiresEvidence,
        derive: p.derive,
        seal: p.seal,
        receipts: (
          read: (id, events) {
            reads.add(id);
            return p.receipts.read(id, events);
          },
          validateParent: p.receipts.validateParent,
          incomplete: p.receipts.incomplete,
          pendingKey: p.receipts.pendingKey,
          pendingLabel: p.receipts.pendingLabel,
        ),
      ),
    );
  }

  final d = shippedDefaultModule;
  final CheckRegistry registry = buildRegistryForModules([
    if (shipped) ...[
      shippedCyclesModule,
      InternalWorkflowModule(
        id: d.id,
        fragments: d.fragments,
        sectionValidators: d.sectionValidators,
        internalLockedRecordChecks: d.internalLockedRecordChecks,
        internalWorkflowValidators: d.internalWorkflowValidators,
        internalFormatPolicy: policyOf,
        internalDescriptions: d.internalDescriptions,
        internalPrimeRules: d.internalPrimeRules,
        internalChecks: d.internalChecks,
        internalReadSteps: d.internalReadSteps,
      ),
    ] else
      InternalWorkflowModule(id: 'watched', internalFormatPolicy: policyOf),
  ]);
  return ConfiguredWorkflowRunner(
    codec: CoreMarkdownCodec(
      workflow: w,
      boundRegistry: registry,
      // The store replays each record while it loads it.
      validateRecord: (item, codec, {String? planOwner}) =>
          assertRecordIntegrity(
            item,
            codec,
            planOwner: planOwner,
            registry: registry,
          ),
      sectionValidators: (runner.codec as CoreMarkdownCodec).sectionValidators,
    ),
    registry: registry,
  );
}

/// A released chapter without its last proof, and one draft or the [edited]
/// chapters, which are complete. Closing a chapter needs its proofs, or
/// pausing it does when [gated] is set.
Future<Book> _press({
  List<String> edited = const [],
  bool gated = false,
}) async {
  const pause = '{id: pause, from: ready, to: paused}';
  final yaml = chapterWorkflow(true)
      .replaceFirst(
        gated ? pause : '    command: close',
        gated ? pause.replaceFirst('}', ', gates: [kids]}') : '    command: close\n    guards: [{id: kids, name: parentChildrenComplete}]',
      )
      .replaceFirst(
        'loops:',
        gated
            ? 'gates:\n  - {id: kids, checks: [{id: kids, name: parentChildrenComplete}]}\nloops:'
            : 'loops:',
      )
      .replaceFirst(
        'status: delivered, terminal: true',
        'status: delivered, terminal: true, role: done',
      );
  final b = Book(
    await compileBook(yaml: yaml),
    session: (await edition(true)).s,
  );
  b.s.store.rows.removeLast();
  if (edited.isEmpty) {
    await _step(b, _create, text: _manuscript, nextId: (_) => _draftId);
  }
  var proofs = 0;
  for (final id in edited) {
    await _step(b, _create, text: _manuscript, nextId: (_) => id);
    await _step(
      b,
      _on(b, 'issue', id),
      nextId: (_) => 'f-${'5' * 31}${proofs++}',
    );
  }
  final codec = b.runner.codec;
  for (final (at, row) in b.s.store.rows.indexed.toList()) {
    if (!edited.contains(idOf(row.item))) continue;
    b.s.store.rows[at] = codec.decode(
      codec
          .encode(row.item)
          .replaceFirst('- Verify ink.', '- Verify ink twice.'),
      allowDraftEdits: true,
    );
  }
  return b;
}

final _manuscript =
    '# Other\n\n## Scenes\n\n- simple | One.\n- simple | Two.\n\n'
    '## Outline\n\n${design()}\n\n## Checks\n\n- Verify ink.\n';
const _create = [
  'create',
  '--kind',
  'chapter',
  '--person',
  owner,
  '--summary',
  'Other',
  '--text-file',
  '-',
];
List<String> _on(Book b, String command, String id) => [
  command,
  id,
  '--person',
  owner,
  '--revision',
  b.s.revision(id),
];

/// Sets [b] up. The missing proof stays missing, as an interruption leaves it.
Future<void> _step(
  Book b,
  List<String> args, {
  String text = '',
  String Function(String)? nextId,
}) async {
  final pending = b.s.store.rows.toList();
  b.s.store.rows.removeWhere(
    (r) => [chapterId, proofA, proofB].contains(idOf(r.item)),
  );
  final kept = pending.where((r) => !b.s.store.rows.contains(r)).toList();
  final out = await command(
    b.runner,
    b.s.store,
    b.s,
    args,
    text: text,
    split: true,
    nextId: nextId,
  );
  expect(out.code, 0, reason: out.out);
  b.s.store.rows.insertAll(0, kept);
}

/// The errors of [result]. Each one about a receipt must say what went wrong.
List<(Object?, Object?, Object?)> _errors(Result result) {
  final errors = rows(jsonDecode(result.out) as Fields, 'errors');
  for (final e in errors.where((e) => e['field'] == 'release')) {
    expect(e['reason'], endsWith('Bad state: reader unavailable'));
  }
  return [for (final e in errors) (e['rule'], e['location'], e['field'])];
}

/// The parents of a successful [result] that it warns about.
List<Object?> _warned(Result result) {
  final all = (jsonDecode(result.out) as Fields)['warnings'] ?? const [];
  return [
    for (final w in (all as List).cast<Fields>())
      if (w['rule'] == 'record.format' && w['field'] == 'release')
        w['location'],
  ];
}

Set<(Object?, Object?, Object?)> _unread(Iterable<String> parents) => {
  for (final id in parents) ('record.format', id, 'release'),
};

class _WatchedReceiptMap extends MapView<String, Object?> {
  _WatchedReceiptMap(super.map, this.id, this.reads);
  final String id;
  final _Reads reads;

  @override
  Iterable<MapEntry<String, Object?>> get entries {
    reads.add(id);
    return super.entries;
  }
}

Store _watchedStore(List<Stored> rows, String id, _Reads reads) {
  final store = Session().store;
  for (final row in rows) {
    if (idOf(row.item) != id) {
      store.rows.add(row);
      continue;
    }
    final wrapped = [
      for (final event in history(row.item))
        if (event['release'] case final Map<String, Object?> release)
          {...event, 'release': _WatchedReceiptMap(release, id, reads)}
        else
          event,
    ];
    store.rows.add((
      revision: row.revision,
      changed: row.changed,
      item: (
        title: row.item.title,
        fields: {...row.item.fields, 'history': wrapped},
        sections: row.item.sections,
      ),
    ));
  }
  return store;
}

/// Lets another writer in before the second lock.
class _Between implements Store {
  _Between(this.inner, this.other);
  final Store inner;
  final Future<void> Function() other;
  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) async {
    await other();
    return inner.locked(use);
  }
}

void main() {
  final commands =
      <String, ({List<String> Function(Book) args, String? only, int writes})>{
        'check': (args: (_) => ['check'], only: null, writes: 0),
        'list': (args: (_) => ['list'], only: null, writes: 0),
        // Another parent does not affect what show prints.
        'show': (args: (b) => ['show', chapterId], only: chapterId, writes: 0),
        'next': (args: (_) => ['next'], only: null, writes: 0),
        'prime': (
          args: (_) => ['prime', '--person', owner],
          only: null,
          writes: 0,
        ),
        // The writing commands first create the missing proof.
        'create': (args: (_) => _create, only: null, writes: 2),
        'issue': (
          args: (b) => _on(b, 'issue', _draftId),
          only: null,
          writes: 4,
        ),
        'pause': (
          args: (b) => _on(b, 'pause', chapterId),
          only: null,
          writes: 2,
        ),
        'import': (
          args: (_) => ['import', _editedId, '--person', owner],
          only: null,
          writes: 2,
        ),
      };
  for (final MapEntry(key: name, value: (:args, :only, :writes))
      in commands.entries) {
    for (final split in [false, if (writes > 0) true]) {
      test(
        '$name ${split ? 'with split publication ' : ''}stops at each failed read',
        () async {
          final b = await _press(edited: [if (name == 'import') _editedId]);
          final before = b.s.store.rows.toList();
          Future<(Result, _Reads, int)> run(_Reads reads) async {
            final session = Session()..now = b.s.now;
            final store = session.store..rows.addAll(before);
            final Result result;
            var published = 0;
            var ids = 0;
            reads.onFailure = () => published = store.writes;
            result = await command(
              _watched(b.runner, reads),
              store,
              session,
              args(b),
              text: _manuscript,
              split: split,
              nextId: (prefix) => '$prefix-${'6' * 31}${ids++}',
            );
            for (final row in store.rows) {
              expect(
                history(row.item).where((e) => e.containsKey('release')),
                hasLength(lessThan(2)),
              );
            }
            if (reads.failed.isEmpty) return (result, reads, store.writes);
            expect(store.writes, published, reason: 'It wrote after the error');
            return (result, reads, published);
          }

          final (good, all, written) = await run(_Reads(only: only));
          expect(good.code, 0, reason: good.out);
          expect(written, writes);
          expect(all.count, greaterThan(1));
          for (final permanent in [false, true]) {
            for (var n = 1; n <= all.count; n++) {
              final reads = _Reads(failAt: n, permanent: permanent, only: only);
              final (result, _, published) = await run(reads);
              final reason =
                  'read $n${permanent ? ' and later' : ''}: ${result.out}';
              if (writes > 0 && published == writes) {
                // The command had done its work.
                expect(result.code, 0, reason: reason);
                expect(
                  _warned(result),
                  unorderedEquals(reads.failed),
                  reason: reason,
                );
                continue;
              }
              expect(result.code, 1, reason: reason);
              expect(
                _errors(result),
                unorderedEquals(_unread(reads.failed)),
                reason: reason,
              );
            }
          }
        },
      );
    }
  }

  test('list reports every parent it cannot read', () async {
    final b = await _press();
    // The graph is built, then the index reads both parents again.
    final reads = _Reads(failAt: 3, permanent: true);
    final out = await Book(
      _watched(b.runner, reads),
      session: b.s,
    ).run(['list'], code: 1);
    expect(reads.failed, {chapterId, _draftId});
    expect(_errors(out), unorderedEquals(_unread(reads.failed)));
  });

  test('list reports each failed read of an invalid graph', () async {
    final b = await _press(edited: [_editedId]);
    Future<Result> run(_Reads reads) =>
        Book(_watched(b.runner, reads), session: b.s).run(['list'], code: 1);
    final all = _Reads();
    final known = _errors(await run(all));
    expect(known, isNotEmpty);
    for (var n = 1; n <= all.count; n++) {
      final reads = _Reads(failAt: n);
      final out = await run(reads);
      expect(
        _errors(out),
        unorderedEquals({...known, ..._unread(reads.failed)}),
        reason: 'read $n',
      );
    }
  });

  test('show answers while only an unrelated parent cannot be read', () async {
    final b = await _press();
    Future<String> show(_Reads reads) async => (await Book(
      _watched(b.runner, reads),
      session: b.s,
    ).run(['show', _draftId])).out;
    final reads = _Reads(failAt: 1, permanent: true, only: chapterId);
    expect(await show(reads), await show(_Reads()));
    expect(reads.failed, {chapterId});
  });

  test('an import beside another edit reports each failed read', () async {
    final b = await _press(edited: [_editedId, _otherId]);
    final before = b.s.store.rows.toList();
    Future<Result> run(_Reads reads) => Book(
      _watched(b.runner, reads),
      session: b.s,
    ).run(['import', _editedId, '--person', owner], code: 1);

    final all = _Reads(only: chapterId);
    expect(_errors(await run(all)).toSet(), {
      ('seal.unimported_edits', _otherId, 'seal'),
    });
    for (var n = 1; n <= all.count; n++) {
      final result = await run(_Reads(failAt: n, only: chapterId));
      expect(_errors(result), [
        ('record.format', chapterId, 'release'),
      ], reason: 'read $n');
    }
    expect(b.s.store.rows, before);
  });

  test('a failed read after a repair leaves the index current', () async {
    final b = await _press();
    final codec = b.runner.codec;
    Future<(Result, int)> run(_Reads reads) async {
      late Result result;
      await inStore((root) async {
        for (final row in b.s.store.rows) {
          final parent = row.item.fields['parent'];
          final id = idOf(row.item);
          root.put(
            parent == null
                ? '$plans/$id/plan.md'
                : '$plans/$parent/proofs/$id.md',
            codec.encode(row.item),
          );
        }
        final files = root.files().length;
        Future<Result> on(ConfiguredWorkflow runner, List<String> args) =>
            runner.run(
              [...args, '--json'],
              store: MarkdownStore(root.root.path, codec: runner.codec),
              now: () => b.s.now,
              terminal: b.s,
              readText: (_) async => const [],
            );
        final parent = codec.encode(b.s.item(chapterId));
        result = await on(_watched(b.runner, reads), [
          ...['pause', chapterId, '--person', owner],
          ...['--revision', codec.sha256Hex(parent)],
        ]);
        final repaired = root.files().length > files;
        if (repaired) {
          final checked = await on(b.runner, ['check']);
          expect(checked.code, 0, reason: checked.out);
          expect(jsonDecode(checked.out), isNot(contains('warnings')));
        }
      });
      return (result, reads.count);
    }

    final (good, count) = await run(_Reads(only: chapterId));
    expect(good.code, 0, reason: good.out);
    for (var n = 1; n <= count; n++) {
      final (result, _) = await run(_Reads(failAt: n, only: chapterId));
      if (result.code == 0) {
        expect(_warned(result), [chapterId], reason: 'read $n');
        continue;
      }
      expect(_errors(result), [
        ('record.format', chapterId, 'release'),
      ], reason: 'read $n');
    }
  });

  test('a failed read of the second parent alone stops a write', () async {
    final b = await _press();
    final other = change(b.s.item(_draftId), fields: {'id': _otherId});
    final codec = b.runner.codec;
    b.s.store.rows.add(codec.decode(codec.encode(other)));
    final reads = _Reads(failAt: 1, only: _otherId);
    final broken = Book(_watched(b.runner, reads), session: b.s);
    final out = await broken.run(_on(b, 'pause', chapterId), code: 1);
    expect(_errors(out), [('record.format', _otherId, 'release')]);
  });

  test('a failed read for the parent hint does not undo the write', () async {
    final b = Book(
      (await _press(gated: true)).runner,
      session: (await edition(true)).s,
    );
    await b.run(_on(b, 'deliver', proofA));
    final all = _Reads();
    Future<Result> deliver(_Reads reads) {
      final s = Session()..now = b.s.now;
      s.store.rows.addAll(b.s.store.rows);
      return Book(
        _watched(b.runner, reads),
        session: s,
      ).run(_on(b, 'deliver', proofB));
    }

    expect(data(await deliver(all)), contains('parent'));
    // The graph after the write reads it, and then the hint does.
    for (final n in [all.count - 1, all.count]) {
      final out = await deliver(_Reads(failAt: n));
      expect(data(out)['status'], 'delivered');
      expect(data(out), isNot(contains('parent')), reason: 'read $n');
      expect(_warned(out), [chapterId], reason: 'read $n');
    }
  });

  group('after a write, with two other parents to read,', () {
    late Book b;
    late int count;
    Future<Result> deliver(_Reads reads) {
      final s = Session()..now = b.s.now;
      s.store.rows.addAll(b.s.store.rows);
      return Book(
        _watched(b.runner, reads),
        session: s,
      ).run(_on(b, 'deliver', proofB));
    }

    setUp(() async {
      b = Book(
        (await _press(gated: true)).runner,
        session: (await edition(true)).s,
      );
      await b.run(_on(b, 'deliver', proofA));
      await _step(b, _create, text: _manuscript, nextId: (_) => _draftId);
      final all = _Reads();
      expect(data(await deliver(all)), contains('parent'));
      count = all.count;
    });

    test('the hint for a healthy parent stays', () async {
      // The last read of the draft is in the graph after the write.
      final draft = _Reads(only: _draftId);
      final good = data(await deliver(draft));
      final reads = _Reads(failAt: draft.count, only: _draftId);
      final out = await deliver(reads);
      expect(reads.failed, {_draftId});
      expect(_warned(out), [_draftId]);
      expect(data(out), good);
    });

    test('each unreadable parent has its own warning', () async {
      // That graph reads both parents, and then the hint reads one.
      final reads = _Reads(failAt: count - 2, permanent: true);
      final out = await deliver(reads);
      expect(reads.failed, {chapterId, _draftId});
      expect(_warned(out), unorderedEquals(reads.failed));
    });
  });

  test('an ordinary replay error is an unmet guard', () async {
    final b = await edition(true);
    b.s.store.rows[0] = saved(change(b.item, fields: {'status': 'paused'}));
    final graph = graphOf(b);
    final unmet = graph.registry.lookup('structuralValid').snapshot!(
      SnapshotCheckContext(graph: graph, id: b.id, action: 'x'),
    );
    expect((unmet?.rule, unmet?.location), ('record.format', b.id));
  });

  test('the drift hint has the time of the event', () async {
    final c = await released();
    const sealed = '2020-02-20T20:20:20Z';
    final item = altered(c.s.item(c.id), (r) => r['at'] = sealed);
    final other = await loadWorkflow(
      patches: [
        layer(
          '  - {op: set, path: "kinds[id=change].formats[id=change-v1].acceptanceMinimum", value: medium}',
        ),
      ],
    );
    final graph = analyzeGraph([saved(item)], other.codec);
    final errors = reconstructPendingChildren(graph, c.id).errors;
    expect(errors.map((e) => e.rule), [
      'release.digest_mismatch',
      'release.source_drift',
    ]);
    final event = c.events.last['at'] as String;
    for (final (error, at, not) in [
      (errors.first, sealed, event),
      (errors.last, event, sealed),
    ]) {
      for (final text in [error.reason, error.repair]) {
        expect(text, allOf(contains(at), isNot(contains(not))));
      }
    }
  });

  test('an edited pending parent has the code of its receipt key', () async {
    final b = await probeKeys();
    editChecks(b);
    final error = (await inspectClaims(b)).blockedDiagnosticsFor(b.id)!.single;
    expect((error.rule, error.field), ('note.edited_root', 'seal'));
  });

  test('recovery errors have the code of the receipt key', () async {
    final b = await probeKeys();
    final claims = indexChildClaims(graphOf(b));
    final unrated = Book(b.runner);
    unrated.s.store.rows.add(
      saved(change(b.item, text: {'Scenes': '- Not rated.'})),
    );
    final bare = Book(await compileBook(yaml: chapterWorkflow(false)));
    bare.s.store.rows.addAll(b.s.store.rows);
    final c = await released();
    final moved = altered(
      c.s.item(c.id),
      (r) => r['at'] = '2020-02-20T20:20:20Z',
    );
    final event = history(moved).last;
    event['note'] = event.remove('release');
    final other = _watched(
      await loadWorkflow(
        patches: [
          layer(
            '  - {op: set, path: "kinds[id=change].formats[id=change-v1].acceptanceMinimum", value: medium}',
          ),
        ],
      ),
      _Reads(),
      shipped: true,
      evidence: 'note',
    );
    final graph = analyzeGraph(
      [saved(moved)],
      other.codec,
      registry: other.registry,
    );
    late Result migrate;
    await inStore((root) async {
      final codec = b.runner.codec;
      root.put('$plans/${b.id}/plan.md', codec.encode(b.item));
      migrate = await b.runner.run(
        ['migrate-store', '--person', owner, '--json'],
        store: MarkdownStore(root.root.path, codec: codec),
        now: () => b.s.now,
        terminal: b.s,
        readText: (_) async => const [],
      );
    });
    expect(
      [
        for (final e in [
          ...reconstructPendingChildren(
            graphOf(bare),
            b.id,
            index: claims,
          ).errors,
          ...reconstructPendingChildren(graphOf(unrated), b.id).errors,
          ...reconstructPendingChildren(graph, c.id).errors,
        ])
          (e.rule, e.location, e.field),
        ..._errors(migrate),
      ],
      [
        ('note.derivation_failed', b.id, 'note'),
        ('note.derivation_failed', b.id, 'note'),
        ('note.digest_mismatch', c.id, 'note'),
        ('note.source_drift', c.id, 'note'),
        ('note.pending', b.id, null),
      ],
    );
  });

  group('an approved change', () {
    late Scene c;
    setUp(() async {
      c = await ready(
        test: 'check();\n' * 120,
        extra: {'lib/scan.dart': 'call();\n' * 100},
        code: original,
      );
      await c.submit();
      c.s.answer = 'accept ${c.id}';
      await c.s.write('accept', c.id);
    });

    test('is not approved while its receipt cannot be read', () {
      final reads = _Reads(failAt: 1, permanent: true, only: c.id);
      final runner = _watched(c.s.runner, reads, shipped: true);
      final graph = analyzeGraph(
        c.s.store.rows,
        runner.codec,
        registry: runner.registry,
      );
      expect(
        [for (final d in graph.diagnostics) (d.rule, d.location, d.field)],
        [('record.format', c.id, 'release')],
      );
      expect(graph.replays[c.id]!.status, 'awaiting-code-acceptance');
    });

    test('replays without an explicit registry', () {
      final runner = c.s.runner as ConfiguredWorkflowRunner;
      final graph = analyzeGraph(
        c.s.store.rows,
        runner.codec,
        registry: runner.registry,
      );
      final item = c.s.item(c.id);
      final events = history(item);
      final at = events.lastIndexWhere((e) => e['action'] == 'accept');
      final kind = graph.kindOf(c.id);
      Diagnostic? replay(Fields acceptance, {CheckRegistry? registry}) =>
          replayCodeReviewAcceptance(
            ReplayCheckContext(
              id: c.id,
              position: at + 1,
              fieldLabel: 'history',
              action: 'accept',
              actor: const ActorPair(owner, null),
              event: {'acceptance': acceptance},
              lastAuthor: graph.replays[c.id]!.lastAuthor,
              latestPassPosition: graph.replays[c.id]!.latestPassPosition,
              latestPassLocks: graph.replays[c.id]!.latestPassLocks,
              workflow: graph.workflow,
              item: item,
              codec: runner.codec,
              kindSpec: kind,
              transition: kind.transitionFor(
                'accept',
                'awaiting-code-acceptance',
              )!,
              statusEntryPosition: at,
              state: {...graph.replays[c.id]!.state},
              registry: registry,
            ),
          );
      final report = events[at]['acceptance'] as Fields;
      final wrong = {...report, 'generatedChildren': <String>[]};
      for (final registry in [null, runner.registry]) {
        expect(replay(report, registry: registry), isNull);
        expect(
          replay(wrong, registry: registry)?.field,
          'history.report.generatedChildren',
        );
      }
      // An explicit registry wins, and this one generates no children.
      final empty = buildRegistryForModules([]);
      expect(replay(wrong, registry: empty), isNull);
    });

    for (final args in [
      ['show'],
      ['prime', '--person', owner],
    ]) {
      test('stops ${args.first} when a guard cannot read it', () async {
        final guarded = await loadWorkflow(
          comparison: c.git,
          patches: [
            layer(
              '  - {op: append, path: "transitions[id=change-v1-pass-code].guards", value: {id: revalidate, name: structuralValid}}',
            ),
          ],
        );
        Future<Result> run(_Reads reads) => command(
          _watched(guarded, reads, shipped: true),
          c.s.store,
          c.s,
          [...args, if (args.first == 'show') c.id],
        );
        final all = _Reads(only: c.id);
        final good = await run(all);
        expect(good.code, 0, reason: good.out);
        for (var n = 1; n <= all.count; n++) {
          final out = await run(_Reads(failAt: n, only: c.id));
          expect(out.code, 1, reason: 'read $n: ${out.out}');
          expect(_errors(out), _unread([c.id]), reason: 'read $n');
        }
      });
    }

    group('native prime through runCli', () {
      late Directory scratch;
      setUp(() async {
        scratch = await Directory.systemTemp.createTemp(
          'dandori-prime-cli-receipt-',
        );
      });
      tearDown(() async {
        if (scratch.existsSync()) {
          await scratch.delete(recursive: true);
        }
      });

      Future<Result> runNativePrime(List<String> args, _Reads reads) async {
        final out = StringBuffer();
        final err = StringBuffer();
        final code = await runCli(
          args,
          workingDirectory: scratch,
          compose:
              ({
                WorkflowSource? project,
                String? projectDiskPath,
                List<WorkflowSource> patches = const [],
                List<String> patchDiskPaths = const [],
              }) => composeEffectiveWorkflow(
                project: project,
                projectDiskPath: projectDiskPath,
                patches: [
                  layer(
                    '  - {op: append, path: "transitions[id=change-v1-pass-code].guards", value: {id: revalidate, name: structuralValid}}',
                  ),
                  ...patches,
                ],
                patchDiskPaths: patchDiskPaths,
              ),
          openStore: (_) => _watchedStore(c.s.store.rows, c.id, reads),
          resolveConfigDir: () => scratch.path,
          outSink: out,
          errSink: err,
        );
        return (code: code, out: out.toString(), err: err.toString());
      }

      test('reports each failed read and keeps the session fallback', () async {
        final all = _Reads(only: c.id);
        final good = await runNativePrime([
          'prime',
          '--person',
          owner,
          '--json',
        ], all);
        expect(good.code, 0, reason: good.out);
        expect(all.count, greaterThan(1));

        for (var n = 1; n <= all.count; n++) {
          final out = await runNativePrime([
            'prime',
            '--person',
            owner,
            '--json',
          ], _Reads(failAt: n, only: c.id));
          expect(out.code, 1, reason: 'read $n: ${out.out}');
          expect(_errors(out), _unread([c.id]), reason: 'read $n');
        }

        final plain = await runNativePrime([
          'prime',
          '--person',
          owner,
        ], _Reads(failAt: all.count, only: c.id));
        expect(plain.code, 1, reason: '${plain.out}${plain.err}');
        expect(plain.err, contains(c.id));
        expect(plain.err, isNot(contains('cli.internal_error')));

        final sessionReads = _Reads(failAt: all.count, only: c.id);
        final session = await runNativePrime([
          'prime',
          '--session',
        ], sessionReads);
        expect(sessionReads.failed, {c.id});
        expect(session.code, 0, reason: '${session.out}${session.err}');
        expect(session.out, '$primeSessionFallbackLine\n');
        expect(session.err, isEmpty);
      });
    });

    test('is read when another writer adds it before the write', () async {
      final codec = c.s.runner.codec;
      final parent = c.s.item(c.id);
      final planned = await c.s.create(proposal());
      final edited = codec
          .encode(c.s.item(planned))
          .replaceFirst('## Why\n\n', '## Why\n\nSharper goal. ');
      for (final failing in [false, true]) {
        await inStore((root) async {
          root.put('$plans/$planned/plan.md', edited);
          final reads = _Reads(failAt: failing ? 1 : null, only: c.id);
          final runner = _watched(c.s.runner, reads, shipped: true);
          Store open(ConfiguredWorkflow by) =>
              MarkdownStore(root.root.path, codec: by.codec);
          late Map<String, List<int>> before;
          final out =
              await guardedCommands(
                runner,
                publicationStore: _Between(open(runner), () async {
                  await open(c.s.runner).locked((s) => s.create(parent));
                  before = root.files();
                }),
              ).run(
                [
                  'import',
                  planned,
                  ...['--person', owner, '--reason', 'Fix', '--json'],
                ],
                store: open(runner),
                now: () => c.s.now,
                terminal: c.s,
                readText: (_) async => const [],
              );
          expect(out.code, 1, reason: out.out);
          expect(reads.failed, {if (failing) c.id});
          expect(_errors(out).map((e) => e.$1), [
            failing ? 'record.format' : 'store.snapshot_changed',
          ], reason: out.out);
          expect(root.files(), before);
        });
      }
    });

    test('is reported when loading the store cannot read it', () async {
      final planned = await c.s.create(proposal());
      final codec = c.s.runner.codec;
      final edited = codec
          .encode(c.s.item(planned))
          .replaceFirst('## Why\n\n', '## Why\n\nSharper goal. ');
      Future<(Result, _Reads, bool)> run(_Reads reads, bool split) async {
        late Result result;
        late bool wrote;
        await inStore((root) async {
          for (final row in c.s.store.rows) {
            final id = idOf(row.item);
            final parent = row.item.fields['parent'];
            root.put(
              parent == null
                  ? '$plans/$id/plan.md'
                  : '$plans/$parent/tasks/$id.md',
              id == planned ? edited : codec.encode(row.item),
            );
          }
          final before = root.files();
          final runner = _watched(c.s.runner, reads, shipped: true);
          Store open() => MarkdownStore(root.root.path, codec: runner.codec);
          reads.onFailure = () => wrote = '${root.files()}' != '$before';
          result =
              await (split
                      ? guardedCommands(runner, publicationStore: open())
                      : runner)
                  .run(
                    [
                      'import',
                      planned,
                      ...['--person', owner, '--reason', 'Fix', '--json'],
                    ],
                    store: open(),
                    now: () => c.s.now,
                    terminal: c.s,
                    readText: (_) async => const [],
                  );
          if (reads.failed.isEmpty) return;
          if (!wrote) expect(root.files(), before);
        });
        return (result, reads, reads.failed.isNotEmpty && wrote);
      }

      for (final split in [false, true]) {
        final (good, all, _) = await run(_Reads(), split);
        expect(good.code, 0, reason: good.out);
        for (var n = 1; n <= all.count; n++) {
          final (result, _, wrote) = await run(_Reads(failAt: n), split);
          if (wrote) {
            // The import had finished.
            expect(result.code, 0, reason: 'read $n: ${result.out}');
            expect(_warned(result), [c.id], reason: 'read $n');
            continue;
          }
          expect(result.code, 1, reason: 'read $n: ${result.out}');
          final errors = _errors(result);
          expect(
            errors.where((e) => e == ('record.format', c.id, 'release')),
            hasLength(1),
            reason: 'read $n: ${result.out}',
          );
          // Its tasks lose their parent when the store leaves it out.
          expect(
            errors.map((e) => '${e.$1}'),
            isNot(contains(startsWith('store.'))),
            reason: 'read $n: ${result.out}',
          );
        }
      }
    });
  });
}
