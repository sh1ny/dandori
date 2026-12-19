@Tags(['pending'])
library;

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
        expect(
          skills.map((s) => s['id']),
          containsAll([
            for (final id in [
              'correctness',
              'security',
              'adversarial',
              'simplicity',
              'performance',
            ])
              'dandori-$id',
          ]),
        );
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
      'patch-relative resources load only from their supplying layer',
      () async {
        final args = [replacement('2.0.0', 'C')];
        final patchFile = source(
          resource('crossing', 'C'),
          'team/crossing/SKILL.md',
        );
        await loadWorkflow(
          project: source(skillBook),
          patches: args,
          resources: [...bookFiles(), patchFile],
        );
        await expectLater(
          loadWorkflow(
            project: source(skillBook),
            patches: args,
            resources: bookFiles(),
          ),
          throwsA(invalidDefinition),
        );
      },
    );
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
