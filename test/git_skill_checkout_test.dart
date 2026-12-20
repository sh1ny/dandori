@Timeout(Duration(minutes: 5))
library;

import 'package:file/local.dart';

import '../tool/skill_checkout.dart';
import 'support/git_checkout.dart';
import 'support/native.dart';

void main() {
  test(
    'private setup checks out the pin and refuses an occupied destination',
    () => withCheckout(
      verify: (source, git, start, reviewed, h, m) async {
        const fs = LocalFileSystem();
        final repo = await git(['rev-parse', '--show-toplevel']);
        final root = fs.directory(repo);
        final refs = await git(['show-ref']);
        final index = await git(['write-tree']);
        final fresh = await root.childDirectory('scratch').create();
        final pin = await checkoutSkills(repo, start, fresh);
        expect(pin, start);
        expect(await gitComparison(fresh.path).head(), start);
        expect(
          await fresh
              .childDirectory('src')
              .childFile('parcel.dart')
              .readAsString(),
          'caller();\nold();\n',
        );
        final occupied = await root.childDirectory('occupied').create();
        final sentinel = await occupied.childFile('keep').writeAsString('mine');
        await expectLater(
          checkoutSkills(repo, reviewed, occupied),
          throwsA(isA<StateError>()),
        );
        expect(await sentinel.readAsString(), 'mine');
        expect(await occupied.childDirectory('.git').exists(), isFalse);
        expect(await git(['show-ref']), refs);
        expect(await git(['write-tree']), index);
        expect(await source.head(), m);
      },
    ),
  );
}
