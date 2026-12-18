import 'package:dandori/src/engine.dart';
import 'package:dandori/src/workflow.dart' show withReadCommands;

import 'support/review_round.dart';

void main() {
  test(
    'round one addresses reviewed text and excludes Notes in both views',
    () async {
      final s = Session([
        change(reviewPlan(), text: {'Notes': 'Do not forward'}),
      ]);
      final p = await packet(s);
      final plain = (await s.run(['review', planId], json: false)).out;
      for (final entry in report(s).entries.take(4)) {
        expect(p[entry.key], entry.value);
        expect(plain, contains(entry.value.toString()));
      }
      final lines = rows(p, 'lines');
      for (final entry in {
        'title': 'Parcel tracking',
        'summary': 'Track shipments',
        'Why': 'Find delayed parcels.',
        'What': 'Read delivery events.',
        'Risk': 'Users: Parcel clerks',
        'Plan': 'Start locally.',
        'Design#db': 'Keep the receipt.',
        'Acceptance': '- A parcel has a receipt.',
        'Open questions': 'None.',
      }.entries) {
        final line = lines.singleWhere(
          (l) => l['unit'] == entry.key && l['text'] == entry.value,
        );
        expect(
          line['line'],
          const {'title', 'summary'}.contains(entry.key) ? 1 : 3,
        );
        expect(plain, contains(entry.value));
        expect(plain, contains(entry.key));
      }
      for (final view in [plain, jsonEncode(p)]) {
        expect(view, isNot(contains('Do not forward')));
      }
      expect(s.store.writes, 0);
    },
  );

  test(
    'default review refuses a legacy plan or a draft as data errors',
    () async {
      for (final item in [
        plan(status: 'review'),
        reviewPlan(status: 'draft'),
      ]) {
        final s = Session([item]);
        await s.run(['review', planId], code: 1);
        expect(s.store.writes, 0);
      }
    },
  );

  test('renaming or removing the read step leaves no built-in alias', () async {
    final s = Session([reviewPlan()]);
    Future<Result> run(Map<String, String> bindings, String command) {
      final workflow = withReadCommands(defaultWorkflow, bindings);
      return DandoriEngine(codec: MarkdownCodec(workflow: workflow)).run(
        [command, planId, '--json'],
        store: s.store,
        now: () => s.now,
        terminal: s,
        readText: (_) => fail('A read step must not request input'),
      );
    }

    const renamed = {'inspect': 'reviewPacket'};
    final result = await run(renamed, 'inspect');
    expect(result.code, 0, reason: result.out);
    expect(data(result), await packet(s));
    expect((await run(renamed, 'review')).code, 2);
    expect((await run({}, 'review')).code, 2);
    expect(s.store.writes, 0);
  });
}
