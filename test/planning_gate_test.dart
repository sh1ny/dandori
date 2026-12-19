@Tags(['pending'])
library;

import 'support/planning.dart';

void main() {
  for (final ending in ['\n', '\r\n', '']) {
    test(
      'only the exact declared deletion works across a rewrite: ${jsonEncode(ending)}',
      () async {
        final c = await story();
        final before = '$assertion$marker$ending';
        checkout(c, other, {spec: before});
        await lockFiles(c, line: 2);
        await c.complete();
        c.git.trees.remove(other);
        c.git.links.remove(other);
        checkout(c, head, {spec: before});
        await c.submit();
        problem(await c.verdict(code: 1), spec);
        await c.withdraw();
        for (final bad in [
          '$assertion\n',
          '${assertion}skip();',
          assertion.replaceAll('\n', '\r\n'),
        ]) {
          final sha = digest(bad).substring(0, 40);
          checkout(c, sha, {spec: bad});
          final result = await c.submit(code: 1);
          problem(result, spec);
        }
        checkout(c, candidate, {spec: assertion, 'test/extra.dart': 'extra'});
        await c.submit();
        expect(c.s.prompts, isEmpty);
        await c.verdict();
        await c.finish();
        expect(c.status, 'done');
        c.git.trees.clear();
        c.git.blobs.clear();
        await reopen(c);
        await c.s.invalidHistory(
          c.id,
          (events) => events.removeWhere((e) => e['action'] == 'lock-tests'),
        );
      },
    );
  }
  test('compare helpers even outside the diff; recheck candidate, tested tree and HEAD', () async {
    final c = await story();
    final files = {spec: assertion, helper: 'helper();'};
    checkout(c, other, files);
    await lockFiles(
      c,
      input: manifest(
        other,
        files: [
          {'path': helper},
          {'path': spec},
        ],
      ),
    );
    await c.complete();
    final start = fixtureCommit('helper outside diff');
    c.git.add(start, {file: original, spec: assertion, helper: 'wrong'}, []);
    for (final paths in [
      {spec: assertion},
      {spec: assertion, 'test/Helper.dart': 'helper();'},
      {...files, helper: 'wrong'},
    ]) {
      checkout(c, fixtureCommit(paths), paths, parent: start);
      problem(await c.submit(from: start, code: 1), helper);
    }
    for (final mode in ['100755', '120000', '160000']) {
      final sha = fixtureCommit(mode);
      checkout(c, sha, files, parent: start);
      c.git.trees[sha]![helper] = (
        mode: mode,
        object: c.git.trees[sha]![helper]!.object,
      );
      problem(await c.submit(from: start, code: 1), helper);
    }
    checkout(c, candidate, files, parent: start);
    await c.submit(from: start);
    c.git.add(head, {file: changed, ...files, helper: 'lost'}, [candidate]);
    c.git.current = head;
    refused(
      await c.verdict(input: c.envelope(sha: candidate), code: 1),
      'code_review.tree_changed',
    );
    c.git.current = candidate;
    await c.verdict();
    refused(
      await c.finish(input: {...c.evidence(), 'tested': head}, code: 1),
      'code_review.tested_mismatch',
    );
    c.git.current = head;
    refused(await c.finish(code: 1), 'code_review.checkout_mismatch');
    c.git.current = candidate;
    await c.finish();
    expect(c.status, 'done');
  });
  test('a forged expected digest or comparison proof cannot replay', () async {
    final c = await story();
    checkout(c, candidate, {spec: assertion});
    await lockFiles(c);
    await c.complete();
    await c.submit();
    for (final action in ['lock-tests', 'submit-code']) {
      await c.s.invalidHistory(c.id, (events) {
        final i = events.indexWhere((e) => e['action'] == action);
        final encoded = jsonEncode(events[i]);
        if (action == 'lock-tests') {
          expect(encoded, contains(digest(assertion)));
          events[i] = jsonDecode(
            encoded.replaceFirst(digest(assertion), digest('other')),
          ) as Fields;
        } else {
          final report = events[i]['report'] as Fields;
          report['candidate'] = fix;
        }
      });
    }
  });
  test(
    'a live format 2 story still finishes without a fabricated manifest',
    () async {
      final c = await Scene.open();
      await reopen(c);
      await c.submit();
      await c.verdict();
      await c.finish();
      expect(c.events.map((e) => e['action']), isNot(contains('lock-tests')));
    },
  );
}
