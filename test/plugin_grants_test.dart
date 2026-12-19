import 'support/editorial.dart';

void main() {
  test('no checkout-selected program or relative grant may launch', () async {
    for (final (yaml, mapping) in [
      (editorial, <String, String>{}),
      (editorial, {'editorial': './checkout/program'}),
      (
        editorial.replaceFirst(
          '{id: editorial}',
          '{id: editorial, executable: bad}',
        ),
        grants,
      ),
      (
        editorial.replaceFirst(
          '  - {id: editorial}',
          '  - {id: editorial}\n  - {id: editorial}',
        ),
        grants,
      ),
    ]) {
      final host = EditorialHost();
      await expectLater(
        host.load(yaml: yaml, mapping: mapping),
        throwsA(isA<FormatException>()),
      );
      expect(host.launches, isEmpty);
    }
  });

  test('describe required providers in declaration order; check does not evaluate them', () async {
    final host = EditorialHost();
    final yaml = editorial.replaceFirst(
      '  - {id: editorial}',
      '  - {id: editorial}\n  - {id: spelling}',
    );
    host.response = (request) =>
        description(host.calls.length == 1 ? 'editorial' : 'spelling');
    final runner = await host.load(
      yaml: yaml,
      mapping: {
        'unused': '$toolPath-unused',
        'spelling': '$toolPath-second',
        ...grants,
      },
    );
    await Book(runner).run(['check']);
    expect(host.launches, [toolPath, '$toolPath-second']);
    expect(host.calls, [
      {'method': 'describe'},
      {'method': 'describe'},
    ]);
  });

  for (final (label, original, replacement) in [
    ('unknown check', 'editorial.dirty', 'editorial.missing'),
    ('unknown action', 'editorial.stamp', 'editorial.missing'),
    ('wrong kind', 'editorial.stamp', 'editorial.dirty'),
    ('double negation', '!editorial.dirty', '!!editorial.dirty'),
    ('bad parameter type', 'marker: FIXME', 'marker: 42'),
    ('missing parameter', 'marker: FIXME', ''),
    ('extra parameter', 'marker: FIXME', 'marker: FIXME, other: 1'),
    ('replay binding', 'on: transition', 'on: replay'),
    ('undeclared section', 'sections: [notes]', 'sections: [story]'),
  ]) {
    test('reject $label before any live call', () async {
      final host = EditorialHost();
      await expectLater(
        host.load(yaml: editorial.replaceFirst(original, replacement)),
        throwsA(invalidDefinition),
      );
      expect(host.calls.where((c) => c['method'] != 'describe'), isEmpty);
    });
  }

  for (final fault in ['identity', 'duplicate', 'schema', 'extra']) {
    test('reject malformed description: $fault', () async {
      final host = EditorialHost();
      host.response = (_) {
        final d = description();
        final checks = d['checks'] as List;
        if (fault == 'identity') d['id'] = 'another';
        if (fault == 'duplicate') checks.add(checks.first);
        if (fault == 'schema')
          checks.first['params']['marker']['type'] = 'expression';
        if (fault == 'extra') d['command'] = 'other';
        return d;
      };
      await expectLater(host.load(), throwsA(isA<FormatException>()));
      expect(host.children, hasLength(1));
    });
  }
}
