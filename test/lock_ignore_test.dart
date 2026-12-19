import 'support/native.dart';
import 'support/review_round.dart' show reviewPlan;

void main() {
  for (final exclusion in [
    '/.dandori/.lock',
    '.dandori/.lock',
    '.dandori/.lock-backup',
  ]) {
    test('first initialization with root exclusion $exclusion', () async {
      final root = await sandbox();
      final ignore = File.fromUri(root.uri.resolve('.gitignore'));
      final original = 'cache/\r\n$exclusion\r\n';
      await ignore.writeAsString(original);
      await markdownStore(root.path)
          .locked((snapshot) => snapshot.create(reviewPlan(status: 'draft')));
      final local = File.fromUri(root.uri.resolve('.dandori/.gitignore'));
      if (exclusion.endsWith('backup')) {
        expect(await local.readAsLines(), ['.lock']);
      } else {
        expect(await local.exists(), isFalse);
      }
      expect(await ignore.readAsString(), original);
    });
  }

  for (final existing in [false, true]) {
    test(
      'create and replace preserve existing store ignore state: $existing',
      () async {
        final root = await sandbox();
        await seed(root, plan());
        final local = File.fromUri(root.uri.resolve('.dandori/.gitignore'));
        if (existing) await local.writeAsString('mine\n');
        final store = markdownStore(root.path);
        final row = await store.locked(
          (snapshot) => snapshot.create(work(first)),
        );
        expect(await local.exists(), existing);
        await store.locked(
          (snapshot) => snapshot.replace(
            first,
            row.revision,
            work(first, status: 'active'),
          ),
        );
        expect(await local.exists(), existing);
        if (existing) expect(await local.readAsString(), 'mine\n');
      },
    );
  }
}
