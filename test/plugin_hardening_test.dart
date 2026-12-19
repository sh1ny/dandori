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

    final resolvedOuter = await outer.resolveSymbolicLinks();
    final resolved = defaultPluginWorkingDirectory(
      projectRoot: projectDir.path,
      tempDir: innerTemp,
    );
    expect(isPathWithinDirectory(resolved, projectDir.path), isFalse);
    expect(await FileSystemEntity.identical(resolved, resolvedOuter), isTrue);

    final host = _RecordingHost();
    final handlers = await resolveAndDescribePlugins(
      requiredProviders: const ['editorial'],
      grants: grants,
      host: host,
      projectRoot: projectDir.path,
      tempDir: innerTemp,
    );
    final check = handlers.singleWhere((h) => h.name == 'editorial.dirty');
    await check.invoke({'marker': 'FIXME'}, const {});
    expect(host.workingDirectories, hasLength(2));
    for (final cwd in host.workingDirectories) {
      expect(isPathWithinDirectory(cwd, projectDir.path), isFalse);
      expect(await FileSystemEntity.identical(cwd, resolvedOuter), isTrue);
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
