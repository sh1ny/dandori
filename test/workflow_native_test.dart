@Timeout(Duration(minutes: 5))
library;

import 'support/compiled.dart';
import 'support/legacy_formats.dart';
import 'support/publishing.dart';
import 'support/review_round.dart' show reviewPlan;

void main() {
  test('standalone and package create identical default layouts outside the checkout', () async {
    final root = await sandbox();
    final text = body(reviewPlan(status: 'draft'));
    final args = [
      ...await legacyPatchArgs(root),
      'create',
      '--root',
      root.path,
      '--kind',
      'plan',
      '--person',
      owner,
      '--summary',
      'Volume',
      '--text-file',
      '-',
      '--json',
    ];
    final a = await standalone(root, args, input: text);
    final b = await cli(root, args, input: utf8.encode(text));
    for (final response in [a, b]) {
      final file = record(root, data(response)['id'] as String);
      final stored = decodeMarkdown(await file.readAsString());
      expect(stored.item.fields['format'], 2);
      expect(body(stored.item), text);
      expect(stored.revision, data(response)['revision']);
    }
    await standalone(root, ['check']);
  });

  test('root selects project, cwd selects ordered patches, root path stays plan.md', () async {
    final root = await sandbox();
    final dir = await Directory.fromUri(root.uri.resolve('inner/')).create();
    final config = await configure(root, chapter);
    final created = await standalone(dir, [
      ...createChapter(),
      '--json',
    ], input: chapterBody);
    final id = data(created)['id'] as String;
    final file = record(root, id);
    expect(await file.exists(), isTrue);
    expect(
      data(await cli(dir, ['next', '--plan', id, '--json']))['item'],
      isNull,
    );
    for (final verb in ['send', 'post']) {
      await File.fromUri(dir.uri.resolve('$verb.yaml')).writeAsBytes(
        layer(
          '  - {op: set, path: "transitions[id=submit-chapter].command", value: $verb}',
        ).bytes,
      );
    }
    final args = [
      '--root',
      root.path,
      '--patch',
      'send.yaml',
      '--patch',
      'post.yaml',
    ];
    final help = await standalone(dir, [...args, '--help']);
    final verbs = help.out
        .split('\n')
        .map((line) => line.trim().split(RegExp(r'\s+')).first);
    expect(verbs, containsAll(['post', 'return', 'publish']));
    for (final other in ['submit', 'send', 'review', 'accept']) {
      expect(verbs, isNot(contains(other)));
    }
    final result = await standalone(dir, [
      ...args,
      'post',
      id,
      '--person',
      owner,
      '--agent',
      author,
      '--revision',
      data(created)['revision'] as String,
      '--json',
    ]);
    expect(data(result)['status'], 'checking');
    final before = await file.readAsBytes();
    await config.writeAsString(
      chapter.replaceFirst('status: checking', 'status: different'),
    );
    await standalone(
      dir,
      [...createChapter(), '--json'],
      input: chapterBody,
      code: 1,
    );
    expect(await file.readAsBytes(), before);
    expect(await file.parent.parent.list().length, 1);
  });

  test('invalid or absent layers fail even with zero records', () async {
    final root = await sandbox();
    final config = await configure(
      root,
      'schema: 1\ntype: workflow\nid: broken\n',
    );
    final result = await standalone(root, ['check', '--json'], code: 1);
    final error = (jsonDecode(result.out)['errors'] as List).first as Fields;
    expect(error.toString(), contains('workflow.yaml'));
    for (final key in ['rule', 'reason', 'repair']) {
      expect(error[key], isNotEmpty);
    }
    final plain = await standalone(root, ['check'], code: 1);
    expect(plain.err, contains('workflow.yaml'));
    expect(plain.out, isEmpty);
    await config.writeAsString(chapter);
    final missing = await standalone(root, [
      'check',
      '--patch',
      'missing.yaml',
    ], code: 3);
    expect(missing.err, contains('missing.yaml'));
    expect(
      await Directory.fromUri(root.uri.resolve('.dandori/plans/')).exists(),
      isFalse,
    );
  });

  test('linked workflow is never followed', () async {
    final root = await sandbox();
    final file = await configure(root, chapter);
    final Link link;
    if (Platform.isWindows) {
      final other = await file.parent.rename(
        root.uri.resolve('outside').toFilePath(),
      );
      link = Link(file.parent.path);
      await link.create(other.path);
    } else {
      final other = await file.rename(
        root.uri.resolve('outside.yaml').toFilePath(),
      );
      link = Link(file.path);
      await link.create(other.path);
    }
    addTearDown(link.delete);
    final result = await standalone(root, [
      '--root',
      root.path,
      'check',
    ], code: 3);
    expect(
      result.err,
      contains(Platform.isWindows ? '.dandori' : 'workflow.yaml'),
    );
  });
}
