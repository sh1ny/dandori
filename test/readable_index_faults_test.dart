@Timeout(Duration(minutes: 5))
library;

import 'package:crypto/crypto.dart';
import 'package:dandori/src/store.dart' show MarkdownStore, StorageException;
import 'package:dandori/src/store_index.dart' show escapeIndexCell;

import 'support/planning.dart' as planning;
import 'support/readable_store.dart';

void main() {
  test(
    'store.index_occupied fires on an empty store before any write or preview',
    () => inStore((c) async {
      final userFile = c.put(indexPath, 'handwritten catalog\n');
      final before = c.files();
      for (final args in [
        ['check'],
        ['reindex', ...delegate, '--dry-run'],
        ['reindex', ...delegate],
      ]) {
        diagnostic(
          await c.run(args, code: 1),
          'store.index_occupied',
          path: indexPath,
        );
        expect(c.files(), before);
      }

      // Guarded create on the empty store also refuses before creating any record.
      final createRefused = await c.run(
        [
          'create',
          '--kind',
          'plan',
          '--summary',
          'Blocked by user index',
          ...delegate,
          '--text-file',
          '-',
        ],
        text: body(proposal()),
        code: 1,
      );
      diagnostic(createRefused, 'store.index_occupied', path: indexPath);
      expect(c.files(), before);

      // Removing the user file allows create and check to succeed.
      userFile.deleteSync();
      final id = await c.create(proposal());
      expect(c.at(indexPath).readAsStringSync(), contains(id));
      await c.run(['check']);
    }),
  );

  test(
    'index publication fault after record commit reports committed work and reindex recovers',
    () => inStore((c) async {
      final config = await loadWorkflow();
      var failIndex = true;
      final faultyStore = MarkdownStore(
        c.root.path,
        codec: config.codec,
        faultHook: (op, path) {
          if (failIndex && op == 'index.write') {
            throw const StorageException(
              'Injected index write failure',
              location: indexPath,
            );
          }
        },
      );

      final result = await command(
        config,
        faultyStore,
        c.session,
        [
          'create',
          '--kind',
          'plan',
          '--summary',
          'Committed before index fault',
          ...delegate,
          '--text-file',
          '-',
        ],
        text: body(proposal()),
        json: true,
      );
      expect(result.code, 3, reason: '${result.out} ${result.err}');
      final errors = rows(jsonDecode(result.out) as Fields, 'errors');
      expect(
        errors.any((e) => e['rule'] == 'store.index_write_failed'),
        isTrue,
        reason: result.out,
      );

      // The record itself was committed; its ID is named in the diagnostic.
      final listed = rows(data(await c.run(['list'])), 'items');
      expect(listed, hasLength(1));
      final committedId = listed.single['id'] as String;
      expect(
        errors.any(
          (e) =>
              e['rule'] == 'store.index_write_failed' &&
              e['reason'].toString().contains(committedId),
        ),
        isTrue,
        reason: result.out,
      );
      expect(c.at(indexPath).existsSync(), isFalse);
      diagnostic(await c.run(['check'], code: 1), 'store.index_stale');

      // Clearing the fault and running reindex repairs the index without
      // repeating the transition.
      failIndex = false;
      await c.index();
      expect(c.at(indexPath).readAsStringSync(), contains(committedId));
      await c.run(['check']);
    }),
  );

  test('prior pinned comparison that included a user INDEX.md fails after upgrade', () async {
    final c = await planning.Scene.open();
    final g = c.git;
    g.add(
      planning.candidate,
      {planning.file: planning.changed, indexPath: 'user index before upgrade'},
      [planning.base],
    );
    await c.submit();

    // Simulate a historical submit-code record whose pinned candidateTreeDigest
    // was computed BEFORE .dandori/INDEX.md was excluded (so the digest differs
    // from the post-upgrade digest that excludes .dandori/INDEX.md).
    final story = c.s.item(c.id);
    final events = [
      for (final e in planning.history(story)) Map<String, Object?>.from(e),
    ];
    final submitEvent = events.last;
    final report = Map<String, Object?>.from(
      submitEvent['report'] as Map<String, Object?>,
    );
    // Compute the real pre-upgrade candidateTreeDigest from the candidate tree
    // when only .dandori/plans/ and .dandori/.lock were excluded (so the user's
    // .dandori/INDEX.md WAS included in the pinned digest).
    final rawTree = await g.tree(planning.candidate);
    final preUpgradePaths =
        rawTree.keys
            .where(
              (p) => !p.startsWith('.dandori/plans/') && p != '.dandori/.lock',
            )
            .toList()
          ..sort();
    expect(preUpgradePaths, contains(indexPath));
    final oldDigestWithUserIndex = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              for (final p in preUpgradePaths)
                {
                  'path': p,
                  'mode': rawTree[p]!.mode,
                  'object': rawTree[p]!.object,
                },
            ]),
          ),
        )
        .toString();
    expect(oldDigestWithUserIndex, isNot(report['candidateTreeDigest']));
    report['candidateTreeDigest'] = oldDigestWithUserIndex;
    submitEvent['report'] = report;
    final pinned = (
      fields: {...story.fields, 'history': events},
      title: story.title,
      sections: story.sections,
    );
    final encoded = encodeMarkdown(pinned);
    final sealed = decodeMarkdown(encoded).item;
    await c.s.store.locked((s) => s.replace(c.id, c.s.revision(c.id), sealed));

    // Pass code review against the pre-upgrade pinned candidateTreeDigest, then
    // attempt finish after the upgrade (where .dandori/INDEX.md is excluded).
    // Finish recomputes the reviewed tree digest and must fail closed rather
    // than accepting either digest.
    await c.verdict(input: c.envelope(sha: planning.candidate));
    g.add(
      planning.head,
      {planning.file: planning.changed, indexPath: 'user index before upgrade'},
      [planning.candidate],
    );
    g.current = planning.head;
    final refused = await c.finish(
      input: {...c.evidence(), 'tested': planning.head},
      code: 1,
    );
    planning.refused(refused, 'code_review.invalid_report');
  });

  test(
    'partial release repair refreshes index for committed child before returning write_uncertain',
    () => inStore((c) async {
      final scene = await released(
        input: brief(bullets: ['simple | First.', 'simple | Second.']),
      );
      final rootFile = c.put(
        '$plans/${scene.id}/plan.md',
        encodeMarkdown(scene.s.item(scene.id)),
      );
      var recordWrites = 0;
      final faultyStore = MarkdownStore(
        c.root.path,
        codec: scene.s.runner.codec,
        faultHook: (op, path) {
          if (op == 'record.write') {
            recordWrites++;
            if (recordWrites == 2) {
              throw const StorageException(
                'Injected second repair child failure',
                location: 'repair',
              );
            }
          }
        },
      );
      final result = await command(
        scene.s.runner,
        faultyStore,
        c.session,
        edit(decodeMarkdown(rootFile.readAsStringSync())),
        text: 'Note',
        json: true,
      );
      expect(result.code, 3, reason: result.out);
      diagnostic(result, 'store.write_uncertain');
      // Index was refreshed to reflect the first committed repair child.
      expect(c.at(indexPath).existsSync(), isTrue);
      expect(
        c
            .at(indexPath)
            .readAsLinesSync()
            .singleWhere((l) => l.contains(scene.id)),
        matches(RegExp(r'\|\s*1\s*\|?\s*$')),
      );
      await c.run(['check'], runner: scene.s.runner);
    }),
  );

  test(
    'release repair refreshes index even when the subsequent command refuses',
    () => inStore((c) async {
      final scene = await released(input: brief(bullets: ['simple | Only.']));
      c.put(
        '$plans/${scene.id}/plan.md',
        encodeMarkdown(scene.s.item(scene.id)),
      );
      // Pass a stale revision so repair commits the missing child, then the
      // replace command refuses with store.stale_revision (GuardedDone).
      final refused = await c.run(
        [
          'replace',
          scene.id,
          ...delegate,
          '--section',
          'Notes',
          '--revision',
          '0' * 64,
          '--text-file',
          '-',
        ],
        text: 'Stale note',
        runner: scene.s.runner,
        code: 1,
      );
      expect(refused.code, 1);
      diagnostic(refused, 'store.stale_revision');
      // Index was still refreshed with the repaired child so check passes.
      expect(c.at(indexPath).existsSync(), isTrue);
      expect(
        c
            .at(indexPath)
            .readAsLinesSync()
            .singleWhere((l) => l.contains(scene.id)),
        matches(RegExp(r'\|\s*1\s*\|?\s*$')),
      );
      await c.run(['check'], runner: scene.s.runner);
    }),
  );

  test(
    'refused-after-repair with index write fault merges index error into JSON envelope',
    () => inStore((c) async {
      final scene = await released(input: brief(bullets: ['simple | Only.']));
      c.put(
        '$plans/${scene.id}/plan.md',
        encodeMarkdown(scene.s.item(scene.id)),
      );
      final faultyStore = MarkdownStore(
        c.root.path,
        codec: scene.s.runner.codec,
        faultHook: (op, path) {
          if (op == 'index.write') {
            throw const StorageException(
              'Injected index write fault after repair',
              location: indexPath,
            );
          }
        },
      );
      final result = await command(
        scene.s.runner,
        faultyStore,
        c.session,
        [
          'replace',
          scene.id,
          ...delegate,
          '--section',
          'Notes',
          '--revision',
          '0' * 64,
          '--text-file',
          '-',
        ],
        text: 'Stale note',
        json: true,
      );
      expect(result.code, 3, reason: result.out);
      final errors = rows(jsonDecode(result.out) as Fields, 'errors');
      expect(
        errors.any((e) => e['rule'] == 'store.stale_revision'),
        isTrue,
        reason: result.out,
      );
      expect(
        errors.any((e) => e['rule'] == 'store.index_write_failed'),
        isTrue,
        reason: result.out,
      );
    }),
  );

  test('escapeIndexCell neutralizes C1 controls, bidi overrides, U+2028/2029 and Markdown emphasis', () {
    const input =
        'A\u0085B\u009bC\u2028D\u2029E \u202eRTL\u2066 *bold* _em_ ~strike~';
    final escaped = escapeIndexCell(input);
    expect(escaped, isNot(contains('\u0085')));
    expect(escaped, isNot(contains('\u009b')));
    expect(escaped, isNot(contains('\u2028')));
    expect(escaped, isNot(contains('\u2029')));
    expect(escaped, isNot(contains('\u202e')));
    expect(escaped, isNot(contains('\u2066')));
    expect(escaped, contains(r'\u202e'));
    expect(escaped, contains(r'\u2066'));
    expect(escaped, contains(r'\*bold\*'));
    expect(escaped, contains(r'\_em\_'));
    expect(escaped, contains(r'\~strike\~'));
  });

  test(
    'rereadAndRefreshIndex reports store.index_stale when reread store is invalid',
    () => inStore((c) async {
      final scene = await released(
        input: brief(bullets: ['simple | First.', 'simple | Second.']),
      );
      final rootFile = c.put(
        '$plans/${scene.id}/plan.md',
        encodeMarkdown(scene.s.item(scene.id)),
      );
      var recordWrites = 0;
      final faultyStore = MarkdownStore(
        c.root.path,
        codec: scene.s.runner.codec,
        faultHook: (op, path) {
          if (op == 'record.write') {
            recordWrites++;
            if (recordWrites == 2) {
              c.put('$plans/${scene.id}/unexpected.txt', 'bad');
              throw const StorageException(
                'Injected second repair child failure',
                location: 'repair',
              );
            }
          }
        },
      );
      final result = await command(
        scene.s.runner,
        faultyStore,
        c.session,
        edit(decodeMarkdown(rootFile.readAsStringSync())),
        text: 'Note',
        json: true,
      );
      expect(result.code, 3, reason: result.out);
      final errors = rows(jsonDecode(result.out) as Fields, 'errors');
      expect(
        errors.any((e) => e['rule'] == 'store.write_uncertain'),
        isTrue,
        reason: result.out,
      );
      expect(
        errors.any((e) => e['rule'] == 'store.index_stale'),
        isTrue,
        reason: result.out,
      );
      expect(c.at(indexPath).existsSync(), isFalse);
    }),
  );
}
