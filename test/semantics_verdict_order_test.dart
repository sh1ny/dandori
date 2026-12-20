import 'support/planning.dart';

void main() {
  test(
    'live verdict reports duplicate and actor errors before citation errors',
    () async {
      final c = await Scene.open();
      await c.submit();
      final badCitation = issue(line: 99);

      final blankPerson = c.envelope(findings: [badCitation]);
      rows(blankPerson, 'reports').single['person'] = ' ';
      refused(
        await c.verdict(input: blankPerson, code: 1),
        'code_review.invalid_actor',
      );

      final blankAgent = c.envelope(findings: [badCitation]);
      rows(blankAgent, 'reports').single['agent'] = ' ';
      refused(
        await c.verdict(input: blankAgent, code: 1),
        'code_review.invalid_actor',
      );

      final excluded = c.envelope(findings: [badCitation]);
      rows(excluded, 'reports').single['agent'] = 'maker';
      refused(
        await c.verdict(input: excluded, code: 1),
        'code_review.excluded_actor',
      );

      final dup = c.envelope(findings: []);
      final second = Map<String, Object?>.from(rows(dup, 'reports').single)
        ..['findings'] = [badCitation];
      (dup['reports'] as List).add(second);
      refused(
        await c.verdict(input: dup, code: 1),
        'code_review.duplicate_reviewer',
      );
    },
  );
}
