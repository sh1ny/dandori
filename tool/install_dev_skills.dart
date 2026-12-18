import 'dart:convert';
import 'dart:io' as io;

import 'package:crypto/crypto.dart';
import 'package:file/file.dart';
import 'package:file/local.dart';

const _manifestRelativePath = 'tool/dev-skills.json';
const _stampFileName = '.dev-skills-stamp.json';
const _installingMarkerName = '.dev-skills-installing';
const _licenseFileName = 'LICENSE';
const _destinationAgents = ['.agents', '.claude'];

final _commitPattern = RegExp(r'^[0-9a-f]{40}$');
final _skillNamePattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

/// Checkout returns the actual commit ID of the temporary source directory.
Future<void> installSkills({
  required Directory root,
  required Future<String> Function(
    String source,
    String commit,
    Directory directory,
  )
  checkout,
}) async {
  final manifest = _readManifest(root);
  final destinations = <Directory>[];
  for (final agentDir in _destinationAgents) {
    final parentDir = root.childDirectory(agentDir);
    final destDir = parentDir.childDirectory('skills');
    _assertSafeDestination(root, parentDir, destDir);
    destinations.add(destDir);
  }

  final states = <_DestinationState>[];
  for (final dest in destinations) {
    states.add(_inspectDestination(dest, manifest));
  }

  final modifiedFiles = <String>[
    for (final state in states) ...state.modifiedFiles,
  ];
  if (modifiedFiles.isNotEmpty) {
    throw StateError(
      'Local modifications or untracked files detected in installed skills; '
      'refusing to overwrite: ${modifiedFiles.join(', ')}. '
      'Delete the listed paths (or remove the affected skills directory) to allow a clean reinstall.',
    );
  }

  if (states.every((state) => state.upToDate)) {
    return;
  }

  final tempDir = root.fileSystem.systemTempDirectory.createTempSync(
    'dandori-dev-skills-',
  );
  Object? primaryError;
  try {
    final actualCommit = (await checkout(
      manifest.source,
      manifest.commit,
      tempDir,
    )).trim();
    if (actualCommit != manifest.commit) {
      throw StateError(
        'Checked-out commit "$actualCommit" does not match pinned commit '
        '"${manifest.commit}".',
      );
    }

    final staged = _stageFromCheckout(tempDir, manifest);
    final digests = <String, String>{
      for (final entry in staged.entries)
        entry.key: sha256.convert(entry.value).toString(),
    };

    for (var i = 0; i < destinations.length; i++) {
      _publishDestination(
        destinations[i],
        manifest,
        staged,
        digests,
        states[i].stamp,
      );
    }
  } catch (error) {
    primaryError = error;
    rethrow;
  } finally {
    try {
      _deleteTempDirectory(tempDir);
    } catch (cleanupError) {
      if (primaryError != null) {
        io.stderr.writeln(
          'Warning: failed to remove temporary checkout "${tempDir.path}": $cleanupError',
        );
      } else {
        rethrow;
      }
    }
  }
}

class _Manifest {
  _Manifest({required this.source, required this.commit, required this.skills});

  final String source;
  final String commit;
  final List<String> skills;
}

class _Stamp {
  _Stamp({
    required this.source,
    required this.commit,
    required this.skills,
    required this.files,
  });

  final String source;
  final String commit;
  final List<String> skills;
  final Map<String, String> files;

  Map<String, Object?> toJson() => {
    'source': source,
    'commit': commit,
    'skills': skills,
    'files': files,
  };
}

class _DestinationState {
  _DestinationState({
    required this.stamp,
    required this.upToDate,
    required this.modifiedFiles,
  });

  final _Stamp? stamp;
  final bool upToDate;
  final List<String> modifiedFiles;
}

void _assertSafeDestination(
  Directory root,
  Directory agentDir,
  Directory skillsDir,
) {
  final fs = root.fileSystem;
  final rootResolved = root.resolveSymbolicLinksSync();
  for (final dir in [agentDir, skillsDir]) {
    final rawType = fs.typeSync(dir.path, followLinks: false);
    if (rawType == FileSystemEntityType.link) {
      throw FileSystemException(
        'Destination path must not be a symbolic link or junction.',
        dir.path,
      );
    }
    if (rawType != FileSystemEntityType.notFound) {
      if (rawType != FileSystemEntityType.directory) {
        throw FileSystemException(
          'Destination path exists and is not a directory.',
          dir.path,
        );
      }
      final resolved = dir.resolveSymbolicLinksSync();
      if (!fs.path.isWithin(rootResolved, resolved)) {
        throw FileSystemException(
          'Destination path resolves outside repository root.',
          dir.path,
        );
      }
    }
  }
}

_Manifest _readManifest(Directory root) {
  final file = root.childDirectory('tool').childFile('dev-skills.json');
  if (!file.existsSync()) {
    throw FileSystemException('Missing manifest file.', file.path);
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(file.readAsStringSync());
  } on FormatException catch (error) {
    throw FormatException('Invalid JSON in $_manifestRelativePath: $error');
  }

  if (decoded is! Map<String, Object?>) {
    throw const FormatException('Manifest root must be a JSON object.');
  }

  const allowedKeys = {'source', 'commit', 'skills'};
  for (final key in decoded.keys) {
    if (!allowedKeys.contains(key)) {
      throw FormatException('Unknown manifest key "$key".');
    }
  }

  final source = decoded['source'];
  if (source is! String || source.trim().isEmpty) {
    throw const FormatException('Manifest "source" must be a nonblank string.');
  }

  final commit = decoded['commit'];
  if (commit is! String || !_commitPattern.hasMatch(commit)) {
    throw const FormatException(
      'Manifest "commit" must be a 40-character lowercase hexadecimal SHA.',
    );
  }

  final rawSkills = decoded['skills'];
  if (rawSkills is! List<Object?> || rawSkills.isEmpty) {
    throw const FormatException(
      'Manifest "skills" must be a nonempty list of skill names.',
    );
  }

  final skills = <String>[];
  final seen = <String>{};
  for (final entry in rawSkills) {
    if (entry is! String || !_isSafeSkillName(entry)) {
      throw FormatException('Invalid skill name "$entry".');
    }
    if (!seen.add(entry)) {
      throw FormatException('Duplicate skill name "$entry" in manifest.');
    }
    skills.add(entry);
  }

  return _Manifest(source: source, commit: commit, skills: skills);
}

bool _isSafeSkillName(String name) {
  if (name.isEmpty || name == '.' || name == '..') {
    return false;
  }
  if (name == _licenseFileName ||
      name == _stampFileName ||
      name == _installingMarkerName) {
    return false;
  }
  if (name.contains('/') || name.contains(r'\') || name.contains('..')) {
    return false;
  }
  return _skillNamePattern.hasMatch(name);
}

_DestinationState _inspectDestination(Directory dest, _Manifest manifest) {
  final fs = dest.fileSystem;
  final markerFile = dest.childFile(_installingMarkerName);
  if (fs.typeSync(markerFile.path, followLinks: false) ==
      FileSystemEntityType.link) {
    throw FileSystemException(
      'Install marker must not be a symbolic link.',
      markerFile.path,
    );
  }
  final stampFile = dest.childFile(_stampFileName);
  final stampType = fs.typeSync(stampFile.path, followLinks: false);
  if (stampType == FileSystemEntityType.link) {
    throw FileSystemException(
      'Stamp file must not be a symbolic link.',
      stampFile.path,
    );
  }

  if (markerFile.existsSync()) {
    // A previous install was interrupted before finishing; allow clean
    // recovery while still reading the prior stamp so skills dropped by a
    // newer manifest get cleaned up.
    _Stamp? previousStamp;
    if (stampType == FileSystemEntityType.file) {
      try {
        previousStamp = _readStamp(stampFile);
      } on FormatException {
        previousStamp = null;
      }
    }
    return _DestinationState(
      stamp: previousStamp,
      upToDate: false,
      modifiedFiles: const [],
    );
  }

  if (stampType == FileSystemEntityType.notFound) {
    final existingConflicts = <String>[];
    if (dest.existsSync()) {
      final licensePath = dest.childFile(_licenseFileName).path;
      if (fs.typeSync(licensePath, followLinks: false) !=
          FileSystemEntityType.notFound) {
        existingConflicts.add(licensePath);
      }
      for (final skill in manifest.skills) {
        final skillPath = dest.childDirectory(skill).path;
        if (fs.typeSync(skillPath, followLinks: false) !=
            FileSystemEntityType.notFound) {
          existingConflicts.add(skillPath);
        }
      }
    }
    return _DestinationState(
      stamp: null,
      upToDate: false,
      modifiedFiles: existingConflicts,
    );
  }

  final stamp = _readStamp(stampFile);
  final modified = <String>[];
  var hasMissingFiles = false;

  for (final entry in stamp.files.entries) {
    final file = _resolveRelativeFile(dest, entry.key);
    final type = fs.typeSync(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      // Missing stamped files are safe to restore on re-install.
      hasMissingFiles = true;
      continue;
    }
    if (type != FileSystemEntityType.file) {
      modified.add(file.path);
      continue;
    }
    final digest = sha256.convert(file.readAsBytesSync()).toString();
    if (digest != entry.value) {
      modified.add(file.path);
    }
  }

  for (final skill in stamp.skills) {
    final skillDir = dest.childDirectory(skill);
    final type = fs.typeSync(skillDir.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      hasMissingFiles = true;
      continue;
    }
    if (type != FileSystemEntityType.directory) {
      modified.add(skillDir.path);
      continue;
    }
    _findUnexpectedFiles(skillDir, skill, stamp.files, modified);
  }

  // Treat any manifest skill not recorded in the old stamp as untracked:
  // refuse if a user-owned file or directory already exists at that path.
  final stampedSkillSet = stamp.skills.toSet();
  for (final skill in manifest.skills) {
    if (stampedSkillSet.contains(skill)) continue;
    final skillPath = dest.childDirectory(skill).path;
    if (fs.typeSync(skillPath, followLinks: false) !=
        FileSystemEntityType.notFound) {
      modified.add(skillPath);
    }
  }

  final matchesManifest =
      stamp.source == manifest.source &&
      stamp.commit == manifest.commit &&
      _listsEqual(stamp.skills, manifest.skills);

  return _DestinationState(
    stamp: stamp,
    upToDate: matchesManifest && modified.isEmpty && !hasMissingFiles,
    modifiedFiles: modified,
  );
}

_Stamp _readStamp(File stampFile) {
  final Object? decoded;
  try {
    decoded = jsonDecode(stampFile.readAsStringSync());
  } on FormatException catch (error) {
    throw FormatException('Invalid stamp file ${stampFile.path}: $error');
  }
  if (decoded is! Map<String, Object?>) {
    throw FormatException('Stamp file ${stampFile.path} must be an object.');
  }

  final source = decoded['source'];
  final commit = decoded['commit'];
  final rawSkills = decoded['skills'];
  final rawFiles = decoded['files'];
  if (source is! String ||
      commit is! String ||
      rawSkills is! List<Object?> ||
      rawFiles is! Map<String, Object?>) {
    throw FormatException('Malformed stamp file ${stampFile.path}.');
  }

  final skills = <String>[];
  for (final skill in rawSkills) {
    if (skill is! String || !_isSafeSkillName(skill)) {
      throw FormatException(
        'Invalid skill name "$skill" in stamp ${stampFile.path}.',
      );
    }
    skills.add(skill);
  }

  final files = <String, String>{};
  for (final entry in rawFiles.entries) {
    final digest = entry.value;
    if (digest is! String || !_isSafeRelativePosixPath(entry.key)) {
      throw FormatException(
        'Invalid file entry "${entry.key}" in stamp ${stampFile.path}.',
      );
    }
    files[entry.key] = digest;
  }

  return _Stamp(source: source, commit: commit, skills: skills, files: files);
}

void _findUnexpectedFiles(
  Directory dir,
  String relativePrefix,
  Map<String, String> knownFiles,
  List<String> modified,
) {
  final fs = dir.fileSystem;
  final entries = dir.listSync(recursive: false, followLinks: false)
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final entry in entries) {
    final name = fs.path.basename(entry.path);
    final rel = '$relativePrefix/$name';
    final type = fs.typeSync(entry.path, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      _findUnexpectedFiles(fs.directory(entry.path), rel, knownFiles, modified);
    } else if (type == FileSystemEntityType.file) {
      if (!knownFiles.containsKey(rel)) {
        modified.add(entry.path);
      }
    } else {
      modified.add(entry.path);
    }
  }
}

Map<String, List<int>> _stageFromCheckout(
  Directory tempDir,
  _Manifest manifest,
) {
  final fs = tempDir.fileSystem;
  final pathCtx = fs.path;
  final checkoutRoot = tempDir.resolveSymbolicLinksSync();
  final staged = <String, List<int>>{};

  final licenseFile = tempDir.childFile(_licenseFileName);
  final licenseBytes = _readCheckedFile(
    licenseFile.path,
    fs: fs,
    checkoutRoot: checkoutRoot,
  );
  staged[_licenseFileName] = licenseBytes;

  final skillsDir = tempDir.childDirectory('skills');
  final skillsDirType = fs.typeSync(skillsDir.path, followLinks: false);
  if (skillsDirType == FileSystemEntityType.notFound) {
    throw FileSystemException(
      'Checkout does not contain a skills directory.',
      skillsDir.path,
    );
  }
  final resolvedSkillsDir = _resolveCheckedPath(
    skillsDir.path,
    fs: fs,
    checkoutRoot: checkoutRoot,
  );
  if (fs.typeSync(resolvedSkillsDir, followLinks: true) !=
      FileSystemEntityType.directory) {
    throw FileSystemException(
      'Checkout skills path is not a directory.',
      skillsDir.path,
    );
  }

  for (final skillName in manifest.skills) {
    final skillPath = pathCtx.join(skillsDir.path, skillName);
    if (!pathCtx.isWithin(skillsDir.path, skillPath)) {
      throw FileSystemException(
        'Skill path escapes skills directory.',
        skillPath,
      );
    }
    final entryType = fs.typeSync(skillPath, followLinks: false);
    if (entryType == FileSystemEntityType.notFound) {
      throw FileSystemException(
        'Selected skill "$skillName" is missing from checkout.',
        skillPath,
      );
    }
    final resolvedSkillDir = _resolveCheckedPath(
      skillPath,
      fs: fs,
      checkoutRoot: checkoutRoot,
    );
    if (fs.typeSync(resolvedSkillDir, followLinks: true) !=
        FileSystemEntityType.directory) {
      throw FileSystemException(
        'Selected skill "$skillName" is not a directory.',
        skillPath,
      );
    }

    final visitedDirs = <String>{resolvedSkillDir};
    final countBefore = staged.length;
    _collectDirectory(
      fs.directory(resolvedSkillDir),
      relativePrefix: skillName,
      fs: fs,
      checkoutRoot: checkoutRoot,
      visitedDirs: visitedDirs,
      staged: staged,
    );
    if (staged.length == countBefore) {
      throw FileSystemException(
        'Selected skill "$skillName" contains no files.',
        skillPath,
      );
    }
  }

  final sortedKeys = staged.keys.toList()..sort();
  return {for (final key in sortedKeys) key: staged[key]!};
}

void _collectDirectory(
  Directory dir, {
  required String relativePrefix,
  required FileSystem fs,
  required String checkoutRoot,
  required Set<String> visitedDirs,
  required Map<String, List<int>> staged,
}) {
  final entries = dir.listSync(recursive: false, followLinks: false)
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final entry in entries) {
    final name = fs.path.basename(entry.path);
    final rel = '$relativePrefix/$name';
    final rawType = fs.typeSync(entry.path, followLinks: false);
    if (rawType == FileSystemEntityType.link) {
      final resolved = _resolveCheckedPath(
        entry.path,
        fs: fs,
        checkoutRoot: checkoutRoot,
      );
      final targetType = fs.typeSync(resolved, followLinks: true);
      if (targetType == FileSystemEntityType.file) {
        staged[rel] = fs.file(resolved).readAsBytesSync();
      } else if (targetType == FileSystemEntityType.directory) {
        if (!visitedDirs.add(resolved)) {
          throw FileSystemException(
            'Cyclic symbolic link in checkout.',
            entry.path,
          );
        }
        _collectDirectory(
          fs.directory(resolved),
          relativePrefix: rel,
          fs: fs,
          checkoutRoot: checkoutRoot,
          visitedDirs: visitedDirs,
          staged: staged,
        );
      } else {
        throw FileSystemException('Unsupported link target.', entry.path);
      }
    } else if (rawType == FileSystemEntityType.directory) {
      final resolved = _resolveCheckedPath(
        entry.path,
        fs: fs,
        checkoutRoot: checkoutRoot,
      );
      if (!visitedDirs.add(resolved)) {
        throw FileSystemException(
          'Cyclic directory reference in checkout.',
          entry.path,
        );
      }
      _collectDirectory(
        fs.directory(resolved),
        relativePrefix: rel,
        fs: fs,
        checkoutRoot: checkoutRoot,
        visitedDirs: visitedDirs,
        staged: staged,
      );
    } else if (rawType == FileSystemEntityType.file) {
      staged[rel] = fs.file(entry.path).readAsBytesSync();
    } else {
      throw FileSystemException('Unsupported entry in checkout.', entry.path);
    }
  }
}

List<int> _readCheckedFile(
  String path, {
  required FileSystem fs,
  required String checkoutRoot,
}) {
  final rawType = fs.typeSync(path, followLinks: false);
  if (rawType == FileSystemEntityType.notFound) {
    throw FileSystemException('Required file missing from checkout.', path);
  }
  final resolved = _resolveCheckedPath(
    path,
    fs: fs,
    checkoutRoot: checkoutRoot,
  );
  if (fs.typeSync(resolved, followLinks: true) != FileSystemEntityType.file) {
    throw FileSystemException('Expected regular file in checkout.', path);
  }
  return fs.file(resolved).readAsBytesSync();
}

String _resolveCheckedPath(
  String entityPath, {
  required FileSystem fs,
  required String checkoutRoot,
}) {
  final resolved = fs.file(entityPath).resolveSymbolicLinksSync();
  if (!fs.path.isWithin(checkoutRoot, resolved)) {
    throw FileSystemException(
      'Path escapes checkout directory "$checkoutRoot".',
      entityPath,
    );
  }
  return resolved;
}

void _publishDestination(
  Directory dest,
  _Manifest manifest,
  Map<String, List<int>> staged,
  Map<String, String> digests,
  _Stamp? previousStamp,
) {
  dest.createSync(recursive: true);

  final marker = dest.childFile(_installingMarkerName);
  marker.writeAsStringSync('installing\n', flush: true);

  final skillsToClear = <String>{
    if (previousStamp != null) ...previousStamp.skills,
    ...manifest.skills,
  };
  for (final skill in skillsToClear) {
    final skillDir = dest.childDirectory(skill);
    if (skillDir.existsSync()) {
      skillDir.deleteSync(recursive: true);
    }
  }

  for (final entry in staged.entries) {
    final target = _resolveRelativeFile(dest, entry.key);
    target.parent.createSync(recursive: true);
    target.writeAsBytesSync(entry.value, flush: true);
  }

  final stamp = _Stamp(
    source: manifest.source,
    commit: manifest.commit,
    skills: manifest.skills,
    files: digests,
  );
  const encoder = JsonEncoder.withIndent('  ');
  dest
      .childFile(_stampFileName)
      .writeAsStringSync('${encoder.convert(stamp.toJson())}\n', flush: true);

  if (marker.existsSync()) {
    marker.deleteSync();
  }
}

File _resolveRelativeFile(Directory base, String relativePosixPath) {
  final parts = relativePosixPath.split('/');
  Directory current = base;
  for (var i = 0; i < parts.length - 1; i++) {
    current = current.childDirectory(parts[i]);
  }
  return current.childFile(parts.last);
}

bool _isSafeRelativePosixPath(String relativePath) {
  if (relativePath.isEmpty ||
      relativePath.startsWith('/') ||
      relativePath.endsWith('/') ||
      relativePath.contains(r'\')) {
    return false;
  }
  final segments = relativePath.split('/');
  for (final segment in segments) {
    if (segment.isEmpty || segment == '.' || segment == '..') {
      return false;
    }
  }
  return true;
}

bool _listsEqual(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void _deleteTempDirectory(Directory tempDir) {
  if (!tempDir.existsSync()) {
    return;
  }
  try {
    tempDir.deleteSync(recursive: true);
  } on FileSystemException {
    if (io.Platform.isWindows && tempDir.fileSystem is LocalFileSystem) {
      io.Process.runSync('attrib', [
        '-R',
        '-H',
        '-S',
        '/S',
        '/D',
        '${tempDir.path}\\*',
      ]);
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } else {
      rethrow;
    }
  }
}

Future<String> _gitCheckout(
  String source,
  String commit,
  Directory directory,
) async {
  directory.createSync(recursive: true);
  await _runGit(['init', '--quiet'], workingDirectory: directory.path);
  await _runGit([
    'remote',
    'add',
    'origin',
    source,
  ], workingDirectory: directory.path);
  await _fetchWithRetry(commit, workingDirectory: directory.path);
  await _runGit([
    'checkout',
    '--quiet',
    '--detach',
    'FETCH_HEAD',
  ], workingDirectory: directory.path);
  return (await _runGit([
    'rev-parse',
    'HEAD',
  ], workingDirectory: directory.path)).trim();
}

Future<void> _fetchWithRetry(
  String commit, {
  required String workingDirectory,
}) async {
  const retryDelays = [Duration(seconds: 1), Duration(seconds: 4)];
  for (var attempt = 0; attempt <= retryDelays.length; attempt++) {
    try {
      await _runGit([
        'fetch',
        '--quiet',
        '--depth',
        '1',
        'origin',
        commit,
      ], workingDirectory: workingDirectory);
      return;
    } on io.ProcessException {
      if (attempt == retryDelays.length) rethrow;
    } on StateError {
      if (attempt == retryDelays.length) rethrow;
    }
    await Future<void>.delayed(retryDelays[attempt]);
  }
}

Future<String> _runGit(
  List<String> args, {
  required String workingDirectory,
}) async {
  final result = await io.Process.run(
    'git',
    args,
    workingDirectory: workingDirectory,
  );
  if (result.exitCode != 0) {
    throw StateError(
      'git ${args.join(' ')} failed with exit code ${result.exitCode}: '
      '${result.stderr}',
    );
  }
  return result.stdout.toString();
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty) {
    io.stderr.writeln('Usage: dart run tool/install_dev_skills.dart');
    io.exitCode = 2;
    return;
  }
  const fs = LocalFileSystem();
  try {
    await installSkills(root: fs.currentDirectory, checkout: _gitCheckout);
  } catch (error) {
    io.stderr.writeln(error);
    io.exitCode = 1;
  }
}
