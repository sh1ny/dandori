@Timeout(Duration(minutes: 5))
library;

import 'support/compiled.dart';
import 'support/planning.dart';

void main() {
  test('installed JSON drives both complete verdicts and local edits survive setup', () async {
    final root = await sandbox();
    final args = [
      'setup',
      '--root',
      root.path,
      '--agent',
      'claude',
      '--agent',
      'codex',
    ];
    await standalone(root, args);
    File example(String dir, String name) => File.fromUri(
      root.uri.resolve('$dir/skills/dandori-code-review/$name.json'),
    );
    for (final request in [false, true]) {
      final action = request ? 'request-code' : 'pass-code';
      final c = await ready();
      await c.submit();
      final raw = await example('.claude', action).readAsString();
      expect(await example('.agents', action).readAsString(), raw);
      final payload = jsonDecode(raw) as Fields;
      final reports = rows(payload, 'reports');
      for (final map in [payload, ...reports]) {
        for (final key in ['id', 'revision', 'submit', 'round', 'candidate']) {
          expect(map, contains(key));
        }
        map['id'] = c.id;
        map['revision'] = c.s.revision(c.id);
        map['submit'] =
            c.events.lastIndexWhere((e) => e['action'] == 'submit-code') + 1;
        map['round'] = 1;
        map['candidate'] = candidate;
      }
      final role = reports.single;
      role['person'] = owner;
      role['agent'] = reviewer;
      final findings = rows(role, 'findings');
      if (request) {
        findings.single['at'] = issue()['at'];
      } else {
        expect(findings, isEmpty);
      }
      await c.verdict(request: request, input: payload);
      expect(c.status, request ? 'fixing' : 'reviewed');
      expect(c.events.last['action'], action);
      if (request)
        expect(
          jsonEncode(c.events.last),
          contains(jsonEncode(findings.single['effect'])),
        );
      await reopen(c);
    }
    final modified = example('.claude', 'pass-code');
    await modified.writeAsString('{}');
    await standalone(root, args, code: 1);
    expect(await modified.readAsString(), '{}');
  }, skip: Platform.environment['CI'] != 'true');
}
