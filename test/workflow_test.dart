import 'package:dandori/dandori.dart';
import 'package:dandori/src/codec.dart' show MarkdownCodec;
import 'package:test/test.dart';

import 'support/records.dart';

void main() {
  test('a draft follows the default plan sections and submits for review', () {
    const Workflow workflow = defaultWorkflow;
    const DocumentCodec codec = MarkdownCodec(workflow: workflow);
    final draft = codec.decode(document(plan(status: 'draft'))).item;
    final kind = workflow.kinds[draft.fields['kind']]!;

    expect(kind.sectionNames, orderedEquals(draft.sections.keys));
    final submit = kind.transitions['submit']!;
    expect(submit.from, contains(draft.fields['status']));
    expect(submit.to, 'review');
  });
}
