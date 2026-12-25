@Timeout(Duration(minutes: 5))
library;

import 'support/guard.dart';
import 'support/seam_lock_output.dart' show lockScene;
import 'support/seam_proposal_output.dart' show fixedProposal;
import 'support/seam_internal.dart';
import 'support/seam_lock_counts.dart' show Counts;

// Compare option names and actual arguments even inside diagnostics. Do not
// snapshot explanatory prose or replace revisions with encounter-order labels.
List<String> _args(String text) => RegExp(
  r'dandori [a-z-]+(?: [a-z]-[a-f0-9]{32})?|--[a-z-]+(?: (?!-)[^\s)\],;]+)?',
).allMatches(text).map((m) => m[0]!).toList();
Object? _shape(Object? v, [String? key]) {
  if (v is Fields)
    return {for (final e in v.entries) e.key: _shape(e.value, e.key)};
  if (v is List) return [for (final x in v) _shape(x, key)];
  if (v is String &&
      const {
        'hint',
        'title',
        'summary',
        'text',
        'message',
        'description',
        'note',
        'notice',
        'repair',
        'prompt',
        'scenario',
        'acceptance',
        'riskBar',
        'subjectNotice',
        'instructions',
        'red',
        'diffText',
        'guidance',
        'next',
        'review',
        'prerequisite',
        'reason',
        'advice',
      }.contains(key))
    return _args(v);
  return v;
}

Future<Fields> _capture(Scene c) async {
  final s = c.s, id = c.id, out = <String, Object?>{};
  void save(String label, Object? value) {
    out[label] = digest(jsonEncode(_shape(value)));
  }

  Future<void> read(String phase) async {
    final before = c.git.calls, writes = s.store.writes;
    final session = await runPrime(
      codec: s.runner.codec,
      registry: (s.runner as ConfiguredWorkflowRunner).registry,
      store: s.store,
      person: owner,
      personSource: 'explicit',
      json: false,
      session: true,
    );
    expect(utf8.encode(session.out).length, lessThanOrEqualTo(8192));
    save(phase, {
      'show': jsonDecode((await s.run(['show', id])).out),
      'prime': jsonDecode((await s.run(['prime', '--person', owner])).out),
      'session': _args(session.out),
      for (final who in [null, owner, 'pat']) ...{
        'next:$who': jsonDecode(
          (await s.run([
            'next',
            if (who != null) ...['--person', who],
          ])).out,
        ),
        'plain:$who': _args(
          (await s.run([
            'next',
            if (who != null) ...['--person', who],
          ], json: false)).out,
        ),
      },
    });
    expect(c.git.calls, before);
    expect(s.store.writes, writes);
  }

  await read('open');
  checkout(c, other, {spec: assertion});
  save('lock', data(await lockFiles(c)));
  await read('ready');
  await s.write('start', first, agent: 'maker');
  final hint = await s.write(
    'finish',
    first,
    agent: 'maker',
    reason: 'Printed',
  );
  save('hint', data(hint));
  await read('waiting');
  checkout(c, candidate, {spec: assertion});
  save('submit', data(await c.submit()));
  await read('review');
  save('packet', [await c.packet(), await c.packet('correctness')]);
  final before = s.snapshot();
  final bad = await c.verdict(input: c.envelope(roles: []), code: 1);
  save('bad', jsonDecode(bad.out));
  expect(s.snapshot(), before);
  final retune = layer(
    '  - {op: set, path: "reviewCycles.code.rounds", value: 1}\n  - {op: set, path: "reviewers[id=performance].attachments[id=story-v3].rank", value: 1}\n  - {op: set, path: "reviewers[id=security].attachments[id=change-v1].rank", value: 1}',
  );
  await reopen(c, patches: [retune]);
  save('pinnedPacket', await c.packet('correctness'));
  save('request', data(await c.verdict(request: true, findings: [issue()])));
  await read('fixing');
  checkout(
    c,
    fix,
    {spec: assertion},
    code: 'caller();\nfixed();\n',
    parent: candidate,
  );
  save('resubmit', data(await c.submit()));
  await read('again');
  save('againPacket', await c.packet('correctness'));
  save(
    'pass',
    data(await c.verdict(decisions: [decision('1.correctness.1', 'resolved')])),
  );
  await read('passed');
  save(
    'finish',
    data(
      await c.finish(input: {...c.evidence(), 'candidate': fix, 'tested': fix}),
    ),
  );
  await reopen(c);
  out['sealed'] = digest(s.snapshot());
  return out;
}

void main() {
  test(
    'plan review keeps its own pin after a tighter patch and reopen',
    () async {
      final s = Project(await loadWorkflow(), [proposal()]);
      await resubmit(s);
      final firstEvent = jsonEncode(history(s.item(planId)).last);
      expect(
        (history(s.item(planId)).last['cyclePolicy'] as Map)['roundLimit'],
        3,
      );
      final firstPacket = await packet(s);
      await verdict(s, request: true, findings: [finding()]);
      s.runner = await loadWorkflow(
        patches: [
          layer('  - {op: set, path: reviewCycles.plan.rounds, value: 1}'),
        ],
      );
      await s.run(['check']);
      await resubmit(s);
      final again = await packet(s);
      expect(again['round'], 2);
      expect(again['submit'], greaterThan(firstPacket['submit'] as int));
      expect(jsonEncode(history(s.item(planId))), contains(firstEvent));
      await verdict(s, decisions: [decision('1.1', 'resolved')]);
      await s.run(['check']);
    },
  );
  test('restore ahead of the fixed review edge retains the known replay refusal', () async {
    const edges = 'transitions[id=change-v1-submit-code].edges';
    final c = await ready();
    await reopen(
      c,
      patches: [
        layer(
          '''  - {op: append, path: "$edges", value: {id: back, from: change-v1-blocked, restoreBeforeBlock: true, loop: work-blocks, gates: [needs-code-acceptance]}}
  - {op: append, path: "$edges", value: {id: send, from: change-v1-blocked, to: change-v1-code-review}}''',
        ),
      ],
    );
    await c.s.write('block', c.id, agent: c.implementer, reason: 'Pause');
    refused(await c.submit(code: 1), 'states.transition');
    expect(c.status, 'blocked');
  });
  test(
    'plan verdict records the renamed evidence, not the command spelling',
    () async {
      final yaml = utf8
          .decode(bundledWorkflowBytes)
          .replaceAll(RegExp(r'\breport\b'), 'scan')
          .replaceFirst(
            'id: plan-v3-pass\n    command: pass',
            'id: plan-v3-pass\n    command: certify',
          );
      final doc = source(yaml, 'default.yaml');
      final s = Project(await loadWorkflow(project: doc), [proposal()]);
      await resubmit(s);
      await s.write(
        'certify',
        planId,
        agent: reviewer,
        args: ['--review', 'audit/1'],
        text: jsonEncode(report(s)),
      );
      final event = history(s.item(planId)).last;
      expect(event, contains('scan'));
      expect(event, isNot(contains('report')));
      s.runner = await loadWorkflow(project: doc);
      await s.run(['check']);
    },
  );
  test('non-create story review honors renamed verdict binding', () async {
    final c = await Scene.open();
    final yaml = utf8
        .decode(bundledWorkflowBytes)
        .replaceFirst(
          'id: story-v2-pass-code\n    command: pass-code',
          'id: story-v2-pass-code\n    command: clear-code',
        );
    final doc = source(yaml, 'default.yaml');
    c.s.runner = await loadWorkflow(project: doc, comparison: c.git);
    await c.submit();
    final packet = await c.packet('correctness');
    expect(packet['candidate'], candidate);
    final action =
        'dandori clear-code ${c.id} --person <reviewer> --revision ${c.s.revision(c.id)} --text-file FILE';
    expect(
      (await c.s.run(['next', '--person', owner], json: false)).out,
      contains(action),
    );
    await c.s.write(
      'clear-code',
      c.id,
      agent: reviewer,
      text: jsonEncode(c.envelope()),
    );
    expect(c.status, 'reviewed');
    expect(c.events.last['action'], 'clear-code');
    c.s.runner = await loadWorkflow(project: doc, comparison: c.git);
    await c.s.run(['check']);
  });
  test('stale and malformed evidence does not publish or change the reviewer options', () async {
    final c = await Scene.open();
    await c.submit();
    final s = c.s;
    final before = await c.packet();
    refused(
      await c.verdict(input: c.envelope()..['revision'] = 'a' * 64, code: 1),
      'code_review.envelope_mismatch',
    );
    refused(
      await c.verdict(input: c.envelope(roles: []), code: 1),
      'code_review.invalid_reports',
    );
    refused(
      await s.write(
        'pass-code',
        c.id,
        agent: reviewer,
        rev: 'f' * 64,
        text: jsonEncode(c.envelope()),
        code: 1,
      ),
      'store.stale_revision',
    );
    expect(await c.packet(), before);
    await c.verdict();
    await c.restart();
  });
  test('ready, post-close and waiting commands agree with the guarded writes', () async {
    final c = await lockScene();
    final s = c.s;
    final priorities = Counts()..bind(c);
    await s.run(['next', '--person', owner]);
    expect(priorities.priorities, hasLength(2));
    expect(priorities.targets, hasLength(1));
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    final counts = Counts()..bind(c);
    final calls = c.git.calls;
    final start =
        'dandori start $first --person $owner --revision ${s.revision(first)}';
    final next = data(await s.run(['next', '--person', owner]));
    expect(next['command'], start);
    expect(next['next'], allOf(contains(start), contains('[--agent AGENT]')));
    expect(counts.activations, hasLength(2));
    expect(counts.folds, 2);
    expect(c.git.calls, calls);
    await s.write('start', first, agent: 'maker');
    final result = data(
      await s.write('finish', first, agent: 'maker', reason: 'Printed'),
    );
    final submit =
        'dandori submit-code $storyId --person $owner --revision ${s.revision(storyId)} --text-file FILE';
    expect((result['parent'] as Map)['command'], submit);
    for (final who in [owner, 'pat']) {
      final text = (await s.run(['next', '--person', who], json: false)).out;
      expect(text, allOf(contains(submit), contains('[--agent AGENT]')));
    }
    checkout(c, candidate, {spec: assertion});
    await c.submit();
    final text = (await s.run(['next', '--person', owner], json: false)).out;
    expect(
      text,
      allOf(
        contains('dandori code-review $storyId --reviewer <role>'),
        contains(
          'dandori pass-code $storyId --person <reviewer> --revision ${s.revision(storyId)} --text-file FILE',
        ),
        contains('[--agent AGENT]'),
      ),
    );
    await c.verdict();
    expect(c.status, 'reviewed');
  });
  for (final change in [false, true])
    test(
      'dfc06d1 ordered review wire and sealed bytes change=$change',
      () async {
        final c = change ? await fixedProposal() : await lockScene();
        if (change) {
          await c.s.write('submit', c.id, agent: author);
          final r = await command(
            c.s.runner,
            c.s.store,
            c.s,
            publish(c),
            text: payload(c),
            split: true,
            nextId: (_) => first,
          );
          expect(r.code, 0, reason: r.out);
        }
        expect(await _capture(c), _main[change ? 1 : 0]);
      },
    );
}

const _main = [
  {
    "open": "f3dc5873628bb1fa704ad4a01113ea5fcda59439296a36010515c6cc2aeab175",
    "lock": "386b9e95ea63143cde9f5dc38ce338dcb52e3fd67ad8ef75bdd3034be6f661d1",
    "ready": "ed744498e9215c44da3d3797a4a40ca144684c52fab636b6163ac08f76b59bda",
    "hint": "97d92180623765c3ef368c9452a0aec49187a9d7c3fe41f74effb18ac2cd6d06",
    "waiting":
        "3f3fbf0651c4795217a68e9e957bca1e26ddc2aab9f3f0f32212bf60ac425485",
    "submit":
        "81d40e6a60323fc60a84711421d3b08c1a8f4905d011355a389bdbabf8373f19",
    "review":
        "54636fc98a3e03aa6b9a226e58da29b69828c435a1fdd69514e13093ae1a2e27",
    "packet":
        "53d4067f8f12b2b5450a61dc39aebc8f56806f2935e826b487c4eb418211e880",
    "bad": "54f9c72fc4d785a50704ab2097c08ccc214bade4bbdb31d51ce9037ab8c87029",
    "pinnedPacket":
        "07bf450cd3959ba5451e0746111f167941ae6e4b4048dbb0ad8ce2795d4d793a",
    "request":
        "9ed7ef00c7c834c0cbdce7978b9dc29be264eb61d548da9b618fcbfff01d7825",
    "fixing":
        "e7508eb4b12019ae4eda03dea36a3df22a949c8a84cd880b812f46e4267ded8e",
    "resubmit":
        "2d642bcc41aec5f5c81e11e860e964f23761ecb92c578d6c8bc2d263a0d3160e",
    "again": "a79fcf061be6dd9a224a4da390d89f55c27e6c783e9ba36ec6a81f4c60a14179",
    "againPacket":
        "a92da27c362907c99276be88c6644c3c4293cb581389082e42ed950103829cbe",
    "pass": "0e82fd7a30735abfc2eda19ad4c941429281f8d01837187abf05ca3c6e006302",
    "passed":
        "b1fe5d4a1efd9cbf7192d6b222824b5476057d69b554c4e25c13f1ff76a26b02",
    "finish":
        "ba85125f21c8ae6fe570924d05a13a92b89f2262df4401c85ac58ea2850845e7",
    "sealed":
        "27e669200bf847658969ce47154c3860aa2d2b0165ee833bc7577846cbb6b2a3",
  },
  {
    "open": "3a74a969ca8b64f38f22a02162cf4bad53887c35ebfd17977da4fb60cdca01fc",
    "lock": "dd7bc0f3648d9adc8ad6ee4c762e8e43d6232b48f461e742683596f50ed4cef3",
    "ready": "61ffe343b9eb1ad223c464fbd678b437252c7d8dd2417e00fd7bd1abac963bfe",
    "hint": "8e45eaef769ba4d2c4011b7cf24d550fd1295c6ce61513a08574b168503edf94",
    "waiting":
        "a42f384eafafa3b25183fc33edd1f894bdf778a8043bfe02be10b06110f8477a",
    "submit":
        "d71f4c8608b38e6306549624fa135d1c23bdecab2f98be9ed5638be0548d5893",
    "review":
        "bdcb19cc92651539ec91b10f58e7c628aa188d75e7e9519ac177f817cd37aa1d",
    "packet":
        "1a63b70dd40eba7bf042bcf9629ca0b3c626286fbf6fb9ec83a21a2416acc226",
    "bad": "fae597b94b16900dc915734cc9aecec9d4a64fdea7b17881916b4495898bbcd0",
    "pinnedPacket":
        "ed5a668d0b6c0ceba54e1fe4df7ded3ea4986655491dd3cd3690a7d0116b2399",
    "request":
        "de0ff7e562e26eddab4c89bf64a83d75fb39f8af8194c827a265030b23114e67",
    "fixing":
        "ea62f1618ecfc53113dd8969d2fe9dfb2afac05f1946db8118694ea89429eb31",
    "resubmit":
        "516a1651a3eab75b7e13c42cd6769239d75f57b188f3db39d25f85b1ad567292",
    "again": "7b8bc780851dcb60df1979207a2158312d94d4c433c0c9237dfdfb5e8b566193",
    "againPacket":
        "e7fd6a219a325bca1aadb76c83fd76202e9e41bb9d3474bc7dbd22dfa8979ade",
    "pass": "7246d53bbebc645cb8354a2accd0cad2b6c7fc6f1d556ebd11a06e8a8acd6fc5",
    "passed":
        "b4a9489ea6d40649b77067fa02f10e94cf189a0276479a3bdc2e2182f0bf96a7",
    "finish":
        "0c0892c046286adabe87932fbcd65ee7d021d81b52ae7176def4b19c52d2445f",
    "sealed":
        "e817205d16c6007b200e95565403ebab94888fcb191d2161e7fb51a05c8bdff1",
  },
];
