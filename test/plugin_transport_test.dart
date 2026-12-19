import 'support/editorial.dart';

void main() {
  for (final fault in [
    'magic',
    'version',
    'banner',
    'duplicate',
    'extra',
    'unknown key',
    'utf8',
    'truncated',
    'oversize',
    'stderr',
    'exit',
    'error',
  ]) {
    test('fail closed without retry: $fault', () async {
      final host = EditorialHost();
      final b = Book(await host.load());
      await b.run(createChapter());
      final before = b.s.snapshot();
      host.fault = fault;
      final failure = await b.move('submit', agent: author, code: 1);
      expect(b.s.snapshot(), before);
      expect(host.children, hasLength(2));
      expect(host.children.last.exit.isCompleted, isTrue);
      expect(host.expire, isNull);
      final error = (jsonDecode(failure.out)['errors'] as List)
          .cast<Fields>()
          .singleWhere((e) => e['provider'] == 'editorial');
      expect(error['method'], 'check');
      expect(
        error['stage'],
        isA<String>().having((s) => s.trim(), 'stage', isNotEmpty),
      );
      expect(failure.out, isNot(contains('Leave town.')));
      expect(
        jsonDecode(failure.out)['errors'].toString(),
        isNot(contains('\u001b')),
      );
      if (['magic', 'version', 'banner'].contains(fault)) {
        expect(host.children.last.input, isEmpty);
      }
    });
  }

  for (final stage in ['handshake hang', 'reply hang']) {
    test('deadline waits for exit and both pipe closures at $stage', () async {
      final host = EditorialHost()..fault = stage;
      final result = expectLater(
        host.load(),
        throwsA(isA<FormatException>()),
      ).whenComplete(() => host.events.add('returned'));
      await host.ready.future;
      host.expire!();
      await host.killed.future;
      expect(host.children.single.exit.isCompleted, isFalse);
      host.releaseExit.complete();
      await result;
      expect(host.expire, isNull);
      expect(host.children.single.inputClosed, isTrue);
      expect(host.events.where((e) => e == 'kill'), hasLength(1));
      expect(host.events, containsAllInOrder(['kill', 'exit', 'returned']));
      for (final stream in ['stdout', 'stderr']) {
        expect(host.events, containsAllInOrder(['$stream closed', 'returned']));
      }
    });
  }

  test('oversized input never reaches an executable', () async {
    final host = EditorialHost();
    final b = Book(await host.load());
    await b.run(
      createChapter(),
      text: chapterBody.replaceFirst('Leave town.', 'é' * 524288),
    );
    await b.move('submit', agent: author, code: 1);
    expect(host.calls, [
      {'method': 'describe'},
    ]);
    expect(host.children.skip(1).every((p) => p.input.isEmpty), isTrue);
  });
}
