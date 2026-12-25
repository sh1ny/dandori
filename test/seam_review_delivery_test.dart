import 'support/guard.dart';
import 'support/seam_lock_output.dart' show lockScene;
import 'support/seam_proposal_output.dart' show fixedProposal;

// Keep argv and commands embedded in human-only fields. Stored events are
// hashed separately, without this prose projection.
Object? _wire(Object? v, [String? key]) {
  if (v is Fields)
    return {for (final e in v.entries) e.key: _wire(e.value, e.key)};
  if (v is List) return [for (final x in v) _wire(x, key)];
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
      }.contains(key)) {
    return RegExp(
      r'''\bdandori(?: [^\s,;()\[\]`]+)+|--[a-z-]+(?: (?!-)[^\s,;()\[\]`]+)?''',
    ).allMatches(v).map((m) => m[0]).toList();
  }
  return v;
}

Future<Scene> _prepared(bool decision) async {
  final c = await lockScene(
    patches: [
      layer(
        '  - {op: set, path: "steps[id=story-v3-review].roundLimit", value: 1}\n'
        '${decision ? '  - {op: set, path: "steps[id=story-v3-review].release", value: story-v3-decision}' : ''}',
      ),
    ],
  );
  checkout(c, other, {spec: assertion});
  await lockFiles(c);
  await c.s.write('start', first, agent: 'maker');
  await c.s.write('finish', first, agent: 'maker', reason: 'Printed');
  checkout(c, candidate, {spec: assertion});
  await c.submit();
  return c;
}

Future<void> _capture(
  Scene c,
  String stage,
  Result result, {
  bool packet = false,
  Map<String, String> policyHashes = const {},
}) async {
  final s = c.s;
  final writes = s.store.writes;
  final output = _wire({
    'action': jsonDecode(result.out),
    for (final cmd in [
      ['show', c.id],
      ['next', '--person', owner],
      ['prime', '--person', owner],
    ])
      cmd.first: jsonDecode((await s.run(cmd)).out),
    if (packet) 'choices': await c.packet(),
    if (packet) 'packet': await c.packet('correctness'),
  });
  expect(s.store.writes, writes);
  var wire = jsonEncode(output);
  var stored = s.snapshot();
  if (policyHashes.isNotEmpty) {
    // A changed source digest also changes the root's metadata seal. Replace
    // only the seal computed from these exact bytes, not whatever is stored.
    final root = document(s.item(c.id));
    final metadata = digest(
      '${root.substring(0, root.indexOf('seal: '))}---\n',
    );
    stored = stored.replaceAll(metadata, '<metadata>');
    for (final entry in policyHashes.entries) {
      wire = wire.replaceAll(entry.key, entry.value);
      stored = stored.replaceAll(entry.key, entry.value);
    }
  }
  expect(digest(wire), _baseline[stage]!.first, reason: '$stage: $wire');
  expect(digest(stored), _baseline[stage]!.last, reason: '$stage: $stored');
}

void main() {
  for (final decision in [false, true]) {
    test(
      decision
          ? 'authorize after batch limit'
          : 'revise into handoff and reassign',
      () async {
        final c = await _prepared(decision);
        if (decision) {
          await _capture(
            c,
            'limit',
            await c.verdict(request: true, findings: [issue()]),
          );
          await _capture(
            c,
            'authorize',
            await c.s.write('authorize-code', c.id, reason: 'Another batch'),
          );
        } else {
          await c.verdict();
          await _capture(c, 'revise', await c.withdraw(passed: true));
          await _capture(c, 'reassign', await c.release());
          c.implementer = 'replacement';
        }
        final again = await c.submit();
        expect(c.submission['batchRound'], 1);
        expect((await c.packet())['round'], 2);
        await _capture(
          c,
          decision ? 'authorized' : 'reassigned',
          again,
          packet: true,
        );
      },
    );
  }
  test('raised approval preview and recorded receipt', () async {
    final c = await fixedProposal();
    final s = c.s;
    await s.write('submit', c.id, agent: author);
    // Label only known source-dependent values, including their occurrences
    // in commands and receipts. Other revisions and proofs stay literal.
    final hashes = {
      digest(utf8.decode(bundledWorkflowBytes)): '<bundle>',
      s.revision(c.id): '<proposal>',
    };
    final released = await command(
      s.runner,
      s.store,
      s,
      publish(c),
      text: payload(c),
      split: true,
      nextId: (_) => first,
    );
    expect(released.code, 0, reason: released.out);
    checkout(c, other, {spec: assertion});
    await lockFiles(c);
    await completeGenerated(c);
    checkout(c, candidate, {
      spec: assertion,
      'lib/count.dart': 'print();\n' * 100,
    });
    await c.submit();
    hashes[s.revision(c.id)] = '<submission>';
    final preview = await s.write('accept', c.id, preview: true);
    final previewRevision = data(preview)['revision'] as String;
    expect(previewRevision, matches(RegExp(r'^[a-f0-9]{64}$')));
    await _capture(
      c,
      'preview',
      preview,
      policyHashes: {...hashes, previewRevision: '<preview>'},
    );
    s.answer = 'accept ${c.id}';
    final receipt = await s.write('accept', c.id);
    expect(previewRevision, digest(s.runner.codec.encode(s.item(c.id))));
    await _capture(
      c,
      'receipt',
      receipt,
      policyHashes: {...hashes, s.revision(c.id): '<receipt>'},
    );
  });
  test('pr-merge keeps the reviewed pass and tested proof', () async {
    final c = await _prepared(false);
    await c.verdict();
    final g = c.git;
    const files = {file: changed, spec: assertion};
    g.add(head, {...files, '.dandori/plans/p-1/plan.md': 'H'}, [candidate]);
    g.current = head;
    g.add(fix, {file: original, spec: assertion}, [base]);
    g.add(merge, files, [fix, head]);
    await _capture(
      c,
      'merge',
      await c.finish(
        input: {
          ...c.evidence(),
          'tested': merge,
          'checkout': 'pr-merge',
          'pr': 34,
          'head': head,
        },
      ),
    );
  });
  test('patch reports first gated edge after fallback', () async {
    const path = 'transitions[id=story-v2-request-code].edges';
    final patch = layer(
      [
        for (final edge in ['handoff', 'decision'])
          '  - {op: remove, path: "$path[id=to-$edge]"}',
        for (final edge in ['handoff', 'decision'])
          '  - {op: append, path: "$path", value: {id: to-$edge, from: story-review, to: ${edge == 'handoff' ? 'story-v2-handoff' : 'owner-decision'}, gates: [code-review-release]}}',
      ].join('\n'),
      'routes.yaml',
    );
    try {
      await loadWorkflow(patches: [patch]);
      fail('Loaded patch');
    } on FormatException catch (e) {
      expect(
        RegExp(r'routes\.yaml:\d+').allMatches(e.message).map((m) => m[0]),
        ['routes.yaml:7', 'routes.yaml:6'],
      );
      expect(e.message, contains('"to-handoff"'));
    }
  });
}

// 9961cea: ordered wire projection, then complete sealed store bytes.
const _baseline = {
  'revise': [
    '2097bcbb401c37bd8d4fae9a85d50e6dfff1982641c6eee6e31d0fdf7e2ee755',
    '047ffa37f38d407d324d80b6c39f24b22c51bbcb818302131ba9920e73b8d831',
  ],
  'reassign': [
    '2856c3945940d8f890eb4957aa3c18df2f5501e341adf8fb778934920c5ce963',
    'b5007d4c7d102f706f26840a0946f3a0316306507ec28b1100f2230604f62cfc',
  ],
  'reassigned': [
    'c909f4f6dc9ee03a9bd66562ed013a19130d8c12133829366adad9b4928442cf',
    'ea9b09f46b61356bee2ca08bc274680914be374129ac1158f36028b2b33e06b1',
  ],
  'limit': [
    'ce9eb4e2d4e97dfeb4d56df611aed54192b2528e220f6b5b75e27201b19994eb',
    '2e77754c898a6d0de4fd61eddda75917241df825e8501c2704f20726cb162466',
  ],
  'authorize': [
    '3632e455bdc1771becef28e65373ef928304d3a0d1455a9513219c1316e8c1b9',
    '22c3bec31210c04aadb8645e7059a99abfc0191a514c76a5fe1582e4f07a49b7',
  ],
  'authorized': [
    '75177e1b4de896abe9068dfc1de90d550be3daea675c6cc164752d39203a3155',
    'dbcf7c2fd83155b40e433f34db1645f626a3dc99a55cbe874b9a4686c0165168',
  ],
  'preview': [
    '60aa1e94b392876b7a2a253a2f943eb58693500c984b09ae51b24b8305312a97',
    'eb069e8ffdee50abdabcc22c37a031a6951b366e5b8543d46209cdd7e84a1383',
  ],
  'receipt': [
    '0c1f75131f42686cfaca98646da0a85df10aa0c06786600cf8ab37d9bf08e8f5',
    'e59e9d2086a725f762d34a644f2e76d9570384a1639fecc1fec5cc3b58d771c9',
  ],
  'merge': [
    '76d51a4925e4cc18d15f6283965a23af60f5b0fc0adfd7552e6eb03b8084d8cc',
    'f8314c77cf5891caaef62ca2cac2e0839eac359ca512b338f84cbf8ac6632e0e',
  ],
};
