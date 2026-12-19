@Tags(['pending'])
library;

import 'dart:io';

import 'support/triage.dart';

void main() {
  group('reviewer bindings', () {
    test('shipped roles bind distinct pinned skills', () {
      final workflow = parseWorkflowYaml((
        name: 'default.yaml',
        bytes: bundledWorkflowBytes,
      ));
      final skills = rows(workflow, 'skills');
      final roles = rows(workflow, 'reviewers');
      expect(
        roles.map((r) => r['id']),
        containsAll([
          'correctness',
          'security',
          'adversarial',
          'simplicity',
          'performance',
        ]),
      );
      expect(roles.map((r) => r['skill']).toSet(), hasLength(roles.length));
      for (final r in roles) {
        expect(skills.map((s) => s['id']), contains(r['skill']));
      }
    });
  }, skip: Platform.environment['CI'] != 'true');
}
