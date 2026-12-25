import 'readable_store.dart';
import 'seam_proposal_output.dart' show root;

const scopes = ['Read label.', 'Sort parcel.', 'Send receipt.'];
Future<(Scene, String)> stage(int n, bool raised) async {
  final git = Trees();
  final s = Project(await loadWorkflow(comparison: git));
  git.locked = () => s.store.held;
  final input = brief(
    hit: raised ? 'components' : '',
    bullets: [for (final v in scopes.take(n)) 'simple | $v'],
  );
  final created = await command(
    s.runner,
    s.store,
    s,
    [
      'create',
      '--kind',
      'change',
      '--person',
      owner,
      '--agent',
      author,
      '--summary',
      input.fields['summary'] as String,
      '--text-file',
      '-',
    ],
    text: body(input),
    split: true,
    nextId: (_) => root,
  );
  expect(created.code, 0, reason: created.out);
  final c = Scene(s, git, root);
  await s.write('submit', root, agent: author);
  final submitted = s.revision(root);
  if (raised) {
    await releaseWork(c);
    expect(c.status, 'passed');
    s.answer = 'accept $root';
  }
  return (c, submitted);
}

Future<Fields> capture(int n, bool raised, Checkout db) async {
  final (c, submitted) = await stage(n, raised);
  const dir = '$plans/reject-duplicates-c-11111111';
  const path = '$dir/reject-duplicates-c-11111111.md';
  final input = encodeMarkdown(c.s.item(root));
  db.put(path, input);
  c.s.store.rows[0] = decodeMarkdown(input);
  final ids = [first, second, third].take(n).iterator;
  final result = await command(
    c.s.runner,
    db.store,
    c.s,
    publish(c, accept: raised),
    text: raised ? '' : payload(c),
    split: true,
    nextId: (p) {
      expect(p, 't');
      expect(ids.moveNext(), isTrue);
      return ids.current;
    },
  );
  expect(result.code, 0, reason: result.out);
  final files = {
    for (final e in db.files().entries)
      if (e.key.startsWith('$dir/')) e.key: utf8.decode(e.value),
  };
  expect(files, hasLength(n + 1));
  final raw = files[path]!;
  final receipt = history(decodeMarkdown(raw).item).last['release'];
  // A bundle comment changes the recorded source and dependent revisions.
  // Match the seal computed from the actual parent bytes, not any stored seal.
  final metadata = digest('${raw.substring(0, raw.indexOf('seal: '))}---\n');
  final bundle = digest(utf8.decode(bundledWorkflowBytes));
  final prior = digest(input);
  final reviewed = raised ? submitted : prior;
  String project(String text) => text
      .replaceFirst('"sha256":"$bundle"', '"sha256":"<bundle>"')
      .replaceFirst('"revision":"$prior"', '"revision":"<input>"');

  files[path] = project(
    raw.replaceFirst('"revision":"$reviewed"', '"revision":"<reviewed>"'),
  ).replaceFirst('"metadata":"$metadata"', '"metadata":"<metadata>"');
  final output = project(result.out)
      .replaceFirst('"revision":"${digest(raw)}"', '"revision":"<released>"');
  return {
    'output': digest(output),
    'receipt': digest(jsonEncode(receipt)),
    'files': {
      for (final p in files.keys.toList()..sort()) p: digest(files[p]!),
    },
  };
}

void wireCases() {
  final fixture = jsonDecode(
    File('test/support/seam_release_d6dfad4.json').readAsStringSync(),
  ) as Fields;
  for (final e in (fixture['captures'] as Fields).entries) {
    test(
      'compat: d6dfad4 ordered JSON, seal, parent and named children ${e.key}',
      () => inStore((db) async {
        final [count, raised] = e.key.split(':');
        expect(await capture(int.parse(count), raised == 'true', db), e.value);
      }),
    );
  }
  for (final cut in [1, 2]) {
    test(
      'compat: repair frozen d6dfad4 after write $cut',
      () => inStore((db) async {
        final expected = (fixture['prefix'] as Fields).cast<String, String>();
        final sorted = expected.keys.toList()..sort();
        for (final name in sorted.take(cut)) {
          db.put(name, expected[name]!);
        }
        db.put(newRoot, document(plan()));
        final before = db.files();
        expect(data(await db.run(['show', root]))['releasePending'], [
          if (cut == 1) first,
          second,
        ]);
        final args = edit(decodeMarkdown(document(plan())));
        await db.run([...args, '--dry-run'], text: 'Inspect');
        expect(db.files(), before);
        await db.run(args, text: 'Inspect');
        expect(
          db.files().keys.where(
            (p) => p.startsWith('$plans/reject-duplicates-'),
          ),
          unorderedEquals(sorted),
        );
        for (final e in expected.entries) {
          expect(db.files()[e.key], utf8.encode(e.value), reason: e.key);
        }
        expect(
          data(await db.run(['check'])),
          isNot(contains('releasePending')),
        );
      }),
    );
  }
}
