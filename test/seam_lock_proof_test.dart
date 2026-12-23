@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

import '../tool/ci_suites.dart';
import 'support/planning.dart';
import 'support/seam_contract_types.dart' show contractLibrary;
import 'support/seam_lock_output.dart';

const _path = 'kinds[id=story].formats[id=story-v3].testLock';
WorkflowSource _set(String key, Object value) =>
    layer('  - {op: set, path: "$_path.$key", value: $value}');

class _Trace extends Trees {
  final log = <String>[];
  @override
  Future<String> head() {
    log.add('head');
    return super.head();
  }

  @override
  Future<List<String>> parents(String id) {
    log.add('parents $id');
    return super.parents(id);
  }

  @override
  Future<Map<String, TreeEntry>> tree(String id) {
    log.add('tree $id');
    return super.tree(id);
  }

  @override
  Future<int> blobSize(String object) {
    log.add('size $object');
    return super.blobSize(object);
  }

  @override
  Future<List<int>> blob(String object) {
    log.add('blob $object');
    return super.blob(object);
  }
}

Future<void> _corrupt(
  Scene c,
  String action,
  void Function(Fields) mutate,
  String rule,
) async {
  final before = c.git.calls;
  final events = (jsonDecode(jsonEncode(c.events)) as List).cast<Fields>();
  mutate(events.lastWhere((e) => e['action'] == action)['report'] as Fields);
  final p = Project(c.s.runner, [
    for (final r in c.s.store.rows)
      if (idOf(r.item) == c.id)
        change(r.item, fields: {'history': events})
      else
        r.item,
  ]);
  refused(await p.run(['check'], code: 1), rule);
  expect(c.git.calls, before);
}

Future<void> _finishChild(Scene c) async {
  await c.s.write('start', first, agent: 'maker');
  await c.s.write('finish', first, agent: 'maker', reason: 'Printed');
}

void main() {
  test(
    'exported types and nested callback inputs cannot expose lock policy',
    () async {
      final exports = (await contractLibrary('lib/dandori.dart'))
          .exportNamespace
          .definedNames2;
      final seen = <InterfaceElement>{};
      final bad = <String>{};
      final policy = RegExp(
        'testLock|lockedFromSize|pendingLine|manifestDigest',
        caseSensitive: false,
      );
      void check(String name) {
        if (policy.hasMatch(name)) bad.add(name);
      }

      void walk(DartType type) {
        if (type is FunctionType) {
          walk(type.returnType);
          for (final p in type.formalParameters) {
            check(p.displayName);
            walk(p.type);
          }
        }
        if (type is RecordType) {
          for (final f in type.namedFields) {
            check(f.name);
            walk(f.type);
          }
          for (final f in type.positionalFields) {
            walk(f.type);
          }
        }
        if (type is! InterfaceType) return;
        for (final arg in type.typeArguments) {
          walk(arg);
        }
        final cls = type.element;
        if (cls.library.isInSdk || !seen.add(cls)) return;
        check(cls.displayName);
        for (final parent in cls.allSupertypes) {
          walk(parent);
        }
        for (final member in [
          ...cls.constructors,
          ...cls.getters,
          ...cls.setters,
          ...cls.methods,
        ]) {
          if (member.isPublic) {
            check(member.displayName);
            walk(member.type);
          }
        }
        for (final f in cls.fields.where((f) => f.isPublic)) {
          check(f.displayName);
          walk(f.type);
        }
      }

      for (final e in exports.entries) {
        check(e.key);
        if (e.value case final InterfaceElement cls) walk(cls.thisType);
      }
      expect(
        seen.map((e) => e.displayName),
        containsAll([
          'Workflow',
          'KindSpec',
          'ModuleCheck',
          'ModuleGraphView',
          'ModuleReadStep',
        ]),
      );
      expect(bad, isEmpty);
    },
  );

  test(
    'activation checks an unsealed grandparent through an unlocked story',
    () async {
      final text = utf8
          .decode(bundledWorkflowBytes)
          .replaceFirst('initial: epic-open', '''initial: epic-open
        testLock: {directory: test, marker: WAIT}''')
          .replaceFirst('  - id: epic-block', '''  - id: epic-lock
    command: lock-tests
    actor: creator
    requiredFields: [report]
    guards: [{id: seal, name: testLockManifest}]
    edges: [{id: lock, from: epic-open, to: epic-open, loop: test-locks}]
  - id: epic-block''');
      final git = Trees();
      final s = Project(
        await loadWorkflow(
          project: source(text, 'default.yaml'),
          comparison: git,
        ),
        [
          plan(),
          work(epicId),
          work(storyId, parent: epicId),
          change(
            taskBody(),
            fields: {'parent': storyId, 'complexity': 'simple'},
          ),
        ],
      );
      refused(
        await s.write('start', first, code: 1),
        'test_lock.ancestor_unlocked',
      );
      final c = Scene(s, git, epicId);
      await lockFiles(c, input: manifest(candidate, files: []));
      await s.run(['check']);
      await s.write('start', first);
      expect(s.item(first).fields['status'], 'active');
    },
  );
  test(
    'a grant uses current limits, but verification uses the sealed limits',
    () async {
      final exact = utf8.encode(assertion).length;
      final c = await lockScene(
        patches: [
          _set('maxFiles', 1),
          _set('maxFileBytes', exact),
          _set('maxTotalBytes', exact),
        ],
      );
      checkout(c, other, {spec: assertion});
      await lockFiles(c);
      final manifest = jsonEncode(c.events.last);
      await _finishChild(c);
      await reopen(c, patches: [_set('maxFileBytes', exact - 1)]);
      final replacement = assertion.replaceFirst('receipt', 'invoice');
      expect(utf8.encode(replacement), hasLength(exact));
      checkout(c, fix, {spec: replacement});
      refused(
        await approve(c, assertion, fix, code: 1),
        'test_lock.file_too_large',
      );
      expect(c.s.prompts, isEmpty);
      checkout(c, candidate, {spec: assertion});
      await c.submit();
      await c.verdict();
      await c.finish();
      expect(jsonEncode(c.events[1]), manifest);
      await reopen(c);
    },
  );
  test('d797516 ordered lock, grant, review, pass, finish and guidance projections', () async {
    final expected = jsonDecode(
      await File('test/support/seam_lock_d797516.json').readAsString(),
    ) as Fields;
    final actual = await lockOutput();
    expect(actual.keys, expected.keys);
    for (final e in actual.entries) {
      expect(jsonEncode(e.value), jsonEncode(expected[e.key]), reason: e.key);
    }
  });
  for (final lines in [100, 400]) {
    test(
      'only verified files change the $lines-line reviewer decision, not sealed policy',
      () async {
        final patch = _set('excludeLockedFromSize', true);
        final normal = await lockScene();
        final excluded = await lockScene(patches: [patch]);
        final bytes = 'check();\n' * (lines - 1);
        for (final c in [excluded, normal]) {
          checkout(c, other, {spec: bytes});
          await lockFiles(c);
          await _finishChild(c);
          checkout(c, fix, {spec: '$bytes '});
          refused(await c.submit(code: 1), 'test_lock.digest_mismatch');
          checkout(c, candidate, {
            spec: bytes,
            'lib/other.dart': 'one();\n',
          }, code: original);
          await c.submit();
          final report = c.submission;
          expect(report['rawChangedLines'], lines);
          expect(report['changedLines'], c == normal ? lines : 1);
          final roles = c == excluded
              ? core
              : lines == 400
              ? high
              : medium;
          expect(rows(report, 'reviewers').map((r) => r['id']), roles);
          expect(
            rows(await c.packet(), 'reviewers').map((r) => r['id']),
            roles,
          );
          await reopen(c, patches: [if (c == excluded) patch]);
        }
        expect(excluded.events[1], normal.events[1]);
        expect(excluded.submission['testLock'], normal.submission['testLock']);
      },
    );
  }
  test('different create version, historical unlocked siblings and changed directory do not share policy', () async {
    final patches = [
      layer('  - {op: set, path: "kinds[id=story].createFormat", value: 2}'),
      _set('directory', 'checks'),
    ];
    final c = await lockScene(patches: patches);
    final s = c.s;
    final sibling = await s.create(work(storyId), parent: epicId);
    expect(s.item(sibling).fields['format'], 2);
    await Scene(s, c.git, sibling).complete();
    refused(
      await s.write('start', first, code: 1),
      'test_lock.ancestor_unlocked',
    );
    const path = 'checks/case_test.dart';
    checkout(c, other, {spec: assertion, path: assertion});
    refused(await lockFiles(c, code: 1), 'test_lock.path_invalid');
    await lockFiles(
      c,
      input: manifest(
        other,
        files: [
          {'path': path},
        ],
      ),
    );
    await reopen(c, patches: patches);
    await _finishChild(c);
    checkout(c, candidate, {spec: assertion});
    refused(await c.submit(code: 1), 'test_lock.file_missing');
    checkout(c, fix, {path: assertion});
    await c.submit();
    expect(
      rows(c.submission['testLock'] as Fields, 'files').single['path'],
      path,
    );
    await reopen(c, patches: patches);
  });
  test('change-v1 excludes verified bytes without a story patch', () async {
    final c = await ready(
      test: 'call();\n' * 400,
      extra: {'lib/line.dart': 'work();\n'},
      code: original,
    );
    await c.submit();
    expect(c.submission['rawChangedLines'], 401);
    expect(c.submission['changedLines'], 1);
    expect(rows(c.submission, 'reviewers').map((r) => r['id']), core);
    await reopen(c);
  });
  test('empty lock is a seal, but cannot be upgraded; preview and refusal are not seals', () async {
    final c = await lockScene();
    final empty = manifest(candidate, files: []);
    refused(
      await lockFiles(c, input: {...empty}..remove('reason'), code: 1),
      'test_lock.reason_required',
    );
    await lockFiles(c, input: empty, preview: true);
    await reopen(c);
    refused(
      await c.s.write('start', first, agent: 'maker', code: 1),
      'test_lock.ancestor_unlocked',
    );
    refused(await c.submit(code: 1), 'test_lock.required');
    await lockFiles(c, input: empty);
    await reopen(c);
    refused(
      await lockFiles(c, input: empty, code: 1),
      'test_lock.already_locked',
    );
    refused(
      await c.s.write('upgrade-lock', c.id, agent: author, text: '{}', code: 1),
      'test_lock.empty_manifest',
    );
    await _finishChild(c);
    await c.submit();
    expect((c.submission['testLock'] as Fields)['files'], isEmpty);
    await c.verdict();
    await c.finish();
    await reopen(c);
    await _corrupt(
      c,
      'lock-tests',
      (r) => r.remove('reason'),
      'test_lock.manifest_replay',
    );
  });
  test('one distinct parent read, preflight before bytes, final HEAD and no Git on reload', () async {
    final git = _Trace();
    final c = await lockScene(git: git);
    git.add(fix, {file: original, 'test/Parcel_test.dart': correction}, []);
    checkout(c, other, {spec: assertion});
    git.links[other] = [base, fix, base];
    await lockFiles(c);
    final oid = digest(assertion).substring(0, 40);
    expect(git.log, [
      'head',
      'tree $other',
      'parents $other',
      'tree $base',
      'tree $fix',
      'size $oid',
      'blob $oid',
      'head',
    ]);
    expect(
      rows(c.events.last['report'] as Fields, 'files').single['introduced'],
      false,
    );
    await reopen(c);
    await _finishChild(c);
    git.log.clear();
    checkout(c, candidate, {});
    git.trees.remove(base);
    refused(await c.submit(code: 1), 'test_lock.file_missing');
    expect(git.log, ['tree $candidate']);
  });
  test(
    'head movement after object access never publishes a manifest',
    () async {
      final g = _Trace();
      final c = await lockScene(git: g);
      checkout(c, other, {spec: assertion});
      g.duringRead = () {
        if (g.log.last.startsWith('blob ')) g.current = head;
      };
      refused(await lockFiles(c, code: 1), 'test_lock.head_moved');
      expect(g.log.last, 'head');
      expect(c.events.map((e) => e['action']), ['create']);
      await reopen(c);
    },
  );
  test('preflight enforces this host’s limits before any blob read', () async {
    for (final (key, n, rule) in [
      ('maxFiles', 1, 'test_lock.too_many_files'),
      ('maxFileBytes', 2, 'test_lock.file_too_large'),
      ('maxTotalBytes', 6, 'test_lock.total_too_large'),
    ]) {
      final git = _Trace();
      final c = await lockScene(
        git: git,
        patches: [
          if (key == 'maxTotalBytes') _set('maxFileBytes', 5),
          _set(key, n),
        ],
      );
      checkout(c, other, {spec: '1234', helper: '5678'});
      refused(
        await lockFiles(
          c,
          input: manifest(
            other,
            files: [
              {'path': spec},
              {'path': helper},
            ],
          ),
          code: 1,
        ),
        rule,
      );
      expect(git.log.where((s) => s.startsWith('blob ')), isEmpty);
    }
  });
  test('historical replacements, repeated grants and tested-tree proof survive offline replay', () async {
    final c = await lockScene();
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    await _finishChild(c);
    final s = c.s;
    s.answer = 'approve-test $storyId';
    const latest = 'expect(receipt.id, isNotEmpty);\n';
    checkout(c, fix, {spec: correction});
    checkout(c, head, {spec: latest});
    await approve(c, assertion, fix);
    await reopen(c);
    refused(
      await approve(c, assertion, head, code: 1),
      'test_lock.grant_stale_old_digest',
    );
    await approve(c, correction, head);
    await reopen(c);
    c.git.current = fix;
    refused(await c.submit(code: 1), 'test_lock.digest_mismatch');
    checkout(c, candidate, {spec: latest});
    await c.submit();
    final proof = c.submission['testLock'] as Fields;
    expect(rows(proof, 'activeGrants').single['position'], 4);
    final packet = jsonEncode((await c.packet('correctness'))['testLock']);
    for (final commit in [fix, head]) {
      expect(packet, contains(commit));
    }
    await c.verdict();
    c.git.add(merge, {file: changed, spec: latest}, [base, candidate]);
    await c.finish(
      input: {
        ...c.evidence(),
        'checkout': 'pr-merge',
        'pr': 7,
        'head': candidate,
        'tested': merge,
      },
    );
    final report = c.events.last['report'] as Fields;
    expect((report['testLock'] as Fields)['commit'], candidate);
    expect((report['testedTestLock'] as Fields)['commit'], merge);
    c.git.trees.clear();
    c.git.blobs.clear();
    await reopen(c);
    await _corrupt(
      c,
      'approve-test',
      (r) => r['grantDigest'] = '0' * 64,
      'test_lock.grant_replay',
    );
    for (final (action, key) in [
      ('submit-code', 'testLock'),
      ('pass-code', 'testLock'),
      ('finish', 'testLock'),
      ('finish', 'testedTestLock'),
    ]) {
      await _corrupt(
        c,
        action,
        (r) => rows(r[key] as Fields, 'activeGrants').single['position'] = 3,
        'test_lock.proof_replay',
      );
    }
  });
  test('stale and malformed lock input, owner denial and wrong grant mode never publish', () async {
    final c = await lockScene();
    final s = c.s;
    checkout(c, other, {spec: assertion});
    refused(
      await s.write(
        'lock-tests',
        storyId,
        agent: author,
        text: jsonEncode(manifest(other)),
        rev: '0' * 64,
        code: 1,
      ),
      'store.stale_revision',
    );
    refused(
      await lockFiles(c, input: {'commit': other}, code: 1),
      'test_lock.files_required',
    );
    await lockFiles(c);
    checkout(c, fix, {spec: correction});
    s.answer = 'no';
    refused(await approve(c, assertion, fix, code: 1), 'commands.confirm_text');
    c.git.trees[fix]![spec] = (
      mode: '100755',
      object: c.git.trees[fix]![spec]!.object,
    );
    refused(
      await approve(c, assertion, fix, code: 1),
      'test_lock.grant_mode_mismatch',
    );
    await reopen(c);
    expect(c.events.map((e) => e['action']), ['create', 'lock-tests']);
  });
  test(
    'selection changes at the approval prompt invalidate the prepared grant',
    () async {
      final c = await lockScene();
      checkout(c, other, {spec: assertion});
      await lockFiles(c);
      checkout(c, fix, {spec: correction});
      final patch = _set('maxFiles', 20);
      final current = [patch];
      c.s.runner = await loadWorkflow(
        comparison: c.git,
        patches: [patch],
        rereadSources: () async => current,
      );
      c.s.answer = 'approve-test $storyId';
      c.s.duringPrompt = () {
        current[0] = _set('maxFiles', 21);
      };
      final before = c.s.snapshot();
      refused(
        await approve(c, assertion, fix, code: 1),
        'workflow.configuration_changed',
      );
      expect(c.s.prompts, hasLength(1));
      expect(c.s.snapshot(), before);
    },
  );
  test(
    'pending bytes survive submit but only their exact deletion may pass',
    () async {
      final c = await lockScene();
      checkout(c, other, {spec: '$marker\r\n$assertion'});
      await lockFiles(c, line: 1);
      await _finishChild(c);
      await c.submit();
      await reopen(c);
      refused(await c.verdict(code: 1), 'test_lock.pending_marker_remaining');
      await c.withdraw();
      checkout(c, fix, {spec: '$assertion\n'});
      refused(await c.submit(code: 1), 'test_lock.digest_mismatch');
      checkout(c, head, {spec: assertion});
      final tree = c.git.trees[head]!;
      tree[spec] = (mode: '100755', object: tree[spec]!.object);
      refused(await c.submit(code: 1), 'test_lock.mode_changed');
      checkout(c, candidate, {spec: assertion});
      await c.submit();
      await c.verdict();
      await c.finish();
      await reopen(c);
      expect(
        rows(c.submission['testLock'] as Fields, 'files').single['match'],
        'markerRemoved',
      );
    },
  );
  test('unassigned historical evidence gains ownership once without re-reading HEAD', () async {
    final g = _Trace();
    final c = await lockScene(child: false, git: g);
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    final sealed = jsonEncode(c.events.last);
    final t = await c.s.task(c.id);
    await reopen(c);
    const stable = 'test/stable_test.dart';
    Future<SuiteSelection> select() => selectSuites(
      store: c.s.store,
      codec: c.s.runner.codec,
      source: g,
      checkout: head,
      discovered: [spec, stable],
    );
    checkout(c, head, {spec: assertion, stable: correction}, parent: other);
    await expectLater(
      select(),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'unassigned',
          allOf(contains(spec), contains(storyId)),
        ),
      ),
    );
    final input = {
      'commit': other,
      'manifestDigest': (c.events[1]['report'] as Fields)['manifestDigest'],
      'files': [
        {'path': spec, 'task': t},
      ],
    };
    Future<Result> upgrade(Fields fields, int code) => c.s.write(
      'upgrade-lock',
      c.id,
      agent: author,
      text: jsonEncode(fields),
      code: code,
    );
    refused(
      await upgrade({...input, 'commit': head}, 1),
      'test_lock.commit_mismatch',
    );
    g.log.clear();
    await upgrade(input, 0);
    expect(g.log, isNot(contains('head')));
    expect(jsonEncode(c.events[1]), sealed);
    await reopen(c);
    refused(await upgrade(input, 1), 'test_lock.already_assigned');
    expect((await select()).skipped.keys, [spec]);
    await _corrupt(
      c,
      'upgrade-lock',
      (r) => r['upgradeDigest'] = '0' * 64,
      'test_lock.upgrade_replay',
    );
  });
}
