import 'support/review_round.dart';

void main() {
  test('packet identity, live revision and reviewer must all match', () async {
    final s = Session([reviewPlan()]);
    final original = report(s);
    await s.write('withdraw', planId, agent: author);
    await resubmit(s);
    await verdict(s, input: jsonEncode(original), code: 1);
    final current = report(s);
    for (final patch in [
      {'id': otherPlan},
      {'revision': 'stale'},
      {'submit': 1},
      {'round': 2},
      {'snapshot': {}},
      {'findings': {}},
      {'decisions': null},
    ]) {
      await verdict(s, input: jsonEncode({...current, ...patch}), code: 1);
    }
    await verdict(s, revision: 'stale', code: 1);
    await verdict(s, agent: author, code: 1);
    for (final action in ['pass', 'request']) {
      await s.write(
        action,
        planId,
        agent: reviewer,
        code: 2,
        args: [action == 'pass' ? '--review' : '--reason', 'text alone'],
      );
    }
    await verdict(s, preview: true);
    await verdict(s);
    final item = s.item(planId);
    expect(item.fields['locks'], locks(item));
    expect(history(item).last['locks'], locks(item));
    expect(history(item).last['action'], 'pass');
    expect(s.store.writes, 3);
  });

  test('invalid evidence never becomes a request or a silent pass', () async {
    final s = Session([reviewPlan()]);
    final bad = [
      for (final key in finding().keys) finding()..remove(key),
      for (final key in ['trigger', 'effect', 'likelihood']) ...[
        {...finding(), key: '  \n'},
        {...finding(), key: 3},
      ],
      finding(kind: 'style'),
      finding(severity: 'fatal'),
      {...finding(), 'block': true},
      for (final at in [
        citation(side: 'old'),
        citation(unit: 'Notes'),
        citation(unit: 'Design#missing'),
        citation(line: 0),
        citation(line: 100),
        {...citation(), 'line': '3'},
        {...citation(), 'extra': true},
      ])
        finding(at: at),
    ];
    for (final f in bad) {
      await verdict(s, request: true, findings: [f], code: 1);
    }
    final raw = jsonEncode(report(s, findings: [finding()]));
    for (final input in [
      '{',
      raw.replaceFirst('"line":3', '"line":3,"line":3'),
      raw.replaceFirst('"round":1', '"round":1,"round":1'),
    ]) {
      await verdict(s, request: true, input: input, code: 1);
    }
    await verdict(
      s,
      findings: [finding(severity: 'moderate')..remove('effect')],
      code: 1,
    );
    expect(s.store.writes, 0);
  });

  for (final kind in [
    'behavior',
    'criterion',
    'contradiction',
    'security',
    'other',
  ]) {
    for (final severity in ['major', 'critical', 'moderate', 'suggestion']) {
      test('$kind at $severity selects exactly one verdict', () async {
        const privateNote = 'Only the dispatch supervisor sees receipt 917.';
        final s = Session([
          change(reviewPlan(), text: {'Notes': privateNote}),
        ]);
        final blocks =
            kind != 'other' && {'major', 'critical'}.contains(severity);
        final issues = [finding(kind: kind, severity: severity)];
        final input = report(s, findings: issues);
        await verdict(s, request: !blocks, findings: issues, code: 1);
        await verdict(s, request: blocks, findings: issues);
        final item = s.item(planId);
        expect(item.fields['status'], blocks ? 'draft' : 'passed');
        final events = history(item);
        expect(events, hasLength(3));
        final stored = events.last['report'] as Fields;
        expect({...stored}..remove('snapshot'), input);
        final snapshot = rows(stored, 'snapshot');
        expect(
          snapshot.map((pair) => pair['name']),
          orderedEquals([
            'title',
            'summary',
            'Why',
            'What',
            'Risk',
            'Plan',
            'Design',
            'Acceptance',
            'Open questions',
          ]),
        );
        final expected = <String, Object?>{
          'title': item.title,
          'summary': item.fields['summary'],
          ...(sections(item)..remove('Notes')),
        };
        for (final pair in snapshot) {
          expect(pair['text'], expected[pair['name']]);
        }
        expect(jsonEncode(snapshot), isNot(contains(privateNote)));
        expect(jsonEncode(snapshot), isNot(contains('## Notes')));
      });
    }
  }

  test(
    'a question alone can return the plan without inventing a blocker',
    () async {
      final s = Session([
        reviewPlan(
          status: 'draft',
          questions: '- [blocking] Who owns retries?',
        ),
      ]);
      await s.write('submit', planId, agent: author);
      expect(s.item(planId).fields['status'], 'review');
      final advice = [finding(severity: 'suggestion')];
      await verdict(s, findings: advice, code: 1);
      await verdict(s, request: true, findings: advice);
      expect(s.item(planId).fields['status'], 'draft');
      await resubmit(s, {'Open questions': 'None.'});
      await verdict(s);
      expect(s.item(planId).fields['status'], 'passed');
    },
  );
}
