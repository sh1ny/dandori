@Tags(['pending'])
library;

import 'support/code_review.dart';

void main() {
  test(
    'last completed review is the baseline even after abandoned changes',
    () async {
      final c = await Scene.open();
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      c.git.add(other, {file: 'abandoned();\n'}, [candidate]);
      c.git.current = other;
      await c.submit();
      await c.withdraw();
      c.git.add(fix, {file: 'caller();\nfixed();\n'}, [other]);
      c.git.current = fix;
      await c.submit();
      await c.restart();
      final p = await c.packet('correctness');
      expect(p['round'], 2);
      final diff = jsonEncode(p['diff']);
      expect(diff, contains('newCall();'));
      expect(diff, contains('fixed();'));
      for (final hidden in ['caller();', 'old();', 'abandoned();']) {
        expect(diff, isNot(contains(hidden)));
      }
      expect(jsonEncode(p['findings']), contains('1.correctness.1'));
      expect(p, isNot(contains('history')));
      expect(p, isNot(contains('notes')));
    },
  );
  test(
    'empty resubmission preserves the pending objection in its packet',
    () async {
      final c = await Scene.open();
      await c.submit();
      await c.verdict(request: true, findings: [issue()]);
      await c.submit();
      await c.restart();
      final packet = await c.packet('correctness');
      expect(packet['diff'], isEmpty);
      expect(jsonEncode(packet['findings']), contains('1.correctness.1'));
    },
  );
}
