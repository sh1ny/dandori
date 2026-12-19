import 'support/legacy_formats.dart';
import 'support/review_round.dart';

void main() {
  test(
    'creation generates distinct IDs and records the injected UTC time',
    () async {
      final s = await legacyProject();
      final fixture = reviewPlan(status: 'draft');
      final id = await s.create(fixture);
      expect(id, matches(RegExp(r'^p-[0-9a-f]{32}$')));
      expect(await s.create(fixture), isNot(id));
      final item = s.item(id);
      expect(item.fields['format'], 2);
      expect(item.fields['owner'], owner);
      expect(item.fields['status'], 'draft');
      expect(item.sections, fixture.sections);
      expect(history(item).single, {
        ...event('create', 'draft', agent: author),
        'at': '2028-02-29T23:59:59Z',
      });
    },
  );

  test('refuse empty or malformed input without a record', () async {
    final s = Session();
    for (final text in ['', '  ', '# Title\n\n## Why\n\nIncomplete.\n']) {
      await s.create(plan(), text: text, code: 1);
    }
    expect(s.store.writes, 0);
  });

  test(
    'replace only the block body, never a neighbor or a stale revision',
    () async {
      final s = Session([plan(status: 'draft')]);
      final original = s.item(planId).sections['Design']!;
      final revision = s.revision(planId);
      const args = ['--section', 'Design#db'];
      const text = r'''Use `disk`.
Keep "$(unexpanded)".''';
      final preview = await s.write(
        'replace',
        planId,
        text: text,
        args: args,
        preview: true,
      );
      expect(data(preview)['preview'], isTrue);
      await s.write('replace', planId, text: text, args: args);
      final item = s.item(planId);
      expect(
        item.sections['Design'],
        original.replaceFirst('Keep the receipt.', text),
      );
      expect(history(item).last['section'], 'Design#db');
      await s.write(
        'replace',
        planId,
        rev: revision,
        text: 'Lost update',
        args: args,
        code: 1,
      );
      await s.write(
        'replace',
        planId,
        text: 'Bad\n\n### [oops] Other\n\nText.',
        args: args,
        code: 1,
      );
      await s.write(
        'replace',
        planId,
        text: 'Bad\n\n## What\n\nText.',
        args: ['--section', 'Why'],
        code: 1,
      );
    },
  );

  test('review freezes a draft until withdrawal', () async {
    final s = Session([plan(status: 'draft')]);
    await s.write('submit', planId, agent: author);
    expect(s.item(planId).fields['status'], 'review');
    await s.write(
      'replace',
      planId,
      text: 'Change',
      args: ['--section', 'What'],
      code: 1,
    );
    await s.write('withdraw', planId, agent: author);
    await s.write(
      'replace',
      planId,
      text: 'Short',
      args: ['--section', 'summary'],
    );
    expect(s.item(planId).fields['summary'], 'Short');
    await s.write(
      'replace',
      planId,
      text: 'New goal',
      args: ['--section', 'Why'],
    );
    expect(s.item(planId).sections['Why'], 'New goal');
  });

  test(
    'import attributes all changed bodies to one person in one event',
    () async {
      final edited = change(
        plan(status: 'draft'),
        text: {'Why': 'New goal', 'Notes': 'New notes'},
      );
      final s = Session();
      s.store.rows.add(saved(edited, ['Why', 'Notes']));
      await s.run(['show', planId], code: 1);
      await s.write('import', planId, agent: author, reason: 'Edit', code: 1);
      await s.write('import', planId, reason: 'Correct the goal');
      final item = s.item(planId);
      expect(item.sections, edited.sections);
      expect(history(item).last, {
        ...event('import', 'draft'),
        'at': '2028-02-29T23:59:59Z',
        'reason': 'Correct the goal',
        'sections': ['Why', 'Notes'],
      });
      expect(s.store.get(planId)!.changed, isEmpty);
      await s.write('import', planId, reason: 'No changes', code: 1);
      final reviewed = Session();
      reviewed.store.rows.add(saved(plan(status: 'passed'), ['Notes']));
      await reviewed.write('import', planId, reason: 'Too late', code: 1);
    },
  );
}
