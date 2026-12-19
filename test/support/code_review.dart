import 'triage.dart';
export 'triage.dart';

final base = '1' * 40,
    candidate = '2' * 40,
    fix = '3' * 40,
    head = '4' * 40,
    merge = '5' * 40,
    other = '6' * 40;
const file = 'src/parcel.dart';
const original = 'caller();\nold();\n';
const changed = 'caller();\nnewCall();\n';
const core = ['correctness'];
const medium = [...core, 'simplicity', 'adversarial'];
const high = [...medium, 'security', 'performance'];
const supplement = {
  'interactions': 'Two callers.',
  'state': 'One durable row.',
  'limits': 'Bounded batch.',
  'verification': 'Repeat scan.',
};

class Trees implements ComparisonSource {
  Trees() {
    add(base, {file: original}, []);
    add(candidate, {file: changed}, [base]);
  }
  final trees = <String, Map<String, TreeEntry>>{};
  final links = <String, List<String>>{};
  final blobs = <String, List<int>>{};
  String current = candidate;
  int calls = 0;
  bool Function()? locked;
  void Function()? duringRead;
  void observe() {
    calls++;
    expect(locked?.call(), isNot(true));
    duringRead?.call();
  }

  void add(String id, Map<String, String> files, List<String> parents) {
    links[id] = parents;
    trees[id] = {
      for (final f in files.entries)
        f.key: (mode: '100644', object: digest(f.value).substring(0, 40)),
    };
    for (final f in files.entries) {
      blobs[trees[id]![f.key]!.object] = utf8.encode(f.value);
    }
  }

  @override
  Future<String> head() async {
    observe();
    return current;
  }

  @override
  Future<List<String>> parents(String commit) async {
    observe();
    return links[commit] ?? (throw FormatException('Unknown commit $commit'));
  }

  @override
  Future<Map<String, TreeEntry>> tree(String commit) async {
    observe();
    return trees[commit] ?? (throw FormatException('Unknown commit $commit'));
  }

  @override
  Future<int> blobSize(String object) async {
    observe();
    return blobs[object]?.length ??
        (throw FormatException('Unknown blob $object'));
  }

  @override
  Future<List<int>> blob(String object) async {
    observe();
    return blobs[object] ?? (throw FormatException('Unknown blob $object'));
  }

  @override
  Future<bool> isAncestor(String ancestor, String descendant) async {
    if (ancestor == descendant) return true;
    for (final p in await parents(descendant)) {
      if (await isAncestor(ancestor, p)) return true;
    }
    return false;
  }
}

Fields issue({
  String severity = 'major',
  int line = 2,
  String side = 'new',
  String kind = 'behavior',
}) => finding(
  severity: severity,
  kind: kind,
  at: {
    'unit': {'path': file, 'kind': 'content'},
    'line': line,
    'side': side,
  },
);

class Scene {
  Scene(this.s, this.git, this.id);
  final Project s;
  final Trees git;
  final String id;
  String implementer = 'builder';
  List<Fields> get events => history(s.item(id));
  Fields get submission =>
      events.lastWhere((e) => e['action'] == 'submit-code')['report'] as Fields;
  String get status => s.item(id).fields['status'] as String;
  static Future<Scene> open({
    String hit = '',
    String complexity = 'simple',
    List<WorkflowSource> patches = const [],
    bool defaults = false,
    bool empty = false,
    ComparisonSource? source,
    String? parent,
  }) async {
    final git = Trees();
    final runner = await loadWorkflow(
      comparison: source ?? git,
      patches: [
        if (!defaults) formats(['story', 'task']),
        ...patches,
      ],
    );
    final s = Project(runner, [plan(), work(epicId)]);
    git.locked = () => s.store.held;
    final id = await s.create(work(storyId), parent: parent ?? epicId);
    final scene = Scene(s, git, id);
    if (!empty) await scene.complete(hit: hit, complexity: complexity);
    return scene;
  }

  Future<Result> complete({
    String hit = '',
    String complexity = 'simple',
  }) async {
    final t = await s.task(id, hit: hit, complexity: complexity);
    await s.write('start', t, agent: 'maker');
    return s.write('finish', t, agent: 'maker', reason: 'Printed');
  }

  Future<Result> submit({
    String? sha,
    String? from,
    Fields extra = const {},
    int code = 0,
    bool preview = false,
    String? agent,
  }) => s.write(
    'submit-code',
    id,
    agent: agent ?? implementer,
    code: code,
    preview: preview,
    text: jsonEncode({
      'base': from ?? base,
      'candidate': sha ?? git.current,
      ...extra,
    }),
  );
  Future<Fields> packet([String? role]) async => data(
    await s.run([
      'code-review',
      id,
      if (role != null) ...['--reviewer', role],
    ]),
  );
  Fields envelope({
    List<String> roles = core,
    List<Fields> findings = const [],
    List<Fields> decisions = const [],
    String? sha,
  }) {
    final identity = {
      'id': id,
      'revision': s.revision(id),
      'submit': events.lastIndexWhere((e) => e['action'] == 'submit-code') + 1,
      'round':
          1 +
          events
              .where((e) => ['request-code', 'pass-code'].contains(e['action']))
              .length,
      'candidate': sha ?? git.current,
    };
    return {
      ...identity,
      'reports': <Fields>[
        for (final role in roles)
          {
            ...identity,
            'reviewer': role,
            'person': owner,
            'agent': reviewer,
            'findings': role == 'correctness' ? findings : <Fields>[],
            'decisions': role == 'correctness' ? decisions : <Fields>[],
          },
      ],
    };
  }

  Future<Result> verdict({
    bool request = false,
    Fields? input,
    List<String> roles = core,
    List<Fields> findings = const [],
    List<Fields> decisions = const [],
    String agent = reviewer,
    int code = 0,
    bool preview = false,
  }) => s.write(
    request ? 'request-code' : 'pass-code',
    id,
    agent: agent,
    code: code,
    preview: preview,
    text: jsonEncode(
      input ?? envelope(roles: roles, findings: findings, decisions: decisions),
    ),
  );
  Future<Result> withdraw({bool passed = false, int code = 0}) => s.write(
    passed ? 'revise-code' : 'withdraw-code',
    id,
    agent: implementer,
    reason: 'Correct the change',
    code: code,
  );
  Future<Result> release({
    String next = 'replacement',
    String? agent,
    int code = 0,
  }) => s.write(
    'reassign-code',
    id,
    agent: agent,
    reason: 'New implementer',
    text: jsonEncode({'person': owner, 'agent': next}),
    code: code,
  );
  Fields evidence() => {
    'pass': events.lastIndexWhere((e) => e['action'] == 'pass-code') + 1,
    'candidate': candidate,
    'url': 'https://ci.example/runs/581/attempts/2',
    'runId': '581',
    'attempt': 2,
    'checkout': 'direct',
    'tested': candidate,
    'conclusion': 'success',
  };
  Future<Result> finish({Fields? input, int code = 0, bool preview = false}) =>
      s.write(
        'finish',
        id,
        agent: implementer,
        code: code,
        preview: preview,
        reason: 'Checked receipt',
        text: jsonEncode(input ?? evidence()),
      );
  Future<void> restart({List<WorkflowSource> patches = const []}) async {
    s.runner = await loadWorkflow(
      comparison: git,
      patches: [
        formats(['story', 'task']),
        ...patches,
      ],
    );
    await s.run(['check']);
  }
}
