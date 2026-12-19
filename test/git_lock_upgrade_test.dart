import 'support/planning.dart';

const keep = 'test/stable_test.dart';

void main() {
  test('upgrade is explicit, author-only, one-shot and tied to the original objects', () async {
    final c = await story();
    c.git.add(base, {file: original, helper: 'older fixture'}, []);
    checkout(c, other, {spec: assertion, helper: 'fixture'});
    await lockFiles(
      c,
      input: manifest(
        other,
        files: [
          {'path': spec},
          {'path': helper},
        ],
      ),
    );
    final originalEvent = jsonEncode(c.events.last);
    final digestValue = (c.events.last['report'] as Fields)['manifestDigest'];
    final firstTask = await c.s.task(c.id);
    final second = await c.s.task(c.id);
    final files = [
      {'path': helper, 'task': second},
      {'path': spec, 'task': firstTask},
    ];
    final payload = <String, Object?>{
      'commit': other,
      'manifestDigest': digestValue,
      'files': files,
    };
    Future<Result> upgrade({
      Fields? body,
      String agent = author,
      int code = 1,
      bool preview = false,
    }) => c.s.write(
      'upgrade-lock',
      c.id,
      agent: agent,
      code: code,
      preview: preview,
      text: jsonEncode(body ?? payload),
    );
    checkout(c, head, {
      spec: correction,
      helper: 'fixture',
      keep: 'pass',
    }, parent: other);
    refused(await upgrade(agent: 'maker'), 'states.actor');
    for (final (bad, rule) in <(Fields, String)>[
      ({'commit': head}, 'test_lock.commit_mismatch'),
      ({'manifestDigest': '0' * 64}, 'test_lock.manifest_mismatch'),
      (
        {
          'files': [files.first],
        },
        'test_lock.incomplete_mapping',
      ),
      (
        {
          'files': [files.first, files.first],
        },
        'test_lock.duplicate_path',
      ),
      (
        {
          'files': [
            files.first,
            {'path': spec, 'task': c.id},
          ],
        },
        'test_lock.invalid_task',
      ),
    ]) {
      refused(await upgrade(body: {...payload, ...bad}), rule);
    }
    final tree = c.git.trees.remove(other)!;
    refused(await upgrade(), 'test_lock.commit_unreadable');
    c.git.trees[other] = tree;
    await upgrade(code: 0, preview: true);
    await upgrade(code: 0);
    expect(
      jsonEncode(c.events.firstWhere((e) => e['action'] == 'lock-tests')),
      originalEvent,
    );
    expect(c.events.last['action'], 'upgrade-lock');
    refused(await upgrade(), 'test_lock.already_assigned');
    await c.s.invalidHistory(c.id, (events) {
      events.last = jsonDecode(
        jsonEncode(events.last).replaceAll(firstTask, second),
      ) as Fields;
    });
    c.git.add(fix, {spec: assertion, helper: 'fixture', keep: 'pass'}, [head]);
    c.git.current = fix;
    c.git.trees.remove(other);
    c.git.links.clear();
    await reopen(c);
    final report = c.events.last['report'] as Fields;
    expect(report['commit'], other);
    expect(report['manifestDigest'], digestValue);
    final assigned = {for (final f in rows(report, 'files')) f['path']: f};
    expect(assigned[spec]!['task'], firstTask);
    expect(assigned[spec]!['introduced'], true);
    expect(assigned[helper]!['task'], second);
    expect(assigned[helper]!['introduced'], false);
  });
  test(
    'upgrading a unit-only lock keeps the approved bytes in force',
    () async {
      final c = await story();
      final task = await c.s.task(c.id);
      final otherTask = await c.s.task(c.id);
      checkout(c, other, {spec: assertion});
      await lockFiles(c);
      final manifestDigest =
          (c.events.last['report'] as Fields)['manifestDigest'];
      checkout(c, fix, {spec: correction}, parent: other);
      c.s.answer = 'approve-test ${c.id}';
      await approve(c, assertion, fix);
      final grant = jsonEncode(c.events.last);
      await c.s.write(
        'upgrade-lock',
        c.id,
        agent: author,
        text: jsonEncode({
          'commit': other,
          'manifestDigest': manifestDigest,
          'files': [
            {'path': spec, 'task': task},
          ],
        }),
      );
      await reopen(c);
      expect(
        jsonEncode(c.events.firstWhere((e) => e['action'] == 'approve-test')),
        grant,
      );
      final binding = rows(c.events.last['report'] as Fields, 'files').single;
      expect(binding['task'], task);
      expect(binding['introduced'], true);
      for (final id in [task, otherTask]) {
        await c.s.write('start', id, agent: 'maker');
        await c.s.write('finish', id, agent: 'maker', reason: 'Verified');
      }
      checkout(c, head, {spec: assertion}, parent: fix);
      refused(await c.submit(code: 1), 'test_lock.digest_mismatch');
      checkout(c, candidate, {spec: correction}, parent: head);
      await c.submit();
      expect(
        jsonEncode((await c.packet('correctness'))['testLock']),
        contains(digest(correction)),
      );
      await c.verdict();
      await c.finish();
      await reopen(c);
      expect(c.status, 'done');
    },
  );
  test('an assigned lock cannot be reassigned with an upgrade', () async {
    final c = await story();
    await c.s.task(c.id);
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    final second = await c.s.task(c.id);
    final result = await c.s.write(
      'upgrade-lock',
      c.id,
      agent: author,
      code: 1,
      text: jsonEncode({
        'commit': other,
        'manifestDigest': (c.events.last['report'] as Fields)['manifestDigest'],
        'files': [
          {'path': spec, 'task': second},
        ],
      }),
    );
    refused(result, 'test_lock.already_assigned');
  });
}
