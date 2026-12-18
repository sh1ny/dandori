import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dandori/dandori.dart';

const planId = 'p-12345678901234567890123456789012';
const otherPlan = 'p-12345678aaaaaaaaaaaaaaaaaaaaaaaa';
const epicId = 'e-22222222222222222222222222222222';
const storyId = 's-33333333333333333333333333333333';
const first = 't-44444444444444444444444444444444';
const second = 't-55555555555555555555555555555555';
const third = 't-66666666666666666666666666666666';
const owner = 'alex';
const author = 'writer';
const reviewer = 'reader';
const date = '2025-03-04T05:06:07Z';
const designText = '''### [api] API

Send the request.

### [db] Storage

Keep the receipt.

### [retry] Retry

Retry only on conflict.

### [private] Extra

Unrelated detail.''';

String digest(String value) => sha256.convert(utf8.encode(value)).toString();
String body(Item item) => '# ${item.title}\n\n${sections(item).values.join()}';
Map<String, String> sections(Item item) {
  final last = item.sections.keys.last;
  return {
    for (final e in item.sections.entries)
      e.key: '## ${e.key}\n\n${e.value}\n${e.key == last ? '' : '\n'}',
  };
}

Fields locks(Item item) => {
  for (final e in sections(item).entries)
    if (e.key != 'Notes') e.key: digest(e.value),
  'title': digest(item.title),
  'summary': digest(item.fields['summary'] as String),
  'identity': digest(
    ['format', 'id', 'kind', 'owner'].map((k) => item.fields[k]).join('\n'),
  ),
};

/// The fixture supplies structural headings explicitly. Never parse candidate
/// Markdown here: an example inside a fence must not enter this digest.
String document(Item item, {String blocks = designText}) {
  final front = StringBuffer('---\n');
  for (final entry in item.fields.entries) {
    if (entry.key == 'history') {
      front.writeln('history:');
      for (final event in entry.value as List) {
        front.writeln('  - ${jsonEncode(event)}');
      }
    } else {
      front.writeln('${entry.key}: ${jsonEncode(entry.value)}');
    }
  }
  final headings = StringBuffer('# ${item.title}\n');
  for (final key in item.sections.keys) {
    headings.writeln('## $key');
    if (key == 'Design') {
      for (final line
          in blocks.split('\n').where((l) => l.startsWith('### '))) {
        headings.writeln(line);
      }
    }
  }
  final seal = {
    'metadata': digest('$front---\n'),
    'structure': digest(headings.toString()),
    for (final e in sections(item).entries) e.key: digest(e.value),
  };
  return '${front}seal: ${jsonEncode(seal)}\n---\n${body(item)}';
}

Fields event(
  String action,
  String to, {
  String person = owner,
  String? agent,
  Fields extra = const {},
}) => {
  'action': action,
  'to': to,
  'person': person,
  'agent': agent,
  'channel': 'cli',
  'at': date,
  ...extra,
};

List<Fields> history(Item item) =>
    (item.fields['history'] as List).cast<Fields>();
String idOf(Item item) => item.fields['id'] as String;
Item change(
  Item item, {
  Fields fields = const {},
  Map<String, String> text = const {},
}) => (
  fields: {...item.fields, ...fields},
  title: item.title,
  sections: {...item.sections, ...text},
);

Item plan({
  String id = planId,
  String status = 'accepted',
  String questions = 'None.',
  String title = 'Parcel tracking',
}) {
  final events = [event('create', 'draft', agent: author)];
  final Item item = (
    fields: {
      'format': 1,
      'id': id,
      'kind': 'plan',
      'status': status,
      'summary': 'Track shipments',
      'owner': owner,
      'parent': null,
      'depends': <String>[],
      'design': <String>[],
      'history': events,
    },
    title: title,
    sections: {
      'Why': 'Find delayed parcels.',
      'What': 'Read delivery events.',
      'Plan': 'Start locally.',
      'Design': designText,
      'Acceptance': '- A parcel has a receipt.',
      'Open questions': questions,
      'Notes': 'None.',
    },
  );
  if (status == 'draft') return item;
  events.add(event('submit', 'review', agent: author));
  if (status == 'review') return item;
  final map = locks(item);
  item.fields['locks'] = map;
  events.add(
    event(
      'pass',
      'passed',
      agent: reviewer,
      extra: {'review': 'review/42', 'locks': map},
    ),
  );
  if (status == 'passed') return item;
  events.add(
    event('accept', 'accepted', extra: {'assurance': 'attested', 'pass': 3}),
  );
  if (status == 'done')
    events.add(event('finish', 'done', extra: {'reason': 'Verified'}));
  return item;
}

Item work(
  String id, {
  String parent = planId,
  String? assignee,
  String? title,
  String status = 'open',
  List<String> depends = const [],
  List<String> refs = const [],
}) {
  final (kind, heading) = switch (id[0]) {
    'e' => ('epic', 'Outcome'),
    's' => ('story', 'Scenario'),
    't' => ('task', 'Work'),
    _ => throw ArgumentError(id),
  };
  final events = [event('create', 'open', agent: author)];
  if (kind == 'task' && ['active', 'done'].contains(status)) {
    events.add(event('start', 'active', person: assignee ?? owner));
  }
  if (['blocked', 'done', 'dropped'].contains(status)) {
    events.add(
      event(
        {'blocked': 'block', 'done': 'finish', 'dropped': 'drop'}[status]!,
        status,
        person: status == 'dropped' ? owner : assignee ?? owner,
        extra: {'reason': 'Fixture evidence'},
      ),
    );
  }
  return (
    fields: {
      'format': 1,
      'id': id,
      'kind': kind,
      'status': status,
      'summary': 'Receipt for $kind',
      if (assignee != null) 'assignee': assignee,
      'parent': parent,
      'depends': depends,
      'design': refs,
      'history': events,
    },
    title: title ?? 'Delivery $kind',
    sections: {
      heading: 'Check the scan.',
      'Acceptance': '- The scan is visible.',
      'Notes': 'None.',
    },
  );
}
