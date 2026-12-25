@Timeout(Duration(minutes: 5))
library;

import 'support/guard.dart' show command, payload, publish;
import 'support/seam_release_press.dart';
import 'support/seam_release_binding.dart' show Printer;

const _kind = 'generatedChildKind', _format = 'generatedChildFormat';
Future<void> _issued(Book b) async {
  await b.move('issue', agent: author);
  final receipt = history(b.item).last['release'] as Fields;
  final tasks = b.s.store.rows.skip(1).map((r) => r.item).toList();
  expect(tasks.map((i) => i.title), ['First.', 'Last.']);
  expect(rows(receipt, 'children').map((e) => e['id']), tasks.map(idOf));
  for (final task in tasks) {
    expect(task.fields['kind'], 'proof');
    expect(task.fields['format'], 2);
    expect(task.fields['status'], 'bound');
    expect(idOf(task), startsWith('f-'));
    expect(task.fields, isNot(contains('assignee')));
    expect(task.fields['weight'], 'simple');
    expect(task.sections['QA'], '- Verify ink.');
    expect(task.sections['Desk'], 'Unassigned');
    expect(task.sections['Copy'], task.title);
  }
  await b.run(['check']);
}

void main() {
  test('compat: Pat releases Alex’s tasks in bullet order and only those tasks belong', () async {
    final c = await proposalScene(
      input: brief(bullets: ['simple | Read.', 'simple | Send.']),
    );
    final s = c.s;
    final ids = [second, first].iterator;
    final args = publish(c);
    args[args.indexOf('--person') + 1] = 'pat';
    final result = await command(
      s.runner,
      s.store,
      s,
      args,
      text: payload(c),
      split: true,
      nextId: (_) {
        if (!ids.moveNext()) fail('Unexpected third task ID request');
        return ids.current;
      },
    );
    expect(result.code, 0, reason: result.out);
    expect(c.events.last['person'], 'pat');
    expect(s.item(second).title, 'Read.');
    expect(s.item(first).title, 'Send.');
    for (final id in [second, first]) {
      expect(s.item(id).fields['assignee'], owner);
    }
    final listed = rows(data(await s.run(['list', '--kind', 'task'])), 'items');
    expect(listed.map((e) => e['id']), [second, first]);
    final stray = change(s.item(first), fields: {'id': third});
    final bad = Project(s.runner, [
      for (final row in s.store.rows) row.item,
      stray,
    ]);
    final check = await bad.run(['check'], code: 1);
    expect(
      rows(jsonDecode(check.out) as Fields, 'errors'),
      contains(
        predicate<Fields>(
          (e) =>
              e['rule'] == 'release.unexpected_child' && e['location'] == third,
        ),
      ),
    );
  });
  test('red: the selected predicate sees resolved restore destinations in both directions', () async {
    final p = Printer(issue: false);
    final b = await p.open();
    for (final action in ['issue', 'pause', 'resume']) {
      await b.move(action, agent: author);
    }
    expect(b.s.store.rows, hasLength(1));
    expect(p.edges, contains(('paused', 'ready')));
    p.edges.clear();
    await b.run(['check']);
    expect(
      p.edges,
      containsAllInOrder([
        ('draft', 'ready'),
        ('ready', 'paused'),
        ('paused', 'ready'),
      ]),
    );
  });
  test('red: a complete generation pair needs an owner', () async {
    await expectLater(
      compileBook(yaml: '${press()}modules: []\n'),
      configError('modules.unknown_field'),
    );
  });
  for (final key in [_kind, _format]) {
    ownerCases(key, key == _kind ? 'task' : '3');
    test('red: $key checked on Dart host including explicit null', () async {
      final r = await compileBook(
        yaml: press(settings: ''),
      ) as ConfiguredWorkflowRunner;
      void validate(Fields kind, Fields format) => r.registry.validateWorkflow(
        dartHost(r.codec.workflow, {_kind: kind, _format: format}),
      );
      validate({}, {});
      validate({v1Path: 'proof'}, {v1Path: 2});
      for (final value in [
        null,
        false,
        if (key == _kind) ...['  ', 'other'] else ...['2', 8],
      ]) {
        expect(
          () => validate(
            {v1Path: key == _kind ? value : 'proof'},
            {v1Path: key == _format ? value : 2},
          ),
          configError('modules.invalid_value', [v1Path, key]),
        );
      }
      expect(
        () => validate(
          key == _kind ? {v1Path: null} : {},
          key == _format ? {v1Path: null} : {},
        ),
        configError('modules.invalid_value', [v1Path]),
      );
    });
    test(
      'red: $key cannot stand alone',
      () => invalidBeforeDiscovery(
        press(settings: '        $key: ${key == _kind ? 'proof' : '2'}\n'),
        [v1Path],
      ),
    );
    test(
      'red: $key type checked before provider discovery',
      () => invalidBeforeDiscovery(
        press().replaceFirst(
          '$key: ${key == _kind ? 'proof' : '2'}',
          '$key: false',
        ),
        [v1Path, key],
        code: 'modules.type',
      ),
    );
  }
  test(
    'red: generation cannot use prose instead of ratings',
    () => invalidBeforeDiscovery(
      press().replaceFirst(
        'shape: ratedBulletList, ratingScale: complexity',
        'shape: prose',
      ),
      [v1Path],
    ),
  );
  test(
    'red: target must be an allowed child',
    () => invalidBeforeDiscovery(
      press().replaceFirst(
        'generatedChildKind: proof',
        'generatedChildKind: chapter',
      ),
      [v1Path, _kind],
    ),
  );
  test(
    'red: exact child version must exist',
    () => invalidBeforeDiscovery(
      press().replaceFirst(
        'generatedChildFormat: 2',
        'generatedChildFormat: 9',
      ),
      [v1Path, _format],
    ),
  );
  test(
    'red: target section without a source names the target',
    () => invalidBeforeDiscovery(
      press().replaceFirst(', defaultText: Unassigned', ''),
      ['proof-v2', _format],
    ),
  );
  test(
    'red: target criteria require source criteria',
    () => invalidBeforeDiscovery(
      press().replaceFirst(
        'name: Checks, shape: bulletList, role: criteria',
        'name: Checks, shape: bulletList',
      ),
      ['proof-v2', _format],
    ),
  );
  test('red: omission selects shipped pair through host copies', () async {
    for (final w in [defaultWorkflow, (await loadWorkflow()).codec.workflow]) {
      for (final view in [w, withReadCommands(w, w.readCommands)]) {
        expect(view.extension('default', _kind, path: changePath), 'task');
        expect(view.extension('default', _format, path: changePath), 3);
      }
    }
  });
  for (final previous in [
    '',
    '        generatedChildKind: null\n        generatedChildFormat: false\n',
  ]) {
    test(
      'red: set both over ${previous.isEmpty ? 'omission' : 'wrong types'}; old history now needs evidence',
      () async {
        final patches = [
          layer(
            '${setting(v1Path, _kind, 'proof')}\n${setting(v1Path, _format, '2')}',
          ),
        ];
        final b = await manuscript(
          yaml: press(settings: previous),
          patches: patches,
        );
        await _issued(b);
        final old = await manuscript(yaml: press(settings: ''));
        await old.move('issue', agent: author);
        await old.run(['check']);
        final newer = Book(b.runner, session: old.s);
        refused(await newer.run(['check'], code: 1), 'evidence.fields');
      },
    );
  }
  test('compat: exact target on entry and no second batch on pause or resolved restore', () async {
    final b = await manuscript();
    await _issued(b);
    for (final command in ['pause', 'resume']) {
      await b.move(command, agent: author);
      expect(history(b.item).last, isNot(contains('release')));
    }
    expect(history(b.item).last['to'], 'ready');
    expect(b.s.store.rows, hasLength(3));
    await b.run(['check']);
    for (final action in ['issue', 'pause', 'resume']) {
      final events = (jsonDecode(jsonEncode(history(b.item))) as List)
          .cast<Fields>();
      final event = events.singleWhere((e) => e['action'] == action);
      if (action == 'issue') {
        event.remove('release');
      } else {
        event['release'] = events[1]['release'];
      }
      final corrupt = Project(b.runner, [
        change(b.item, fields: {'history': events}),
        for (final t in b.s.store.rows.skip(1)) t.item,
      ]);
      final result = await corrupt.run(['check'], code: 1);
      expect(
        rows(jsonDecode(result.out) as Fields, 'errors'),
        contains(
          predicate<Fields>(
            (e) => e['rule'] == 'evidence.fields' && e['location'] == b.id,
          ),
        ),
        reason: result.out,
      );
    }
  });
}
