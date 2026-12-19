import 'support/legacy_formats.dart';
import 'support/native.dart';
import 'support/triage.dart';

void main() {
  test(
    'legacy fixtures create a format 2 plan and format 1 children',
    () async {
      final s = await legacyProject([plan()]);
      final id = await s.create(reviewPlan(status: 'draft'));
      final story = await s.create(work(storyId), parent: planId);
      final task = await s.create(work(first), parent: story);
      expect(s.item(id).fields['format'], 2);
      expect(s.item(story).fields['format'], 1);
      expect(s.item(task).fields['format'], 1);
      await s.run(['check']);
    },
  );

  test('the CLI patch accepts the same legacy plan body', () async {
    final root = await sandbox();
    final draft = reviewPlan(status: 'draft');
    final result = await cli(root, [
      ...await legacyPatchArgs(root),
      'create',
      '--root',
      root.path,
      '--kind',
      'plan',
      '--person',
      owner,
      '--summary',
      'Fixture',
      '--text-file',
      '-',
      '--json',
    ], input: utf8.encode(body(draft)));
    final created = decodeMarkdown(
      await record(root, data(result)['id'] as String).readAsString(),
    ).item;
    expect(created.fields['format'], 2);
    expect(body(created), body(draft));
  });
}
