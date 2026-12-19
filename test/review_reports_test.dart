@Tags(['pending'])
library;

import 'package:dandori/src/store.dart' show StorageException;

import 'support/code_review.dart';

class RefusedWrite extends Memory {
  RefusedWrite(super.initial);
  Item? candidate;

  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async {
    candidate = item;
    throw const StorageException('Fixture refused replacement');
  }
}

void main() {
  test('failed replacement cannot commit only advice or only a pass', () async {
    final c = await Scene.open();
    await c.submit();
    final store = RefusedWrite(c.s.store.rows.map((r) => r.item));
    final before = store.get(c.id)!;
    final result = await c.s.runner.run(
      [
        'pass-code',
        c.id,
        '--person',
        owner,
        '--agent',
        reviewer,
        '--revision',
        before.revision,
        '--text-file',
        '-',
        '--json',
      ],
      store: store,
      terminal: c.s,
      now: () => c.s.now,
      readText: (_) async => utf8.encode(
        jsonEncode(c.envelope(findings: [issue(severity: 'suggestion')])),
      ),
    );
    expect(result.code, 3);
    expect(store.candidate!.sections['Notes'], contains('1.correctness.1'));
    expect(history(store.candidate!).last['action'], 'pass-code');
    expect(store.get(c.id), before);
  });
  test('a deleted repeated line is a valid old-side citation', () async {
    final c = await Scene.open();
    c.git.add(base, {file: 'a\na\nb\n'}, []);
    c.git.add(candidate, {file: 'a\nb\na\n'}, [base]);
    await c.submit();
    await c.verdict(request: true, findings: [issue(side: 'old')]);
    expect(c.status, 'fixing');
  });
  test('lead must submit one valid independent report for each role', () async {
    final c = await Scene.open(hit: 'state');
    await c.submit();
    for (final mutate in <void Function(List<Fields>)>[
      (r) => r.removeLast(),
      (r) => r.add({...r.first}),
      (r) => r.last['reviewer'] = 'other',
      (r) => r.last['revision'] = 'old',
      (r) => r.first['agent'] = 'maker',
      (r) => r.first['agent'] = 'builder',
      (r) => r.last['candidate'] = base,
      (r) => r.last['submit'] = 0,
      (r) => r.last['round'] = 2,
      (r) => r.last['extra'] = true,
    ]) {
      final input = c.envelope(roles: high);
      mutate(input['reports'] as List<Fields>);
      await c.verdict(input: input, code: 1);
    }
    await c.verdict(roles: high, agent: 'absent', code: 1);
    await c.verdict(roles: high, preview: true);
    expect(c.status, 'review');
    await c.verdict(roles: high);
    expect(c.status, 'reviewed');
    final declared = parseWorkflowYaml((
      name: 'default.yaml',
      bytes: bundledWorkflowBytes,
    ));
    final reports = rows(c.events.last['report'] as Fields, 'reports');
    expect(reports.map((r) => r['reviewer']), high);
    for (final report in reports) {
      final role = report['reviewer'];
      final binding = rows(
        declared,
        'reviewers',
      ).singleWhere((r) => r['id'] == role);
      final pin = rows(
        declared,
        'skills',
      ).singleWhere((s) => s['id'] == binding['skill']);
      final skill = report['skill'] as Fields;
      for (final key in ['id', 'version', 'sha256']) {
        expect(skill[key], isNotNull);
        expect(skill[key], pin[key], reason: '$role $key');
      }
      expect(report['person'], owner);
      expect(report['agent'], reviewer);
      expect(report['reason'], isNotEmpty);
    }
    await c.s.invalidHistory(c.id, (events) => events.last.remove('report'));
  });
  test('first-round caller must cite the changed callee; scenarios cannot be blank', () async {
    final c = await Scene.open();
    await c.submit();
    for (final bad in [
      issue(line: 1, severity: 'critical'),
      issue(line: 3),
      issue(side: 'old', line: 1),
      issue(kind: 'style'),
      issue(severity: 'huge'),
      for (final key in ['trigger', 'likelihood', 'effect'])
        {...issue(), key: '  '},
    ]) {
      await c.verdict(request: true, findings: [bad], code: 1);
    }
    await c.verdict(findings: [issue()], code: 1);
    await c.verdict(request: true, code: 1);
    await c.verdict(
      request: true,
      findings: [
        issue(),
        {
          ...issue(severity: 'moderate'),
          'effect': 'Advice\n## Injected\n\u001b[2J',
        },
      ],
    );
    expect(c.status, 'fixing');
    final notes = c.s.item(c.id).sections['Notes']!;
    expect(notes, contains('1.correctness.2'));
    expect(notes, isNot(contains('\n## Injected')));
    expect(notes, isNot(contains('\u001b')));
  });
  test('empty diff preserves blockers; changed severity and decisions determine verdict', () async {
    final c = await Scene.open();
    await c.submit();
    await c.verdict(request: true, findings: [issue()]);
    await c.submit();
    await c.restart();
    const id = '1.correctness.1';
    final resolved = decision(id, 'resolved');
    for (final bad in <List<Fields>>[
      [],
      [resolved, resolved],
      [decision('1.unknown.1', 'advice')],
      [decision(id, 'open')],
      [
        {...resolved, 'reason': ''},
      ],
    ]) {
      await c.verdict(decisions: bad, code: 1);
    }
    await c.verdict(
      request: true,
      findings: [issue()],
      decisions: [resolved],
      code: 1,
    );
    await c.verdict(
      request: true,
      findings: [
        issue(),
        issue(severity: 'critical', kind: 'security'),
      ],
      decisions: [resolved],
    );
    await c.submit();
    expect(c.s.item(c.id).sections['Notes'], contains('2.correctness.1'));
    await c.verdict(decisions: [resolved], code: 1);
    await c.verdict(decisions: [decision('2.correctness.2', 'advice')]);
    expect(c.status, 'reviewed');
    await c.restart();
  });
  test('role decisions cannot close a different role’s objection', () async {
    final c = await Scene.open(hit: 'components');
    await c.submit();
    final firstRound = c.envelope(roles: medium);
    (firstRound['reports'] as List<Fields>).last['findings'] = [issue()];
    await c.verdict(input: firstRound, request: true);
    await c.submit();
    final d = decision('1.adversarial.1', 'resolved');
    await c.verdict(roles: medium, decisions: [d], code: 1);
    final next = c.envelope(roles: medium);
    (next['reports'] as List<Fields>).last['decisions'] = [d];
    await c.verdict(input: next);
    expect(c.status, 'reviewed');
  });
}
