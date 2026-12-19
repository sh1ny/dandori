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
    'last completed review is the baseline even after abandoned changes',
    () async {
      final c = await Scene.open();
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      c.git.add(other, {file: 'abandoned();\n'}, [candidate]);
      c.git.current = other;
      await c.submit();
      await c.withdraw();
      c.git.add(fix, {file: 'caller();\nfixed();\n'}, [other]);
      c.git.current = fix;
      await c.submit();
      await c.restart();
      final p = await c.packet('correctness');
      expect(p['round'], 2);
      final diff = jsonEncode(p['diff']);
      expect(diff, contains('newCall();'));
      expect(diff, contains('fixed();'));
      for (final hidden in ['caller();', 'old();', 'abandoned();']) {
        expect(diff, isNot(contains(hidden)));
      }
      expect(jsonEncode(p['findings']), contains('1.correctness.1'));
      expect(p, isNot(contains('history')));
      expect(p, isNot(contains('notes')));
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
      await c.verdict(request: true, findings: [issue(side: 'old')]);
      expect(c.status, 'fixing');
    },
  );
}
