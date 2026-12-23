import 'package:crypto/crypto.dart';

import 'support/seam_press.dart';

const _plain = '${chapter}modules: [consumer, source]\n';

WorkflowModule _module({
  String id = 'consumer',
  List<String> module = const [],
  List<String> check = const [],
  List<String> read = const [],
  List<String> field = const [],
  ModuleScope scope = ModuleScope.step,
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
    ModuleFragment(scope: scope, key: 'colour', decode: (n) => n.value),
    ModuleFragment(
      scope: scope,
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
    const WorkflowModule(id: 'editor'),
  ],
);

Matcher _fails(List<String> parts) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'message',
    allOf([for (final part in parts) contains(part)]),
  ),
);

const _step = 'steps[id=queued]';

/// Reads a setting of `catalog`, which it never declares, only at [site].
WorkflowModule _reader(String site) {
  final base = press();
  Object? read(String at, ModuleWorkflowView view) =>
      at == site ? view.extension('catalog', 'shelf', path: _step) : null;
  return WorkflowModule(
    id: 'press',
    workflowFields: base.workflowFields,
    sectionValidators: base.sectionValidators,
    checks: {
      'reviewVerdict': ModuleCheck(
        snapshot: (c) => read('snapshot', c.graph.workflow) as Diagnostic?,
        replay: (c) => read('replay', c.workflow) as Diagnostic?,
      ),
    },
    readSteps: {
      'deskRead': ModuleReadStep(
        run: (c) => (
          data: {'shelf': read('read', c.graph.workflow)},
          plain: null,
          diagnostics: [],
        ),
      ),
    },
    fragments: [
      ModuleFragment(
        scope: ModuleScope.workflow,
        key: 'route',
        decode: (n) => n.value,
        validate: (w, _, _) => read('field', w) as Diagnostic?,
      ),
    ],
    descriptions: [
      ModuleDescription(
        target: ModuleTarget.show,
        describe: (c) => (
          topLevel: {'shelf': ?read('description', c.workflow)},
          namespaced: {},
        ),
      ),
    ],
    primeRules: [
      ModuleRule(
        id: 'inspect_copy',
        after: 'follow_skill_and_checks',
        text: 'Inspect copy.',
        applies: (w) => read('prime', w) != null,
      ),
    ],
  );
}

void main() {
  for (final (site, rule, user) in [
    ('snapshot', 'modules.check_failed', 'check "reviewVerdict"'),
    ('replay', 'modules.check_failed', 'check "reviewVerdict"'),
    ('read', 'modules.read_failed', 'read step "deskRead"'),
    ('description', 'modules.projection_failed', null),
    ('prime', 'modules.projection_failed', null),
    ('field', 'modules.missing_dependency', 'field "route"'),
  ]) {
    test('$site names the owner, path and repair of an undeclared read', () async {
      final load = loadPress(
        yaml:
            '${newsroom.replaceFirst('[press]', '[press, catalog]').replaceFirst('status: queued}', 'status: queued, shelf: CITY}')}route: queued\n',
        catalog: [
          _reader(site),
          WorkflowModule(
            id: 'catalog',
            fragments: [
              ModuleFragment(
                scope: ModuleScope.step,
                key: 'shelf',
                decode: (n) => n.value,
              ),
            ],
          ),
        ],
      );
      final String reason, repair;
      if (site == 'field') {
        final message = await load.then<String>(
          (_) => fail('loaded'),
          onError: (Object e) => (e as FormatException).message,
        );
        expect(message, startsWith('[$rule] fiction.yaml:'));
        [reason, repair] = message.split(' Repair: ');
      } else {
        final s = Project(await load);
        final e = await create(s, 'CITY');
        final a = await create(s, 'CITY', parent: e);
        final result = switch (site) {
          'read' => await s.run(['inspect', e], code: 1),
          'description' => await s.run(['show', a], code: 1),
          'prime' => await s.run(['prime', '--person', owner], code: 1),
          _ => await s.write('take', a, agent: author, code: 1),
        };
        final error = rows(jsonDecode(result.out) as Fields, 'errors').single;
        expect(error['rule'], rule);
        reason = error['reason'] as String;
        repair = error['repair'] as String;
      }
      for (final part in ['odule "press"', '"catalog"', '"shelf"', _step]) {
        expect(reason, contains(part));
      }
      expect(
        repair,
        contains('"catalog" to the depends list of module "press"'),
      );
      if (user != null) expect(repair, contains(user));
    });
  }

  // Guidance does not know the actor. That excuses a check that needs one, but
  // never an undeclared read.
  Object? undeclared(ModuleWorkflowView w) => w.extension('catalog', 'shelf');
  Future<Project> open(
    String from,
    String to,
    String gate, {
    bool crash = false,
  }) async {
    expect(newsroom, contains(from));
    return Project(
      await loadPress(
        yaml: (newsroom + gate)
            .replaceFirst('[press]', '[press, catalog]')
            .replaceFirst(RegExp(r' +readSteps:\n.*\n'), '')
            .replaceFirst('name: reviewVerdict', 'name: free')
            .replaceFirst(from, to),
        handlers: [
          (
            name: 'local.stock',
            kind: 'check',
            params: {},
            outputs: {},
            invoke: (_, _) => {'value': true},
          ),
        ],
        catalog: [
          WorkflowModule(
            id: 'press',
            workflowFields: press().workflowFields,
            sectionValidators: press().sectionValidators,
            readSteps: press().readSteps,
            checks: {
              'free': ModuleCheck(snapshot: (_) => null),
              'needsActor': ModuleCheck(
                snapshot: (c) =>
                    c.actor == null ? throw StateError('who') : null,
              ),
              'broken': ModuleCheck(
                snapshot: (c) =>
                    (c.actor, undeclared(c.graph.workflow)).$2 as Diagnostic?,
              ),
            },
            descriptions: [
              ModuleDescription(
                target: ModuleTarget.waiting,
                describe: (c) => (
                  topLevel: {
                    'shelf': crash
                        ? throw StateError('x')
                        : undeclared(c.workflow),
                  },
                  namespaced: {},
                ),
              ),
            ],
          ),
          const WorkflowModule(id: 'catalog'),
        ],
      ),
    );
  }

  Future<Fields> primed(Project s, String id) async {
    final all = data(await s.run(['prime', '--person', owner]));
    final row = [
      for (final group in ['agent', 'personOnly', 'waiting'])
        ...rows(all, group),
    ].singleWhere((row) => row['id'] == id);
    return row['next'] as Fields;
  }

  for (final (first, second, fails) in [
    ('{id: a, name: broken}', ', gates: [first]', true),
    ('{id: a, name: "!broken"}', ', gates: [first]', true),
    ('{id: a, name: needsActor}, {id: b, name: broken}', '', true),
    ('{id: a, name: needsActor}', ', gates: [first]', false),
  ]) {
    test('guidance for a gate with $first', () async {
      const edge = '{id: begin, from: queued, to: editing';
      final s = await open(
        '[$edge}]',
        '[$edge, gates: [first]}, {id: skip, from: queued, to: filed$second}]',
        'gates: [{id: first, checks: [$first]}]\n',
      );
      final a = await create(s, 'CITY', parent: await create(s, 'CITY'));
      final shown = data(await s.run(['show', a]))['next'];
      final told = (await s.run(['next'])).out;
      final next = await primed(s, a);
      final took = await s.write('take', a, agent: author, code: fails ? 1 : 0);
      final names = fails ? contains('"shelf"') : isNot(contains('threw'));
      expect(shown, names);
      expect(next['mode'], fails ? 'waiting' : 'conditional_delegated');
      if (!fails) return;
      if (second.isNotEmpty) expect(told, contains('without declaring'));
      expect(next['diagnosticCodes'], ['modules.check_failed']);
      refused(took, 'modules.check_failed');
    });
  }

  test('a parent reports an undeclared read in its guard', () async {
    const publish = 'command: publish\n    actor: owner\n';
    final guard = '$publish    guards: [{id: a, name: broken}]\n';
    final s = await open(publish, guard, '');
    final next = await primed(s, await create(s, 'CITY'));
    expect(next['mode'], 'waiting');
    expect(next['diagnosticCodes'], ['modules.check_failed']);
  });

  // A handler sends the write down the other of its two paths.
  for (final (check, crash) in [
    ('free', false),
    ('local.stock', false),
    ('free', true),
  ]) {
    test('a hint after a write, gate $check, other failure $crash', () async {
      final s = await open(
        'to: filed}',
        'to: filed, gates: [first]}',
        'gates: [{id: first, checks: [{id: a, name: $check}]}]\n',
        crash: crash,
      );
      final a = await create(s, 'CITY', parent: await create(s, 'CITY'));
      await s.write('take', a, agent: author);
      final filed = await s.write('file', a, agent: author);
      final warned = (jsonDecode(filed.out) as Fields)['warnings'];
      expect(
        '$warned',
        crash
            ? 'null'
            : allOf(contains('"shelf"'), contains('projection_failed')),
      );
    });
  }

  test('a check cannot read through the inputs of its sibling', () async {
    var reads = 0;
    Diagnostic? read(ModuleSnapshotContext c) {
      c.graph.workflow.extension('source', 'shelf');
      reads++;
      return null;
    }

    final book = Book(
      await _load(
        _plain.replaceFirst(
          'command: submit',
          'command: submit\n    guards: [{id: a, name: declared}, {id: b, name: sibling}]',
        ),
        WorkflowModule(
          id: 'consumer',
          checks: {
            'declared': ModuleCheck(depends: ['source'], snapshot: read),
            'sibling': ModuleCheck(snapshot: read),
          },
        ),
      ),
    );
    await book.run(createChapter());
    final result = await book.move('submit', code: 1);
    expect(result.out, contains('modules.check_failed'));
    expect(result.out, contains('check \\"sibling\\"'));
    expect(reads, 1);
  });

  test('default needs cycles only for what reads a cycle', () async {
    const alone = '${chapter}modules: [default]\n';
    const evidence =
        'evidenceFields: [{id: payload, kind: structuredJson, cliOption: text-file, placeholder: FILE}]\n';
    String guard(String name) =>
        '${alone.replaceFirst('command: return', 'command: return\n    requiredFields: [payload]\n    guards: [{id: a, name: $name}]')}$evidence';
    String gate(String name) =>
        '${alone}gates: [{id: g, checks: [{id: a, name: $name}]}]\n';
    String step(String policy) =>
        alone.replaceFirst('status: checking}', 'status: checking, $policy}');
    const policy = 'review policy on step "checking"';
    final skill = utf8.encode('---\nname: rev\ndescription: R.\n---\nR.\n');
    final attached =
        '''${alone}skills: [{id: rev, version: "1.0.0", directory: rev, sha256: ${sha256.convert(skill)}}]
reviewers: [{id: rev, skill: rev, attachments: [{id: a, step: checking, when: always}]}]
''';
    for (final (yaml, line, user) in [
      (guard('codeReviewVerdict'), 34, 'check "codeReviewVerdict"'),
      (gate('codeReviewRelease'), 44, 'check "codeReviewRelease"'),
      (gate('"!codeReviewRelease"'), 44, 'check "codeReviewRelease"'),
      (step('release: writing'), 23, policy),
      (step('selection: default'), 23, policy),
      (step('choices: [{id: rev}]'), 23, policy),
      (attached, 23, policy),
      (guard('codeReviewRevise'), 0, ''),
      (gate('needsCodeAcceptance'), 0, ''),
      (step('choices: []'), 0, ''),
    ]) {
      final load = loadWorkflow(
        project: source(yaml),
        resources: [if (yaml == attached) (name: 'rev/SKILL.md', bytes: skill)],
      );
      if (line == 0) {
        await load;
        continue;
      }
      await expectLater(
        load,
        _fails([
          'fiction.yaml:$line: [modules.missing_dependency] Module "default" $user',
          'unselected module "cycles"',
        ]),
        reason: '$user $yaml',
      );
    }
    for (final (yaml, owner) in [
      (guard('codeReviewVerdict'), 'cycles'),
      (step('release: writing'), 'default'),
    ]) {
      await expectLater(
        loadWorkflow(
          project: source(yaml.replaceFirst('[default]', '[default, cycles]')),
        ),
        _fails(['"checking"', 'Module "$owner" owns this field.']),
      );
    }
  });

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

  // The user comes second in "modules", and only its second input is missing.
  final yaml = _plain.replaceFirst('[consumer, source]', '[editor, consumer]');
  const inputs = ['editor', 'source'];
  Matcher missing(String location, String user) => _fails([
    '$location: [modules.missing_dependency] Module "consumer" $user',
    'unselected module "source"',
    '(fiction.yaml:',
  ]);

  test('every check and read step names its own line', () async {
    for (final (operation, module, user) in [
      (
        'path: "transitions[id=submit-chapter].guards", value: {id: a, name: verifyCopy}',
        _module(check: inputs),
        'check "verifyCopy"',
      ),
      (
        'path: gates, value: {id: quality, checks: [{id: a, name: "!verifyCopy"}]}',
        _module(check: inputs),
        'check "verifyCopy"',
      ),
      (
        'path: "kinds[id=chapter].formats[id=chapter-v1].readSteps", value: {id: a, step: inspectCopy, steps: [writing]}',
        _module(read: inputs),
        'read step "inspectCopy"',
      ),
      (
        'path: readCommands, value: {id: a, command: inspect, step: inspectCopy}',
        _module(read: inputs),
        'read step "inspectCopy"',
      ),
    ]) {
      final patch = layer('  - {op: append, $operation}');
      await expectLater(
        _load(yaml, module, patches: [patch]),
        missing('team.yaml:4', user),
      );
    }
  });

  test('a field in every scope names its own line', () async {
    for (final (scope, before, path) in [
      (ModuleScope.workflow, 'id: publishing\n', ''),
      (ModuleScope.kind, '    prefix: c\n    ', 'kinds[id=chapter].'),
      (
        ModuleScope.format,
        'initial: writing\n        ',
        'kinds[id=chapter].formats[id=chapter-v1].',
      ),
      (ModuleScope.section, 'name: Story, ', '[id=story].'),
      (ModuleScope.step, 'id: writing, ', 'steps[id=writing].'),
      (
        ModuleScope.transition,
        'command: submit\n    ',
        'transitions[id=submit-chapter].',
      ),
    ]) {
      final end = yaml.indexOf(before) + before.length;
      final inline = before.endsWith(', ');
      final used = yaml.replaceRange(
        end,
        end,
        inline
            ? 'copyRef: x, '
            : 'copyRef: x\n${before.substring(before.indexOf('\n') + 1)}',
      );
      final line = '\n'.allMatches(yaml.substring(0, end)).length + 1;
      final module = _module(field: inputs, scope: scope);
      await expectLater(
        _load(used, module),
        allOf(
          missing('fiction.yaml:$line', 'field "'),
          _fails(['${path}copyRef"']),
        ),
        reason: scope.name,
      );
      await _load(yaml, module);

      // A supplied field reaches its validator once, even without a value.
      for (final (text, decode) in <(String, Object? Function(Object?))>[
        ('null', (value) => value),
        ('x', (_) => null),
      ]) {
        final seen = <Object?>[];
        final strict = WorkflowModule(
          id: 'consumer',
          fragments: [
            ModuleFragment(
              scope: scope,
              key: 'copyRef',
              decode: (n) => decode(n.value),
              validate: (_, _, value) {
                seen.add(value);
                return Diagnostic(
                  location: '',
                  rule: 'copy.missing',
                  reason: '',
                  repair: '',
                );
              },
            ),
          ],
        );
        await _load(yaml, strict);
        expect(seen, isEmpty, reason: scope.name);
        await expectLater(
          _load(used.replaceFirst('copyRef: x', 'copyRef: $text'), strict),
          _fails(['[copy.missing] fiction.yaml:$line', '${path}copyRef"']),
          reason: '${scope.name} $text',
        );
        expect(seen, [null]);
      }
    }
  });

  test('a bad setting names its owner, path, rule and repair', () async {
    const text = ModuleField(type: String, required: true);
    ModuleFragment shelf({
      ModuleField? scalar,
      Map<String, ModuleField> fields = const {},
      Map<String, ModuleField> entries = const {},
    }) => ModuleFragment(
      scope: ModuleScope.step,
      key: 'shelf',
      scalar: scalar,
      fields: fields,
      entryFields: entries,
      decode: (n) => n.value,
    );
    // Follows a reference to another step without checking what it finds.
    final follow = ModuleFragment(
      scope: ModuleScope.transition,
      key: 'route',
      decode: (n) => n.value,
      validate: (w, _, step) {
        final path = 'steps[id=$step]';
        (w.extension('consumer', 'shelf', path: path) as String).trim();
        return null;
      },
    );
    for (final (fragment, value, rule, path) in [
      (shelf(scalar: text), '17', 'type', 'shelf'),
      (shelf(scalar: text), null, 'missing_field', 'shelf'),
      (shelf(fields: {'code': text}), '17', 'type', 'shelf'),
      (shelf(fields: {'code': text}), '{code: 17}', 'type', 'shelf'),
      (shelf(fields: {'code': text}), '{}', 'missing_field', 'shelf'),
      (shelf(entries: {'code': text}), '17', 'type', 'shelf'),
      (shelf(entries: {'code': text}), '{top: 17}', 'type', 'shelf.top'),
      (shelf(), '17', 'invalid_value', 'route'),
      (shelf(), null, 'invalid_value', 'route'),
    ]) {
      final route = path == 'route';
      final doc = _plain
          .replaceFirst(
            'status: checking}',
            'status: checking${value == null ? '' : ', shelf: $value'}}',
          )
          .replaceFirst(
            'command: submit',
            'command: submit${route ? '\n    route: checking' : ''}',
          );
      // A required field is checked on the first step, which has none.
      final steps = !route && fragment.scalar != null && value != null
          ? doc.replaceFirst('status: draft}', 'status: draft, shelf: A}')
          : doc;
      final where = route ? 'transitions[id=submit-chapter]' : 'steps[id=';
      await expectLater(
        _load(
          steps,
          WorkflowModule(id: 'consumer', fragments: [fragment, follow]),
        ),
        _fails([
          'fiction.yaml:',
          '[modules.$rule]',
          'odule "consumer"',
          where,
          path,
          ' Repair: ',
        ]),
        reason: '$rule $value',
      );
    }

    // The same mistakes made by a patch, and a decoder that crashes.
    const code = ModuleField(type: String, patchable: true);
    for (final (fragment, value, set, parts) in [
      (shelf(scalar: code), 'A', '17', ['[modules.type]']),
      (shelf(scalar: code), 'A', '[B]', ['requires a scalar value']),
      (shelf(scalar: code), '{a: b}', 'B', ['is not a scalar']),
      (shelf(fields: {'code': code}), '{code: A}', '17', ['[modules.type]']),
      (
        ModuleFragment(
          scope: ModuleScope.step,
          key: 'shelf',
          decode: (n) => (n.value as String).trim(),
        ),
        '17',
        null,
        ['[modules.invalid_value]', 'fiction.yaml:'],
      ),
    ]) {
      final leaf = fragment.fields.isEmpty ? 'shelf' : 'shelf.code';
      await expectLater(
        _load(
          _plain.replaceFirst(
            'status: draft}',
            'status: draft, shelf: $value}',
          ),
          WorkflowModule(id: 'consumer', fragments: [fragment]),
          patches: [
            if (set != null)
              layer(
                '  - {op: set, path: "steps[id=writing].$leaf", value: $set}',
              ),
          ],
        ),
        _fails([
          ...parts,
          'odule "consumer"',
          'steps[id=writing].$leaf"',
          ' Repair: ',
          if (set != null) 'team.yaml:4',
        ]),
        reason: '$parts',
      );
    }
  });
}
