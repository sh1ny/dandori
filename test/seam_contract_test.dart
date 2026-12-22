import 'support/seam_press.dart';

void main() {
  test(
    'the live graph and its nested data cannot mutate a later read',
    () async {
      final views = <Object>[];
      final s = Project(
        await loadPress(catalog: [press(inspectGraph: views.add)]),
      );
      final e = await create(s, 'CITY');
      final a = await create(s, 'CITY', parent: e);
      await s.write('take', a, agent: author);
      expect(views, isNotEmpty);
      for (final graph in views) {
        final dynamic view = graph;
        expect(() => view.codec, throwsNoSuchMethodError);
        expect(() => view.registry, throwsNoSuchMethodError);
        final byId = view.byId as Map;
        final Item item = byId[a].item;
        expect(() => byId.remove(e), throwsUnsupportedError);
        expect(() => item.sections['Desk'] = 'ARTS', throwsUnsupportedError);
        expect(() => item.fields['status'] = 'filed', throwsUnsupportedError);
        expect(
          () => history(item).first['action'] = 'file',
          throwsUnsupportedError,
        );
        expect(
          () => (item.fields['history'] as List).clear(),
          throwsUnsupportedError,
        );
      }
      expect(data(await s.run(['show', a]))['deskCode'], 'CITY');
      expect(s.item(a).fields['status'], 'editing');
      await s.run(['check']);
    },
  );
}
