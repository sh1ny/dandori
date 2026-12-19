import 'dart:io';
import 'dart:isolate';

import 'support/skill_pack.dart';
import 'support/triage.dart';

void main() {
  group('workflow resources', () {
    test(
      'shipped reviewer pins resolve next to YAML and match actual bytes',
      () async {
        final uri = await Isolate.resolvePackageUri(
          Uri.parse('package:dandori/workflows/default.yaml'),
        );
        final workflow = parseWorkflowYaml((
          name: 'default.yaml',
          bytes: await File.fromUri(uri!).readAsBytes(),
        ));
        final skills = rows(workflow, 'skills');
        final roles = rows(workflow, 'reviewers');
        expect(
          roles.map((r) => r['id']),
          containsAll([
            'correctness',
            'security',
            'adversarial',
            'simplicity',
            'performance',
          ]),
        );
        expect(roles.map((r) => r['skill']).toSet(), hasLength(roles.length));
        for (final r in roles) {
          expect(skills.map((s) => s['id']), contains(r['skill']));
        }
        for (final skill in skills) {
          final file = File.fromUri(
            uri.resolve('${skill['directory']}/SKILL.md'),
          );
          expect(
            digest((await file.readAsString()).replaceAll('\r\n', '\n')),
            skill['sha256'],
          );
          expect(skill['version'], matches(RegExp(r'^\d+\.\d+\.\d+$')));
        }
      },
    );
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
    test(
      'missing, aliased, unsafe and incorrectly pinned resources are refused',
      () async {
        for (final bad in [
          skillBook.replaceFirst('1.0.0', '^1.0.0'),
          skillBook.replaceFirst('skill: crossing', 'skill: lost'),
          skillBook.replaceFirst(
            '"directory":"crossing"',
            '"directory":"../crossing"',
          ),
          skillBook.replaceFirst(
            '"directory":"crossing"',
            '"directory":"/crossing"',
          ),
          skillBook.replaceFirst(digest(resource('crossing', 'A')), 'a' * 64),
          skillBook.replaceFirst('"id":"proofing"', '"id":"crossing"'),
        ]) {
          await expectLater(
            loadWorkflow(project: source(bad), resources: bookFiles()),
            throwsA(invalidDefinition),
          );
        }
        await expectLater(
          loadWorkflow(
            project: source(skillBook),
            resources: bookFiles().skip(1).toList(),
          ),
          throwsFormatException,
        );
      },
    );
    test(
      'a skill changed under a staged write invalidates the snapshot',
      () async {
        final project = source(skillBook);
        final files = bookFiles();
        var changed = false;
        final b = Book(
          await loadWorkflow(
            project: project,
            resources: files,
            rereadSources: () async => [
              project,
              if (!changed)
                files.first
              else
                source(resource('crossing', 'D'), files.first.name),
              files.last,
            ],
          ),
        );
        await b.run(createChapter());
        changed = true;
        await b.move('submit', agent: author, code: 1);
        expect(b.item.fields['status'], 'draft');
      },
    );
  }, skip: Platform.environment['CI'] != 'true');
}
