import 'support/triage.dart';

void main() {
  test('custom workflow triage uses declared levels, triggers, and profile without default names', () async {
    const customYaml = '''
schema: 1
type: workflow
id: custom-triage
formatVersion: 1
levels:
  - {id: minor, rank: 1}
  - {id: moderate, rank: 2}
  - {id: severe, rank: 3}
triageTriggers:
  - {id: io, minimum: moderate}
  - {id: crypto, minimum: severe}
designProfiles:
  - id: custom
    triageBlock: assessment
    lightTier: brief
    fullTier: thorough
    hitAnswers: [applies, unknown]
    clearAnswers: [clear]
    lightBlocks: [overview]
    fullBlocks: [overview, threat-model]
kinds:
  - id: brief
    prefix: b
    root: true
    children: []
    createFormat: 1
    formats:
      - id: brief-v1
        format: 1
        initial: brief-draft
        hasOwner: true
        designProfile: custom
        sections:
          - {id: design, name: Design, shape: designBlocks}
steps:
  - {id: brief-draft, formatRef: brief-v1, status: draft}
  - {id: brief-done, formatRef: brief-v1, status: done, terminal: true, role: done}
transitions:
  - id: brief-finish
    command: finish
    actor: owner
    edges:
      - {id: to-done, from: brief-draft, to: brief-done}
''';
    final configured = await loadWorkflow(
      project: (name: 'custom.yaml', bytes: utf8.encode(customYaml)),
    );
    final s = Project(configured);
    const lightBody = '''# Custom brief

## Design

### [assessment] Scope

io: clear | new:lib/io.dart | No I/O | pipe in reason allowed
crypto: clear | lib/app.dart:1 | No crypto

### [overview] Summary

Light overview.
''';
    final lightRes = await s.run([
      'create',
      '--kind',
      'brief',
      '--person',
      owner,
      '--summary',
      'Light custom',
      '--text-file',
      '-',
    ], text: lightBody);
    final lightId = data(lightRes)['id'] as String;
    final lightView = data(await s.run(['show', lightId]));
    expect(lightView['tier'], 'brief');
    expect(lightView['risk'], 'minor');

    const fullMissing = '''# Custom brief

## Design

### [assessment] Scope

io: applies | new:lib/io.dart | Adds disk I/O
crypto: clear | lib/app.dart:1 | No crypto

### [overview] Summary

Missing threat model.
''';
    await s.run(
      [
        'create',
        '--kind',
        'brief',
        '--person',
        owner,
        '--summary',
        'Invalid full',
        '--text-file',
        '-',
      ],
      text: fullMissing,
      code: 1,
    );

    const fullValid = '''# Custom brief

## Design

### [assessment] Scope

io: clear | lib/io.dart:1 | No I/O
crypto: unknown | new:lib/sign.dart | Might touch signatures

### [overview] Summary

Full overview.

### [threat-model] Threats

Key handling.
''';
    final fullRes = await s.run([
      'create',
      '--kind',
      'brief',
      '--person',
      owner,
      '--summary',
      'Full custom',
      '--text-file',
      '-',
    ], text: fullValid);
    final fullId = data(fullRes)['id'] as String;
    final fullView = data(await s.run(['show', fullId]));
    expect(fullView['tier'], 'thorough');
    expect(fullView['risk'], 'severe');
    // Default answer words are rejected when the profile renames them.
    const defaultWordBody = '''# Custom brief

## Design

### [assessment] Scope

io: no | lib/io.dart:1 | Default word rejected
crypto: no | lib/app.dart:1 | Default word rejected

### [overview] Summary

Should fail.
''';
    await s.run(
      [
        'create',
        '--kind',
        'brief',
        '--person',
        owner,
        '--summary',
        'Default words rejected',
        '--text-file',
        '-',
      ],
      text: defaultWordBody,
      code: 1,
    );
    await s.run(['check']);
  });

  test('workflow loader rejects invalid triage declarations', () async {
    for (final patch in [
      '  - {op: append, path: "triageTriggers", value: {id: extra, minimum: missing}}',
      '  - {op: append, path: "levels", value: {id: bad-rank, rank: 2}}',
      '  - {op: append, path: "designProfiles", value: {id: bad-profile, triageBlock: triage, lightBlocks: [context, decisions], fullBlocks: [context]}}',
      '  - {op: append, path: "ratingScales", value: {id: bad-scale, values: [{id: opt, level: missing}]}}',
    ]) {
      await expectLater(
        loadWorkflow(patches: [layer(patch)]),
        throwsA(isA<FormatException>()),
      );
    }
  });
}
