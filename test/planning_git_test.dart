@Tags(['pending'])
@Timeout(Duration(minutes: 5))
library;

import 'support/planning.dart';

import 'dart:io';

import 'support/git_checkout.dart';

void main() {
  test(
    'raw Git objects preserve CRLF and distinguish case-only moves',
    () => withCheckout(
      verify: (adapter, git, start, reviewed, h, m) async {
        await git(['config', 'core.safecrlf', 'false']);
        await git(['config', 'core.ignorecase', 'false']);
        final dir = Directory(await git(['rev-parse', '--show-toplevel']));
        final raw = File.fromUri(dir.uri.resolve('raw'));
        Future<String> publish(String path, String content) async {
          await raw.writeAsBytes(utf8.encode(content));
          final oid = await git([
            'hash-object',
            '-w',
            '--no-filters',
            raw.absolute.path,
          ]);
          await git(['read-tree', reviewed]);
          await git([
            'update-index',
            '--add',
            '--cacheinfo',
            '100644,$oid,$path',
          ]);
          final tree = await git(['write-tree']);
          final sha = await git([
            'commit-tree',
            tree,
            '-p',
            reviewed,
            '-m',
            'raw bytes',
          ]);
          await git(['update-ref', 'HEAD', sha]);
          final entries = await adapter.tree(sha);
          expect(entries.keys.where((p) => p.startsWith('test/')), [path]);
          expect(
            await adapter.blob(entries[path]!.object),
            utf8.encode(content),
          );
          return sha;
        }

        final c = await story(source: adapter);
        final text = assertion.replaceAll('\n', '\r\n');
        c.git.current = await publish(spec, '$marker\r\n$text');
        await lockFiles(c, line: 1);
        await c.complete();
        for (final (name, bytes) in [
          ('test/Parcel_test.dart', text),
          (spec, assertion),
        ]) {
          problem(
            await c.submit(
              from: start,
              sha: await publish(name, bytes),
              code: 1,
            ),
            spec,
          );
        }
        final sha = await publish(spec, text);
        await c.submit(from: start, sha: sha);
        await c.verdict(input: c.envelope(sha: sha));
        await c.finish(
          input: {...c.evidence(), 'candidate': sha, 'tested': sha},
        );
        expect(c.status, 'done');
      },
    ),
  );
}
