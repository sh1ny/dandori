@Tags(['pending'])
library;

import 'support/code_review.dart';

void main() {
  test('pinned assignment survives a team change without copying source into history', () async {
    final c = await Scene.open(complexity: 'complex');
    await c.submit();
    final before = await c.packet('security');
    expect(before['reviewer'], 'security');
    expect(before['candidate'], candidate);
    expect(before['revision'], c.s.revision(c.id));
    expect(before['round'], 1);
    expect(before['batchRound'], 1);
    final skill = before['skill'] as Fields;
    expect(skill['id'], 'dandori-security');
    expect(digest(before['instructions'] as String), skill['sha256']);
    expect(jsonEncode(before['diff']), contains('newCall();'));
    expect(jsonEncode(before['diff']), isNot(contains('caller();')));
    expect(jsonEncode(c.events), isNot(contains('newCall();')));
    await c.restart(
      patches: [
        layer(
          '  - {op: set, path: "reviewers[id=security].skill", value: dandori-simplicity}',
        ),
      ],
    );
    expect(await c.packet('security'), before);
    await c.s.run(['code-review', c.id, '--reviewer', 'missing'], code: 1);
    c.git.blobs.clear();
    await c.s.run(['code-review', c.id, '--reviewer', 'security'], code: 1);
    final calls = c.git.calls;
    await c.s.run(['check']);
    expect(c.git.calls, calls);
  });
  test(
    'listing and role packets show selected coverage and supplement',
    () async {
      final c = await Scene.open();
      await c.submit(
        extra: {
          'hits': [
            {
              'id': 'harm',
              'location': 'src/parcel.dart:2',
              'reason': 'Cannot recover a deleted receipt.',
            },
          ],
          'supplement': supplement,
        },
      );
      final list = await c.packet();
      expect(list['rank'], 3);
      expect(rows(list, 'reviewers').map((r) => r['id']), high);
      expect(jsonEncode(await c.packet('security')), contains('Two callers.'));
    },
  );
  test(
    'exact repeated lines and deletion coordinates survive line shifts',
    () async {
      final c = await Scene.open();
      c.git.add(base, {file: 'a\na\nb\n'}, []);
      c.git.add(candidate, {file: 'a\nb\na\n'}, [base]);
      await c.submit();
      final diff = rows(await c.packet('correctness'), 'diff');
      expect(diff.map((r) => [r['side'], r['line']]), [
        ['old', 2],
        ['new', 3],
      ]);
    },
  );
}
