import 'support/publishing.dart';

void main() {
  test('resolve scalars before any YAML 1.1 coercions', () {
    final parsed = parseWorkflowYaml(
      source('''values: [yes, false, true, null, 0, -42, 012, 1.0, 2026-12-19, "true", '42', "!ready"]
steps:
  - id: write # comment
    label: "a: b # c"
'''),
    );
    expect(parsed['values'], [
      'yes',
      false,
      true,
      null,
      0,
      -42,
      '012',
      '1.0',
      '2026-12-19',
      'true',
      '42',
      '!ready',
    ]);
    expect(parsed['steps'], [
      {'id': 'write', 'label': 'a: b # c'},
    ]);
  });
  for (final bad in [
    'key:',
    'key: !custom word',
    'key: !!str 2',
    'key: &x text',
    'key: *missing',
    'key: {<<: {name: x}}',
    'key: [one, , two]',
    'false: value',
    '2: value',
    'a: 1\na: 2',
    r'outer: {a: one, "\u0061": two}',
    '%YAML 1.2\n---\nx: 1',
    'a: 1\n---\nb: 2',
    'a: [1, 2',
  ]) {
    test('reject $bad', () {
      expect(() => parseWorkflowYaml(source(bad)), throwsA(invalidDefinition));
    });
  }
  test('bound bytes before decoding and nesting before recursion', () {
    for (final input in [
      (name: 'bad.yaml', bytes: [0xff]),
      source('x: ${'é' * 524288}'),
      source('x: ${'[' * 65}0${']' * 65}'),
    ]) {
      expect(() => parseWorkflowYaml(input), throwsA(invalidDefinition));
    }
    expect(
      parseWorkflowYaml(source('x: ${'a' * (1048576 - 3)}'))['x'],
      hasLength(1048576 - 3),
    );
  });
}
