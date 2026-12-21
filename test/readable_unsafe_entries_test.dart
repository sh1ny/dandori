@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/store.dart'
    show PreflightSnapshot, StorageException;
import 'package:file/memory.dart';

import 'support/readable_store.dart';

void main() {
  test('readable root symlink is rejected with store.symlink', () async {
    final root = await sandbox();
    final outside = Directory.fromUri(root.uri.resolve('outside'))
      ..createSync(recursive: true);
    final outsideDoc = File.fromUri(outside.uri.resolve('$parcel.md'));
    outsideDoc.writeAsStringSync(document(plan()));

    final linkPath = Directory.fromUri(root.uri.resolve('$plans/$parcel')).path;
    Directory.fromUri(root.uri.resolve(plans)).createSync(recursive: true);
    Link(linkPath).createSync(outside.path);

    final c = Checkout(root);
    diagnostic(await c.run(['check'], code: 1), 'store.symlink');
  }, skip: Platform.isWindows);

  test(
    'Windows junction in place of readable root is rejected with store.symlink',
    () async {
      final root = await sandbox();
      final outside = Directory.fromUri(root.uri.resolve('outside'))
        ..createSync(recursive: true);
      File.fromUri(outside.uri.resolve('$parcel.md'))
          .writeAsStringSync(document(plan()));

      final plansDir = Directory.fromUri(root.uri.resolve(plans))
        ..createSync(recursive: true);
      final junctionPath = '${plansDir.path}\\$parcel';
      final mklink = Process.runSync('cmd', [
        '/c',
        'mklink',
        '/J',
        junctionPath,
        outside.path,
      ]);
      expect(mklink.exitCode, 0, reason: '${mklink.stdout} ${mklink.stderr}');

      final c = Checkout(root);
      diagnostic(await c.run(['check'], code: 1), 'store.symlink');
    },
    skip: !Platform.isWindows,
  );

  test(
    'case-only alias of an existing stem is rejected with store.case_alias',
    () => inStore((c) async {
      c.put(newRoot, document(plan()));
      c.put(newTask, document(work(first)));
      // Add a case-only alias for the task file in the same directory.
      final aliasTask = '$plans/$parcel/tasks/Delivery-task-t-44444444.md';
      c.put(aliasTask, document(work(second)));
      diagnostic(await c.run(['check'], code: 1), 'store.case_alias');

      // Also check a case-only alias for a root folder.
      c.at(aliasTask).deleteSync();
      const upperRoot = 'Parcel-tracking-p-12345678';
      c.put('$plans/$upperRoot/$upperRoot.md', document(plan(id: otherPlan)));
      diagnostic(await c.run(['check'], code: 1), 'store.case_alias');
    }),
  );

  test(
    'exact rule IDs for mixed root, duplicate, foreign child, occupied target and unknown show',
    () => inStore((c) async {
      // Mixed root: legacy child under readable root.
      c.put(newRoot, document(plan()));
      c.put('$plans/$parcel/tasks/$first.md', document(work(first)));
      diagnostic(await c.run(['check'], code: 1), 'store.mixed_layout');

      // Clean up mixed child, test unknown show rule IDs.
      c.at('$plans/$parcel/tasks/$first.md').deleteSync();
      diagnostic(
        await c.run(['show', 'aardvark'], code: 2),
        'discovery.prefix_syntax',
      );
      diagnostic(
        await c.run(['show', 'p-99999999'], code: 1),
        'discovery.not_found',
      );

      // Duplicate child and foreign child rule IDs.
      c.put(newTask, document(work(first)));
      c.put('$plans/$otherPlan/plan.md', document(plan(id: otherPlan)));
      c.put(
        '$plans/$parcel/tasks/foreign-task-t-55555555.md',
        document(work(second, parent: otherPlan)),
      );
      diagnostic(await c.run(['check'], code: 1), 'store.misplaced');
      c.at('$plans/$parcel/tasks/foreign-task-t-55555555.md').deleteSync();
      c.put('$plans/$otherPlan/tasks/$first.md', document(work(first)));
      diagnostic(await c.run(['check'], code: 1), 'graph.duplicate_id');
      c.at('$plans/$otherPlan/tasks/$first.md').deleteSync();

      // Occupied target: all 25 stem lengths (8..32 hex) occupied for a root.
      final targetId = 'p-${'a' * 32}';
      final hex = 'a' * 32;
      for (var len = 8; len <= 32; len++) {
        Directory(c.at('$plans/occupied-p-${hex.substring(0, len)}').path)
            .createSync(recursive: true);
      }
      final occupiedItem = plan(
        id: targetId,
        title: 'Occupied',
        status: 'draft',
      );
      await c.store.locked((s) async {
        final preflight = (s as PreflightSnapshot).preflightCreateBatch([
          occupiedItem,
        ]);
        expect(
          preflight.any(
            (d) => d.rule == 'store.target_occupied' && d.location == targetId,
          ),
          isTrue,
        );
      });
      await expectLater(
        () => c.store.locked((s) => s.create(occupiedItem)),
        throwsA(
          isA<StorageException>().having(
            (e) => e.message,
            'message',
            contains('store.target_occupied'),
          ),
        ),
      );
    }),
  );

  test('preflightReplace checks case-insensitive prefix and temp-file budget', () async {
    final limit = Platform.isWindows
        ? 259
        : Platform.isMacOS
        ? 1023
        : 4095;
    final lock = File.fromUri((await sandbox()).uri.resolve('project.lock'));
    final fs = MemoryFileSystem.test(
      style: Platform.isWindows
          ? FileSystemStyle.windows
          : FileSystemStyle.posix,
    );
    // Choose checkout prefix so plan.md fits but its 33-char temp file exceeds
    // the file limit by 1 unit.
    // Relative temp path: .dandori/plans/<34-char-id>/.dandori-tmp-0000000000000000.tmp
    // Length with leading sep: 1 + 8 + 1 + 5 + 1 + 34 + 1 + 33 = 84.
    final basePrefix = Platform.isWindows ? r'C:\' : '/';
    final targetPrefixLen = limit - 83;
    final dir = fs.directory(
      '$basePrefix${'R' * (targetPrefixLen - basePrefix.length)}',
    )..createSync(recursive: true);
    await IOOverrides.runZoned(
      () async {
        final c = Checkout(dir);
        c.put(oldRoot, document(plan(status: 'draft')));
        await c.store.locked((s) async {
          final diags = (s as PreflightSnapshot).preflightReplace(planId);
          expect(
            diags.any(
              (d) =>
                  d.rule == 'store.path_too_long' &&
                  d.location.contains('.dandori-tmp-'),
            ),
            isTrue,
            reason: diags.map((d) => '${d.rule}@${d.location}').join(', '),
          );
        });
      },
      createFile: (path) => path.endsWith('${Platform.pathSeparator}.lock')
          ? lock
          : fs.file(path),
      createDirectory: fs.directory,
      createLink: fs.link,
      fseGetTypeSync: (path, follow) => fs.typeSync(path, followLinks: follow),
      fseGetType: (path, follow) => fs.type(path, followLinks: follow),
      fseIdenticalSync: fs.identicalSync,
    );
  });

  test(
    'create refuses end-to-end with store.path_too_long before writing any record',
    () => inStore((c) async {
      final longDir = 'd' * 256;
      final customYaml =
          '''schema: 1
type: workflow
id: longdir
kinds:
  - id: board
    root: true
    prefix: b
    children: [card]
    createFormat: 1
    formats:
      - id: board-v1
        format: 1
        initial: open
        canHaveChildrenIn: [open]
        sections: [{id: summary, name: Summary, shape: prose}]
  - id: card
    root: false
    prefix: c
    directory: $longDir
    children: []
    createFormat: 1
    formats:
      - id: card-v1
        format: 1
        initial: card-open
        allowsAssignee: true
        sections: [{id: summary, name: Summary, shape: prose}]
steps:
  - {id: open, formatRef: board-v1, status: open}
  - {id: card-open, formatRef: card-v1, status: open}
transitions: []
''';
      final runner = await compileBook(yaml: customYaml);
      final boardId =
          data(
                await c.run(
                  [
                    'create',
                    '--kind',
                    'board',
                    '--summary',
                    'Board',
                    ...delegate,
                    '--text-file',
                    '-',
                  ],
                  runner: runner,
                  text: '# Board\n\n## Summary\n\nText.\n',
                ),
              )['id']
              as String;
      final before = c.files();
      final refused = await c.run(
        [
          'create',
          '--kind',
          'card',
          '--parent',
          boardId,
          '--summary',
          'Card',
          ...delegate,
          '--text-file',
          '-',
        ],
        runner: runner,
        text: '# Card\n\n## Summary\n\nText.\n',
        code: 1,
      );
      diagnostic(refused, 'store.path_too_long');
      expect(c.files(), before);
    }),
  );

  test(
    'release repair preflight returns all diagnostics before writing any child',
    () async {
      final scene = await released(
        input: brief(bullets: ['simple | First.', 'simple | Second.']),
      );
      final limit = Platform.isWindows
          ? 259
          : Platform.isMacOS
          ? 1023
          : 4095;
      final lock = File.fromUri((await sandbox()).uri.resolve('project.lock'));
      final fs = MemoryFileSystem.test(
        style: Platform.isWindows
            ? FileSystemStyle.windows
            : FileSystemStyle.posix,
      );
      final basePrefix = Platform.isWindows ? r'C:\' : '/';
      final targetPrefixLen = limit - 88;
      final dir = fs.directory(
        '$basePrefix${'p' * (targetPrefixLen - basePrefix.length)}',
      )..createSync(recursive: true);
      await IOOverrides.runZoned(
        () async {
          final c = Checkout(dir);
          final rootFile = c.put(
            '$plans/${scene.id}/plan.md',
            encodeMarkdown(scene.s.item(scene.id)),
          );
          final before = c.files();
          final result = await c.run(
            edit(decodeMarkdown(rootFile.readAsStringSync())),
            text: 'Repaired',
            runner: scene.s.runner,
            code: 1,
          );
          final errors = rows(jsonDecode(result.out) as Fields, 'errors');
          final childIds = children(scene).map(idOf).toList();
          for (final childId in childIds) {
            expect(
              errors.any(
                (e) =>
                    e['rule'] == 'store.path_too_long' &&
                    e['location'].toString().contains(childId),
              ),
              isTrue,
              reason: result.out,
            );
          }
          expect(c.files(), before);
        },
        createFile: (path) => path.endsWith('${Platform.pathSeparator}.lock')
            ? lock
            : fs.file(path),
        createDirectory: fs.directory,
        createLink: fs.link,
        fseGetTypeSync: (path, follow) =>
            fs.typeSync(path, followLinks: follow),
        fseGetType: (path, follow) => fs.type(path, followLinks: follow),
        fseIdenticalSync: fs.identicalSync,
      );
    },
  );
}
