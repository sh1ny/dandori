import 'package:dandori/src/modules/default/shipped_modules.dart';

import 'editorial.dart' show EditorialHost, grants;
import 'planning.dart';
import 'seam_internal.dart';
export 'planning.dart';
export 'seam_internal.dart';

const v1Path = 'kinds[id=chapter].formats[id=chapter-v1]';
const v2Path = 'kinds[id=chapter].formats[id=chapter-v2]';
const changePath = 'kinds[id=change].formats[id=change-v1]';
String get shipped => utf8.decode(bundledWorkflowBytes);
String get profiles => shipped.substring(
  shipped.indexOf('levels:\n'),
  shipped.indexOf('reviewers:\n'),
);
String setting(String path, String key, String value) =>
    '  - {op: set, path: "$path.$key", value: $value}';
Matcher configError(String code, [List<String> parts = const []]) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'diagnostic',
    allOf([contains('[$code]'), for (final part in parts) contains(part)]),
  ),
);

Workflow dartHost(Workflow w, Map<String, Fields> values) => Workflow(
  formatVersion: 1,
  summaryMaxScalarLength: w.summaryMaxScalarLength,
  summaryFieldName: w.summaryFieldName,
  fieldOrder: w.fieldOrder,
  cliChannel: w.cliChannel,
  bootstrapChannel: w.bootstrapChannel,
  createAction: w.createAction,
  editAction: w.editAction,
  editSectionField: w.editSectionField,
  importAction: w.importAction,
  lockExtraFields: w.lockExtraFields,
  identityLockFields: w.identityLockFields,
  evidenceFields: w.evidenceFields,
  kinds: w.kinds,
  readCommands: w.readCommands,
  steps: w.steps,
  gates: w.gates,
  loops: w.loops,
  roles: w.roles,
  levels: w.levels,
  designProfiles: w.designProfiles,
  ratingScales: w.ratingScales,
  triageTriggers: w.triageTriggers,
  extensions: w.extensions,
  scopedExtensions: {
    ...w.scopedExtensions,
    'default': {...?w.scopedExtensions['default'], ...values},
  },
);

void ownerCases(String key, String value, {bool bound = false}) {
  final press = WorkflowModule(
    id: 'press',
    fragments: [
      ModuleFragment(
        scope: ModuleScope.format,
        key: key,
        scalar: const ModuleField(type: bool, patchable: true),
        decode: (n) => n.value == true ? 'bound' : 'loose',
      ),
    ],
  );
  String book(String modules, String literal) =>
      '${chapter.replaceFirst('initial: writing', 'initial: writing\n        $key: $literal')}modules: [$modules]\n';
  if (bound)
    test('red: $key needs a selected owner', () async {
      final yaml =
          book('', value).replaceFirst(
            'shape: prose',
            'shape: ratedBulletList, ratingScale: complexity',
          ) +
          profiles;
      await expectLater(
        compileBook(yaml: yaml),
        configError('modules.unknown_field', [key]),
      );
    });
  test(
    'red: unrelated owner of $key sets book binding, not generation or limits',
    () async {
      final b = Book(
        await loadWorkflow(
          project: source(book('press', 'false')),
          modules: [press],
          patches: [layer(setting(v1Path, key, 'true'))],
        ),
      );
      expect(
        b.runner.codec.workflow.extension('press', key, path: v1Path),
        'bound',
      );
      await b.run(createChapter());
      await b.move('submit', agent: author);
      await b.run(['check']);
      expect(history(b.item).last, isNot(contains('release')));
    },
  );
  test('compat: two owners of $key, even if the leaf is absent', () async {
    for (final order in ['press, default', 'default, press']) {
      await expectLater(
        loadWorkflow(
          project: source('${chapter}modules: [$order]\n'),
          modules: [press],
        ),
        configError('modules.duplicate_owner', [key]),
      );
    }
  });
  for (final op in ['append', 'remove']) {
    test('red: $op cannot alter $key', () async {
      final patch = layer(
        '  - {op: $op, path: "$changePath.$key"${op == 'append' ? ', value: $value' : ''}}',
      );
      await expectLater(
        loadWorkflow(patches: [patch]),
        configError('modules.immutable', [key]),
      );
    });
  }
}

Future<void> invalidBeforeDiscovery(
  String yaml,
  List<String> parts, {
  String code = 'modules.invalid_value',
}) async {
  final error = configError(code, parts);
  final node = composeEffectiveWorkflow(
    project: source(yaml),
    modules: [],
    patches: [],
  ).document;
  expect(
    () => compileWorkflowNode(
      node,
      modules: shippedModuleCatalog,
      defaultSelection: v1DefaultModuleIds,
    ),
    error,
  );
  expect(
    () => compileWorkflowNodeForSetup(
      node,
      modules: shippedModuleCatalog,
      defaultSelection: v1DefaultModuleIds,
    ),
    error,
  );
  final host = EditorialHost();
  await expectLater(
    loadWorkflow(
      project: source('${yaml}providers: [{id: editorial}]\n'),
      host: host,
      plugins: grants,
    ),
    error,
  );
  expect(host.launches, isEmpty);
  expect(host.calls, isEmpty);
}
