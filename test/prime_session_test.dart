@Timeout(Duration(minutes: 5))
library;

import 'support/prime_host.dart';

void main() {
  const session = ['prime', '--session'];
  test(
    'compact context excludes project prose without truncating full JSON',
    () async {
      final root = await sandbox();
      for (var i = 0; i < 140; i++) {
        await seed(
          root,
          plan(
            id: 'p-${i.toRadixString(16).padLeft(32, '0')}',
            status: 'draft',
            title: 'Private parcel $i ${'界' * 40}',
          ),
        );
      }
      await seed(root, plan(status: 'passed'));
      final full = data(
        await isolated(root, root, ['prime', '--json', '--person', owner]),
      );
      expect(full['agent'], hasLength(140));
      expect(full['personOnly'], hasLength(1));
      await isolated(root, root, ['setup', '--default-person', owner]);
      final result = await isolated(root, root, session);
      expect(utf8.encode(result.out).length, lessThanOrEqualTo(8192));
      expect(result.out, contains(planId.substring(0, 8)));
      expect(result.out, isNot(contains('Private parcel')));
      expect(result.out, isNot(contains('Find delayed parcels.')));
      expect(result.out, isNot(contains('\x1b')));
    },
  );

  test(
    'locked and corrupt stores yield the same safe session fallback only',
    () async {
      final root = await sandbox();
      final f = await seed(root, plan());
      final busy = await markdownStore(root.path)
          .locked((_) => isolated(root, root, session));
      await f.writeAsString('private-broken-record');
      final broken = await isolated(root, root, session);
      expect(broken.out, busy.out);
      expect(const LineSplitter().convert(broken.out), hasLength(1));
      expect(broken.out.trim(), isNotEmpty);
      expect(broken.out, isNot(contains('private-broken-record')));
      expect(broken.out, isNot(contains(root.path)));
      final normal = await isolated(root, root, ['prime', '--json'], code: 1);
      expect(jsonDecode(normal.out)['errors'], isNotEmpty);
      await isolated(root, root, [...session, '--json'], code: 2);
      await isolated(root, root, [...session, '--person', owner], code: 2);
    },
  );
}
