@Timeout(Duration(minutes: 5))
@Tags(['pending'])
library;

import 'support/code_review.dart';
import 'support/compiled.dart';

void main() {
  test('unpatched default completes a new story beside old formats', () async {
    final c = await Scene.open(defaults: true);
    expect(c.s.item(c.id).fields['format'], 2);
    expect(c.s.store.rows.last.item.fields['format'], 2);
    await c.submit();
    await c.verdict();
    await c.finish();
    expect(c.status, 'done');
    await c.s.run(['check']);
    final old = Session([
      plan(),
      work(storyId),
      work(first, parent: storyId, status: 'done'),
      change(reviewPlan(), fields: {'id': otherPlan}),
    ]);
    await old.write('finish', storyId, reason: 'Existing review');
    expect(old.item(storyId).fields['status'], 'done');
    await old.run(['check']);
  });
  test(
    'package and standalone default create a triaged proposal outside checkout',
    () async {
      final root = await sandbox();
      final input = body(proposal('harm'));
      final args = [
        'create',
        '--root',
        root.path,
        '--kind',
        'plan',
        '--person',
        owner,
        '--summary',
        'Receipt',
        '--text-file',
        '-',
        '--json',
      ];
      for (final result in [
        await standalone(root, args, input: input),
        await cli(root, args, input: utf8.encode(input)),
      ]) {
        final item = decodeMarkdown(
          await record(root, data(result)['id'] as String).readAsString(),
        ).item;
        expect(item.fields['format'], 3);
        expect(body(item), input);
      }
      await standalone(root, ['check']);
    },
  );
}
