import 'package:dandori/src/git_transport.dart';

import 'support/planning.dart';

void main() {
  final oid = 'a' * 40;
  final header = '100644 blob $oid       3\t';
  final entry = utf8.encode('${header}path with spaces\t café\n\x00');
  ComparisonSource reader(
    List<int> stdout, {
    List<int> stderr = const [],
    int exit = 0,
    bool broken = false,
  }) => gitObjectReader(
    (operation, object) async => (
      stdout: operation == 'size' ? utf8.encode('3\n') : stdout,
      stderr: stderr,
      exitCode: exit,
      streamError: broken ? StateError('pipe closed') : null,
    ),
    objectWidth: 40,
  );
  test(
    'only complete raw inventories yield exact paths, sizes and modes',
    () async {
      expect(await reader([]).tree(candidate), isEmpty);
      final source = reader([
        ...entry,
        ...utf8.encode(
          '120000 blob $oid 3\tlink\x00160000 commit $base -\tmodule\x00',
        ),
      ]);
      final tree = await source.tree(candidate);
      expect(tree['path with spaces\t café\n'], (mode: '100644', object: oid));
      expect(tree['link']!.mode, '120000');
      expect(tree['module']!.mode, '160000');
      expect(await source.blobSize(oid), 3);
      expect(await reader([0, 255, 10]).blob(oid), [0, 255, 10]);
    },
  );
  test('never publish a prefix or accept a cut or malformed record', () async {
    for (final tail in [
      entry,
      [0],
      entry.sublist(0, entry.length - 1),
      [...utf8.encode(header), 255, 0],
      for (final line in [
        '100644 tree $oid 3',
        '100644 blob xyz 3',
        '100644 blob $oid -1',
        '160000 blob $oid 3',
        '000000 blob $oid 3',
      ])
        utf8.encode('$line\tother\x00'),
    ]) {
      await expectLater(
        reader([...entry, ...tail]).tree(candidate),
        throwsFormatException,
      );
    }
    for (final s in [
      reader(entry, stderr: [33]),
      reader(entry, exit: 1),
      reader(entry, broken: true),
    ]) {
      await expectLater(s.tree(candidate), throwsFormatException);
    }
    for (final bytes in [
      [1, 2],
      [1, 2, 3, 4],
    ]) {
      await expectLater(reader(bytes).blob(oid), throwsFormatException);
    }
  });
  test(
    'ancestry distinguishes a clean negative from noise or failure',
    () async {
      expect(await reader([], exit: 1).isAncestor(base, candidate), isFalse);
      for (final s in [
        reader([], exit: 1, stderr: [33]),
        reader([], exit: 128),
        reader([], broken: true),
      ]) {
        await expectLater(s.isAncestor(base, candidate), throwsFormatException);
      }
      final parents = '$candidate $base $head';
      expect(await reader(utf8.encode('$parents\n')).parents(candidate), [
        base,
        head,
      ]);
      // Valid IDs without the final LF are an incomplete rev-list record.
      await expectLater(
        reader(utf8.encode(parents)).parents(candidate),
        throwsFormatException,
      );
    },
  );
}
