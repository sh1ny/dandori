import 'dart:io';

import 'package:dandori/src/plugin_transport.dart';

import 'support/editorial.dart';

class _RecordingHost extends EditorialHost {
  final workingDirectories = <String>[];

  @override
  Future<PluginProcess> start(
    String executable, {
    required String workingDirectory,
    required Map<String, String> environment,
  }) async {
    workingDirectories.add(workingDirectory);
    return super.start(
      executable,
      workingDirectory: workingDirectory,
      environment: environment,
    );
  }
}

void main() {
  test('plugin working directory falls back outside project when TEMP is inside project', () async {
    final outer = await Directory.systemTemp.createTemp('dandori-plugin-cwd-');
    addTearDown(() async {
      if (await outer.exists()) {
        await outer.delete(recursive: true);
      }
    });
    final projectDir = await Directory.fromUri(outer.uri.resolve('project/'))
        .create();
    final innerTemp = await Directory.fromUri(projectDir.uri.resolve('tmp/'))
        .create();

    final resolved = defaultPluginWorkingDirectory(
      projectRoot: projectDir.path,
      tempDir: innerTemp,
    );
    expect(isPathWithinDirectory(resolved, projectDir.path), isFalse);
    expect(
      await FileSystemEntity.identical(
        resolved,
        await outer.resolveSymbolicLinks(),
      ),
      isTrue,
    );

    final host = _RecordingHost();
    await loadWorkflow(
      project: source(editorial),
      plugins: grants,
      host: host,
      projectRoot: projectDir.path,
    );
    expect(host.workingDirectories, isNotEmpty);
    for (final cwd in host.workingDirectories) {
      expect(isPathWithinDirectory(cwd, projectDir.path), isFalse);
    }
  });

  test(
    'refuses Windows batch script extensions (.bat and .cmd) without launching',
    () async {
      final prefix = Platform.isWindows
          ? r'C:\tools\editorial'
          : '/tools/editorial';
      for (final ext in ['.bat', '.cmd', '.BAT', '.Cmd', '.bat.', '.cmd ']) {
        final candidate = '$prefix$ext';
        expect(isValidAbsolutePluginPath(candidate), isFalse);
        final host = EditorialHost();
        await expectLater(
          loadWorkflow(
            project: source(editorial),
            plugins: {'editorial': candidate},
            host: host,
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(contains('editorial'), contains('.bat/.cmd')),
            ),
          ),
        );
        expect(host.launches, isEmpty);
      }
    },
  );
}
