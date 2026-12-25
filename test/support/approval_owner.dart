import 'editorial.dart' show EditorialHost, grants;
import 'seam_press.dart';

export 'seam_press.dart';

const team = [
  (owner, null),
  (owner, author),
  ('casey', null),
  ('casey', author),
  ('sam', null),
  ('sam', author),
];

// Articles need a sealed pass and then an approval without a purpose.
String approvedYaml(
  String actor, {
  bool own = false,
  bool owned = true,
  bool wire = true,
}) =>
    '${newsroom.replaceFirst('desk: CITY', 'desk: CITY\nproviders: [{id: editorial}]').replaceFirst('initial: assembling', 'initial: assembling\n        hasOwner: $owned').replaceFirst('[editor, publisher]', '[editor, {id: anyone, identity: any}]').replaceFirst('        allowsAssignee: true\n', '        allowsAssignee: true\n        hasOwner: $own\n        lockedSections: [desk]\n').replaceFirst('  - {id: editing,', '  - {id: checked, formatRef: article-v1, status: checked}\n  - {id: editing,').replaceFirst('  - id: take\n', '''  - id: certify
    command: certify
    actor: anyone
    requiredFields: [seal]
    lockEffect: computeAndSet
    edges: [{id: seal, from: queued, to: checked}]
  - id: take
''').replaceFirst('''actor: assignee
    guards: [{id: matching, name: reviewVerdict}]
    edges: [{id: begin, from: queued''', '''actor: $actor
    approvals: [{id: tty, provider: terminal}${wire ? ', {id: wire, provider: editorial.answer}' : ''}]
    edges: [{id: begin, from: checked''')}evidenceFields:\n  - {id: seal, kind: locksMap}\n';

/// An article casey created and certified, and the provider that approves it.
Future<(Project, String, EditorialHost, void Function(Fields))> certified(
  String actor, {
  bool own = false,
  bool owned = true,
  bool wire = true,
  String assignee = 'casey',
  String by = 'casey',
  String? agent,
  bool notes = false,
}) async {
  final host = EditorialHost();
  var reply = <String, Object?>{};
  host.response = (request) => request['method'] == 'describe'
      ? {
          'id': 'editorial',
          'checks': <Object>[],
          'actions': <Object>[],
          'approvals': [
            {'name': 'answer'},
          ],
        }
      : reply;
  final s = Project(
    await loadWorkflow(
      project: source(
        notes
            ? notedYaml(approvedYaml(actor, own: own, owned: owned, wire: wire))
            : approvedYaml(actor, own: own, owned: owned, wire: wire),
      ),
      modules: [press()],
      plugins: grants,
      host: host,
    ),
  );
  host.locked = () => s.store.held;
  final id = await makeItem(
    s,
    'article',
    parent: await create(s, 'CITY'),
    person: by,
    agent: agent,
    assignee: assignee,
  );
  await s.write('certify', id, person: 'rae', agent: 'checker');
  return (s, id, host, (Fields next) => reply = next);
}

/// Lets an article hold notes, which anyone may close.
String notedYaml(String yaml) => yaml
    .replaceFirst('    children: []', '    children: [note]')
    .replaceFirst(
      'initial: queued',
      'initial: queued\n        canHaveChildrenIn: [checked]',
    )
    .replaceFirst('steps:\n  - {id: assembling', '''  - id: note
    prefix: n
    root: false
    directory: notes
    children: []
    createFormat: 1
    formats:
      - id: note-v1
        format: 1
        initial: jotted
        sections:
          - {id: desk, name: Desk, shape: deskCode}
steps:
  - {id: jotted, formatRef: note-v1, status: jotted}
  - {id: kept, formatRef: note-v1, status: kept, role: done, terminal: true}
  - {id: assembling''')
    .replaceFirst('transitions:\n', '''transitions:
  - id: keep
    command: keep
    actor: anyone
    edges: [{id: store, from: jotted, to: kept}]
''');

Future<String> makeItem(
  Project s,
  String kind, {
  String? parent,
  String person = 'casey',
  String? agent,
  String? assignee,
}) async {
  final made = await s.run([
    ...['create', '--kind', kind, '--summary', 'Copy', '--text-file', '-'],
    ...['--person', person],
    if (agent != null) ...['--agent', agent],
    if (parent != null) ...['--parent', parent],
    if (assignee != null) ...['--assignee', assignee],
  ], text: '# Copy\n\n## Desk\n\nCITY\n');
  return data(made)['id'] as String;
}

/// Arguments of a hinted command, with real values for its placeholders.
List<String> filled(Object? hint) {
  final words = hint is String
      ? RegExp(r'"(?:\\.|[^"\\])*"|\S+')
            .allMatches(hint)
            .map((m) => m[0]!)
            .map((w) => w.startsWith('"') ? jsonDecode(w) as String : w)
            .skip(1)
      : (hint as List).cast<String>();
  return [
    for (final word in words)
      switch (word) {
        '<reference>' => 'item/9',
        '<agent>' => author,
        '<copyist>' || '<anyone>' => owner,
        _ => word,
      },
  ];
}

/// What prime tells [viewer] to do next with [id].
Future<Fields> primeRoute(Project s, String id, String? viewer) async {
  final info = data(
    await s.run([
      'prime',
      if (viewer != null) ...['--person', viewer],
    ]),
  );
  return [
        for (final group in ['agent', 'personOnly', 'waiting'])
          ...rows(info, group),
      ].singleWhere((r) => r['id'] == id)['next']
      as Fields;
}

Fields approvedReply(Object? subject) => {
  'subject': subject,
  'channel': 'wire',
  'reference': 'item/9',
  'approved': true,
  'owner': owner,
  'decisionId': 'decision-9',
};

Project copyOf(Project s) => Project(s.runner)..store.rows.addAll(s.store.rows);

/// The item with another owner in the receipt of its last event.
Item withReceipt(Item item, Object? approver, {bool terminal = false}) {
  final events = (jsonDecode(jsonEncode(history(item))) as List).cast<Fields>();
  final receipt = events.last['approval'] as Fields;
  (receipt['subject'] as Fields)['owner'] = approver;
  if (terminal) {
    receipt
      ..['provider'] = 'terminal'
      ..remove('reference')
      ..remove('decisionId');
    events.last['channel'] = 'tty';
  }
  return change(item, fields: {'history': events});
}
