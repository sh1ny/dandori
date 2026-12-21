import 'dart:io';

import 'package:dandori/src/git_comparison.dart' show resolveGitExecutable;

import 'support/code_review.dart';

void main() {
  for (final sensitivePath in [
    'lib/src/auth.dart',
    'src/permissions.yaml',
    'Security/x.dart',
  ]) {
    test(
      'sensitive-path rule matches filename stem and ASCII case-folded segment: $sensitivePath',
      () async {
        final c = await Scene.open();
        c.git.add(
          candidate,
          {file: original, sensitivePath: 'updated();\n'},
          [base],
        );
        // Light task without supplement must fail because harm trigger fires.
        await c.submit(code: 1);
        await c.submit(extra: {'supplement': supplement});
        final p = c.submission;
        expect(p['rank'], 3);
        expect(rows(p, 'reviewers').map((r) => r['id']), high);
        expect(jsonEncode(c.events.last), contains(sensitivePath));
      },
    );
  }

  test(
    'CRLF-only and EOF-newline-only changes produce non-empty diff lines',
    () async {
      // 1. LF -> CRLF change
      final c1 = await Scene.open();
      c1.git.add(base, {file: 'alpha\nbeta\n'}, []);
      c1.git.add(candidate, {file: 'alpha\r\nbeta\r\n'}, [base]);
      await c1.submit();
      final p1 = await c1.packet('correctness');
      expect(rows(p1, 'diff'), isNotEmpty);

      // 2. Trailing EOF newline removal is recorded as a metadata unit.
      final c2 = await Scene.open();
      c2.git.add(base, {file: 'alpha\nbeta\n'}, []);
      c2.git.add(candidate, {file: 'alpha\nbeta'}, [base]);
      await c2.submit();
      final p2 = await c2.packet('correctness');
      expect(rows(p2, 'eofChanges'), [
        {'path': file, 'kind': 'eof-newline-removed'},
      ]);
    },
  );

  test('pinned instructions survive a patch changing skill text and emit a drift note', () async {
    final c = await Scene.open(complexity: 'complex');
    await c.submit();
    final before = await c.packet('security');
    final pinnedInstructions = before['instructions'] as String;
    expect(before['note'], isNull);

    // Verify packet includes required context separation & metadata fields.
    expect(before['submit'], 2);
    expect(before['reasons'], isA<List<Object?>>());
    expect(before['comparison'], isA<Map<String, Object?>>());
    expect(before['subjectNotice'], isA<String>());
    final ctx = before['context'] as Map<String, Object?>;
    expect(ctx['acceptance'], isA<String>());

    // Patch dandori-security to a new directory + version + text + sha256.
    const updatedBody =
        '---\nname: dandori-security\ndescription: Updated security skill.\n---\n\nUpdated security instructions v2.\n';
    final updatedSha = digest(updatedBody);
    final patch = layer(
      '  - {op: set, path: "skills[id=dandori-security].directory", value: "custom-security"}\n'
      '  - {op: set, path: "skills[id=dandori-security].version", value: "2.0.0"}\n'
      '  - {op: set, path: "skills[id=dandori-security].sha256", value: "$updatedSha"}',
    );
    c.s.runner = await loadWorkflow(
      comparison: c.git,
      patches: [
        formats(['story', 'task']),
        patch,
      ],
      resources: [
        (name: 'custom-security/SKILL.md', bytes: utf8.encode(updatedBody)),
      ],
    );
    await c.s.run(['check']);

    final after = await c.packet('security');
    expect(after['instructions'], pinnedInstructions);
    expect(after['skill'], before['skill']);
    expect(after['note'], contains('dandori-security'));
  });

  test('offline replay rejects dropped reviewer, missing floor reviewer, or missing excluded implementer', () async {
    final c = await Scene.open(complexity: 'complex');
    await c.submit();

    // Tampering excluded to remove implementer must fail replay.
    await c.s.invalidHistory(c.id, (events) {
      final report = events.last['report'] as Fields;
      report['excluded'] = <Fields>[];
    });

    // Tampering reviewers to drop a rank-required reviewer must fail replay.
    await c.s.invalidHistory(c.id, (events) {
      final report = events.last['report'] as Fields;
      (report['reviewers'] as List).removeLast();
    });
  });

  test('packet context resolves renamed scenario, criteria, and riskBar sections from workflow roles', () async {
    final renamePatch = layer(
      '  - {op: set, path: "kinds[id=story].formats[id=story-v2].sections[id=scenario].name", value: Summary}\n'
      '  - {op: set, path: "kinds[id=story].formats[id=story-v2].sections[id=acceptance].name", value: Checks}\n'
      '  - {op: set, path: "kinds[id=plan].formats[id=plan-v2].sections[id=risk].name", value: Bar}',
    );
    final git = Trees();
    final runner = await loadWorkflow(
      comparison: git,
      patches: [
        formats(['story', 'task']),
        renamePatch,
      ],
    );
    final draftPlan = reviewPlan();
    final renamedPlanSections = <String, String>{
      for (final e in draftPlan.sections.entries)
        (e.key == 'Risk' ? 'Bar' : e.key): e.value,
    };
    final s = Project(runner, [
      (
        fields: draftPlan.fields,
        title: draftPlan.title,
        sections: renamedPlanSections,
      ),
    ])..answer = 'accept $planId';
    git.locked = () => s.store.held;
    final revPass = s.revision(planId);
    await s.write(
      'pass',
      planId,
      agent: reviewer,
      args: ['--review', 'rev/1'],
      text: jsonEncode({
        'id': planId,
        'revision': revPass,
        'submit': 2,
        'round': 1,
        'findings': const <Object>[],
        'decisions': const <Object>[],
      }),
    );
    await s.write('accept', planId);
    final createdEpic = await s.create(work(epicId), parent: planId);
    final baseStory = work(storyId);
    final storyIdCreated = await s.create((
      fields: baseStory.fields,
      title: baseStory.title,
      sections: const {
        'Summary': 'Custom scenario.',
        'Checks': '- Custom criterion.',
        'Notes': 'None.',
      },
    ), parent: createdEpic);
    final c = Scene(s, git, storyIdCreated);
    await c.complete();
    await c.submit();
    final pkt = await c.packet('correctness');
    final ctx = pkt['context'] as Map<String, Object?>;
    expect(ctx['scenario'], contains('Custom scenario.'));
    expect(ctx['acceptance'], contains('Custom criterion.'));
    expect(ctx['riskBar'], isA<String>());
    expect((ctx['riskBar'] as String).trim(), isNotEmpty);
  });

  test('resubmission evaluates pinned raiseRules even after a workflow patch changes thresholds', () async {
    final c = await Scene.open();
    await c.submit();
    expect(c.submission['rank'], 1);
    await c.withdraw();

    // Patch size-medium threshold from 100 up to 500 after first submission.
    await c.restart(
      patches: [
        layer(
          '  - {op: set, path: "raiseRules[id=size-medium].threshold", value: 500}',
        ),
      ],
    );
    c.git.add(fix, {file: original, 'more': 'line\n' * 150}, [candidate]);
    c.git.current = fix;
    await c.submit();
    // Pinned threshold (100) must still raise 150 lines to rank 2.
    expect(c.submission['rank'], 2);
    expect(rows(c.submission, 'reviewers').map((r) => r['id']), medium);
  });

  test('generic release gate routes to a custom-named release step', () async {
    final customReleasePatch = layer(
      '  - {op: append, path: steps, value: {id: custom-handoff, formatRef: story-v2, status: custom-handoff}}\n'
      '  - {op: set, path: "steps[id=story-review].roundLimit", value: 1}\n'
      '  - {op: set, path: "steps[id=story-review].release", value: custom-handoff}\n'
      '  - {op: append, path: "transitions[id=story-v2-request-code].edges", value: {id: to-custom, from: story-review, to: custom-handoff, gates: [code-review-release]}}\n'
      '  - {op: remove, path: "transitions[id=story-v2-request-code].edges[id=to-fixing]"}\n'
      '  - {op: append, path: "transitions[id=story-v2-request-code].edges", value: {id: to-fixing, from: story-review, to: story-v2-fixing, loop: code-returns}}\n'
      '  - {op: append, path: "transitions[id=story-v2-drop].edges", value: {id: from-custom, from: custom-handoff, to: story-v2-dropped}}',
    );
    final c = await Scene.open(patches: [customReleasePatch]);
    await c.submit();
    await c.verdict(request: true, findings: [issue()]);
    expect(c.status, 'custom-handoff');
  });

  test('loader refuses a code review step missing its release', () async {
    final workflow = parseWorkflowYaml((
      name: 'default.yaml',
      bytes: bundledWorkflowBytes,
    ));
    final step = rows(
      workflow,
      'steps',
    ).singleWhere((s) => s['id'] == 'story-review');
    final withoutRelease = Map<String, Object?>.from(step);
    expect(withoutRelease.remove('release'), isNotNull);
    final withReleasePatch = layer('''
  - {op: remove, path: "steps[id=story-review]"}
  - {op: append, path: steps, value: ${jsonEncode(step)}}''');
    final missingReleasePatch = layer('''
  - {op: remove, path: "steps[id=story-review]"}
  - {op: append, path: steps, value: ${jsonEncode(withoutRelease)}}''');
    await loadWorkflow(patches: [withReleasePatch]);
    await expectLater(
      loadWorkflow(patches: [missingReleasePatch]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          allOf(contains('story-review'), contains('release')),
        ),
      ),
    );
  });

  test('resolveGitExecutable skips relative, project-local, and git.cmd-only PATH entries', () async {
    final temp = await Directory.systemTemp.createTemp('dandori-git-path-');
    try {
      final project = Directory('${temp.path}${Platform.pathSeparator}repo')
        ..createSync();
      final inProjectBin = Directory(
        '${project.path}${Platform.pathSeparator}bin',
      )..createSync();
      final cmdOnlyDir = Directory(
        '${temp.path}${Platform.pathSeparator}cmd-only',
      )..createSync();
      final validBin = Directory(
        '${temp.path}${Platform.pathSeparator}valid-bin',
      )..createSync();

      final gitName = Platform.isWindows ? 'git.exe' : 'git';
      final sep = Platform.isWindows ? ';' : ':';
      File('${temp.path}${Platform.pathSeparator}$gitName')
          .writeAsStringSync('fake');
      File('${inProjectBin.path}${Platform.pathSeparator}$gitName')
          .writeAsStringSync('fake');
      File('${cmdOnlyDir.path}${Platform.pathSeparator}git.cmd')
          .writeAsStringSync('fake');
      final expectedGit = File(
        '${validBin.path}${Platform.pathSeparator}$gitName',
      )..writeAsStringSync('fake');

      final injectedPath = [
        'relative-bin',
        temp.path,
        inProjectBin.path,
        cmdOnlyDir.path,
        validBin.path,
      ].join(sep);

      final resolved = resolveGitExecutable(
        project.path,
        pathEnv: injectedPath,
        currentDir: temp.path,
      );
      expect(resolved.toLowerCase(), expectedGit.absolute.path.toLowerCase());
    } finally {
      await temp.delete(recursive: true);
    }
  });

  test(
    'EOF-only change is citable only as normalized metadata unit (new:1)',
    () async {
      final c = await Scene.open();
      c.git.add(base, {file: 'alpha\nbeta\n'}, []);
      c.git.add(candidate, {file: 'alpha\nbeta'}, [base]);
      await c.submit();
      final badSide = finding(
        severity: 'major',
        kind: 'behavior',
        at: {
          'unit': {'path': file, 'kind': 'metadata'},
          'line': 1,
          'side': 'old',
        },
      );
      final badLine = finding(
        severity: 'major',
        kind: 'behavior',
        at: {
          'unit': {'path': file, 'kind': 'metadata'},
          'line': 2,
          'side': 'new',
        },
      );
      await c.verdict(request: true, findings: [badSide], code: 1);
      await c.verdict(request: true, findings: [badLine], code: 1);

      final metaFinding = finding(
        severity: 'major',
        kind: 'behavior',
        at: {
          'unit': {'path': file, 'kind': 'metadata'},
          'line': 1,
          'side': 'new',
        },
      );
      await c.verdict(request: true, findings: [metaFinding]);
      expect(c.status, 'fixing');
    },
  );

  test(
    'round-2 major finding on a newly changed line blocks and replays offline',
    () async {
      final c = await Scene.open();
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      c.git.add(
        fix,
        {file: 'caller();\nnewCall();\naddedInRound2();\n'},
        [candidate],
      );
      c.git.current = fix;
      await c.submit();
      final round2Major = issue(line: 3);
      final resolved1 = decision('1.correctness.1', 'resolved');
      await c.verdict(findings: [round2Major], decisions: [resolved1], code: 1);
      await c.verdict(
        request: true,
        findings: [round2Major],
        decisions: [resolved1],
      );
      expect(c.status, 'fixing');
      await c.submit();
      await c.restart();
      final pkt = await c.packet('correctness');
      expect(jsonEncode(pkt['findings']), contains('2.correctness.1'));
      // Proves offline replay preserved 2.correctness.1 as an open blocker.
      await c.verdict(code: 1);
      await c.verdict(decisions: [decision('2.correctness.1', 'resolved')]);
      expect(c.status, 'reviewed');
    },
  );

  test('offline finish replay refuses a testedTreeDigest differing from pinned pass digest', () async {
    final c = await Scene.open();
    await c.submit();
    await c.verdict();
    await c.finish();
    expect(c.status, 'done');

    Future<void> expectInvalidReport(
      void Function(Fields report) mutate,
    ) async {
      final copy = (jsonDecode(jsonEncode(history(c.s.item(c.id)))) as List)
          .cast<Fields>();
      mutate(copy.last['report'] as Fields);
      final bad = Project(c.s.runner, [
        for (final r in c.s.store.rows)
          if (idOf(r.item) == c.id)
            change(r.item, fields: {'history': copy})
          else
            r.item,
      ]);
      final res = await bad.run(['check'], code: 1);
      expect(bad.store.writes, 0);
      final errors = (jsonDecode(res.out)['errors'] as List).cast<Fields>();
      expect(
        errors.any((e) => e['rule'] == 'code_review.invalid_report'),
        isTrue,
        reason: errors.toString(),
      );
    }

    // testedTreeDigest differs from passTreeDigest.
    await expectInvalidReport((report) {
      report['testedTreeDigest'] = '0' * 64;
    });
    // Both report digests equal the same wrong value, exercising the check
    // against the pinned submission digest (latestPassTreeDigest).
    await expectInvalidReport((report) {
      report['passTreeDigest'] = '0' * 64;
      report['testedTreeDigest'] = '0' * 64;
    });
  });
}
