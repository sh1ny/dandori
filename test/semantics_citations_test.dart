import 'package:dandori/src/comparison_scope.dart';

import 'support/planning.dart';

void main() {
  test(
    'two snapshots distinguish invalid, outside and current coordinates',
    () async {
      final g = Trees()
        ..add(base, {
          file: 'a\nb\nc\n',
          'prior': 'x',
          'now': 'y',
          'opaque': 'before',
        }, [])
        ..add(
          candidate,
          {file: 'A\nB\nc\n', 'prior': 'x\n', 'now': 'y', 'opaque': 'before'},
          [base],
        )
        ..add(
          fix,
          {file: 'A\nZ\nC\n', 'prior': 'x\n', 'now': 'y\n', 'opaque': '\u0000'},
          [base],
        )
        ..current = fix;
      final scope = await verdictCitations(
        comparison: g,
        workflow: defaultWorkflow,
        id: storyId,
        submission: {
          'round': 2,
          'base': base,
          'roundBase': candidate,
          'candidate': fix,
        },
      );
      expect(scope.error, isNull);
      final at = scope.lookup!;
      final calls = g.calls;
      for (final (side, line, expected) in [
        ('old', 1, null),
        ('old', 2, true),
        ('old', 3, true),
        ('new', 1, false),
        ('new', 2, true),
        ('new', 3, true),
        ('new', 4, null),
      ]) {
        expect(
          at(file, 'content', side, line),
          expected,
          reason: '$side $line',
        );
      }
      expect(at('prior', 'metadata', 'new', 1), false);
      expect(at('now', 'metadata', 'new', 1), true);
      expect(at('now', 'metadata', 'old', 1), isNull);
      expect(at('now', 'metadata', 'new', 2), isNull);
      expect(at('NOW', 'metadata', 'new', 1), isNull);
      expect(at('opaque', 'content', 'new', 1), isNull);
      expect(g.calls, calls);
    },
  );

  test(
    'round-only deletion and cumulative-only addition are not interchangeable',
    () async {
      final c = await Scene.open();
      c.git.add(base, {file: 'a\nb\nc\n'}, []);
      c.git.add(candidate, {file: 'A\nB\nc\n'}, [base]);
      await c.submit();
      await c.verdict();
      await c.withdraw(passed: true);
      c.git.add(fix, {file: 'A\nb\nc\n'}, [base]);
      c.git.current = fix;
      await c.submit();
      refused(
        await c.verdict(findings: [issue(side: 'old', line: 1)], code: 1),
        'code_review.invalid_citation',
      );
      await c.verdict(
        request: true,
        findings: [
          issue(line: 1),
          issue(side: 'old'),
          issue(),
        ],
      );
      final role = rows(c.events.last['report'] as Fields, 'reports').single;
      expect(rows(role, 'findings').map((f) => f['inChangedScope']), [
        false,
        true,
        true,
      ]);
      await c.submit();
      expect(
        rows(await c.packet('correctness'), 'findings').map((f) => f['id']),
        ['2.correctness.2', '2.correctness.3'],
      );
    },
  );

  test(
    'a verdict checks one committed range regardless of reports and findings',
    () async {
      final c = await Scene.open(hit: 'state');
      await c.submit();
      final before = c.git.calls;
      await c.verdict(roles: high, preview: true);
      final reads = c.git.calls - before;
      final many = c.envelope(roles: high);
      for (final r in rows(many, 'reports')) {
        r['findings'] = [
          for (var i = 0; i < 12; i++) issue(severity: 'moderate'),
        ];
      }
      final start = c.git.calls;
      await c.verdict(input: many, preview: true);
      expect(c.git.calls - start, reads);
      c.git.blobs.clear();
      refused(await c.verdict(roles: high, code: 1), 'code_review.git_error');
    },
  );

  test(
    'later round with legacy missing base reuses the cumulative comparison',
    () async {
      final g = Trees();
      final read = (int round) => verdictCitations(
        comparison: g,
        workflow: defaultWorkflow,
        id: storyId,
        submission: {'base': base, 'candidate': candidate, 'round': round},
      );
      final first = await read(1);
      expect(first.lookup!(file, 'content', 'old', 2), true);
      expect(first.lookup!(file, 'content', 'new', 1), isNull);
      final calls = g.calls;
      final later = await read(2);
      expect(later.lookup!(file, 'content', 'new', 2), true);
      expect(g.calls - calls, calls);
    },
  );
}
