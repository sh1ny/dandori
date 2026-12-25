@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/core/checks.dart'
    show InternalWorkflowModule, RegisteredCheck;

import 'support/guard.dart';
import 'support/seam_release_binding.dart';
import 'support/seam_release_codec.dart';
import 'support/seam_release_press.dart';

const _receipt = '  - {id: release, kind: structuredJson}';
String _trigger(String output) =>
    '''    triggers:
      - id: publish
        on: transition
        actions: [{id: print, name: local.print, outputs: {$output}}]
''';
WorkflowHandler _action(void Function() called, {bool copy = false}) => (
  name: 'local.print',
  kind: 'action',
  params: {},
  outputs: {
    'sections': [if (copy) 'done'],
    'evidence': [if (!copy) 'release'],
  },
  invoke: (_, __) {
    called();
    return {
      'sections': {if (copy) 'done': '- Different checks.'},
      'evidence': {
        if (!copy) 'release': {'ticket': 1},
      },
    };
  },
);
Future<Scene> _pass(String writer, void Function() called) async {
  final check = InternalWorkflowModule(
    id: 'probe',
    internalChecks: {
      'stamp': RegisteredCheck(
        prepare: (ctx) {
          called();
          return (
            eventFields: {
              'release': {'ticket': 1},
            },
            sectionEdits: {},
            extraResultData: {},
            diagnostics: [],
          );
        },
      ),
    },
  );
  var yaml = shipped
      .replaceFirst('evidenceFields:\n', 'evidenceFields:\n$_receipt\n')
      .replaceFirst(
        '  - id: change-v1-pass\n',
        '  - id: change-v1-pass\n    optionalFields: [release]\n${writer == 'trigger' ? _trigger('evidence: [release]') : ''}',
      );
  if (writer == 'check') {
    final at = yaml.indexOf('  - id: change-v1-pass\n');
    yaml = yaml.replaceFirst(
      '    guards:\n',
      '    guards:\n      - {id: stamp, name: stamp}\n',
      at,
    );
    yaml += 'modules: [cycles, default, probe]\n';
  }
  final git = Trees();
  final s = Project(
    await loadWorkflow(
      project: source(yaml, 'default.yaml'),
      modules: [if (writer == 'check') check],
      handlers: [if (writer == 'trigger') _action(called)],
      comparison: git,
    ),
  );
  git.locked = () => s.store.held;
  final id = await s.create(
    brief(bullets: ['simple | Read.', 'simple | Send.']),
  );
  await s.write('submit', id, agent: author);
  return Scene(s, git, id);
}

Future<Result> _previewOrIssue(Book b, bool preview) async {
  final before = b.s.snapshot(), writes = b.s.store.writes;
  var allocated = false;
  final result = await command(
    b.runner,
    b.s.store,
    b.s,
    [
      'issue',
      b.id,
      '--person',
      owner,
      '--agent',
      author,
      '--revision',
      b.s.revision(b.id),
      if (preview) '--dry-run',
    ],
    split: true,
    nextId: (_) {
      if (allocated) fail('Unexpected second proof ID request');
      allocated = true;
      return 'f-${'4' * 32}';
    },
  );
  expect(b.s.store.writes, writes, reason: result.out);
  expect(b.s.snapshot(), before);
  return result;
}

void main() {
  test(
    'compat: optional release with no writer opens two tasks and passes check',
    () async {
      final c = await _pass('none', () => fail('unexpected writer'));
      await releaseWork(c);
      expect(c.status, 'open');
      expect(children(c).map((i) => i.title), ['Read.', 'Send.']);
      expect(
        rows(
          c.events.last['release'] as Fields,
          'children',
        ).map((e) => e['id']),
        children(c).map(idOf),
      );
      await c.s.run(['check']);
    },
  );
  for (final preview in [true, false]) {
    for (final writer in ['check', 'trigger']) {
      test('red: $writer supplies competing value, preview=$preview', () async {
        var calls = 0;
        final c = await _pass(writer, () => calls++);
        final before = c.s.snapshot(), writes = c.s.store.writes;
        final result = await command(c.s.runner, c.s.store, c.s, [
          ...publish(c),
          if (preview) '--dry-run',
        ], text: payload(c));
        expect(calls, greaterThan(0));
        expect(c.s.store.writes, writes, reason: result.out);
        expect(c.s.snapshot(), before);
        located(result, c.id, 'workflow.conflicting_output', 'release');
      });
    }
    test(
      'red: trigger changes copied input after derivation, preview=$preview',
      () async {
        var calls = 0;
        final b = await manuscript(
          yaml: press(
            actions:
                '    writesSections: [done]\n${_trigger('sections: [done]')}',
          ),
          handlers: [_action(() => calls++, copy: true)],
          scenes: ['One.'],
        );
        final result = await _previewOrIssue(b, preview);
        expect(calls, greaterThan(0));
        located(result, b.id, 'record.format', 'release');
      },
    );
    test(
      'compat: ordinary candidate error still identifies the child, preview=$preview',
      () async {
        final b = await manuscript(
          runner: faulty(await compileBook(yaml: press()), (item, n, text) {
            if (item.fields['kind'] == 'proof' && n == 2)
              throw const FormatException('unavailable');
            return text;
          }),
          scenes: ['One.'],
        );
        located(
          await _previewOrIssue(b, preview),
          'f-${'4' * 32}',
          'record.format',
          null,
        );
      },
    );
    test('red: nondeterministic reconstruction, preview=$preview', () async {
      final b = await manuscript(
        runner: faulty(
          await compileBook(yaml: press()),
          (item, n, text) =>
              item.fields['kind'] == 'proof' && n > 2 ? '$text\n' : text,
        ),
        scenes: ['One.'],
      );
      located(
        await _previewOrIssue(b, preview),
        b.id,
        'record.format',
        'release',
      );
    });
  }
  test('red: confirmed owner write validates the fresh batch', () async {
    final c = await proposalScene(input: brief(hit: 'components'));
    await releaseWork(c);
    expect(c.status, 'passed');
    var confirmed = false, freshEncodes = 0;
    c.s.answer = 'accept ${c.id}';
    c.s.duringPrompt = () {
      confirmed = true;
    };
    c.s.runner = faulty(
      c.s.runner,
      (item, n, text) =>
          confirmed && item.fields['kind'] == 'task' && ++freshEncodes > 2
          ? '$text\n'
          : text,
    );
    final before = c.s.snapshot();
    final result = await command(
      c.s.runner,
      c.s.store,
      c.s,
      publish(c, accept: true),
    );
    expect(confirmed, isTrue);
    expect(c.s.snapshot(), before);
    located(result, c.id, 'record.format', 'release');
  });
  test(
    'red: custom producer decides count independently of rated scopes',
    () async {
      final b = await Printer(count: 1).open();
      await b.move('issue', agent: author);
      expect(b.s.store.rows.skip(1).map((r) => r.item.title), ['Proof 1']);
      await b.run(['check']);
    },
  );
  for (final (label, p) in [
    ('empty', Printer(count: 0)),
    ('wrong digest', Printer(badSeal: true)),
    ('throws on reconstruction', Printer(failOnRepeat: true)),
  ]) {
    test('red: $label does not reach publication', () async {
      final b = await p.open();
      final before = b.s.snapshot();
      final writes = b.s.store.writes;
      final result = await command(b.runner, b.s.store, b.s, [
        'issue',
        b.id,
        '--person',
        owner,
        '--agent',
        author,
        '--revision',
        b.s.revision(b.id),
      ]);
      expect(b.s.store.writes, writes);
      expect(b.s.snapshot(), before);
      located(
        result,
        b.id,
        'record.format',
        label == 'empty' ? 'Scenes' : 'release',
      );
    });
  }
}
