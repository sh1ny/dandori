import 'support/legacy_formats.dart';
import 'support/triage.dart';

void main() {
  test(
    'reopen and compare with the stored baseline without any Git state',
    () async {
      final s = Session([reviewPlan()]);
      await verdict(s, request: true, findings: [finding()]);
      await resubmit(s, {'What': 'Keep both scans.'});
      final item = s.item(planId);
      final encoded = encodeMarkdown(item);
      final restored = decodeMarkdown(encoded.replaceAll('\n', '\r\n'));
      expect(restored.item.fields, item.fields);
      final reopened = Session([restored.item]);
      await reopened.run(['check']);
      expect(await packet(reopened), await packet(s));
      await verdict(reopened, decisions: [decision('1.1', 'resolved')]);
      expect(reopened.item(planId).fields['status'], 'passed');
    },
  );

  test(
    'a fresh metadata seal cannot legitimize corrupt review evidence',
    () async {
      final s = Session([reviewPlan()]);
      await verdict(s, request: true, findings: [finding()]);
      await resubmit(s);
      await verdict(s, decisions: [decision('1.1', 'resolved')]);
      await s.write('revise', planId, agent: author);
      final item = s.item(planId);
      expect(decodeMarkdown(document(item)).item.fields, item.fields);
      for (final mutate in <void Function(List<Fields>)>[
        (h) => h[2].remove('report'),
        (h) => (h[2]['report'] as Map).remove('snapshot'),
        (h) => (h[2]['report'] as Map)['snapshot'] = {},
        (h) => (h[2]['report'] as Map)['id'] = otherPlan,
        (h) => (h[2]['report'] as Map)['revision'] = ' ',
        (h) => (h[2]['report'] as Map)['submit'] = 1,
        (h) => (h[2]['report'] as Map)['findings'] = [
          finding(severity: 'moderate'),
        ],
        (h) => (h[2]['report'] as Map)['findings'] = [
          finding(at: citation(line: 99)),
        ],
        (h) => (h[4]['report'] as Map)['round'] = 3,
        (h) => (h[4]['report'] as Map)['decisions'] = [],
        (h) => (h[4]['report'] as Map)['decisions'] = [decision('1.1', 'open')],
        (h) => (h[4]['locks'] as Map)['What'] = digest('other text'),
      ]) {
        final events = (jsonDecode(jsonEncode(history(item))) as List)
            .cast<Fields>();
        mutate(events);
        final forged = change(item, fields: {'history': events});
        expect(() => decodeMarkdown(document(forged)), throwsFormatException);
        await Session([forged]).run(['check'], code: 1);
      }
    },
  );

  test(
    'twenty verdicts store one snapshot each without nesting history',
    () async {
      final workflow = await loadWorkflow(
        patches: [
          layer('  - {op: set, path: reviewCycles.plan.rounds, value: 21}'),
        ],
      );
      final s = Project(workflow, [reviewPlan(status: 'draft')]);
      await resubmit(s);
      for (var i = 1; i <= 20; i++) {
        await verdict(s);
        final stored = history(s.item(planId)).last['report'] as Fields;
        expect(stored['round'], i);
        final snapshot = jsonEncode(stored['snapshot']);
        expect('Keep the receipt.'.allMatches(snapshot), hasLength(1));
        expect(snapshot, isNot(contains('independent/42')));
        await s.write('revise', planId, agent: author);
        await resubmit(s);
      }
      expect(
        history(s.item(planId)).where((e) => e.containsKey('report')),
        hasLength(20),
      );
      expect((await packet(s))['diff'], isEmpty);
    },
  );

  test('format 1 still accepts an ordinary pass in a mixed store', () async {
    final s = await legacyProject([
      reviewPlan(),
      plan(id: otherPlan, status: 'review'),
    ]);
    await s.write(
      'pass',
      otherPlan,
      agent: reviewer,
      args: ['--review', 'old/1'],
    );
    s.answer = 'accept $otherPlan';
    await s.write('accept', otherPlan);
    final child = await s.create(work(first), parent: otherPlan);
    expect(s.item(child).fields['format'], 1);
    expect(s.item(otherPlan).fields['format'], 1);
    expect((await packet(s))['round'], 1);
    await s.run(['check']);
  });
}
