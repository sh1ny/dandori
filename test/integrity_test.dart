import 'support/session.dart';

void main() {
  final raw = document(plan(status: 'draft'));
  test(
    'recover every edited draft body in document order, not a forged header',
    () {
      final edited = raw
          .replaceFirst('Find delayed', 'Search for')
          .replaceFirst('Unrelated detail.', 'Last design block.')
          .replaceFirst('## Notes\n\nNone.', '## Notes\n\nAt EOF.');
      expect(() => decodeMarkdown(edited), throwsFormatException);
      final stored = decodeMarkdown(edited, allowDraftEdits: true);
      expect(stored.changed, ['Why', 'Design', 'Notes']);
      expect(stored.revision, digest(edited));
      expect(stored.item.sections['Notes'], 'At EOF.');
    },
  );
  for (final entry in {
    'title': raw.replaceFirst('Parcel tracking', 'Changed'),
    'summary': raw.replaceFirst('Track shipments', 'New summary'),
    'structure': raw.replaceFirst('[api]', '[new]'),
    'missing digest': raw.replaceFirst('"Notes":', '"Other":'),
    'changed status': raw.replaceFirst('status: "draft"', 'status: "accepted"'),
    'submitted body': document(plan(status: 'review'))
        .replaceFirst('Find delayed', 'Changed'),
    'accepted Notes': document(plan())
        .replaceFirst('## Notes\n\nNone.', '## Notes\n\nImported.'),
  }.entries) {
    test(
      'import refuses ${entry.key}',
      () => expect(
        () => decodeMarkdown(entry.value, allowDraftEdits: true),
        throwsFormatException,
      ),
    );
  }

  test('acceptance and Notes edits keep the original pass locks', () {
    final item = plan();
    history(item).add(event('edit', 'accepted', extra: {'section': 'Notes'}));
    final stored = decodeMarkdown(
      document(change(item, text: {'Notes': 'Follow up.'})),
    );
    expect(stored.item.fields['locks'], locks(item));
    expect(stored.item.sections['Notes'], 'Follow up.');
  });

  for (final fault in [
    'wrong pass',
    'agent acceptance',
    'wrong owner',
    'self review',
    'unknown event',
    'invalid date',
    'missing review',
    'pass locks',
    'missing locks',
    'blocking',
    'changed design',
    'changed title',
    'changed summary',
    'post-pass edit',
    'illegal jump',
  ]) {
    test('reject $fault despite a fresh file seal', () {
      var item = plan(
        questions: fault == 'blocking' ? '- [blocking] Decide?' : 'None.',
      );
      final events = history(item);
      switch (fault) {
        case 'wrong pass':
          events.last['pass'] = 1;
        case 'agent acceptance':
          events.last['agent'] = 'bot';
        case 'wrong owner':
          events.last['person'] = 'other';
        case 'self review':
          events[2]['agent'] = author;
        case 'unknown event':
          events[1]['action'] = 'skip';
        case 'invalid date':
          events.last['at'] = '2025-02-31T12:00:00Z';
        case 'missing review':
          events[2].remove('review');
        case 'pass locks':
          events[2]['locks'] = {...locks(item), 'Design': '0' * 64};
        case 'missing locks':
          item.fields.remove('locks');
        case 'changed design':
          item.sections['Design'] = '$designText\nChanged.';
        case 'changed title':
          item = (
            fields: item.fields,
            title: 'Different',
            sections: item.sections,
          );
        case 'changed summary':
          item.fields['summary'] = 'Different';
        case 'post-pass edit':
          events.insert(
            3,
            event('edit', 'passed', extra: {'section': 'Notes'}),
          );
        case 'illegal jump':
          events.removeAt(1);
      }
      expect(() => decodeMarkdown(document(item)), throwsFormatException);
    });
  }

  test(
    'history rejects an earlier unauthorized edit even on a closed task',
    () {
      final task = work(first, status: 'done');
      history(task)
          .insert(2, event('edit', 'active', extra: {'section': 'Work'}));
      expect(() => decodeMarkdown(document(task)), throwsFormatException);
    },
  );
}
