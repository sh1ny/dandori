@Tags(['pending'])
library;

import 'dart:io';

import 'support/skill_pack.dart';
import 'support/triage.dart';

void main() {
  group('skill discovery', () {
    test(
      'patch-relative bytes win and discovery follows the current step',
      () async {
        final resources = [
          ...bookFiles(),
          source(resource('crossing', 'C'), 'team/crossing/SKILL.md'),
        ];
        final runner = await loadWorkflow(
          project: source(skillBook),
          patches: [replacement('2.0.0', 'C')],
          resources: resources,
        );
        final b = Book(runner);
        await b.run(createChapter());
        for (final (id, v) in [('crossing', '2.0.0'), ('proofing', '1.2.0')]) {
          final view = data(await b.run(['show', b.id]));
          final skill = view['skill'] as Fields;
          expect(skill['id'], id);
          expect(skill['version'], v);
          expect(jsonEncode(skill), contains('setup'));
          if (id == 'crossing') await b.move('submit', agent: author);
        }
        await b.move('publish');
        expect(data(await b.run(['show', b.id]))['skill'], isNull);
      },
    );
    test('ready task and parent hints expose the right skill without prompt bodies', () async {
      final s = Project(await loadWorkflow(), [
        plan(),
        work(storyId),
        work(first, parent: storyId),
      ]);
      final task = data(await s.run(['next']))['skill'] as Fields;
      expect(task['id'], isNotEmpty);
      expect(task['version'], isNotEmpty);
      expect(task, isNot(contains('instructions')));
      for (final cmd in [
        ['show', first],
        ['next'],
      ]) {
        final out = (await s.run(cmd, json: false)).out;
        expect(out, contains(task['id']));
        expect(out, contains(task['version']));
      }
      await s.write('start', first);
      final hint =
          data(await s.write('finish', first, reason: 'ok'))['parent']
              as Fields;
      final skill = data(await s.run(['show', storyId]))['skill'];
      expect(skill, isA<Map>());
      expect(hint['skill'], skill);
      expect(
        rows(data(await s.run(['next'])), 'parents').single['skill'],
        skill,
      );
    });
  }, skip: Platform.environment['CI'] != 'true');
}
