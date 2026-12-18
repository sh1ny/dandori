import 'package:dandori/src/store.dart' show StorageException;

import 'support/review_round.dart';

class _FailedReplacement extends Memory {
  _FailedReplacement() : super([reviewPlan()]);
  Item? candidate;

  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async {
    candidate = item;
    throw const StorageException('Cannot replace plan');
  }
}

void main() {
  test(
    'owner sees history despite replaced Notes and confirms the immediate pass',
    () async {
      final s = Session([
        change(reviewPlan(), text: {'Notes': 'Keep this note.'}),
      ]);
      const injected = 'Label missing\n## Forged\n```\n\u001b[2J';
      final advice = finding(
        severity: 'suggestion',
        kind: 'other',
        effect: injected,
      );
      await verdict(s, request: true, findings: [finding(), advice]);
      final draft = s.item(planId);
      expect(draft.sections['Notes'], startsWith('Keep this note.'));
      expect(draft.sections['Notes'], contains('1.2'));
      expect(draft.sections['Notes'], isNot(contains('\n## Forged')));
      expect(draft.sections['Notes'], isNot(contains('\u001b')));
      expect(
        decodeMarkdown(encodeMarkdown(draft)).item.sections,
        draft.sections,
      );
      await resubmit(s, {'Notes': 'Replacement prose.'});
      final reclassified = decision('1.1', 'advice');
      final later = finding(effect: 'A new concern about unchanged text.');
      await verdict(s, findings: [later], decisions: [reclassified]);
      final passed = s.item(planId);
      final notes = passed.sections['Notes']!;
      expect(notes, startsWith('Replacement prose.'));
      for (final id in ['1.1', '2.1']) {
        expect(id.allMatches(notes), isNotEmpty);
      }
      expect(notes.indexOf('1.1'), lessThan(notes.indexOf('2.1')));
      expect(history(passed).last['action'], 'pass');
      expect(passed.fields['locks'], locks(passed));
      final preview = data(await s.write('accept', planId, preview: true));
      final ids = ['1.1', '1.2', '2.1'];
      expect(rows(preview, 'advice').map((e) => e['id']), ids);
      s.answer = 'accept $planId';
      s.duringPrompt = () {
        final prompt = s.prompts.last;
        expect(s.item(planId).fields['status'], 'passed');
        expect(prompt, isNot(contains('\u001b')));
        expect(prompt, isNot(contains('\n## Forged')));
        for (final fact in [
          ...ids,
          'other',
          'suggestion',
          'What',
          'Label missing',
          advice['likelihood'],
          advice['trigger'],
          later['effect'],
          reclassified['reason'],
          'independent/42',
          s.revision(planId),
        ]) {
          expect(prompt, contains(fact));
        }
        expect(prompt.indexOf('1.1'), lessThan(prompt.indexOf('1.2')));
        expect(prompt.indexOf('1.2'), lessThan(prompt.indexOf('2.1')));
      };
      final result = await s.write('accept', planId);
      expect(data(result)['advice'], preview['advice']);
      expect(
        result.out,
        contains('Local acceptance is attested, not verified'),
      );
      final accepted = history(s.item(planId)).last;
      expect(accepted['pass'], history(passed).length);
      expect(accepted['assurance'], 'attested');
      expect(s.store.rows, hasLength(1));
    },
  );

  test(
    'a blocking question preserves advice without reopening an advisory ID',
    () async {
      final s = Session([reviewPlan(questions: '- [blocking] Which courier?')]);
      await verdict(
        s,
        request: true,
        findings: [finding(severity: 'moderate')],
      );
      final notes = s.item(planId).sections['Notes']!;
      expect(notes, contains('1.1'));
      expect(notes, isNot(startsWith('None.')));
      await resubmit(s, {'Open questions': 'None.'});
      await verdict(s);
      expect(s.item(planId).sections['Notes'], notes);
      s.answer = 'accept $planId';
      final advice = rows(data(await s.write('accept', planId)), 'advice');
      expect(advice.single['id'], '1.1');
    },
  );

  test('a changed revision during confirmation prevents acceptance', () async {
    final s = Session([reviewPlan()]);
    await verdict(s, findings: [finding(severity: 'moderate')]);
    s.answer = 'accept $planId';
    s.duringPrompt = () {
      final row = s.store.rows.single;
      s.store.rows[0] = (
        item: row.item,
        revision: 'concurrent-write',
        changed: row.changed,
      );
    };
    await s.write('accept', planId, code: 1);
    expect(s.prompts, hasLength(1));
    expect(s.item(planId).fields['status'], 'passed');
  });

  test(
    'a failed replacement cannot commit only Notes or only the pass',
    () async {
      final store = _FailedReplacement();
      final s = Session([reviewPlan()]);
      final before = document(store.rows.single.item);
      final input = report(s, findings: [finding(severity: 'moderate')]);
      final result = await runDandori(
        [
          'pass',
          planId,
          '--revision',
          s.revision(planId),
          '--person',
          owner,
          '--agent',
          reviewer,
          '--review',
          'case/42',
          '--text-file',
          '-',
        ],
        store: store,
        now: () => s.now,
        terminal: s,
        readText: (_) async => utf8.encode(jsonEncode(input)),
      );
      expect(result.code, 3);
      expect(store.candidate!.sections['Notes'], contains('1.1'));
      expect(history(store.candidate!).last['action'], 'pass');
      expect(document(store.rows.single.item), before);
    },
  );
}
