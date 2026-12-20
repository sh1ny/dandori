import 'dart:io';

import 'package:dandori/src/default_workflow_bundle.dart'
    show bundledDefaultSkills;
import 'package:dandori/src/setup.dart' show runSetupCommand;

import 'support/planning.dart';
import 'support/skill_pack.dart' as pack;

void main() {
  group('shipped code-review companion examples', () {
    for (final request in [false, true]) {
      final fileName = request ? 'request-code.json' : 'pass-code.json';
      test(
        '$fileName validates through the real verdict command unchanged',
        () async {
          final c = await ready();
          final existing = {
            for (final e in c.git.trees[candidate]!.entries)
              e.key: utf8.decode(c.git.blobs[e.value.object]!),
          };
          c.git.add(
            candidate,
            {
              ...existing,
              'lib/src/example.dart':
                  '${List.generate(15, (i) => 'line ${i + 1};').join('\n')}\n',
            },
            [base],
          );
          await c.submit();

          final rawBytes =
              bundledDefaultSkills['skills/dandori-code-review/$fileName']!;
          final payload = jsonDecode(utf8.decode(rawBytes)) as Fields;
          final reports = rows(payload, 'reports');
          final submitIndex =
              c.events.lastIndexWhere((e) => e['action'] == 'submit-code') + 1;
          for (final map in [payload, ...reports]) {
            map['id'] = c.id;
            map['revision'] = c.s.revision(c.id);
            map['submit'] = submitIndex;
            map['round'] = 1;
            map['candidate'] = candidate;
          }
          final report = reports.single;
          report['person'] = owner;
          report['agent'] = reviewer;

          await c.verdict(request: request, input: payload);
          expect(c.status, request ? 'fixing' : 'reviewed');
          expect(
            c.events.last['action'],
            request ? 'request-code' : 'pass-code',
          );
        },
      );
    }
  });

  group('journaled no-receipt companion recovery', () {
    for (final mainChanged in [true, false]) {
      test(
        'recovers interrupted first install when workflow moves to v2 (main changed: $mainChanged)',
        () async {
          final root = await Directory.systemTemp.createTemp(
            'dandori-companion-recovery-',
          );
          addTearDown(() async {
            if (await root.exists()) {
              await root.delete(recursive: true);
            }
          });

          Future<File> put(Uri uri, String value) async {
            final f = File.fromUri(uri);
            await f.parent.create(recursive: true);
            return f.writeAsString(value);
          }

          const companionName = 'example.json';
          const v1Companion = '"first"\n';
          const v2Companion = '"second"\n';
          final v1Main = pack.resource('crossing', 'A');
          final v2Main = pack.resource('crossing', mainChanged ? 'C' : 'A');

          final v2Entry = jsonEncode({
            ...jsonDecode(
              pack.entry('crossing', '2.0.0', mainChanged ? 'C' : 'A'),
            ) as Fields,
            'companions': [
              {'name': companionName, 'sha256': digest(v2Companion)},
            ],
          });
          final v2Yaml = pack.skillBook.replaceFirst(
            pack.entry('crossing', '1.0.0', 'A'),
            v2Entry,
          );

          final config = await put(
            root.uri.resolve('.dandori/workflow.yaml'),
            v2Yaml,
          );
          for (final f in pack.bookFiles()) {
            await put(config.uri.resolve(f.name), utf8.decode(f.bytes));
          }
          await put(config.uri.resolve('crossing/SKILL.md'), v2Main);
          await put(config.uri.resolve('crossing/$companionName'), v2Companion);

          // Simulate an interrupted first install of v1 (no receipt yet) where
          // both SKILL.md and example.json were written before crash.
          const relRoot = '.agents/skills';
          await put(root.uri.resolve('$relRoot/crossing/SKILL.md'), v1Main);
          await put(
            root.uri.resolve('$relRoot/crossing/$companionName'),
            v1Companion,
          );
          await put(
            config.uri.resolve('.dandori-skills-setup-journal.json'),
            jsonEncode({
              'pendingRoots': {
                relRoot: {
                  'crossing': [digest(v1Main)],
                },
              },
            }),
          );

          final projectSource = (
            name: '.dandori/workflow.yaml',
            bytes: await config.readAsBytes(),
          );
          final first = await runSetupCommand(
            arguments: const ['setup', '--agent', 'codex', '--json'],
            projectRoot: root.path,
            projectSource: projectSource,
            projectDiskPath: config.path,
          );
          expect(first.code, 0, reason: '${first.out}\n${first.err}');
          expect(
            await File.fromUri(root.uri.resolve('$relRoot/crossing/SKILL.md'))
                .readAsString(),
            v2Main,
          );
          expect(
            await File.fromUri(
              root.uri.resolve('$relRoot/crossing/$companionName'),
            ).readAsString(),
            v2Companion,
          );

          final second = await runSetupCommand(
            arguments: const ['setup', '--agent', 'codex', '--json'],
            projectRoot: root.path,
            projectSource: projectSource,
            projectDiskPath: config.path,
          );
          expect(second.code, 0, reason: '${second.out}\n${second.err}');
          final secondData =
              (jsonDecode(second.out) as Fields)['data'] as Fields;
          expect(secondData['writes'], 0);
        },
      );
    }
  });
}
