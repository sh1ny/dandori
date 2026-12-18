import 'support/review_round.dart';

void main() {
  test(
    'replay rejects forged round-2 scope violations and format 1 reports',
    () async {
      final s = Session([
        change(
          reviewPlan(),
          text: {'What': 'Keep this line\nDelete this line'},
        ),
      ]);
      await verdict(s);
      await s.write('revise', planId, agent: author);
      await resubmit(s, {'What': 'Inserted line\nKeep this line'});
      await verdict(
        s,
        request: true,
        findings: [finding(at: citation(side: 'new', line: 3))],
      );

      final item = s.item(planId);
      for (final mutate in <void Function(List<Fields>)>[
        // Major finding on shifted unchanged line cannot justify request on replay.
        (h) => (h.last['report'] as Map)['findings'] = [
          finding(at: citation(side: 'new', line: 4)),
        ],
        // Non-deleted old line citation cannot pass replay.
        (h) => (h.last['report'] as Map)['findings'] = [
          finding(at: citation(side: 'old', line: 3)),
        ],
        // BOM in snapshot title fails replay.
        (h) => ((h.last['report'] as Map)['snapshot'] as List)[0]['text'] =
            '\uFEFFParcel tracking',
      ]) {
        final events = (jsonDecode(jsonEncode(history(item))) as List)
            .cast<Fields>();
        mutate(events);
        final forged = change(item, fields: {'history': events});
        expect(() => decodeMarkdown(document(forged)), throwsFormatException);
      }

      // Format 1 rejects an extra report field on pass.
      final legacy = plan(status: 'passed');
      final legacyEvents = (jsonDecode(jsonEncode(history(legacy))) as List)
          .cast<Fields>();
      legacyEvents.last['report'] = <String, Object?>{};
      final forgedLegacy = change(legacy, fields: {'history': legacyEvents});
      expect(
        () => decodeMarkdown(document(forgedLegacy)),
        throwsFormatException,
      );
    },
  );
}
