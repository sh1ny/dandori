import 'dart:io';

import 'support/planning.dart';
import 'support/seam_output.dart';

import 'support/seam_internal.dart';

void main() {
  test(
    'bound independent review contributes one rule even without live records',
    () async {
      final book = await loadWorkflow() as ConfiguredWorkflowRunner;
      for (final store in [null, Memory([])]) {
        final result = await runPrime(
          codec: book.codec,
          registry: book.registry,
          store: store,
          person: null,
          personSource: 'ask',
          json: true,
          session: false,
        );
        final rules = (data(result)['rules'] as List).cast<String>();
        expect(
          rules.where((id) => id == 'seek_independent_review'),
          hasLength(1),
        );
        expect(
          rules,
          containsAllInOrder([
            'follow_skill_and_checks',
            'seek_independent_review',
          ]),
        );
      }
    },
  );
  test('6915c8f item, parent, read and session projections retain their wire order', () async {
    final expected = jsonDecode(
      await File('test/support/seam_6915c8f.json').readAsString(),
    ) as Fields;
    final actual = await beforeOutput();
    for (final values in [expected, actual]) {
      for (final view in ['show', 'next']) {
        for (final entry in rows(values[view] as Fields, 'triage')) {
          entry.remove('reason');
        }
      }
    }
    expect(actual, expected);
  });
  test(
    'an unbound v1 profile never asks a reader to review, even without a store',
    () async {
      final book = await compileBook() as ConfiguredWorkflowRunner;
      for (final store in [null, Memory([])]) {
        Future<Result> read(bool session) => runPrime(
          codec: book.codec,
          registry: book.registry,
          store: store,
          person: null,
          personSource: 'ask',
          json: !session,
          session: session,
        );
        final rules = data(await read(false))['rules'] as List;
        expect(rules, contains('cli_only_writes'));
        expect(rules, isNot(contains('seek_independent_review')));
        final output = (await read(true)).out;
        expect(output, isNot(contains('seek_independent_review')));
        expect(utf8.encode(output).length, lessThanOrEqualTo(8192));
      }
    },
  );
}
