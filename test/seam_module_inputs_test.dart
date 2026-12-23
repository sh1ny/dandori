import 'support/seam_press.dart';

const _plain = '${chapter}modules: [consumer, source]\n';

WorkflowModule _module({
  String id = 'consumer',
  List<String> module = const [],
  List<String> check = const [],
  List<String> read = const [],
  List<String> field = const [],
}) => WorkflowModule(
  id: id,
  depends: module,
  checks: {'verifyCopy': ModuleCheck(depends: check, snapshot: (_) => null)},
  readSteps: {
    'inspectCopy': ModuleReadStep(
      depends: read,
      run: (_) => (data: {}, plain: null, diagnostics: []),
    ),
  },
  fragments: [
    ModuleFragment(
      scope: ModuleScope.step,
      key: 'copyRef',
      depends: field,
      decode: (n) => n.value,
    ),
  ],
);

Future<ConfiguredWorkflow> _load(
  String yaml,
  WorkflowModule module, {
  List<WorkflowSource> patches = const [],
}) => loadWorkflow(
  project: source(yaml),
  patches: patches,
  modules: [
    module,
    const WorkflowModule(id: 'source'),
  ],
);

Matcher _fails(List<String> parts) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'message',
    allOf([for (final part in parts) contains(part)]),
  ),
);

void main() {
  // No workflow uses these registrations, so only their lists can be at fault.
  final sites = <String, WorkflowModule Function(List<String>)>{
    'Module "consumer"': (ids) => _module(module: ids),
    'Module "consumer" check "verifyCopy"': (ids) => _module(check: ids),
    'Module "consumer" read step "inspectCopy"': (ids) => _module(read: ids),
    'Module "consumer" step field "copyRef"': (ids) => _module(field: ids),
  };
  for (final MapEntry(key: user, value: build) in sites.entries) {
    test('$user refuses a malformed list at load', () async {
      for (final (ids, rule, reason) in [
        (['bad_id'], 'modules.invalid_id', 'invalid module ID "bad_id".'),
        ([''], 'modules.invalid_id', 'invalid module ID "".'),
        (['consumer'], 'modules.invalid_id', 'its own module.'),
        (['source', 'source'], 'modules.duplicate', '"source" more than once.'),
      ]) {
        final parts = ['fiction.yaml:', '[$rule] $user ', reason];
        await expectLater(_load(_plain, build(ids)), _fails(parts));
      }
    });
  }

  test('an unselected module may declare anything', () async {
    await _load('${chapter}modules: [source]\n', _module(check: ['bad_id']));
  });

  test('every use names its own line and the module list', () async {
    final yaml = _plain.replaceFirst(', source]', ']');
    const at = '(fiction.yaml:';
    for (final (operation, module, user) in [
      (
        'path: "transitions[id=submit-chapter].guards", value: {id: a, name: verifyCopy}',
        _module(check: ['source']),
        'check "verifyCopy"',
      ),
      (
        'path: gates, value: {id: quality, checks: [{id: a, name: "!verifyCopy"}]}',
        _module(check: ['source']),
        'check "verifyCopy"',
      ),
      (
        'path: "kinds[id=chapter].formats[id=chapter-v1].readSteps", value: {id: a, step: inspectCopy, steps: [writing]}',
        _module(read: ['source']),
        'read step "inspectCopy"',
      ),
      (
        'path: readCommands, value: {id: a, command: inspect, step: inspectCopy}',
        _module(read: ['source']),
        'read step "inspectCopy"',
      ),
    ]) {
      final patch = layer('  - {op: append, $operation}');
      await expectLater(
        _load(yaml, module, patches: [patch]),
        _fails([
          'team.yaml:4: [modules.missing_dependency] Module "consumer" $user',
          'unselected module "source"',
          at,
        ]),
      );
    }
  });
}
