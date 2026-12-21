import 'support/seam_press.dart';

void main() {
  test('import validates the edited body before publishing an event', () async {
    final yaml =
        newsroom.replaceFirst(
          '        initial: queued',
          '''        initial: queued
        import:
          steps: [queued]
          actor: directPerson
          requiredFields: [sections]''',
        ) +
        'evidenceFields:\n  - {id: sections, kind: orderedSectionList}\n';
    final s = Project(await loadPress(yaml: yaml));
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    final original = s.item(a);
    final index = s.store.rows.indexWhere((r) => idOf(r.item) == a);
    void edit(String desk) {
      s.store.rows[index] = saved(change(original, text: {'Desk': desk}), [
        'Desk',
      ]);
    }

    edit('arts');
    final before = s.snapshot();
    final failure = await s.write('import', a, code: 1);
    final errors = (jsonDecode(failure.out) as Fields)['errors'] as List;
    expect(
      errors,
      contains(
        allOf(
          containsPair('rule', 'desk.code'),
          containsPair('location', isNotEmpty),
          containsPair('field', 'Desk'),
          containsPair('reason', isNotEmpty),
          containsPair('repair', isNotEmpty),
        ),
      ),
    );
    expect(s.snapshot(), before);
    expect(s.store.get(a)!.changed, ['Desk']);
    edit('ARTS');
    await s.write('import', a);
    expect(s.store.get(a)!.changed, isEmpty);
    expect(s.item(a).sections['Desk'], 'ARTS');
    expect(history(s.item(a)).last['action'], 'import');
    expect(history(s.item(a)).last['sections'], ['Desk']);
  });
  test(
    'a custom shape refuses invalid creates, edits and recovered drafts',
    () async {
      final s = Project(await loadPress());
      await create(s, 'city', code: 1);
      expect(s.store.writes, 0);
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      final codec = s.runner.codec;
      final text = codec.encode(s.item(a));
      final stored = codec.decode(text);
      expect(codec.encode(stored.item), text);
      expect(stored.item.sections['Desk'], 'CITY');
      final bad = text.replaceFirst('\nCITY\n', '\ncity\n');
      expect(bad, isNot(text));
      expect(
        () => codec.decode(bad, allowDraftEdits: true),
        throwsFormatException,
      );
      expect(
        () => codec.encode(change(s.item(a), text: {'Desk': 'city'})),
        throwsFormatException,
      );
      await s.write(
        'replace',
        a,
        agent: author,
        args: ['--section', 'Desk'],
        text: 'city',
        code: 1,
      );
      expect(s.store.get(a)!.revision, stored.revision);
      await s.write(
        'replace',
        a,
        agent: author,
        args: ['--section', 'Desk'],
        text: 'ARTS',
      );
      expect(s.item(a).sections['Desk'], 'ARTS');
    },
  );
}
