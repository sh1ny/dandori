@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/core/checks.dart'
    show
        CheckRegistry,
        FormatPolicy,
        InternalWorkflowModule,
        buildRegistryForModules;
import 'package:dandori/src/integrity.dart'
    show assertRecordIntegrity, inspectRecordIntegrity;
import 'package:dandori/src/triage.dart' show evaluateItemTriage;
import 'package:dandori/src/workflow.dart' show KindSpec, SectionSpec;

import 'support/seam_release_binding.dart' show limited;
import 'support/seam_release_press.dart';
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
  int? number,
  String? formatId, {
  Map<int, KindSpec> versions = const {},
  List<SectionSpec>? sections,
  Set<String>? children,
}) => KindSpec(
  name: k.name,
  prefix: k.prefix,
  isRoot: k.isRoot,
  allowedChildren: children ?? k.allowedChildren,
  directoryName: k.directoryName,
  initialStatus: k.initialStatus,
  bootstrapInitialStatuses: k.bootstrapInitialStatuses,
  liveStatuses: k.liveStatuses,
  closedStatuses: k.closedStatuses,
  canHaveChildrenIn: k.canHaveChildrenIn,
  sections: sections ?? k.sections,
  formatId: formatId,
  formatNumber: number,
  editRules: k.editRules,
  transitions: k.transitions,
  versions: versions,
);

/// A host codec whose own registry may disagree with that of the runner.
class _HostCodec extends MarkdownCodec {
  const _HostCodec(Workflow workflow, this.defaultRegistry)
    : super(workflow: workflow);

  @override
  final CheckRegistry defaultRegistry;
}

void main() {
  test('a limit path shared by two format versions is refused', () async {
    final r = await compileBook(yaml: _rated) as ConfiguredWorkflowRunner;
    final w = r.codec.workflow;
    final k = w.kinds['chapter']!;
    void validate(String second) => r.registry.validateWorkflow(
      host(
        w,
        kinds: {
          'chapter': _chapter(
            k,
            1,
            'chapter-v1',
            versions: {2: _chapter(k, 2, second)},
          ),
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

  for (final strict in ['codec', 'runner']) {
    test('the stricter $strict refuses two scenes before any write', () async {
      final bound =
          await compileBook(yaml: press()) as ConfiguredWorkflowRunner;
      final oneScene = buildRegistryForModules([
        InternalWorkflowModule(
          id: 'one-scene',
          internalFormatPolicy: (view, kind, version) => (
            limits: {'scenes': (min: null, max: 1)},
            production: bound.registry
                .formatPolicyFor(bound.codec.workflow, kind, version)!
                .production,
          ),
        ),
      ]);
      final runner = ConfiguredWorkflowRunner(
        codec: _HostCodec(
          bound.codec.workflow,
          strict == 'codec' ? oneScene : bound.registry,
        ),
        registry: strict == 'codec' ? bound.registry : oneScene,
      );

      Future<void> refused(
        Book b,
        List<String> args, {
        String? text,
        String? after,
      }) async {
        final before = b.s.snapshot(), writes = b.s.store.writes;
        final result = await runner.run(
          [...args, '--person', owner, '--agent', author, '--json'],
          store: b.s.store,
          now: () => b.s.now,
          terminal: b.s,
          readText: (_) async => utf8.encode(text ?? ''),
        );
        expect(result.code, 1, reason: result.out);
        final errors = rows(jsonDecode(result.out) as Fields, 'errors');
        expect(errors.first['rule'], 'record.format', reason: result.out);
        expect(errors.first['location'], isNotEmpty);
        expect(errors.first['reason'], contains('Scenes'));
        expect(b.s.snapshot(), after ?? before);
        if (after == null) expect(b.s.store.writes, writes);
      }

      List<String> move(Book b, String command) => [
        command, b.id, '--revision', b.s.revision(b.id), //
      ];

      final b = await manuscript(runner: bound);
      await refused(
        Book(bound),
        [
          'create',
          '--kind',
          'chapter',
          '--summary',
          'Edition',
          '--text-file',
          '-',
        ],
        text:
            '# ${b.item.title}\n\n'
            '${b.item.sections.entries.map((s) => '## ${s.key}\n\n${s.value}\n').join('\n')}',
      );
      await refused(b, move(b, 'issue'));
      await b.move('issue');
      final whole = b.s.snapshot();
      b.s.store.rows.removeLast();
      // Repair needs no new text for the parent, so a strict codec still
      // completes the release before it refuses the move itself.
      await refused(
        b,
        move(b, 'pause'),
        after: strict == 'codec' ? whole : null,
      );
    });
  }

  group('a Dart format path', () {
    late ConfiguredWorkflowRunner r;
    late KindSpec k;
    setUp(() async {
      r = await compileBook(yaml: _rated) as ConfiguredWorkflowRunner;
      k = r.codec.workflow.kinds['chapter']!;
    });
    Workflow book(
      KindSpec chapter,
      Map<String, Map<String, Object?>> settings,
    ) => host(
      r.codec.workflow,
      kinds: {'chapter': chapter},
      slots: {'default': settings},
    );

    test('is refused when a base shares the ID and number of an override', () {
      final prose = [
        for (final s in k.sections)
          if (s.id != 'story') s,
      ];
      final chapter = _chapter(
        k,
        2,
        'chapter-v1',
        sections: prose,
        versions: {2: _chapter(k, 2, 'chapter-v1')},
      );
      r.registry.validateWorkflow(book(chapter, {}));
      expect(
        () => r.registry.validateWorkflow(
          book(chapter, {
            'maxWork': {v1Path: 1},
          }),
        ),
        configError('modules.invalid_value', [v1Path, 'maxWork']),
      );
    });

    test('names one reachable format, in validation and in use', () {
      const ids = [null, '', ' ', 'null', 'chapter-v1', 'chapter-v2'];
      var accepted = 0;
      for (final baseId in ids) {
        for (final overrideId in ids) {
          for (final baseNumber in [null, 1, 2]) {
            for (final key in [1, 2]) {
              for (final id in ids.nonNulls) {
                final w = book(
                  _chapter(
                    k,
                    baseNumber,
                    baseId,
                    versions: {key: _chapter(k, key, overrideId)},
                  ),
                  {
                    'maxWork': {'kinds[id=chapter].formats[id=$id]': 1},
                  },
                );
                final named = [
                  for (final version in [1, 2])
                    if (w.resolveKind('chapter', version)?.formatId == id)
                      version,
                ];
                final reason =
                    'base=$baseId/$baseNumber override=$overrideId/$key path=$id';
                if (id.trim().isEmpty || named.length != 1) {
                  expect(
                    () => r.registry.validateWorkflow(w),
                    configError('modules.invalid_value', ['maxWork']),
                    reason: reason,
                  );
                  continue;
                }
                accepted++;
                r.registry.validateWorkflow(w);
                expect(
                  [
                    for (final version in [1, 2])
                      if (w.resolveKind('chapter', version) case final kind?
                          when r.registry
                              .formatPolicyFor(w, kind, version)!
                              .limits
                              .isNotEmpty)
                        version,
                  ],
                  named,
                  reason: reason,
                );
              }
            }
          }
        }
      }
      expect(accepted, greaterThan(0));
    });

    test('gives a format without an ID no settings', () {
      for (final id in [null, '', ' ']) {
        final w = book(
          _chapter(k, 1, id, versions: {2: _chapter(k, 2, 'null')}),
          {
            'maxWork': {'kinds[id=chapter].formats[id=null]': 1},
          },
        );
        r.registry.validateWorkflow(w);
        FormatPolicy? policy(int version) => r.registry.formatPolicyFor(
          w,
          w.resolveKind('chapter', version)!,
          version,
        );
        expect(policy(1)!.limits, isEmpty);
        expect(policy(2)!.limits['story'], (min: null, max: 1));
      }
    });

    test('cannot generate a kind with a blank name', () {
      final w = host(
        r.codec.workflow,
        kinds: {
          'chapter': _chapter(k, 1, 'chapter-v1', children: {' '}),
          ' ': _chapter(k, 1, 'blank-v1', sections: const []),
        },
        slots: {
          'default': {
            'generatedChildKind': {v1Path: ' '},
            'generatedChildFormat': {v1Path: 1},
          },
        },
      );
      expect(
        () => r.registry.validateWorkflow(w),
        configError('modules.invalid_value', [v1Path, 'generatedChildKind']),
      );
    });
  });
}
