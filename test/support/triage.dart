import 'publishing.dart';
import 'review_round.dart';
export 'publishing.dart';
export 'review_round.dart';

const triggers = [
  'components',
  'state',
  'concurrency',
  'boundary',
  'volume',
  'harm',
];
const light = ['context', 'decisions'];
const full = [...light, 'interactions', 'state', 'limits', 'verification'];
String checklist([String hit = '', String answer = 'yes']) => [
  for (final id in triggers)
    '$id: ${hit == id ? answer : 'no'} | src/scan.dart:14 | Checked $id against the parcel handler.',
].join('\n');
String design([String hit = '', String answer = 'yes', bool? detailed]) => [
  '### [triage] Scope\n\n${checklist(hit, answer)}',
  for (final key in (detailed ?? hit.isNotEmpty) ? full : light)
    '### [$key] Parcel $key\n\nEvidence about $key.',
].join('\n\n');
Item proposal([String hit = '', String answer = 'yes', bool? detailed]) =>
    change(
      reviewPlan(status: 'draft'),
      fields: {'format': 3},
      text: {'Design': design(hit, answer, detailed)},
    );
Item taskBody({String hit = '', String answer = 'yes', bool? detailed}) {
  final t = work(first);
  return (
    fields: {...t.fields, 'format': 2},
    title: t.title,
    sections: {
      'Triage': checklist(hit, answer),
      'Design detail': [
        for (final key in (detailed ?? hit.isNotEmpty) ? full : light)
          '$key: Local $key evidence.',
      ].join('\n'),
      ...t.sections,
    },
  );
}

WorkflowSource formats(List<String> kinds) => layer(
  [
    for (final kind in kinds)
      '  - {op: set, path: "kinds[id=$kind].createFormat", value: ${kind == 'plan' ? 3 : 2}}',
  ].join('\n'),
  'formats.yaml',
);

class Project extends Session {
  Project(this.runner, [super.initial]);
  ConfiguredWorkflow runner;
  @override
  Future<Result> run(
    List<String> args, {
    String? text,
    bool json = true,
    int code = 0,
  }) async {
    final result = await runner.run(
      [...args, if (json) '--json'],
      store: store,
      now: () => now,
      terminal: this,
      readText: (path) async {
        expect(path, '-');
        return utf8.encode(text!);
      },
    );
    expect(result.code, code, reason: '$args: ${result.err} ${result.out}');
    if (json) expect(jsonDecode(result.out)['ok'], code == 0);
    return result;
  }

  Future<String> task(
    String parent, {
    String hit = '',
    String answer = 'yes',
    String complexity = 'simple',
    int code = 0,
    String? text,
    List<String> extra = const [],
  }) => create(
    taskBody(hit: hit, answer: answer),
    parent: parent,
    code: code,
    text: text,
    args: ['--field', 'complexity=${jsonEncode(complexity)}', ...extra],
  );
  Future<void> invalidHistory(
    String id,
    void Function(List<Fields>) corrupt,
  ) async {
    final copy = (jsonDecode(jsonEncode(history(item(id)))) as List)
        .cast<Fields>();
    corrupt(copy);
    final bad = Project(runner, [
      for (final r in store.rows)
        if (idOf(r.item) == id)
          change(r.item, fields: {'history': copy})
        else
          r.item,
    ]);
    await bad.run(['check'], code: 1);
    expect(bad.store.writes, 0);
  }
}
