@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;
import 'package:dandori/src/core/checks.dart'
    show
        ChildReceipt,
        ChildReceipts,
        InternalWorkflowModule,
        buildRegistryForModules;
import 'package:dandori/src/graph.dart' show indexChildClaims;
import 'package:dandori/src/store.dart' show DiagnosticSnapshot;

import 'support/seam_receipts.dart';

/// [b] with the shipped producer, but its receipts handled by [change].
Book _handled(Book b, ChildReceipts Function(ChildReceipts) change) {
  final runner = b.runner as ConfiguredWorkflowRunner;
  final w = runner.codec.workflow;
  final registry = buildRegistryForModules([
    InternalWorkflowModule(
      id: 'own-receipts',
      internalFormatPolicy: (_, kind, version) {
        final policy = runner.registry.formatPolicyFor(w, kind, version)!;
        final p = policy.production;
        if (p == null) return policy;
        return (
          limits: policy.limits,
          production: (
            targetKind: p.targetKind,
            targetFormat: p.targetFormat,
            evidenceKey: p.evidenceKey,
            sourceField: p.sourceField,
            requiresEvidence: p.requiresEvidence,
            derive: p.derive,
            seal: p.seal,
            receipts: change(p.receipts),
          ),
        );
      },
    ),
  ]);
  final codec = CoreMarkdownCodec(workflow: w, boundRegistry: registry);
  return Book(
    ConfiguredWorkflowRunner(codec: codec, registry: registry),
    session: b.s,
  );
}

Diagnostic _own(String location, String rule) =>
    Diagnostic(location: location, rule: rule, reason: 'own', repair: 'own');

void main() {
  test('the producer alone decides which receipt errors exist', () async {
    final seen = <Object?>[];
    ChildReceipts own(ChildReceipts r) => (
      read: r.read,
      validateParent:
          ({
            required id,
            required kind,
            required status,
            required childStatuses,
            required children,
            required ids,
          }) {
            seen.add((id, kind, status, children.length, ids));
            return [if (ids == null) _own(id, 'press.unlisted')];
          },
      incomplete:
          ({required id, required kind, required action, required missing}) {
            seen.add((id, kind, action, missing.join()));
            return _own(id, 'press.absent');
          },
      pendingKey: r.pendingKey,
      pendingLabel: r.pendingLabel,
    );

    final ticket = _handled(await edition(true, shapes['ticket']), own);
    expect(graphOf(ticket).diagnostics.map((d) => d.rule), ['press.unlisted']);
    expect(seen, [(chapterId, 'chapter', 'ready', 0, null)]);

    // The shipped rule would refuse the unlisted child here.
    final empty = _handled(
      await edition(true, shapes['empty'], chapterId, true),
      own,
    );
    expect(graphOf(empty).diagnostics, isEmpty);

    seen.clear();
    final missing = _handled(await edition(true, shapes['missing']), own);
    expect(completion(missing), 'press.absent');
    expect(seen.last, (chapterId, 'chapter', 'close', proofA));
  });

  test(
    'receipt handlers cannot change what they receive or returned',
    () async {
      final b = await edition(true, shapes['missing']);
      final before = b.runner.codec.encode(b.item);
      final attempts = <void Function()>[];
      final returned = <ChildReceipt>[];
      final handled = _handled(
        b,
        (r) => (
          read: (id, events) {
            for (final event in events) {
              final value = event.value as Map;
              final list = value['children'] as List;
              attempts.addAll([
                events.clear,
                value.clear,
                list.clear,
                (list.first as Map).clear,
              ]);
            }
            final receipt = r.read(id, events);
            if (receipt == null) return null;
            final own = (
              ids: [...receipt.ids!],
              entries: [...receipt.entries],
              diagnostics: [...receipt.diagnostics],
              origin: receipt.origin,
            );
            returned.add(own);
            return own;
          },
          validateParent:
              ({
                required id,
                required kind,
                required status,
                required childStatuses,
                required children,
                required ids,
              }) {
                attempts.addAll([
                  childStatuses.clear,
                  children.clear,
                  if (ids != null) ids.clear,
                ]);
                // The caller must not rely on a growable list.
                return const [];
              },
          incomplete:
              ({
                required id,
                required kind,
                required action,
                required missing,
              }) {
                attempts.add(missing.clear);
                return _own(id, 'press.absent');
              },
          pendingKey: r.pendingKey,
          pendingLabel: r.pendingLabel,
        ),
      );

      final index = indexChildClaims(graphOf(handled));
      expect(completion(handled), 'press.absent');
      for (final receipt in returned) {
        receipt.ids!.clear();
        receipt.entries.clear();
        receipt.diagnostics.add(_own(b.id, 'press.late'));
      }
      final claims = index.byRoot[b.id]!;
      expect(claims.entries.map((e) => e.id), [proofA]);
      expect(claims.errors, isEmpty);
      expect(attempts, hasLength(greaterThan(7)));
      for (final attempt in attempts) {
        expect(attempt, throwsUnsupportedError);
      }
      expect(b.runner.codec.encode(b.item), before);
    },
  );

  test('a failed read of a finished parent is reported once', () async {
    final b = await edition(true);
    await b.move('close');
    final yaml = chapterWorkflow(true).replaceFirst(
      '    command: close',
      '    command: close\n    guards: [{id: children, name: parentChildrenComplete}]',
    );
    final guarded = Book(await compileBook(yaml: yaml), session: b.s);
    var reads = 0;
    final broken = withReceipts(
      guarded,
      read: (_, _) {
        reads++;
        throw StateError('reader unavailable');
      },
    );
    final out = await broken.run(['check'], code: 1);
    expect(
      [
        for (final error in rows(jsonDecode(out.out) as Fields, 'errors'))
          (error['location'], error['rule']),
      ],
      [(b.id, 'record.format')],
    );
    // The completion check reads too. Otherwise this proves nothing.
    expect(reads, greaterThan(1));
  });

  test('claim errors use the evidence key of the producer', () async {
    const otherId = 'c-22222222222222222222222222222222';
    final b = await probeKeys();
    final proof = (await edition(true)).s.item(proofA);
    final codec = b.runner.codec;
    // Both parents claim the proof, and the second one has it.
    for (final item in [
      change(b.item, fields: {'id': otherId}),
      change(proof, fields: {'parent': otherId}),
    ]) {
      b.s.store.rows.add(codec.decode(codec.encode(item)));
    }
    final claims = indexChildClaims(graphOf(b)).byRoot;
    expect(
      [
        for (final id in [chapterId, otherId])
          for (final error in claims[id]!.errors)
            (error.location, error.rule, error.field),
      ],
      [
        (chapterId, 'note.wrong_parent', 'note'),
        (chapterId, 'note.duplicate_id', 'note'),
        (otherId, 'note.duplicate_id', 'note'),
      ],
    );
  });

  for (final rule in ['release.digest_mismatch', 'release.pending']) {
    test('prime stops on a $rule error it did not raise itself', () async {
      final b = await edition(false);
      final out = await command(b.runner, _Faulty(b.item, rule), b.s, [
        'prime',
        '--person',
        owner,
      ]);
      expect(out.code, 1);
      final error = rows(jsonDecode(out.out) as Fields, 'errors').single;
      expect([error['location'], error['rule']], [b.id, rule]);
    });
  }

  test('plain output names the parent on check and list, and the missing '
      'children everywhere', () async {
    final b = await edition(true, shapes['duplicate']);
    final summary = '$chapterId missing $proofA, $proofB';
    for (final (args, line) in [
      (['check'], 'OK (chapter: 1, proof: 0) (release pending: $summary)'),
      (['list'], 'Release pending: $summary'),
      (
        ['show', b.id],
        'Release pending: missing generated children: $proofA, $proofB',
      ),
    ]) {
      final out = await command(b.runner, b.s.store, b.s, args, json: false);
      expect(out.code, 0);
      expect(out.out.trimRight().split('\n').last, line);
    }
  });

  test('pending output cannot take a core field', () async {
    final b = await edition(true);
    for (final key in ['id', 'extensions', 'counts', 'items']) {
      final runner =
          withReceipts(b, key: key).runner as ConfiguredWorkflowRunner;
      expect(
        () => runner.registry.validateWorkflow(runner.codec.workflow),
        configError('modules.reserved_slot'),
        reason: key,
      );
    }
  });
}

/// A store that reports [rule] for a record it holds.
class _Faulty extends Memory implements DiagnosticSnapshot {
  _Faulty(Item item, this.rule) : super([item]);
  final String rule;
  @override
  bool get storeExists => true;
  @override
  String get storeRoot => 'memory';
  @override
  List<Diagnostic> get storeDiagnostics => [_own(chapterId, rule)];
}
