import 'dart:async';

import 'package:dandori/src/cli.dart' show runCli;

import 'support/compiled.dart';
import 'support/skill_pack.dart';

void main() {
  test(
    'mid-root interruption after first skill lands recovers cleanly',
    () async {
      final root = await sandbox();
      final config = await configure(root, skillBook);
      for (final s in bookFiles()) {
        final f = File.fromUri(config.uri.resolve(s.name));
        await f.parent.create(recursive: true);
        await f.writeAsBytes(s.bytes);
      }

      final firstInstalled = File.fromUri(
        root.uri.resolve('.claude/skills/crossing/SKILL.md'),
      );
      final secondInstalled = File.fromUri(
        root.uri.resolve('.claude/skills/proofing/SKILL.md'),
      );
      final args = ['setup', '--agent', 'claude', '--json'];
      final outer = Zone.current;
      var faulted = false;

      final out = StringBuffer();
      final code = await IOOverrides.runZoned(
        () => runCli(
          args,
          workingDirectory: root,
          outSink: out,
          errSink: StringBuffer(),
        ),
        createFile: (p) {
          final norm = p.replaceAll(Platform.pathSeparator, '/');
          if (!faulted &&
              norm.endsWith('/.claude/skills/proofing/SKILL.md') &&
              firstInstalled.existsSync()) {
            faulted = true;
            throw FileSystemException('Crash after first skill landed', p);
          }
          return outer.run(() => File(p));
        },
      );

      expect(faulted, isTrue);
      expect(code, 3);
      expect(firstInstalled.existsSync(), isTrue);
      expect(secondInstalled.existsSync(), isFalse);

      // Next run must recover using the journaled pins rather than refusing
      // crossing/ as an unrelated directory.
      final recoverOut = StringBuffer();
      final recoverCode = await runCli(
        args,
        workingDirectory: root,
        outSink: recoverOut,
        errSink: StringBuffer(),
      );
      expect(recoverCode, 0, reason: recoverOut.toString());
      final recovered =
          (jsonDecode(recoverOut.toString()) as Fields)['data'] as Fields;
      expect(recovered['recoveredRoots'], ['.claude/skills']);
      expect(await firstInstalled.readAsString(), resource('crossing', 'A'));
      expect(await secondInstalled.readAsString(), resource('proofing', 'B'));

      // Mid-update interruption: replace crossing with v2.0.0 and crash before receipt.
      final patch = File.fromUri(root.uri.resolve('team/change.yaml'));
      await patch.parent.create(recursive: true);
      await patch.writeAsBytes(replacement('2.0.0', 'C').bytes);
      final patchSkill = File.fromUri(
        root.uri.resolve('team/crossing/SKILL.md'),
      );
      await patchSkill.parent.create(recursive: true);
      await patchSkill.writeAsString(resource('crossing', 'C'));

      final updateArgs = [...args, '--patch', patch.path];
      var updateFaulted = false;
      final updateOut = StringBuffer();
      final updateCode = await IOOverrides.runZoned(
        () => runCli(
          updateArgs,
          workingDirectory: root,
          outSink: updateOut,
          errSink: StringBuffer(),
        ),
        createFile: (p) {
          final norm = p.replaceAll(Platform.pathSeparator, '/');
          if (!updateFaulted &&
              norm.endsWith('/.claude/skills/.dandori-skills-receipt.json') &&
              firstInstalled.readAsStringSync() == resource('crossing', 'C')) {
            updateFaulted = true;
            throw FileSystemException('Crash before receipt update', p);
          }
          return outer.run(() => File(p));
        },
      );
      expect(updateFaulted, isTrue);
      expect(updateCode, 3);

      // Recovery after mid-update crash must succeed, not report new bytes as local edits.
      final resumeOut = StringBuffer();
      final resumeCode = await runCli(
        updateArgs,
        workingDirectory: root,
        outSink: resumeOut,
        errSink: StringBuffer(),
      );
      expect(resumeCode, 0, reason: resumeOut.toString());
      final resumed =
          (jsonDecode(resumeOut.toString()) as Fields)['data'] as Fields;
      expect(resumed['recoveredRoots'], ['.claude/skills']);
      expect(await firstInstalled.readAsString(), resource('crossing', 'C'));
    },
  );

  test('journaled root still refuses a file matching no pin', () async {
    final root = await sandbox();
    final config = await configure(root, skillBook);
    for (final s in bookFiles()) {
      final f = File.fromUri(config.uri.resolve(s.name));
      await f.parent.create(recursive: true);
      await f.writeAsBytes(s.bytes);
    }
    final firstInstalled = File.fromUri(
      root.uri.resolve('.claude/skills/crossing/SKILL.md'),
    );
    final args = ['setup', '--agent', 'claude', '--json'];
    final outer = Zone.current;
    var faulted = false;
    final code = await IOOverrides.runZoned(
      () => runCli(
        args,
        workingDirectory: root,
        outSink: StringBuffer(),
        errSink: StringBuffer(),
      ),
      createFile: (p) {
        final norm = p.replaceAll(Platform.pathSeparator, '/');
        if (!faulted &&
            norm.endsWith('/.claude/skills/proofing/SKILL.md') &&
            firstInstalled.existsSync()) {
          faulted = true;
          throw FileSystemException('Crash after first skill landed', p);
        }
        return outer.run(() => File(p));
      },
    );
    expect(code, 3);
    await firstInstalled.writeAsString('user-authored content');
    final retryCode = await runCli(
      args,
      workingDirectory: root,
      outSink: StringBuffer(),
      errSink: StringBuffer(),
    );
    expect(retryCode, 1);
    expect(await firstInstalled.readAsString(), 'user-authored content');
  });
}
