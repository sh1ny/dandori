@Tags(['pending'])
library;

import 'support/code_review.dart';

import 'support/rejections.dart';

void main() {
  test('a third pass permits a finish preview before handoff', () async {
    final c = await Scene.open();
    await reject(c, 2);
    await c.submit();
    await c.verdict(decisions: [decision('1.correctness.1', 'resolved')]);
    await c.finish(preview: true);
    expect(c.status, 'reviewed');
  });
  test(
    'waiting parents guide submission, review and CI without claiming success',
    () async {
      final c = await Scene.open(empty: true);
      final hint = data(await c.complete())['parent'] as Fields;
      expect(hint['command'], contains('submit-code'));
      expect(hint['command'], contains(c.s.revision(c.id)));
      expect(hint['command'], contains('--text-file'));
      expect(hint['person'], owner);
      Future<void> guidance(List<String> facts) async {
        final before = c.s.snapshot();
        for (final args in [
          ['next'],
          ['show', c.id],
        ]) {
          for (final json in [true, false]) {
            final result = await c.s.run(args, json: json);
            final view = json
                ? jsonEncode(
                    args.first == 'next'
                        ? rows(data(result), 'parents').single
                        : data(result)['next'],
                  )
                : result.out;
            for (final fact in facts) {
              expect(view, contains(fact));
            }
          }
        }
        expect(c.s.snapshot(), before);
        expect(c.s.prompts, isEmpty);
      }

      await guidance(['submit-code', c.id, c.s.revision(c.id)]);
      await c.submit();
      await guidance(['code-review', 'correctness']);
      await c.verdict();
      await guidance(['finish', c.id, '--text-file', c.s.revision(c.id)]);
      final waiting = rows(data(await c.s.run(['next'])), 'parents').single;
      expect(waiting['ci'], containsPair('candidate', candidate));
      final ci = waiting['ci'] as Fields;
      expect(ci['runBeforeNextStory'], true);
      expect(ci['dispatchAtPassHead'], true);
      expect(ci['conclusion'], isNull);
      final help = await c.s.run(['--help'], json: false);
      for (final flag in [
        'submit-code',
        '--reviewer',
        'request-code',
        'pass-code',
        'reassign-code',
        '--text-file',
      ]) {
        expect(help.out, contains(flag));
      }
    },
  );
  test('open blocker and exhausted batch direct the owner to handoff', () async {
    final c = await Scene.open(
      patches: [
        layer(
          '  - {op: set, path: "steps[id=story-review].roundLimit", value: 1}',
        ),
      ],
    );
    await c.submit();
    await c.verdict(request: true, findings: [issue()]);
    final hint = rows(data(await c.s.run(['next'])), 'parents').single;
    expect(hint['role'], 'owner');
    expect(hint['command'], contains('reassign-code'));
    expect(hint['command'], isNot(contains('--agent')));
    expect(jsonEncode(hint), contains('1.correctness.1'));
    expect(hint['round'], 1);
    expect(hint['roundLimit'], 1);
  });
}
