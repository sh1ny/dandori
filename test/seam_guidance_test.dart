import 'support/seam_internal.dart';

import 'support/seam_press.dart';

void desk(Fields row) {
  expect(row['deskCode'], 'CITY');
  expect(row['extensions'], {
    'press': {'matches': true},
  });
  for (final key in [
    'tier',
    'risk',
    'triage',
    'round',
    'roundLimit',
    'review',
    'reviewers',
    'openBlockers',
    'ci',
  ]) {
    expect(row.containsKey(key), isFalse, reason: key);
  }
}

void main() {
  Matcher conflict(String rule, String path) => throwsA(
    isA<FormatException>()
        .having((e) => e.message, 'rule', contains(rule))
        .having(
          (e) => e.message.replaceAll(rule, ''),
          'offending slot or rule',
          contains(path),
        ),
  );
  test('the read binding selects a declared role, not the module', () async {
    expect(
      ModuleTarget.values.map((t) => t.name),
      unorderedEquals(['show', 'next', 'waiting', 'prime']),
    );
    final alternate = newsroom.replaceFirst(
      'actorRole: editor',
      'actorRole: publisher',
    );
    final s = Project(await loadPress(yaml: alternate));
    final e = await create(s, 'CITY');
    final brief = data(await s.run(['prime', '--person', owner]));
    final read =
        rows(brief, 'agent').singleWhere((r) => r['id'] == e)['next'] as Fields;
    expect(read['command'], 'inspect');
    expect(read['actorRole'], 'publisher');
    await expectLater(
      loadPress(
        yaml: alternate.replaceFirst(
          'roles: [editor, publisher]',
          'roles: [editor]',
        ),
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'binding',
          allOf(contains('publisher'), contains('readCommands')),
        ),
      ),
    );
  });
  test('shared rule anchors follow selection, not catalog order, without live items', () async {
    WorkflowModule peer(String rule) => WorkflowModule(
      id: 'copy',
      primeRules: [
        ModuleRule(
          id: rule,
          after: 'follow_skill_and_checks',
          text: 'Send to copy.',
          applies: (_) => true,
        ),
      ],
    );
    final yaml = newsroom.replaceFirst('[press]', '[press, copy]');
    await expectLater(
      loadPress(yaml: yaml, catalog: [peer('consult_desk'), press()]),
      conflict('modules.duplicate_rule', 'consult_desk'),
    );
    final runner = await loadPress(
      yaml: yaml,
      catalog: [peer('send_copy'), press()],
    ) as ConfiguredWorkflowRunner;
    for (final store in [null, Memory([])]) {
      Future<Result> brief({bool session = false, bool json = false}) =>
          runPrime(
            codec: runner.codec,
            registry: runner.registry,
            store: store,
            person: null,
            personSource: 'ask',
            json: json,
            session: session,
          );
      final rules = (data(await brief(json: true))['rules'] as List)
          .cast<String>();
      final anchor = rules.indexOf('follow_skill_and_checks');
      expect(anchor, greaterThanOrEqualTo(0));
      expect(rules.skip(anchor + 1).take(2), ['consult_desk', 'send_copy']);
      expect(rules, isNot(contains('seek_independent_review')));
      final session = (await brief(session: true)).out;
      expect(session, contains('consult_desk'));
      expect(
        session.indexOf('send_copy'),
        greaterThan(session.indexOf('consult_desk')),
      );
      final plain = (await brief()).out;
      expect(plain, contains('Ask the desk editor.'));
      expect(
        plain.indexOf('Send to copy.'),
        greaterThan(plain.indexOf('Ask the desk editor.')),
      );
    }
  });
  test('plain module values cannot add a line or terminal escape', () async {
    const unsafe = 'CITY\nInjected:\u001b[31mARTS';
    final s = Project(await loadPress(catalog: [press(display: unsafe)]));
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    for (final args in [
      ['show', a],
      ['next'],
    ]) {
      expect(data(await s.run(args))['deskCode'], unsafe);
      final plain = (await s.run(args, json: false)).out;
      expect(plain, isNot(contains('\u001b')));
      expect(plain, isNot(contains('\nInjected:')));
      expect(
        plain.split('\n'),
        contains(
          allOf(
            contains('deskCode'),
            contains('CITY'),
            contains('Injected:'),
            contains('ARTS'),
          ),
        ),
      );
    }
  });
  test('read, ready and waiting targets keep distinct actions and editorial fields', () async {
    final s = Project(await loadPress());
    final e = await create(s, 'CITY');
    final a = await create(s, 'CITY', parent: e);
    final writes = s.store.writes;
    desk(data(await s.run(['show', a])));
    final picked = data(await s.run(['next']));
    expect(picked['id'], a);
    desk(picked);
    final brief = data(await s.run(['prime', '--person', owner]));
    final rules = (brief['rules'] as List).cast<String>();
    expect(rules, isNot(contains('seek_independent_review')));
    expect(rules.where((r) => r == 'consult_desk'), hasLength(1));
    expect(
      rules.indexOf('consult_desk'),
      rules.indexOf('follow_skill_and_checks') + 1,
    );
    final read =
        rows(brief, 'agent').singleWhere((r) => r['id'] == e)['next'] as Fields;
    expect(read['actorRole'], 'editor');
    expect(read['command'], 'inspect');
    expect(read['argv'], contains(e));
    desk(read);
    final compact = await s.run(['prime', '--session'], json: false);
    expect(compact.out, contains('consult_desk'));
    expect(compact.out, isNot(contains('CITY')));
    expect(utf8.encode(compact.out).length, lessThanOrEqualTo(8192));
    expect(s.store.writes, writes);
    await s.write('take', a, agent: author);
    await s.write('file', a, agent: author);
    final waiting = rows(data(await s.run(['next'])), 'parents').single;
    expect(waiting['id'], e);
    desk(waiting);
  });
  test(
    'core fields, competing claims and missing rule anchors fail at load',
    () async {
      for (final name in [
        'command',
        'revision',
        'extensions',
        'skill',
        'actorRole',
      ]) {
        await expectLater(
          loadPress(catalog: [press(field: name)]),
          conflict('modules.reserved_slot', name),
        );
      }
      await expectLater(
        loadPress(catalog: [press(anchor: 'unknown_anchor')]),
        conflict('modules.unknown_anchor', 'unknown_anchor'),
      );
      final peer = WorkflowModule(
        id: 'copy',
        descriptions: [
          ModuleDescription(
            target: ModuleTarget.show,
            topLevel: ['deskCode'],
            describe: (_) => (
              topLevel: {'deskCode': 'other'},
              namespaced: const <String, Object?>{},
            ),
          ),
        ],
      );
      await expectLater(
        loadPress(
          yaml: newsroom.replaceFirst('[press]', '[press, copy]'),
          catalog: [press(), peer],
        ),
        conflict('modules.duplicate_slot', 'deskCode'),
      );
    },
  );
  test(
    'a broken projection fails the read without publishing any output data',
    () async {
      final s = Project(await loadPress(catalog: [press(fail: true)]));
      final e = await create(s, 'CITY');
      final before = s.snapshot();
      final response =
          jsonDecode((await s.run(['show', e], code: 1)).out) as Fields;
      expect(response['data'], isNull);
      expect(response['errors'], isNotEmpty);
      expect(s.snapshot(), before);
    },
  );
}
