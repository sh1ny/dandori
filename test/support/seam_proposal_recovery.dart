import 'dart:async';

import 'package:dandori/src/core/workflow.dart' show KindSpec;
import 'package:dandori/src/graph.dart';
import 'package:dandori/src/guarded_commit.dart'
    show reconstructPendingChildren;

import 'guard.dart';

// A projection over a completed replay lets one reconstruction input fail
// without introducing a second fault in receipt or record validation.
class _View extends GraphSnapshot {
  _View(
    GraphSnapshot g, {
    DocumentCodec? codec,
    this.noGeneration = false,
    this.empty = false,
    Item? item,
  }) : super(
         codec: codec ?? g.codec,
         registry: g.registry,
         byId: {...g.byId, if (item != null) idOf(item): saved(item)},
         replays: {...g.replays},
         rootPlanById: g.rootPlanById,
         childrenByParent: g.childrenByParent,
         designBlocksByPlan: g.designBlocksByPlan,
         orderedIds: g.orderedIds,
         kindCounts: g.kindCounts,
         diagnostics: g.diagnostics,
       );
  final bool noGeneration, empty;
  @override
  KindSpec kindOf(String id) =>
      noGeneration ? super.workflow.resolveKind('plan', 1)! : super.kindOf(id);
  @override
  Workflow get workflow =>
      empty ? _withoutSources(super.workflow) : super.workflow;
}

Workflow _withoutSources(Workflow w) => Workflow(
  formatVersion: w.formatVersion,
  summaryMaxScalarLength: w.summaryMaxScalarLength,
  summaryFieldName: w.summaryFieldName,
  fieldOrder: w.fieldOrder,
  cliChannel: w.cliChannel,
  bootstrapChannel: w.bootstrapChannel,
  createAction: w.createAction,
  editAction: w.editAction,
  editSectionField: w.editSectionField,
  importAction: w.importAction,
  lockExtraFields: w.lockExtraFields,
  identityLockFields: w.identityLockFields,
  evidenceFields: w.evidenceFields,
  kinds: w.kinds,
  levels: w.levels,
  designProfiles: w.designProfiles,
  triageTriggers: w.triageTriggers,
  ratingScales: w.ratingScales,
  extensions: w.extensions,
  scopedExtensions: w.scopedExtensions,
  fromYaml: true,
);

class _Broken extends MarkdownCodec {
  _Broken(Workflow w, this.failAt) : super(workflow: w);
  final int failAt;
  int calls = 0;
  @override
  String encode(Item item) {
    if (item.fields['kind'] == 'task' && ++calls == failAt)
      throw FormatException('encoder-$failAt');
    return super.encode(item);
  }
}

WorkflowSource _layer(String name, [String level = 'medium']) => layer(
  '  - {op: set, path: "kinds[id=change].formats[id=change-v1].acceptanceMinimum", value: $level}',
  name,
);
final _a = _layer('a.yaml'), _b = _layer('b.yaml');
String _hash(WorkflowSource p) => digest(utf8.decode(p.bytes));
Item _wrong(Item item) =>
    altered(item, (r) => rows(r, 'children').last['digest'] = '0' * 64);
List<Diagnostic> _errors(GraphSnapshot graph, String id, List<String> rules) {
  final result = reconstructPendingChildren(graph, id);
  expect(result.missingChildren, isEmpty);
  expect(result.errors.map((e) => e.rule), rules);
  for (final e in result.errors) {
    expect(e.location, id);
    expect(e.field, 'release');
    expect(e.reason, contains(id));
    expect(e.repair, isNotEmpty);
  }
  return result.errors;
}

void recoveryCases() {
  for (final ownerRelease in [false, true]) {
    for (final cut in [1, 2]) {
      test(
        'sealed prefix after write $cut, owner=$ownerRelease, reads and repeat repair',
        () async {
          final c = await proposalScene(
            input: brief(
              hit: ownerRelease ? 'components' : '',
              bullets: ['simple | Read.', 'simple | Send.'],
            ),
          );
          if (ownerRelease) {
            await releaseWork(c);
            c.s.answer = 'accept ${c.id}';
          }
          final record = c.s.item(c.id);
          Future<Result> release(Store db) {
            final ids = [first, second].iterator;
            return command(
              c.s.runner,
              db,
              c.s,
              publish(c, accept: ownerRelease),
              text: ownerRelease ? '' : payload(c),
              split: true,
              nextId: (_) {
                expect(ids.moveNext(), isTrue);
                return ids.current;
              },
            );
          }

          final reference = Memory([record]);
          expect((await release(reference)).code, 0);
          final expected = {
            for (final row in reference.rows)
              idOf(row.item): encodeMarkdown(row.item),
          };
          final db = Writer([record, plan()])
            ..disconnect = cut
            ..persisted = true
            ..lost = Completer<void>()
            ..settled = Completer<void>();
          final request = release(db);
          await Future.any([
            db.lost!.future,
            request.then((out) => fail('No disconnect: ${out.out}')),
          ]);
          db.settled!.complete();
          expect((await request).code, 3);
          final prompts = c.s.prompts.length;
          final order = [c.id, first, second];
          void sealed(int n) {
            expect(db.attempts.take(n), order.take(n));
            for (final id in order.take(n)) {
              expect(encodeMarkdown(db.records[id]!.item), expected[id]);
            }
          }

          sealed(cut);
          final loaded = await loadWorkflow(patches: [_a]);
          for (final args in [
            ['show', c.id],
            ['list'],
            ['check'],
          ]) {
            final out = await command(loaded, db, c.s, args);
            expect(out.code, 0, reason: out.out);
            expect(out.out, contains('releasePending'));
            expect(out.out, contains(second));
            expect(db.attempts, hasLength(cut));
            sealed(cut);
          }
          for (final note in ['Inspect', 'Repeat']) {
            final out = await command(
              loaded,
              db,
              c.s,
              edit(db.records[planId]!),
              text: note,
              split: true,
            );
            expect(out.code, 0, reason: out.out);
            sealed(3);
            expect(c.s.prompts, hasLength(prompts));
          }
          expect(db.attempts, [...order, planId, planId]);
        },
      );
    }
  }
  for (final failure in [
    'generation',
    'triage',
    'count',
    'derive',
    'encode',
    'digest',
    'receipt',
    'complete',
    'success',
  ]) {
    test('only failed reconstruction appends drift: $failure', () async {
      final c = await released();
      final item = c.s.item(c.id);
      final runner = await loadWorkflow(patches: [_a]);
      final g = analyzeGraph([
        saved(item),
        if (failure == 'complete') saved(children(c).single),
      ], runner.codec);
      final broken = _Broken(g.workflow, failure == 'derive' ? 1 : 2);
      final view = _View(
        g,
        noGeneration: failure == 'generation',
        codec: ['derive', 'encode'].contains(failure) ? broken : null,
        item: switch (failure) {
          'triage' => (
            fields: item.fields,
            title: item.title,
            sections: {...item.sections}..remove('Design'),
          ),
          'count' => change(
            item,
            text: {'Work': '- simple | One.\n- simple | Two.'},
          ),
          'digest' => _wrong(item),
          'receipt' => altered(
            item,
            (r) => rows(r, 'children').single.remove('digest'),
          ),
          _ => item,
        },
      );
      if (failure == 'success') {
        final result = reconstructPendingChildren(view, c.id);
        expect(result.errors, isEmpty);
        expect(
          encodeMarkdown(result.missingChildren.single),
          encodeMarkdown(children(c).single),
        );
        return;
      }
      if (failure == 'complete') {
        _errors(view, c.id, []);
        return;
      }
      if (failure == 'receipt') {
        _errors(view, c.id, ['release.invalid_receipt']);
        return;
      }
      final primary = switch (failure) {
        'count' => 'release.count_mismatch',
        'digest' => 'release.digest_mismatch',
        _ => 'release.derivation_failed',
      };
      final errors = _errors(view, c.id, [primary, 'release.source_drift']);
      if (['derive', 'encode'].contains(failure)) {
        expect(broken.calls, broken.failAt);
        expect(errors.first.reason, contains('encoder-${broken.failAt}'));
      }
      for (final e in errors) {
        for (final value in [reviewer, owner, c.events.last['at'] as String]) {
          expect(e.reason, contains(value));
        }
      }
      expect(errors.last.reason, contains(_hash(_a)));
    });
  }
  for (final variant in [
    'added',
    'changed',
    'missing',
    'reordered',
    'identical',
    'empty loaded',
    'empty pin',
    'invalid',
    'mixed',
    'no fold',
    'different fold',
  ]) {
    test('source identities of only the affected replay: $variant', () async {
      final c = await proposalScene(patches: [_a, _b]);
      await releaseWork(c);
      final item = _wrong(c.s.item(c.id));
      final events = (jsonDecode(jsonEncode(history(item))) as List)
          .cast<Fields>();
      final pin = (events[1]['policy'] as Fields)['acceptance'] as Fields;
      final sources = rows(pin, 'sources');
      if (variant == 'empty pin') pin['sources'] = [];
      if (variant == 'invalid' || variant == 'mixed')
        pin['sources'] = [
          null,
          {'name': 1, 'sha256': 'bad'},
          {'name': 'bad', 'sha256': false},
          if (variant == 'mixed') ...[sources[2], sources[1], sources[2]],
        ];
      final current = change(item, fields: {'history': events});
      final before = jsonEncode(pin);
      final patches = switch (variant) {
        'added' => [_a, _b, _layer('extra.yaml')],
        'missing' => [_a],
        'changed' => [_layer('a.yaml', 'low'), _b],
        'reordered' => [_b, _a],
        'identical' => [_a, _b],
        _ => <WorkflowSource>[],
      };
      final runner = await loadWorkflow(patches: patches);
      final unrelated = await released();
      final graph = _View(
        analyzeGraph([
          saved(current),
          saved(unrelated.s.item(unrelated.id)),
        ], runner.codec),
        empty: variant == 'empty loaded',
      );
      expect(graph.replays[c.id]!.diagnostics, isEmpty);
      if (variant == 'no fold') graph.replays.remove(c.id);
      // Keep history intact but give this root a replay whose sources match.
      if (variant == 'different fold')
        graph.replays[c.id] = graph.replays[unrelated.id]!;
      final drift = [
        'added',
        'missing',
        'changed',
        'reordered',
        'mixed',
      ].contains(variant);
      final errors = _errors(graph, c.id, [
        'release.digest_mismatch',
        if (drift) 'release.source_drift',
      ]);
      expect(jsonEncode(pin), before);
      if (drift) {
        final hint = errors.last.reason;
        final identities = RegExp(r'[\w.-]+\.yaml=[a-f0-9]{64}')
            .allMatches(hint)
            .map((m) => m[0]);
        expect(identities, [
          for (final s in (pin['sources'] as List).whereType<Fields>())
            if (s['name'] is String && s['sha256'] is String)
              '${s['name']}=${s['sha256']}',
          for (final s in runner.codec.workflow.policySources)
            '${s.name}=${s.sha256}',
        ]);
        final detail = hint.split('[').first;
        if (variant == 'reordered') {
          expect(detail, isNot(contains('.yaml')));
        } else {
          final affected = switch (variant) {
            'added' => 'extra.yaml',
            'missing' => 'b.yaml',
            'changed' => 'a.yaml',
            _ => 'default.yaml',
          };
          expect(detail, contains(affected));
          if (variant == 'changed') {
            expect(detail, contains('${_hash(_a)} -> ${_hash(patches.first)}'));
          }
        }
      }
    });
  }
  test('an unrelated pending root warns without changing its seal', () async {
    final c = await released();
    final sealed = _wrong(c.s.item(c.id));
    final db = Memory([sealed, plan()]);
    final out = await command(
      await loadWorkflow(patches: [_a]),
      db,
      c.s,
      edit(db.get(planId)!),
      text: 'New',
    );
    expect(out.code, 0, reason: out.out);
    final warnings = rows(jsonDecode(out.out) as Fields, 'warnings');
    expect(warnings.map((w) => w['rule']), [
      'release.digest_mismatch',
      'release.source_drift',
    ]);
    expect(warnings.map((w) => w['location']), everyElement(c.id));
    expect(db.writes, 1);
    expect(encodeMarkdown(db.get(c.id)!.item), encodeMarkdown(sealed));
  });
  test(
    'a valid prefix does not publish any child before the last digest checks',
    () async {
      final c = await released(
        input: brief(bullets: ['simple | One.', 'simple | Two.']),
      );
      final record = _wrong(c.s.item(c.id));
      final db = Memory([record]);
      final loaded = await loadWorkflow(patches: [_a]);
      final result = await command(
        loaded,
        db,
        c.s,
        edit(db.rows.single),
        text: 'Retry',
      );
      expect(result.code, 1);
      expect(
        rows(jsonDecode(result.out) as Fields, 'errors').map((e) => e['rule']),
        ['release.digest_mismatch', 'release.source_drift'],
      );
      expect(db.writes, 0);
      expect(encodeMarkdown(db.rows.single.item), encodeMarkdown(record));
    },
  );
}
