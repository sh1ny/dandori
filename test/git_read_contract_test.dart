@Timeout(Duration(minutes: 5))
library;

import 'support/git_checkout.dart';
import 'support/native.dart';

void main() {
  test(
    'read a detached linked checkout without changing staged or dirty files',
    () => withCheckout(
      verify: (source, git, start, reviewed, h, m) async {
        final root = Directory(await git(['rev-parse', '--show-toplevel']));
        final linked = Directory.fromUri(root.uri.resolve('linked space'));
        await git(['worktree', 'add', '--detach', linked.path, reviewed]);
        final path = File.fromUri(root.uri.resolve('src/parcel.dart'));
        await path.writeAsString('staged');
        await git(['add', '--', 'src/parcel.dart']);
        await path.writeAsString('dirty');
        final index = await git(['write-tree']);
        final refs = await git(['show-ref']);
        final detached = gitComparison(linked.path);
        expect(await detached.head(), reviewed);
        expect(await detached.parents(reviewed), [start]);
        expect(await detached.isAncestor(start, start), isTrue);
        expect(await source.head(), m);
        expect(await source.parents(m), [start, h]);
        expect(
          await source.blob((await source.tree(m))['src/parcel.dart']!.object),
          utf8.encode('caller();\nnewCall();\n'),
        );
        expect(await git(['write-tree']), index);
        expect(await git(['show-ref']), refs);
        expect(await path.readAsString(), 'dirty');
        await expectLater(
          gitComparison(path.parent.path).head(),
          throwsFormatException,
        );
        await expectLater(
          gitComparison(root.uri.resolve('.git').toFilePath()).head(),
          throwsFormatException,
        );
        await expectLater(
          source.tree(await git(['rev-parse', 'HEAD^{tree}'])),
          throwsFormatException,
        );
        await expectLater(source.blobSize(reviewed), throwsFormatException);
        await expectLater(source.tree('HEAD~1'), throwsFormatException);
        await expectLater(
          source.parents(start.substring(0, 12)),
          throwsFormatException,
        );
        await expectLater(source.head(), completion(m));
      },
    ),
  );
  test(
    'a shallow boundary is neither a root nor a proven negative',
    () => withCheckout(
      verify: (source, git, start, reviewed, h, m) async {
        final root = Directory(await git(['rev-parse', '--show-toplevel']));
        final shallow = Directory.fromUri(root.uri.resolve('shallow'));
        await git([
          'clone',
          '--no-local',
          '--depth=1',
          root.path,
          shallow.path,
        ]);
        final limited = gitComparison(shallow.path);
        expect(await limited.head(), m);
        expect((await limited.tree(m)).keys, contains('src/parcel.dart'));
        await expectLater(limited.parents(m), throwsFormatException);
        await expectLater(limited.isAncestor(start, m), throwsFormatException);
      },
    ),
  );
}
