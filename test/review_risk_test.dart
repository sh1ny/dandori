import 'support/review_round.dart';

void main() {
  test(
    'default Risk requires each label once in order with a nonblank value',
    () async {
      final draft = reviewPlan(status: 'draft');
      final lines = risk.split('\n');
      final s = Session([draft]);
      expect(decodeMarkdown(document(draft)).item.sections['Risk'], risk);
      expect(
        decodeMarkdown(document(plan())).item.sections,
        isNot(contains('Risk')),
      );
      for (final invalid in [
        for (final field in lines) ...[
          lines.where((l) => l != field).join('\n'),
          risk.replaceFirst(field, '${field.split(':').first}:   '),
          risk.replaceFirst(field, '$field\n$field'),
        ],
        lines.reversed.join('\n'),
        '$risk\nCost: high',
        '$risk\ncontinued',
      ]) {
        final bad = change(draft, text: {'Risk': invalid});
        expect(() => decodeMarkdown(document(bad)), throwsFormatException);
        await s.write(
          'replace',
          planId,
          agent: author,
          args: ['--section', 'Risk'],
          text: invalid,
          code: 1,
        );
        final imported = Session()..store.rows.add(saved(bad, ['Risk']));
        await imported.write('import', planId, reason: 'Correct risk', code: 1);
      }
      await s.write(
        'replace',
        planId,
        agent: author,
        args: ['--section', 'Risk'],
        text: lines.join('\n\n'),
      );
      await resubmit(s);
      expect(jsonEncode(await packet(s)), contains('50 parcels a day'));
    },
  );

  test('a draft import affects the diff and the new pass lock', () async {
    final s = Session([reviewPlan()]);
    await verdict(s);
    final original = s.item(planId);
    expect((original.fields['locks'] as Map)['Risk'], locks(original)['Risk']);
    final revised = risk.replaceFirst('50 parcels', '500 parcels');
    final forged = change(original, text: {'Risk': revised});
    expect(() => decodeMarkdown(document(forged)), throwsFormatException);
    final tampered = Session([forged])..answer = 'accept $planId';
    await tampered.write('accept', planId, code: 1);
    expect(tampered.prompts, isEmpty);
    await s.write('revise', planId, agent: author);
    final edited = document(s.item(planId))
        .replaceFirst('## Risk\n\n$risk', '## Risk\n\n$revised');
    final stored = decodeMarkdown(edited, allowDraftEdits: true);
    expect(stored.changed, ['Risk']);
    s.store.rows[0] = stored;
    await s.write('import', planId, reason: 'Count both shifts');
    await resubmit(s);
    expect((await packet(s))['diff'], [
      {
        ...citation(unit: 'Risk', side: 'old', line: 5),
        'text': 'Scale: 50 parcels a day',
      },
      {...citation(unit: 'Risk', line: 5), 'text': 'Scale: 500 parcels a day'},
    ]);
    await verdict(s);
    final latest = s.item(planId);
    expect(latest.fields['locks'], locks(latest));
    expect(latest.fields['locks'], isNot(original.fields['locks']));
  });
}
