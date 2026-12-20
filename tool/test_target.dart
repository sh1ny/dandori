import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dandori/dandori.dart';
import 'package:dandori/src/configuration.dart'
    show WorkflowComposer, composeEffectiveWorkflow;
import 'package:dandori/src/setup.dart' show collectDiskSkillResources;
import 'package:dandori/src/store.dart' show MarkdownStore;
import 'package:dandori/src/test_lock.dart' show validateTestLockPath;

import 'ci_suites.dart';

/// Return the arguments after 'dart test', or throw a FormatException.
List<String> testArguments(
  List<String> targets, {
  required bool all,
  required String? ci,
}) {
  if (all) {
    if (ci != 'true') {
      throw const FormatException(
        'The full test suite may run only when CI=true.',
      );
    }
    if (targets.isNotEmpty) {
      throw FormatException(
        'test-all does not accept target arguments: ${targets.join(' ')}',
      );
    }
    return const [];
  }

  if (targets.isEmpty) {
    throw const FormatException(
      'Specify one Dart test file, --name <filter>, or --tags <tag>.',
    );
  }

  if (targets.length == 1) {
    final target = targets.single;
    if (_isSingleTestFile(target)) {
      return List<String>.unmodifiable(targets);
    }
    throw FormatException(
      'Expected one Dart test file, got "$target". '
      'Pass one .dart file, --name <filter>, or --tags <tag>.',
    );
  }

  if (targets.length == 2 &&
      (targets[0] == '--name' || targets[0] == '--tags')) {
    if (targets[1].trim().isEmpty) {
      throw FormatException('${targets[0]} requires a nonblank value.');
    }
    return List<String>.unmodifiable(targets);
  }

  throw const FormatException(
    'Pass exactly one Dart test file, --name <filter>, or --tags <tag>.',
  );
}

bool _isSingleTestFile(String value) {
  if (value.trim().isEmpty || value.startsWith('-')) {
    return false;
  }
  if (value.endsWith('/') || value.endsWith(r'\')) {
    return false;
  }
  if (!value.endsWith('.dart')) {
    return false;
  }
  final slash = value.lastIndexOf('/');
  final backslash = value.lastIndexOf(r'\');
  final separator = slash > backslash ? slash : backslash;
  final basename = separator == -1 ? value : value.substring(separator + 1);
  return basename.length > '.dart'.length;
}

/// Recursively discovers regular `*_test.dart` files under `<root>/test/`,
/// rejecting symbolic links, non-regular entries, traversal, and case aliases.
List<String> discoverTestSuites(String rootPath) {
  final rootDir = Directory(rootPath).absolute;
  final testDir = Directory.fromUri(rootDir.uri.resolve('test'));
  final testDirType = FileSystemEntity.typeSync(
    testDir.path,
    followLinks: false,
  );
  if (testDirType != FileSystemEntityType.directory) {
    throw FormatException(
      'Expected regular directory "test" under "$rootPath" (found $testDirType).',
    );
  }

  final suites = <String>[];
  final seenLower = <String, String>{};
  final stack = <({Directory dir, String prefix})>[
    (dir: testDir, prefix: 'test'),
  ];

  while (stack.isNotEmpty) {
    final current = stack.removeLast();
    final entries = current.dir.listSync(recursive: false, followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entries) {
      final rawPath = entity.path;
      final normalized = rawPath.replaceAll('\\', '/');
      final trimmed = normalized.endsWith('/')
          ? normalized.substring(0, normalized.length - 1)
          : normalized;
      final slash = trimmed.lastIndexOf('/');
      final name = slash == -1 ? trimmed : trimmed.substring(slash + 1);
      final relPath = '${current.prefix}/$name';
      final lower = relPath.toLowerCase();
      final prior = seenLower[lower];
      if (prior != null) {
        throw FormatException(
          'Case collision in test/ inventory between "$prior" and "$relPath".',
        );
      }
      seenLower[lower] = relPath;

      final type = FileSystemEntity.typeSync(rawPath, followLinks: false);
      if (type == FileSystemEntityType.link) {
        throw FormatException(
          'Symbolic link "$relPath" is not allowed in test/ inventory.',
        );
      }
      if (type == FileSystemEntityType.directory) {
        stack.add((dir: Directory(rawPath), prefix: relPath));
      } else if (type == FileSystemEntityType.file) {
        if (name.endsWith('_test.dart')) {
          final pathErr = validateTestLockPath(relPath, 'test');
          if (pathErr != null) {
            throw FormatException('Unsafe test path "$relPath": $pathErr');
          }
          suites.add(relPath);
        }
      } else {
        throw FormatException(
          'Unsupported filesystem entry "$relPath" ($type) in test/ inventory.',
        );
      }
    }
  }

  suites.sort();
  return List<String>.unmodifiable(suites);
}

Future<WorkflowSource?> _readProjectWorkflow(String rootPath) async {
  final dandoriDir = Directory.fromUri(
    Directory(rootPath).absolute.uri.resolve('.dandori'),
  );
  final dirType = FileSystemEntity.typeSync(
    dandoriDir.path,
    followLinks: false,
  );
  if (dirType == FileSystemEntityType.notFound) {
    return null;
  }
  if (dirType != FileSystemEntityType.directory) {
    throw FormatException(
      'Expected regular ".dandori" directory under "$rootPath" (found $dirType).',
    );
  }
  final workflowFile = File.fromUri(dandoriDir.uri.resolve('workflow.yaml'));
  final fileType = FileSystemEntity.typeSync(
    workflowFile.path,
    followLinks: false,
  );
  if (fileType == FileSystemEntityType.notFound) {
    return null;
  }
  if (fileType != FileSystemEntityType.file) {
    throw FormatException(
      'Expected regular file ".dandori/workflow.yaml" under "$rootPath" (found $fileType).',
    );
  }
  final bytes = await workflowFile.readAsBytes();
  return (name: workflowFile.path, bytes: bytes);
}

/// Verifies that every file under `<root>/.dandori/` (excluding `.dandori/.lock`)
/// in the working tree matches the committed tree at [checkout] byte-for-byte,
/// with no modified, added, deleted, or symlinked store files.
Future<void> verifyCommittedStoreMatchesWorkingTree({
  required String rootPath,
  required ComparisonSource source,
  required String checkout,
}) async {
  final rootDir = Directory(rootPath).absolute;
  final dandoriDir = Directory.fromUri(rootDir.uri.resolve('.dandori'));
  final dirType = FileSystemEntity.typeSync(
    dandoriDir.path,
    followLinks: false,
  );
  if (dirType != FileSystemEntityType.directory) {
    throw FormatException(
      'Expected regular ".dandori" directory under "$rootPath" (found $dirType).',
    );
  }

  final workingFiles = <String, File>{};
  final stack = <({Directory dir, String prefix})>[
    (dir: dandoriDir, prefix: '.dandori'),
  ];
  while (stack.isNotEmpty) {
    final current = stack.removeLast();
    final entries = current.dir.listSync(recursive: false, followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entries) {
      final rawPath = entity.path;
      final normalized = rawPath.replaceAll('\\', '/');
      final trimmed = normalized.endsWith('/')
          ? normalized.substring(0, normalized.length - 1)
          : normalized;
      final slash = trimmed.lastIndexOf('/');
      final name = slash == -1 ? trimmed : trimmed.substring(slash + 1);
      final relPath = '${current.prefix}/$name';
      if (relPath == '.dandori/.lock') continue;

      final type = FileSystemEntity.typeSync(rawPath, followLinks: false);
      if (type == FileSystemEntityType.link) {
        throw FormatException(
          'Symbolic link "$relPath" is not allowed in ".dandori" store.',
        );
      }
      if (type == FileSystemEntityType.directory) {
        stack.add((dir: Directory(rawPath), prefix: relPath));
      } else if (type == FileSystemEntityType.file) {
        workingFiles[relPath] = File(rawPath);
      } else {
        throw FormatException(
          'Unsupported filesystem entry "$relPath" ($type) in ".dandori" store.',
        );
      }
    }
  }

  final committedTree = await source.tree(checkout);
  final committedStoreEntries = <String, TreeEntry>{};
  for (final entry in committedTree.entries) {
    if (!entry.key.startsWith('.dandori/') || entry.key == '.dandori/.lock') {
      continue;
    }
    if (entry.value.mode != '100644' && entry.value.mode != '100755') {
      throw FormatException(
        'Committed store path "${entry.key}" has non-regular mode "${entry.value.mode}" in "$checkout".',
      );
    }
    committedStoreEntries[entry.key] = entry.value;
  }

  for (final relPath in workingFiles.keys) {
    if (!committedStoreEntries.containsKey(relPath)) {
      throw FormatException(
        'Uncommitted store file "$relPath" is not present in checkout "$checkout".',
      );
    }
  }
  final blobDigestCache = <String, String>{};
  for (final entry in committedStoreEntries.entries) {
    final workingFile = workingFiles[entry.key];
    if (workingFile == null) {
      throw FormatException(
        'Committed store file "${entry.key}" is missing from the working tree.',
      );
    }
    final oid = entry.value.object;
    var committedDigest = blobDigestCache[oid];
    if (committedDigest == null) {
      committedDigest = sha256.convert(await source.blob(oid)).toString();
      blobDigestCache[oid] = committedDigest;
    }
    final workingDigest = sha256
        .convert(await workingFile.readAsBytes())
        .toString();
    if (workingDigest != committedDigest) {
      throw FormatException(
        'Working store file "${entry.key}" differs from committed checkout "$checkout".',
      );
    }
  }
}

void _appendStepSummary(String? summaryPath, String content) {
  final trimmed = summaryPath?.trim();
  if (trimmed == null || trimmed.isEmpty) return;
  final file = File(trimmed);
  var prefix = '';
  if (file.existsSync()) {
    final existing = file.readAsStringSync();
    if (existing.isNotEmpty && !existing.endsWith('\n')) {
      prefix = '\n';
    }
  }
  final suffix = content.endsWith('\n') ? '' : '\n';
  file.writeAsStringSync('$prefix$content$suffix', mode: FileMode.append);
}

Future<ConfiguredWorkflow> loadCiWorkflow(
  String root,
  ComparisonSource source, {
  WorkflowComposer compose = composeEffectiveWorkflow,
}) async {
  final projectSource = await _readProjectWorkflow(root);
  final diskResources = await collectDiskSkillResources(
    project: projectSource,
    projectDiskPath: projectSource?.name,
    patches: const [],
  );
  return loadWorkflow(
    project: projectSource,
    comparison: source,
    resources: diskResources,
    projectRoot: root,
  );
}

Future<void> main(List<String> args) async {
  if (args.isEmpty || (args.first != 'local' && args.first != 'all')) {
    stderr.writeln('Usage: dart run tool/test_target.dart <local|all> [args]');
    exitCode = 2;
    return;
  }

  final all = args.first == 'all';
  final List<String> forwarded;
  try {
    forwarded = testArguments(
      args.sublist(1),
      all: all,
      ci: Platform.environment['CI'],
    );
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 2;
    return;
  }

  if (!all) {
    if (forwarded.length == 1 && Directory(forwarded.single).existsSync()) {
      stderr.writeln(
        'Expected a Dart test file, got directory "${forwarded.single}".',
      );
      exitCode = 2;
      return;
    }
    final process = await Process.start(Platform.resolvedExecutable, [
      'test',
      ...forwarded,
    ], mode: ProcessStartMode.inheritStdio);
    exitCode = await process.exitCode;
    return;
  }

  final root = Directory.current.absolute.path;
  final ComparisonSource source = gitComparison(root);
  final expectedCheckout = Platform.environment['DANDORI_CI_CHECKOUT_SHA']
      ?.trim();
  final ConfiguredWorkflow configured;
  final List<String> discovered;
  try {
    if (expectedCheckout == null || expectedCheckout.isEmpty) {
      throw const FormatException('Missing DANDORI_CI_CHECKOUT_SHA.');
    }
    await verifyCommittedStoreMatchesWorkingTree(
      rootPath: root,
      source: source,
      checkout: expectedCheckout,
    );
    configured = await loadCiWorkflow(root, source);
    discovered = discoverTestSuites(root);
  } catch (error) {
    stderr.writeln('CI test runner preflight failed: $error');
    exitCode = 1;
    return;
  }

  final store = MarkdownStore(root, codec: configured.codec);
  final summaryPath = Platform.environment['GITHUB_STEP_SUMMARY'];
  exitCode = await runCiSuites(
    store: store,
    codec: configured.codec,
    source: source,
    environment: Platform.environment,
    discovered: discovered,
    launch: (paths) async {
      final process = await Process.start(
        Platform.resolvedExecutable,
        ['test', ...paths],
        workingDirectory: root,
        mode: ProcessStartMode.inheritStdio,
      );
      return await process.exitCode;
    },
    report: (message) {
      stdout.writeln(message);
      _appendStepSummary(summaryPath, message);
    },
  );
}
