import 'support/native.dart';

void main() {
  test(
    'write each kind to its plan and reject misplaced or duplicate records',
    () async {
      final root = await sandbox();
      final store = markdownStore(root.path);
      final items = [
        plan(),
        work(epicId),
        work(storyId, parent: epicId),
        work(first, parent: storyId),
      ];
      for (final item in items) {
        await store.locked((snapshot) => snapshot.create(item));
      }
      final folder = record(root).parent;
      expect(
        folder.uri.pathSegments.where((s) => s.isNotEmpty).last,
        isNot(planId),
      );
      for (final (kind, id) in [
        ('epics', epicId),
        ('stories', storyId),
        ('tasks', first),
      ]) {
        final file = record(root, id);
        expect(
          file.parent.path,
          File.fromUri(folder.uri.resolve('$kind/x')).parent.path,
        );
        expect(file.uri.pathSegments.last, isNot('$id.md'));
        expect(decodeMarkdown(await file.readAsString()).item.fields['id'], id);
      }
      await cli(root, ['reindex']);
      await cli(root, ['check']);
      final task = record(root, first);
      final taskName = task.uri.pathSegments.last;
      final duplicate = await task.copy(
        folder.uri.resolve('stories/$taskName').toFilePath(),
      );
      expect((await cli(root, ['check'], code: 1)).err, contains(first));
      await duplicate.delete();
      await task.rename(
        folder.uri.resolve('tasks/${taskName.toUpperCase()}').toFilePath(),
      );
      await cli(root, ['check'], code: 1);
    },
  );

  test('a second process cannot read through a held project lock', () async {
    final root = await sandbox();
    await seed(root, plan());
    await markdownStore(root.path).locked((_) async {
      final refused = await cli(root, ['check'], code: 3);
      expect(refused.err.toLowerCase(), contains('lock'));
    });
    await cli(root, ['check']);
  });

  test('a stale revision cannot overwrite a successful replacement', () async {
    final root = await sandbox();
    final item = plan(status: 'draft');
    final file = await seed(root, item);
    final args = [
      'replace',
      planId,
      '--person',
      owner,
      '--revision',
      digest(document(item)),
      '--section',
      'Why',
      '--text-file',
      '-',
    ];
    await cli(root, args, input: utf8.encode('First update'));
    final before = await file.readAsBytes();
    expect(
      decodeMarkdown(utf8.decode(before)).item.sections['Why'],
      'First update',
    );
    await cli(root, args, input: utf8.encode('Second update'), code: 1);
    expect(await file.readAsBytes(), before);
  });

  test('reject an external record link without reading its contents', () async {
    final root = await sandbox();
    final outside = File.fromUri(root.uri.resolve('outside.md'));
    await outside.writeAsString(document(plan()));
    final file = record(root);
    await file.parent.create(recursive: true);
    await Link(file.path).create(outside.path);
    final refused = await cli(root, ['show', planId], code: 1);
    expect(refused.out, isEmpty);
    expect(refused.err, isNot(contains('Find delayed parcels.')));
  }, skip: Platform.isWindows);

  test('Windows sharing violation preserves the original and cleans up the temporary file', () async {
    final root = await sandbox();
    final item = plan(status: 'draft');
    final file = await seed(root, item);
    final before = await file.readAsBytes();
    final helper = await Process.start(
      'pwsh',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'''
$ErrorActionPreference = 'Stop'
$f = [System.IO.File]::Open($env:DANDORI_TEST_FILE, 'Open', 'Read', 'ReadWrite')
try {
  [Console]::WriteLine('ready')
  [Console]::Out.Flush()
  [void][Console]::ReadLine()
} finally { $f.Dispose() }
''',
      ],
      workingDirectory: root.path,
      environment: {'DANDORI_TEST_FILE': file.path},
    );
    final errors = helper.stderr.transform(utf8.decoder).join();
    try {
      expect(
        await helper.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first,
        'ready',
      );
      final failure = await cli(
        root,
        [
          'replace',
          planId,
          '--person',
          owner,
          '--revision',
          digest(document(item)),
          '--section',
          'Why',
          '--text-file',
          '-',
        ],
        input: utf8.encode('New body'),
        code: 3,
      );
      expect(failure.err.toLowerCase(), contains('sharing'));
    } finally {
      await helper.stdin.close();
      expect(await helper.exitCode, 0, reason: await errors);
    }
    expect(await file.readAsBytes(), before);
    expect(await file.parent.list().map((entry) => entry.path).toList(), [
      file.path,
    ]);
  }, skip: !Platform.isWindows);
}
