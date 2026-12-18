import 'support/session.dart';

void main() {
  for (final item in [
    plan(status: 'draft'),
    work(epicId),
    work(storyId, parent: epicId),
    work(first, parent: storyId, assignee: 'sam'),
  ]) {
    test(
      '${item.fields['kind']} has ordered front matter, lines of history and stable revision',
      () {
        final raw = document(item);
        for (final input in [raw, raw.replaceAll('\n', '\r\n')]) {
          final parsed = decodeMarkdown(input);
          expect(parsed.revision, digest(raw));
          expect(parsed.changed, isEmpty);
          expect(parsed.item.fields, item.fields);
          expect(parsed.item.sections, item.sections);
          expect(parsed.item.title, item.title);
          final rendered = encodeMarkdown(parsed.item);
          expect(rendered, endsWith('\n'));
          expect(rendered, isNot(contains('\r')));
          expect(rendered, contains('history:\n  - {'));
          expect(rendered, endsWith(body(item)));
          expect(decodeMarkdown(rendered).item.fields, item.fields);
        }
      },
    );
  }

  test('fences, indented examples and deeper headings are content', () {
    const example =
        '~~~~text\n## Why\n~~~\n### [api] Example\n~~~~~\n\n```\n# Title\n```\n    ## Plan\n#### Example';
    final fixture = change(plan(status: 'draft'), text: {'What': example});
    expect(decodeMarkdown(document(fixture)).item.sections['What'], example);
  });

  final draft = plan(status: 'draft');
  final original = document(draft);
  for (final entry in <String, String>{
    'BOM': '\ufeff$original',
    'bare CR': original.replaceFirst('\n', '\r'),
    'NUL': original.replaceFirst('Track', '\x00Track'),
    'no final newline': original.trimRight(),
    'duplicate field': original.replaceFirst(
      'format: 1',
      'format: 1\nformat: 1',
    ),
    'duplicate event key': original.replaceFirst(
      '{"action"',
      '{"to":"draft","action"',
    ),
    'wrong order': original
        .replaceFirst('format: 1\n', '')
        .replaceFirst('kind:', 'format: 1\nkind:'),
    'missing heading': original.replaceFirst('## What\n', ''),
    'unexpected heading': original.replaceFirst(
      '## Why',
      '## Extra\n\nText\n\n## Why',
    ),
    'duplicate heading': original.replaceFirst('## Plan', '## Why'),
  }.entries) {
    test(
      'reject ${entry.key}',
      () => expect(() => decodeMarkdown(entry.value), throwsFormatException),
    );
  }

  for (final entry in <String, Fields>{
    'unknown key': {'slug': 'copy'},
    'wrong version': {'format': 2},
    'float version': {'format': 1.0},
    'mismatched id': {'id': epicId},
    'missing digits': {'id': 'p-12345678'},
    'bad summary': {'summary': 'x\ny'},
    'blank owner': {'owner': ' '},
    'too long': {'summary': 'é' * 241},
    'plan assignee': {'assignee': 'sam'},
    'parent': {'parent': first},
    'wrong type': {'depends': '[]'},
    'plan design ref': {
      'design': ['$planId#api'],
    },
    'status drift': {'status': 'review'},
    'empty history': {'history': []},
  }.entries) {
    test('reject sealed record with ${entry.key}', () {
      final raw = document(change(draft, fields: entry.value));
      expect(() => decodeMarkdown(raw), throwsFormatException);
    });
  }

  for (final entry in <String, String>{
    'Why': '  ',
    'Plan': '```dart\nnot closed',
    'What': '### Unexpected\n\ntext',
    'Acceptance': '- yes\nno',
    'Open questions': '- [maybe] Now?',
    'Design': designText.replaceFirst('[db]', '[api]'),
  }.entries) {
    test('reject invalid ${entry.key} even with a matching seal', () {
      final item = change(draft, text: {entry.key: entry.value});
      expect(
        () => decodeMarkdown(document(item, blocks: item.sections['Design']!)),
        throwsFormatException,
      );
    });
  }

  test('count summary scalar values rather than UTF-16 code units', () {
    final text = String.fromCharCode(0x10437) * 240;
    expect(
      decodeMarkdown(document(change(draft, fields: {'summary': text})))
          .item
          .fields['summary'],
      text,
    );
  });
}
