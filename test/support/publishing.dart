import 'dart:convert';

import 'session.dart';

export 'dart:convert';

export 'session.dart';

WorkflowSource source(String text, [String name = 'fiction.yaml']) =>
    (name: name, bytes: utf8.encode(text));

const chapterBody =
    '# Crossing\n\n## Story\n\nLeave town.\n\n## Notes\n\nNone.\n';
const chapter = '''schema: 1
type: workflow
id: publishing
kinds:
  - id: chapter
    prefix: c
    root: true
    children: []
    createFormat: 1
    formats:
      - id: chapter-v1
        format: 1
        initial: writing
        fields:
          - {id: audience, type: string, required: true}
          - {id: pages, type: integer, required: true}
          - {id: proof, type: boolean, required: true}
        sections:
          - {id: story, name: Story, shape: prose}
          - {id: notes, name: Notes, shape: prose}
steps:
  - {id: writing, formatRef: chapter-v1, status: draft}
  - {id: checking, formatRef: chapter-v1, status: checking}
  - {id: printed, formatRef: chapter-v1, status: published, terminal: true}
transitions:
  - id: submit-chapter
    command: submit
    actor: author
    edges:
      - {id: send, from: writing, to: checking}
  - id: return-chapter
    command: return
    actor: reviewer
    edges:
      - {id: retry, from: checking, to: writing, loop: revisions}
  - id: print-chapter
    command: publish
    actor: owner
    edges:
      - {id: print, from: checking, to: printed}
loops:
  - {id: revisions, limit: 3}
''';

const metadata = ['audience="teens"', 'pages=17', 'proof=false'];
List<String> createChapter([List<String> fields = metadata]) => [
  'create',
  '--kind',
  'chapter',
  '--summary',
  'A crossing',
  '--person',
  owner,
  '--agent',
  author,
  '--text-file',
  '-',
  for (final field in fields) ...['--field', field],
];

WorkflowSource layer(String operations, [String name = 'team.yaml']) =>
    source('schema: 1\ntype: patch\noperations:\n$operations\n', name);

Future<ConfiguredWorkflow> compileBook({
  String yaml = chapter,
  List<WorkflowSource> patches = const [],
  List<WorkflowHandler> handlers = const [],
  Map<String, String> plugins = const {},
  PluginHost? host,
  Future<List<WorkflowSource>> Function()? rereadSources,
}) => loadWorkflow(
  project: source(yaml),
  patches: patches,
  handlers: handlers,
  plugins: plugins,
  host: host,
  rereadSources: rereadSources,
);

class Book {
  Book(this.runner, {Session? session, Store? store})
    : s = session ?? Session(),
      override = store;
  final ConfiguredWorkflow runner;
  final Session s;
  final Store? override;
  String get id => idOf(s.store.rows.first.item);
  Item get item => s.item(id);

  Future<Result> run(
    List<String> args, {
    String text = chapterBody,
    int code = 0,
  }) async {
    final before = s.store.writes;
    final result = await runner.run(
      [...args, '--json'],
      store: override ?? s.store,
      now: () => s.now,
      terminal: s,
      readText: (path) async {
        expect(path, '-');
        return utf8.encode(text);
      },
    );
    expect(result.code, code, reason: '$args: ${result.out} ${result.err}');
    expect(jsonDecode(result.out)['ok'], code == 0);
    if (code != 0 || args.contains('--dry-run')) expect(s.store.writes, before);
    return result;
  }

  Future<Result> move(
    String command, {
    int code = 0,
    bool preview = false,
    String? agent,
    List<String> extra = const [],
  }) => run([
    command,
    id,
    '--person',
    owner,
    '--revision',
    s.revision(id),
    if (agent != null) ...['--agent', agent],
    if (preview) '--dry-run',
    ...extra,
  ], code: code);
}

Matcher get invalidDefinition => isA<FormatException>().having(
  (e) => e.toString(),
  'location',
  contains('.yaml'),
);
