import 'dart:convert';
import 'dart:io';

import 'package:dandori/src/cli.dart';
import 'package:dandori/src/engine.dart';
import 'package:dandori/src/store.dart';

import 'support/session.dart';

class _ThrowingStore implements Store {
  _ThrowingStore(this.error);

  final Object error;

  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) async => throw error;
}

void main() {
  test('extractRootFlag preserves --root inside another option value', () {
    final extracted = extractRootFlag([
      'create',
      '--root',
      '/virtual/project',
      '--kind',
      'plan',
      '--summary',
      '--root',
      '--person',
      'alex',
      '--text-file',
      '-',
    ]);
    expect(extracted.error, isNull);
    expect(extracted.root, '/virtual/project');
    expect(extracted.forwarded, [
      'create',
      '--kind',
      'plan',
      '--summary',
      '--root',
      '--person',
      'alex',
      '--text-file',
      '-',
    ]);

    final reasonValue = extractRootFlag([
      'drop',
      planId,
      '--person',
      'alex',
      '--revision',
      'rev',
      '--reason',
      '--root',
    ]);
    expect(reasonValue.error, isNull);
    expect(reasonValue.root, isNull);
    expect(reasonValue.forwarded, [
      'drop',
      planId,
      '--person',
      'alex',
      '--revision',
      'rev',
      '--reason',
      '--root',
    ]);

    expect(
      engineValueOptions(defaultWorkflow),
      containsAll(['summary', 'reason', 'review', 'depends', 'design']),
    );
  });

  test('runDandori handles StaleRevisionException without catching FormatException', () async {
    final stale = await runDandori(
      ['check', '--json'],
      store: _ThrowingStore(
        const StaleRevisionException('stale rev', location: planId),
      ),
      now: () => DateTime.utc(2028, 3, 1),
      terminal: Session(),
      readText: (_) async => const [],
    );
    expect(stale.code, 1);
    final decoded = jsonDecode(stale.out) as Map<String, Object?>;
    final errors = (decoded['errors'] as List).cast<Map<String, Object?>>();
    expect(errors.first['rule'], 'store.stale_revision');

    await expectLater(
      runDandori(
        ['check', '--json'],
        store: _ThrowingStore(const FormatException('unrelated format error')),
        now: () => DateTime.utc(2028, 3, 1),
        terminal: Session(),
        readText: (_) async => const [],
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'runCli catches unexpected exceptions with documented exit codes',
    () async {
      final out1 = StringBuffer();
      final err1 = StringBuffer();
      final code1 = await runCli(
        ['check', '--root', '/virtual/project'],
        terminal: Session(),
        openStore: (_) => _ThrowingStore(StateError('boom')),
        outSink: out1,
        errSink: err1,
      );
      expect(code1, 1);
      expect(out1.toString(), isEmpty);
      expect(err1.toString(), contains('cli.internal_error'));
      expect(err1.toString(), contains('boom'));

      final out3 = StringBuffer();
      final err3 = StringBuffer();
      final code3 = await runCli(
        ['check', '--root', '/virtual/project'],
        terminal: Session(),
        openStore: (_) =>
            _ThrowingStore(const FileSystemException('disk full', '/virtual')),
        outSink: out3,
        errSink: err3,
      );
      expect(code3, 3);
      expect(out3.toString(), isEmpty);
      expect(err3.toString(), contains('store.io'));
      expect(err3.toString(), contains('disk full'));
    },
  );
}
