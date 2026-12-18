import 'dart:convert';

import 'session.dart';

export 'dart:convert';

export 'session.dart';

const risk = '''Users: Parcel clerks
Threats: Trust clerks, not incoming scans
Scale: 50 parcels a day
Good enough: Never lose a receipt''';

Item reviewPlan({String status = 'review', String questions = 'None.'}) {
  final base = plan(status: status, questions: questions);
  return (
    fields: {...base.fields, 'format': 2},
    title: base.title,
    sections: {
      for (final entry in base.sections.entries) ...{
        entry.key: entry.value,
        if (entry.key == 'What') 'Risk': risk,
      },
    },
  );
}

Fields citation({String unit = 'What', int line = 3, String side = 'new'}) => {
  'side': side,
  'unit': unit,
  'line': line,
};

Fields finding({
  String severity = 'major',
  String kind = 'behavior',
  String effect = 'A duplicate scan overwrites the original receipt.',
  Fields? at,
}) => {
  'severity': severity,
  'class': kind,
  'likelihood': 'Clerks retry after every lost acknowledgement.',
  'trigger': 'Scan the same parcel twice.',
  'effect': effect,
  'at': at ?? citation(),
};

Fields decision(String id, String result) => {
  'id': id,
  'result': result,
  'reason': 'Rechecked the duplicate scan for $id: $result.',
};

// Derive the expected envelope independently of the packet under test.
Fields report(
  Session s, {
  String id = planId,
  List<Fields> findings = const [],
  List<Fields> decisions = const [],
}) {
  final events = history(s.item(id));
  return {
    'id': id,
    'revision': s.revision(id),
    'submit': events.lastIndexWhere((e) => e['action'] == 'submit') + 1,
    'round':
        1 +
        events
            .where((e) => const {'request', 'pass'}.contains(e['action']))
            .length,
    'findings': findings,
    'decisions': decisions,
  };
}

Future<Result> verdict(
  Session s, {
  bool request = false,
  List<Fields> findings = const [],
  List<Fields> decisions = const [],
  String? input,
  String agent = reviewer,
  String? revision,
  int code = 0,
  bool preview = false,
}) => s.write(
  request ? 'request' : 'pass',
  planId,
  agent: agent,
  rev: revision,
  text:
      input ?? jsonEncode(report(s, findings: findings, decisions: decisions)),
  reason: request ? 'Check duplicate scans.' : null,
  args: request ? const [] : const ['--review', 'independent/42'],
  code: code,
  preview: preview,
);

Future<void> resubmit(Session s, [Map<String, String> edits = const {}]) async {
  for (final entry in edits.entries) {
    await s.write(
      'replace',
      planId,
      agent: author,
      args: ['--section', entry.key],
      text: entry.value,
    );
  }
  await s.write('submit', planId, agent: author);
}

Future<Fields> packet(Session s) async => data(await s.run(['review', planId]));

List<Fields> rows(Fields packet, String key) =>
    (packet[key] as List).cast<Fields>();
