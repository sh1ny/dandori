import 'support/legacy_formats.dart';
import 'support/session.dart';

void main() {
  test(
    'write full parent, dependency and design IDs at mixed depths',
    () async {
      final s = await legacyProject([plan(), work(first)]);
      final epic = await s.create(work(epicId), parent: '12345678');
      final story = await s.create(work(storyId), parent: epic);
      final task = await s.create(
        work(second),
        parent: story,
        args: [
          '--assignee',
          'sam',
          '--design',
          '12345678#db',
          '--depends',
          't-44444444',
        ],
      );
      expect(epic, startsWith('e-'));
      expect(story, startsWith('s-'));
      expect(task, startsWith('t-'));
      expect(s.item(epic).fields['parent'], planId);
      expect(s.item(story).fields['parent'], epic);
      final fields = s.item(task).fields;
      expect(fields['parent'], story);
      expect(fields['status'], 'open');
      expect(fields['assignee'], 'sam');
      expect(fields['depends'], [first]);
      expect(fields['design'], ['$planId#db']);
      expect(history(s.item(task)).single['agent'], author);
      final extra = await s.create(work(third), parent: epic);
      expect(s.item(extra).fields['parent'], epic);
    },
  );

  test('refuse early work, closed parents and invalid links', () async {
    await (await legacyProject([plan(status: 'passed')]))
        .create(work(first), parent: planId, code: 1);
    final s = await legacyProject([
      plan(),
      work(first, status: 'dropped'),
      work(storyId, status: 'dropped'),
    ]);
    for (final parent in [storyId, first, epicId]) {
      await s.create(work(second), parent: parent, code: 1);
    }
    await s.create(
      work(second),
      parent: planId,
      args: ['--depends', first],
      code: 1,
    );
    await s.create(
      work(second),
      parent: planId,
      args: ['--design', '$planId#gone'],
      code: 1,
    );
    await s.create(
      work(epicId),
      parent: planId,
      args: ['--depends', first],
      code: 1,
    );
    expect(s.store.writes, 0);
  });

  for (final (id, description) in [
    (epicId, 'Outcome'),
    (storyId, 'Scenario'),
    (first, 'Work'),
  ]) {
    test(
      'open $description belongs to author or owner, Notes to assignee',
      () async {
        final s = Session([plan(), work(id, assignee: 'sam')]);
        await s.write(
          'replace',
          id,
          agent: author,
          args: ['--section', description],
          text: 'New scope',
        );
        expect(s.item(id).sections[description], 'New scope');
        await s.write(
          'replace',
          id,
          args: ['--section', 'Acceptance'],
          text: '- Check it.',
        );
        expect(s.item(id).sections['Acceptance'], '- Check it.');
        await s.write(
          'replace',
          id,
          person: 'sam',
          args: ['--section', description],
          text: 'Overreach',
          code: 1,
        );
        await s.write(
          'replace',
          id,
          args: ['--section', 'Notes'],
          text: 'Not assigned',
          code: 1,
        );
        await s.write(
          'replace',
          id,
          person: 'sam',
          agent: 'helper',
          args: ['--section', 'Notes'],
          text: 'Progress',
        );
        expect(history(s.item(id)).last, containsPair('section', 'Notes'));
        expect(history(s.item(id)).last['to'], 'open');
      },
    );
  }

  for (final state in ['active', 'blocked', 'done', 'dropped']) {
    test('$state freezes scope and controls Notes', () async {
      final s = Session([plan(), work(first, status: state)]);
      for (final name in ['Work', 'Acceptance']) {
        await s.write(
          'replace',
          first,
          args: ['--section', name],
          text: '- Change',
          code: 1,
        );
      }
      final live = state == 'active' || state == 'blocked';
      await s.write(
        'replace',
        first,
        args: ['--section', 'Notes'],
        text: 'Log',
        code: live ? 0 : 1,
      );
      if (live) {
        final last = history(s.item(first)).last;
        expect(last['action'], 'edit');
        expect(last['to'], state);
        expect(s.item(first).sections['Notes'], 'Log');
      }
    });
  }
}
