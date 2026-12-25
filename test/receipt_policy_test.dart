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
}
