import 'support/editorial.dart';

void main() {
  test(
    'fresh calls run outside lock; dry run and replay have distinct effects',
    () async {
      final s = Session();
      final host = EditorialHost()..locked = () => s.store.held;
      final b = Book(await host.load(), session: s);
      await b.run(createChapter());
      await b.run(
        createChapter(),
        text: chapterBody.replaceFirst('Leave town.', 'Hidden sibling.'),
      );
      final rev = s.revision(b.id);
      await b.move('submit', agent: author, preview: true);
      expect(b.item.sections['Notes'], 'None.');
      await b.move('submit', agent: author);
      expect(s.store.writes, 3);
      expect(b.item.sections['Notes'], 'Sent');
      expect(history(b.item).last['to'], 'checking');
      await b.run(['check']);
      expect(host.calls.map((c) => c['method']), [
        'describe',
        'check',
        'action',
        'check',
        'action',
      ]);
      expect(host.children, hasLength(5));
      for (final (index, request) in host.calls.indexed.skip(1)) {
        final check = request['method'] == 'check';
        expect(request['name'], check ? 'dirty' : 'stamp');
        expect(
          request['params'],
          check ? {'marker': 'FIXME'} : {'label': 'sent'},
        );
        final context = request['context'] as Fields;
        expect(context['preview'], index <= 2);
        expect(context['revision'], rev);
        expect(context['command'], 'submit');
        expect(context['source'], 'writing');
        expect(context['destination'], 'checking');
        expect(context['actor'], {'person': owner, 'agent': author});
        expect(context['staged'], isA<Map>());
        expect(context['evidence'], isA<Map>());
        expect(context.toString(), contains('Leave town.'));
        for (final private in [
          'history',
          'Hidden sibling.',
          'environment',
          'terminal',
        ]) {
          expect(context.toString(), isNot(contains(private)));
        }
      }
    },
  );

  for (final change in [
    'target',
    'sibling',
    'added',
    'removed',
    'configuration',
    'invalid',
  ]) {
    test(
      'reject changed $change after the last action without retry',
      () async {
        final s = Session();
        final host = EditorialHost()..locked = () => s.store.held;
        var yaml = editorial;
        final b = Book(
          await host.load(reread: () async => [source(yaml)]),
          session: s,
        );
        await b.run(createChapter());
        await b.run(createChapter());
        final rows = s.store.rows;
        host.onCall = (request) {
          if (request['method'] != 'action') return;
          expect(s.store.held, isFalse);
          final index = change == 'target' ? 0 : 1;
          final row = rows[index];
          switch (change) {
            case 'target':
            case 'sibling':
              rows[index] = (
                item: row.item,
                revision: 'new-version',
                changed: const [],
              );
            case 'added':
              final item = row.item;
              rows.add(
                saved((
                  fields: {
                    ...item.fields,
                    'id': 'c-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
                  },
                  title: item.title,
                  sections: item.sections,
                )),
              );
            case 'removed':
              rows.removeLast();
            case 'configuration':
              yaml = yaml.replaceFirst('limit: 3', 'limit: 2');
            case 'invalid':
              rows[index] = (
                item: row.item,
                revision: row.revision,
                changed: ['Story'],
              );
          }
        };
        await b.move('submit', agent: author, code: 1);
        expect(host.calls.map((r) => r['method']), [
          'describe',
          'check',
          'action',
        ]);
        expect(b.item.fields['status'], 'draft');
        expect(b.item.sections['Notes'], 'None.');
      },
    );
  }

  for (final bad in [
    {
      'sections': {'story': 'Replaced'},
      'evidence': {},
    },
    {
      'sections': {'notes': '## Story\n\nBad'},
      'evidence': {},
    },
    {
      'sections': {},
      'evidence': {'status': 'published'},
    },
    {'sections': {}, 'evidence': {}, 'extra': true},
  ]) {
    test('refuse out-of-contract result $bad', () async {
      final host = EditorialHost();
      final b = Book(await host.load());
      await b.run(createChapter());
      host.response = (request) =>
          request['method'] == 'check' ? {'value': false} : bad;
      await b.move('submit', agent: author, code: 1);
      expect(b.item.fields['status'], 'draft');
    });
  }
}
