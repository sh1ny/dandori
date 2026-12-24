import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';

import 'support/planning.dart';

const _threshold = 'kinds[id=change].formats[id=change-v1].acceptanceMinimum';

void main() {
  for (final value in ['absent', '" "']) {
    test('a patched threshold $value names the patch and its line', () async {
      await expectLater(
        loadWorkflow(
          patches: [layer('  - {op: set, path: "$_threshold", value: $value}')],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('team.yaml:4: [proposal.invalid_minimum]'),
              isNot(contains('default.yaml')),
            ),
          ),
        ),
      );
    });
  }

  test('the CLI, setup, skills and store never read proposal state', () {
    // The locked seam_proposal_boundary scan covers the other engine files.
    final private = RegExp(
      r'proposalPolicy|proposalAcceptance|proposalAccepted|ownerAccepted|codeAccepted|pinnedPolicy|acceptanceMinimum|needsCodeAcceptance|acceptancePolicy|proposal\.',
      caseSensitive: false,
    );
    final reads = <String>[];
    for (final name in [
      'cli',
      'setup',
      'skills',
      'store',
      'store_index',
      'store_layout',
    ]) {
      final path = 'lib/src/$name.dart';
      final unit = parseString(
        content: File(path).readAsStringSync(),
        path: path,
      ).unit;
      for (var t = unit.beginToken; !t.isEof; t = t.next!) {
        if (private.hasMatch(t.lexeme)) reads.add('$path: ${t.lexeme}');
      }
    }
    expect(reads, isEmpty);
  });
}
