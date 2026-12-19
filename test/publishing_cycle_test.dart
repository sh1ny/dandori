@Timeout(Duration(minutes: 8))
@Tags(['pending'])
library;

import 'dart:isolate';

import 'support/compiled.dart';

void main() {
  for (final channel in ['orca-item', 'github-review']) {
    test(
      'native press: $channel, alternate locks, roles and patched return',
      () async {
        final root = await sandbox();
        final uri = await Isolate.resolvePackageUri(
          Uri.parse('package:dandori/dandori.dart'),
        );
        File fixture(String suffix) =>
            File.fromUri(uri!.resolve('../test/fixtures/press$suffix.yaml'));
        final yaml = await fixture('').readAsString();
        final config = await configure(root, yaml);
        final patch = fixture('-patch').absolute.path;
        final plugin = await (await executable('editorial')).copy(
          root.uri
              .resolve('press${Platform.isWindows ? '.exe' : ''}')
              .toFilePath(),
        );
        Future<Result> run(
          List<String> args, {
          int code = 0,
          String input = '',
          bool patched = true,
        }) => standalone(
          root,
          [
            ...args,
            '--plugin',
            'editorial=${plugin.path}',
            if (patched) ...['--patch', patch],
            '--json',
          ],
          input: input,
          code: code,
        );
        final revisions = <String, String>{};
        Future<String> create(
          String kind,
          String heading, {
          String? parent,
        }) async {
          final r = data(
            await run([
              'create',
              '--kind',
              kind,
              '--summary',
              'Issue',
              '--person',
              owner,
              '--agent',
              author,
              '--text-file',
              '-',
              if (parent == null) ...[
                '--field',
                'edition=7',
              ] else ...[
                '--parent',
                parent,
              ],
            ], input: '# First\n\n## $heading\n\nOriginal.\n'),
          );
          final id = r['id'] as String;
          revisions[id] = r['revision'] as String;
          return id;
        }

        Future<Fields> move(
          String id,
          String verb, {
          String? agent,
          List<String> args = const [],
          String input = '',
          int code = 0,
          bool patched = true,
        }) async {
          final result = await run(
            [
              verb,
              id,
              '--person',
              owner,
              if (agent != null) ...['--agent', agent],
              '--revision',
              revisions[id]!,
              ...args,
            ],
            input: input,
            code: code,
            patched: patched,
          );
          if (code != 0) return {};
          final row = data(result);
          revisions[id] = row['revision'] as String;
          return row;
        }

        await run(['check']);
        final v = await create('volume', 'Copy');
        await move(
          v,
          'replace',
          agent: author,
          args: ['--section', 'Copy', '--text-file', '-'],
          input: 'Revised.',
        );
        await move(v, 'send', agent: author);
        await move(v, 'return', agent: reviewer);
        await move(v, 'send', agent: author);
        await move(v, 'certify', agent: author, code: 1);
        await move(v, 'certify', agent: reviewer);
        final subject =
            data(
                  await run([
                    'approval-request',
                    v,
                    '--approval-channel',
                    channel,
                  ]),
                )['subject']
                as Fields;
        expect(subject['id'], v);
        expect(subject['revision'], revisions[v]);
        expect(subject['owner'], owner);
        expect(subject['transition'], 'commission');
        final decision = File('${plugin.path}.json');
        final args = [
          '--approval-channel',
          channel,
          '--approval-ref',
          'source-42',
        ];
        for (final approved in [false, true]) {
          await decision.writeAsString(
            jsonEncode({
              'subject': subject,
              'channel': channel,
              'reference': 'source-42',
              'approved': approved,
              'owner': owner,
              'decisionId': 'receipt-73',
            }),
          );
          await move(v, 'commission', args: args, code: approved ? 0 : 1);
        }
        await decision.delete();
        final n = await create('entry', 'Passage', parent: v);
        await move(v, 'shelve', code: 1);
        expect(data(await run(['next']))['id'], n);
        await move(n, 'compose');
        await move(n, 'correct');
        await move(n, 'compose');
        final before = await run(['show', n]);
        await move(n, 'correct', patched: false, code: 1);
        expect(
          data(await run(['show', n]))['revision'],
          data(before)['revision'],
        );
        await move(n, 'correct');
        await move(n, 'compose');
        await move(n, 'correct', code: 1);
        final hint = (await move(n, 'print'))['parent'] as Fields;
        expect(hint['command'], contains('shelve $v'));
        await move(v, 'shelve');
        await run(['check']);
        expect(
          (data(await run(['list']))['items'] as List).map((e) => e['status']),
          ['shelved', 'printed'],
        );
        expect((await run(['show', v])).out, contains('Revised.'));
        final volume = await record(root, v).readAsString();
        for (final fact in [
          '"consent":"witnessed"',
          '"channel":"$channel"',
          'receipt-73',
          'edition: 7',
        ]) {
          expect(volume, contains(fact));
        }
        expect(
          await File.fromUri(
            root.uri.resolve('.dandori/plans/$v/entries/$n.md'),
          ).readAsString(),
          contains('"assurance":"press-copy"'),
        );
        await run(['code-review', v], code: 2);
        await config.writeAsString(
          yaml.replaceFirst(
            '    grantsChildren: true',
            '''    grantsChildren: true
    triggers:
      - id: counterfeit
        on: transition
        actions: [{id: spoof, name: editorial.imprint, outputs: {evidence: [consent]}}]''',
          ),
        );
        final error = await run(['check'], code: 1);
        expect(error.out, contains('workflow.protected_output'));
        expect(error.out, contains('consent'));
      },
    );
  }
}
