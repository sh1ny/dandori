@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/core/checks.dart' show buildRegistryForModules;
import 'package:dandori/src/integrity.dart'
    show assertRecordIntegrity, inspectRecordIntegrity;
import 'package:dandori/src/triage.dart' show evaluateItemTriage;
import 'package:dandori/src/workflow.dart' show KindSpec;

import 'support/seam_release_binding.dart' show limited;
import 'support/seam_release_settings.dart';
import 'support/seam_review_host.dart' show host;

final _rated =
    chapter
        .replaceFirst(
          'initial: writing',
          'initial: writing\n        designProfile: standard',
        )
        .replaceFirst(
          'shape: prose}',
          '''shape: ratedBulletList, ratingScale: complexity}
          - {id: design, name: Outline, shape: designBlocks}''',
        ) +
    profiles;

KindSpec _chapter(
  KindSpec k,
  int number,
  String formatId, [
  Map<int, KindSpec> versions = const {},
]) => KindSpec(
  name: k.name,
  prefix: k.prefix,
  isRoot: k.isRoot,
  allowedChildren: k.allowedChildren,
  directoryName: k.directoryName,
  initialStatus: k.initialStatus,
  bootstrapInitialStatuses: k.bootstrapInitialStatuses,
  liveStatuses: k.liveStatuses,
  closedStatuses: k.closedStatuses,
  canHaveChildrenIn: k.canHaveChildrenIn,
  sections: k.sections,
  formatId: formatId,
  formatNumber: number,
  editRules: k.editRules,
  transitions: k.transitions,
  versions: versions,
);

void main() {
  test('a limit path shared by two format versions is refused', () async {
    final r = await compileBook(yaml: _rated) as ConfiguredWorkflowRunner;
    final w = r.codec.workflow;
    final k = w.kinds['chapter']!;
    void validate(String second) => r.registry.validateWorkflow(
      host(
        w,
        kinds: {
          'chapter': _chapter(k, 1, 'chapter-v1', {2: _chapter(k, 2, second)}),
        },
        slots: {
          'default': {
            'maxWork': {v1Path: 1},
          },
        },
      ),
    );
    validate('chapter-v2');
    expect(
      () => validate('chapter-v1'),
      configError('modules.invalid_value', [v1Path, 'maxWork']),
    );
  });

  test('a registry passed next to an unbound codec sets the limits', () async {
    final b = Book(await compileBook(yaml: _rated));
    await b.run(
      createChapter(),
      text:
          '# Crossing\n\n## Story\n\n- simple | Leave.\n- simple | Arrive.\n\n'
          '## Outline\n\n${design()}\n\n## Notes\n\nNone.\n',
    );
    final codec = MarkdownCodec(workflow: b.runner.codec.workflow);
    final press = buildRegistryForModules([limited('press')]);

    expect(evaluateItemTriage(b.item, codec)?.ratedBullets, hasLength(2));
    assertRecordIntegrity(b.item, codec);
    expect(inspectRecordIntegrity(b.item, codec).diagnostics, isEmpty);

    expect(
      () => evaluateItemTriage(b.item, codec, registry: press),
      throwsFormatException,
    );
    expect(
      () => assertRecordIntegrity(b.item, codec, registry: press),
      throwsFormatException,
    );
    expect(
      inspectRecordIntegrity(
        b.item,
        codec,
        registry: press,
      ).diagnostics.map((d) => d.rule),
      ['record.format'],
    );
  });
}
