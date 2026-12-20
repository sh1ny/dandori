@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/default_workflow_bundle.dart'
    show bundledDefaultSkills;

import 'support/guard.dart';

void main() {
  test('create --depends allows present records of a blocked group and refuses absent reserved children', () async {
    final customYaml = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst(
          '  - id: task\n    prefix: t\n    root: false\n    directory: tasks\n    children: []',
          '  - id: task\n    prefix: t\n    root: false\n    directory: tasks\n    children: [story]',
        )
        .replaceFirst(
          '      - id: task-v3\n        format: 3\n        initial: task-v3-open',
          '      - id: task-v3\n        format: 3\n        initial: task-v3-open\n        canHaveChildrenIn: [task-v3-open]',
        );
    final runner = await loadWorkflow(
      project: source(customYaml, 'custom.yaml'),
      resources: [
        for (final entry in bundledDefaultSkills.entries)
          (name: entry.key, bytes: entry.value),
      ],
    );
    final s = Project(runner);
    final changeId = await s.create(
      brief(bullets: ['simple | Read.', 'simple | Send.']),
    );
    await s.write('submit', changeId, agent: author);
    final scene = Scene(s, Trees(), changeId);
    await releaseWork(scene);
    final tasks = children(scene);
    expect(tasks, hasLength(2));

    final presentChild = tasks.first;
    final presentId = idOf(presentChild);
    final missingId = idOf(tasks.last);
    final brokenRoot = altered(
      s.item(changeId),
      (receipt) => rows(receipt, 'children').last['digest'] = '0' * 64,
    );
    final storyUnderPresent = work(storyId, parent: presentId);

    final db = Memory([brokenRoot, presentChild, storyUnderPresent]);

    // Depending on a present record of the blocked group succeeds.
    final ok = await command(runner, db, s, [
      'create',
      '--kind',
      'task',
      '--parent',
      storyId,
      '--depends',
      presentId,
      '--person',
      owner,
      '--agent',
      author,
      '--summary',
      'Depends on present task',
      '--field',
      'complexity="simple"',
      '--text-file',
      '-',
    ], text: body(taskBody()));
    expect(ok.code, 0, reason: ok.out);
    final createdId = data(ok)['id'] as String;
    expect(db.get(createdId)!.item.fields['depends'], [presentId]);
    expect(ok.out, contains(changeId));
    expect(ok.out, contains('release.digest_mismatch'));

    // Depending on an absent reserved child of the blocked group is refused.
    final writesBefore = db.writes;
    final refusedDep = await command(runner, db, s, [
      'create',
      '--kind',
      'task',
      '--parent',
      storyId,
      '--depends',
      missingId,
      '--person',
      owner,
      '--agent',
      author,
      '--summary',
      'Depends on missing reserved task',
      '--field',
      'complexity="simple"',
      '--text-file',
      '-',
    ], text: body(taskBody()));
    refused(refusedDep, 'release.digest_mismatch');
    expect(refusedDep.out, contains(missingId));
    expect(db.writes, writesBefore);

    // Mutating the blocked owner, its present child, its reserved child, or
    // creating directly under the blocked owner stays refused.
    for (final args in [
      edit(db.get(changeId)!),
      edit(db.get(presentId)!),
      ['start', missingId, '--person', owner, '--revision', '0' * 64],
      [
        'create',
        '--kind',
        'task',
        '--parent',
        changeId,
        '--person',
        owner,
        '--agent',
        author,
        '--summary',
        'Under blocked change',
        '--field',
        'complexity="simple"',
        '--text-file',
        '-',
      ],
    ]) {
      final blocked = await command(
        runner,
        db,
        s,
        args,
        text: args.first == 'create' ? body(taskBody()) : 'Blocked edit',
      );
      refused(blocked, 'release.digest_mismatch');
      expect(db.writes, writesBefore);
    }
  });
}
