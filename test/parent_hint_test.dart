import 'support/session.dart';

void main() {
  for (final json in [true, false]) {
    test('last child points to its story despite other ready work ($json)', () async {
      final s = Session([
        plan(),
        work(storyId, assignee: 'sam'),
        work(first, parent: storyId, status: 'active'),
        work(second),
      ]);
      final revision = s.revision(storyId);
      final result = await s.write('finish', first, reason: 'Seen', json: json);
      final command =
          'dandori finish $storyId --person sam --revision $revision --reason EVIDENCE';
      if (json) {
        final parent = data(result)['parent'] as Fields;
        expect(parent, containsPair('id', storyId));
        expect(parent, containsPair('kind', 'story'));
        expect(parent, containsPair('title', 'Delivery story'));
        expect(parent, containsPair('revision', revision));
        expect(parent, containsPair('person', 'sam'));
        expect(parent, containsPair('role', 'assignee'));
        expect(parent, containsPair('prerequisite', null));
        expect(parent['command'], command);
      } else {
        expect(result.out, contains('Delivery story'));
        expect(result.out, contains(command));
      }
      expect(s.revision(storyId), revision);
      expect(data(await s.run(['next']))['id'], second);
    });
  }

  test('last epic points to the owner; closing the root has no hint', () async {
    final s = Session([
      plan(),
      work(epicId),
      work(first, parent: epicId, status: 'done'),
    ]);
    final parent =
        data(await s.write('finish', epicId, reason: 'Done'))['parent']
            as Fields;
    expect(parent['id'], planId);
    expect(parent['person'], owner);
    expect(parent['role'], 'owner');
    expect(parent['command'], isNot(contains('--agent')));
    expect(parent['revision'], s.revision(planId));
    final waiting =
        (data(await s.run(['next']))['parents'] as List).single as Fields;
    for (final key in [
      'command',
      'role',
      'revision',
      'person',
      'prerequisite',
    ]) {
      expect(parent[key], waiting[key], reason: key);
    }
    expect(
      data(await s.write('finish', planId, reason: 'Done')),
      isNot(contains('parent')),
    );
  });

  for (final blocked in ['none', epicId, storyId]) {
    test('last drop explains the remaining prerequisite: $blocked', () async {
      final s = Session([
        plan(),
        work(epicId, status: blocked == epicId ? 'blocked' : 'open'),
        work(
          storyId,
          parent: epicId,
          status: blocked == storyId ? 'blocked' : 'open',
        ),
        work(first, parent: storyId),
        if (blocked != 'none') work(second, parent: storyId, status: 'done'),
      ]);
      final parent =
          data(await s.write('drop', first, reason: 'Obsolete'))['parent']
              as Fields;
      expect(parent['id'], storyId);
      expect(
        parent['prerequisite'],
        matches(
          RegExp(
            blocked == 'none' ? 'done|dropped' : 'block|resume',
            caseSensitive: false,
          ),
        ),
      );
      expect(s.store.writes, 1);
    });
  }

  test('no premature hints on a live sibling, preview or refusal', () async {
    final s = Session([plan(), work(first, status: 'active'), work(second)]);
    expect(
      data(await s.write('finish', first, reason: 'Done')),
      isNot(contains('parent')),
    );
    final preview = await s.write(
      'drop',
      second,
      reason: 'Skip',
      preview: true,
    );
    expect(data(preview), isNot(contains('parent')));
    final refusal = await s.write(
      'drop',
      second,
      reason: 'Skip',
      agent: author,
      code: 1,
    );
    expect(refusal.out, isNot(contains('dandori finish')));
  });
}
