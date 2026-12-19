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
}
