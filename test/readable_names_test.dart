@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test(
    'allocate safe stems, extend collisions and freeze on title edit',
    () => inStore((c) async {
      final examples = <String, (String, String)>{
        planId: ('  Parcel /TRACKING?!'.trim(), parcel),
        otherPlan: ('Parcel tracking', 'parcel-tracking-p-12345678a'),
        'p-${'b' * 32}': ('Привет 世界', 'item-p-bbbbbbbb'),
        'p-${'c' * 32}': ('CON', 'con-p-cccccccc'),
        'p-${'d' * 32}': ('${'X' * 31} / suffix', '${'x' * 31}-p-dddddddd'),
        'p-${'e' * 32}': ('..\\../A_B.C:/D', 'a-b-c-d-p-eeeeeeee'),
        'p-${'f' * 32}': ('A' * 50, '${'a' * 32}-p-ffffffff'),
      };
      for (final entry in examples.entries) {
        final (title, stem) = entry.value;
        final item = plan(id: entry.key, title: title, status: 'draft');
        final row = await c.store.locked((s) => s.create(item));
        final path = c.at('$plans/$stem/$stem.md');
        expect(path.existsSync(), isTrue, reason: stem);
        expect(decodeMarkdown(path.readAsStringSync()).revision, row.revision);
      }
      final old = decodeMarkdown(c.at(newRoot).readAsStringSync());
      await c.store.locked(
        (s) => s.replace(
          planId,
          old.revision,
          plan(status: 'draft', title: 'New heading'),
        ),
      );
      expect(
        decodeMarkdown(c.at(newRoot).readAsStringSync()).item.title,
        'New heading',
      );
      expect(
        c.files().keys.where((p) => p.endsWith('.md')),
        hasLength(examples.length),
      );
    }),
  );
}
