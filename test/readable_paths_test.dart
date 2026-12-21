@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test('Windows refuses over-budget creation before publishing any record', () async {
    final base = await sandbox();
    final prefix = base.resolveSymbolicLinksSync();
    final targetLength = 174;
    expect(prefix.length, lessThan(targetLength - 3));
    final root = Directory(
      '$prefix${Platform.pathSeparator}😀${'a' * (targetLength - prefix.length - 3)}',
    )..createSync();
    final c = Checkout(root);
    final title = 'x' * 32;
    c.put(oldRoot, document(plan()));
    final before = c.files();
    final input = proposal();
    final r = await c.run(
      [
        'create',
        '--kind',
        'plan',
        '--summary',
        'Large checkout',
        ...delegate,
        '--text-file',
        '-',
      ],
      text: body((
        fields: input.fields,
        title: title,
        sections: input.sections,
      )),
      code: 1,
    );
    expect(
      rows(
        jsonDecode(r.out) as Fields,
        'errors',
      ).any((e) => e['location'].toString().contains(title)),
      isTrue,
    );
    expect(c.files(), before);
  }, skip: !Platform.isWindows);
  test(
    'a long title does not consume the directory component budget',
    () => inStore((c) async {
      final title = 'abcdef' * 70;
      await c.store.locked((s) => s.create(plan(title: title)));
      final stem = '${title.substring(0, 32)}-p-12345678';
      expect(c.at('$plans/$stem/$stem.md').existsSync(), isTrue);
    }),
  );
}
