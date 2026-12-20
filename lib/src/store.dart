import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'codec.dart';
import 'integrity.dart';
import 'types.dart';
import 'workflow.dart';

const String storeDirName = '.dandori';
const String storePlansDirName = 'plans';
const String storeLockFileName = '.lock';

final RegExp _tempFilePattern = RegExp(r'^\.dandori-tmp-[0-9a-f]{16}\.tmp$');

/// Storage-level failure mapped to exit code 3 by the engine.
class StorageException implements Exception {
  const StorageException(this.message, {this.location = 'store'});

  final String location;
  final String message;

  @override
  String toString() => message;
}

/// Conditional-write revision mismatch mapped to exit code 1 by the engine.
class StaleRevisionException implements Exception {
  const StaleRevisionException(this.message, {this.location = 'store'});

  final String location;
  final String message;

  @override
  String toString() => message;
}

/// Optional interface implemented by file-backed [Snapshot] instances to
/// surface store existence plus path, casing, symlink, and decode diagnostics.
abstract interface class DiagnosticSnapshot implements Snapshot {
  bool get storeExists;
  String get storeRoot;
  List<Diagnostic> get storeDiagnostics;
}

/// Optional interface for snapshots that defer store initialization and
/// lock acquisition until a live write is about to proceed.
abstract interface class WritePreparableSnapshot implements Snapshot {
  /// Acquires real store exclusion for a lazily uncreated store and reloads
  /// any concurrently written records. Returns `true` when the supposed empty
  /// view changed before exclusion was acquired (when [throwOnChanged] is
  /// false), or throws [StorageException] when [throwOnChanged] is true or the
  /// reloaded store is invalid.
  bool prepareForWrite({bool throwOnChanged = true});
}

/// Local filesystem store backed by a [DocumentCodec] and [Workflow].
class MarkdownStore implements Store {
  MarkdownStore(this.root, {required this.codec});

  final String root;
  final DocumentCodec codec;

  static final Set<String> _inProcessLocks = <String>{};

  Workflow get workflow => codec.workflow;

  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) async {
    final rootDir = Directory(root);
    final rootPath = rootDir.absolute.path;
    final dandoriDir = Directory(_join(rootPath, '.dandori'));

    _assertNotLink(rootPath, 'store');
    final dandoriType = FileSystemEntity.typeSync(
      dandoriDir.path,
      followLinks: false,
    );
    if (dandoriType == FileSystemEntityType.link) {
      throw const StorageException(
        'Store directory ".dandori" must not be a symbolic link or junction.',
      );
    }

    final lockHandle = _LockHandle();
    try {
      if (dandoriType == FileSystemEntityType.notFound) {
        // Do not create .dandori or missing parent folders on read commands;
        // initialize and lock lazily only if snapshot.create() is invoked.
        final snapshot = _MarkdownSnapshot.uncreated(
          rootPath: rootPath,
          dandoriDir: dandoriDir,
          codec: codec,
          ensureLockedStore: () =>
              _ensureAndLock(rootDir, dandoriDir, lockHandle),
        );
        return await use(snapshot);
      }

      if (dandoriType != FileSystemEntityType.directory) {
        throw StorageException(
          'Store path "${dandoriDir.path}" exists and is not a directory.',
        );
      }

      final lockPath = _join(dandoriDir.path, '.lock');
      final lockExistedBefore =
          FileSystemEntity.typeSync(lockPath, followLinks: false) !=
          FileSystemEntityType.notFound;
      final canonical = _acquireLock(rootDir, dandoriDir, lockHandle);
      final snapshot = _MarkdownSnapshot.load(
        rootDir: canonical.rootDir,
        dandoriDir: canonical.dandoriDir,
        codec: codec,
        needsFirstInitGitignore: !lockExistedBefore,
      );
      return await use(snapshot);
    } finally {
      lockHandle.release();
    }
  }

  ({Directory rootDir, Directory dandoriDir, bool lockExistedBefore})
  _ensureAndLock(
    Directory rootDir,
    Directory dandoriDir,
    _LockHandle lockHandle,
  ) {
    if (lockHandle.isHeld) {
      return (
        rootDir: Directory(rootDir.resolveSymbolicLinksSync()),
        dandoriDir: Directory(dandoriDir.resolveSymbolicLinksSync()),
        lockExistedBefore: true,
      );
    }
    final lockPath = _join(dandoriDir.path, '.lock');
    final lockExistedBefore =
        FileSystemEntity.typeSync(lockPath, followLinks: false) !=
        FileSystemEntityType.notFound;
    try {
      if (!dandoriDir.existsSync()) {
        dandoriDir.createSync(recursive: true);
      }
    } on FileSystemException catch (error) {
      throw StorageException(
        'Unable to initialize store directory "${dandoriDir.path}": ${error.message}',
      );
    }
    final canonical = _acquireLock(rootDir, dandoriDir, lockHandle);
    return (
      rootDir: canonical.rootDir,
      dandoriDir: canonical.dandoriDir,
      lockExistedBefore: lockExistedBefore,
    );
  }

  static void _initializeStoreGitignore(
    Directory rootDir,
    Directory dandoriDir,
  ) {
    final localIgnore = File(_join(dandoriDir.path, '.gitignore'));
    if (FileSystemEntity.typeSync(localIgnore.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      return;
    }
    final rootIgnore = File(_join(rootDir.path, '.gitignore'));
    if (FileSystemEntity.typeSync(rootIgnore.path, followLinks: false) ==
        FileSystemEntityType.file) {
      try {
        final raw = utf8.decode(
          rootIgnore.readAsBytesSync(),
          allowMalformed: true,
        );
        final lines = raw.replaceAll('\r\n', '\n').split('\n');
        if (lines.any(
          (line) => line == '.dandori/.lock' || line == '/.dandori/.lock',
        )) {
          return;
        }
      } on FileSystemException {
        // Fall through to writing local .gitignore if the root ignore file
        // cannot be read.
      }
    }
    try {
      localIgnore.writeAsStringSync('.lock\n', flush: true);
    } on FileSystemException catch (error) {
      throw StorageException(
        'Unable to write "${localIgnore.path}": ${error.message}',
      );
    }
  }

  ({Directory rootDir, Directory dandoriDir}) _acquireLock(
    Directory rootDir,
    Directory dandoriDir,
    _LockHandle lockHandle,
  ) {
    final canonicalDandori = dandoriDir.resolveSymbolicLinksSync();
    final lockPath = _join(canonicalDandori, '.lock');
    _assertNotLink(lockPath, 'store.lock');

    // Normalize case on Windows and macOS because their default filesystems
    // are case-insensitive.
    final lockKey = (Platform.isWindows || Platform.isMacOS)
        ? lockPath.toLowerCase()
        : lockPath;
    if (!_inProcessLocks.add(lockKey)) {
      throw StorageException(
        'Project lock "$lockPath" is already held by this process (pid=$pid).',
      );
    }
    lockHandle.inProcessKey = lockKey;

    try {
      final file = File(lockPath).openSync(mode: FileMode.append);
      lockHandle.file = file;
      file.lockSync(FileLock.exclusive, 1024, 2048);
      lockHandle.osLocked = true;
    } on FileSystemException catch (error) {
      final holder = _readLockHolder(lockPath);
      final holderText = holder == null ? '' : ' (held by $holder)';
      throw StorageException(
        'Project lock "$lockPath" is held by another process$holderText: ${error.message}',
      );
    }

    try {
      lockHandle.file!.setPositionSync(0);
      final payload = utf8.encode('pid=$pid\n'.padRight(64));
      lockHandle.file!.writeFromSync(payload);
      lockHandle.file!.flushSync();
    } on FileSystemException {
      // Writing the advisory holder PID is best-effort once OS lock is held.
    }

    return (
      rootDir: Directory(rootDir.resolveSymbolicLinksSync()),
      dandoriDir: Directory(canonicalDandori),
    );
  }

  String? _readLockHolder(String lockPath) {
    RandomAccessFile? reader;
    try {
      reader = File(lockPath).openSync(mode: FileMode.read);
      final bytes = reader.readSync(64);
      final text = utf8.decode(bytes, allowMalformed: true).trim();
      return text.isEmpty ? null : text;
    } on FileSystemException {
      return null;
    } finally {
      try {
        reader?.closeSync();
      } on FileSystemException {
        // Ignore close errors.
      }
    }
  }

  void _assertNotLink(String path, String location) {
    if (FileSystemEntity.typeSync(path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw StorageException(
        'Path "$path" must not be a symbolic link or junction.',
        location: location,
      );
    }
  }
}

class _LockHandle {
  String? inProcessKey;
  RandomAccessFile? file;
  bool osLocked = false;

  bool get isHeld => osLocked;

  void release() {
    if (file != null) {
      if (osLocked) {
        try {
          file!.unlockSync(1024, 2048);
        } on FileSystemException {
          // Best-effort unlock before closing handle.
        }
        osLocked = false;
      }
      try {
        file!.closeSync();
      } on FileSystemException {
        // Best-effort close.
      }
      file = null;
    }
    if (inProcessKey != null) {
      MarkdownStore._inProcessLocks.remove(inProcessKey);
      inProcessKey = null;
    }
  }
}

class _MarkdownSnapshot implements DiagnosticSnapshot, WritePreparableSnapshot {
  _MarkdownSnapshot({
    required this.storeRoot,
    required Directory? plansDir,
    required this.codec,
    required this.rows,
    required this.pathsById,
    required this.storeDiagnostics,
    required bool storeExists,
    bool needsFirstInitGitignore = false,
    this.ensureLockedStore,
  }) : _plansDir = plansDir,
       _storeExists = storeExists,
       _needsFirstInitGitignore = needsFirstInitGitignore;

  @override
  final String storeRoot;

  Directory? _plansDir;
  bool _storeExists;
  bool _needsFirstInitGitignore;
  final ({Directory rootDir, Directory dandoriDir, bool lockExistedBefore})
  Function()?
  ensureLockedStore;

  final DocumentCodec codec;
  final List<Stored> rows;
  final Map<String, String> pathsById;

  @override
  bool get storeExists => _storeExists;

  @override
  final List<Diagnostic> storeDiagnostics;

  Workflow get workflow => codec.workflow;

  static _MarkdownSnapshot uncreated({
    required String rootPath,
    required Directory dandoriDir,
    required DocumentCodec codec,
    required ({Directory rootDir, Directory dandoriDir, bool lockExistedBefore})
    Function()
    ensureLockedStore,
  }) => _MarkdownSnapshot(
    storeRoot: rootPath,
    plansDir: null,
    codec: codec,
    rows: <Stored>[],
    pathsById: <String, String>{},
    storeDiagnostics: <Diagnostic>[],
    storeExists: false,
    needsFirstInitGitignore: true,
    ensureLockedStore: ensureLockedStore,
  );

  static _MarkdownSnapshot load({
    required Directory rootDir,
    required Directory dandoriDir,
    required DocumentCodec codec,
    bool needsFirstInitGitignore = false,
  }) {
    final workflow = codec.workflow;
    final rootKinds = workflow.rootKinds;
    const rootFileName = 'plan.md';
    final kindByDirName = <String, KindSpec>{
      for (final kind in workflow.kinds.values)
        if (!kind.isRoot && kind.directoryName != null)
          kind.directoryName!: kind,
    };

    final plansDir = Directory(_join(dandoriDir.path, 'plans'));
    final rows = <Stored>[];
    final pathsById = <String, String>{};
    final diagnostics = <Diagnostic>[];
    final rootCanonical = rootDir.path;

    final plansType = FileSystemEntity.typeSync(
      plansDir.path,
      followLinks: false,
    );
    if (plansType == FileSystemEntityType.link) {
      diagnostics.add(
        Diagnostic(
          location: plansDir.path,
          rule: 'store.symlink',
          reason:
              'Plans directory "${plansDir.path}" must not be a symbolic link.',
          repair: 'Replace the link with a real directory under .dandori.',
        ),
      );
      return _MarkdownSnapshot(
        storeRoot: rootDir.path,
        plansDir: plansDir,
        codec: codec,
        rows: rows,
        pathsById: pathsById,
        storeDiagnostics: diagnostics,
        storeExists: true,
        needsFirstInitGitignore: needsFirstInitGitignore && rows.isEmpty,
      );
    }
    if (plansType == FileSystemEntityType.notFound) {
      return _MarkdownSnapshot(
        storeRoot: rootDir.path,
        plansDir: plansDir,
        codec: codec,
        rows: rows,
        pathsById: pathsById,
        storeDiagnostics: diagnostics,
        storeExists: true,
        needsFirstInitGitignore: needsFirstInitGitignore,
      );
    }
    if (plansType != FileSystemEntityType.directory) {
      diagnostics.add(
        Diagnostic(
          location: plansDir.path,
          rule: 'store.layout',
          reason: '"${plansDir.path}" is not a directory.',
          repair: 'Restore ".dandori/plans" as a directory.',
        ),
      );
      return _MarkdownSnapshot(
        storeRoot: rootDir.path,
        plansDir: plansDir,
        codec: codec,
        rows: rows,
        pathsById: pathsById,
        storeDiagnostics: diagnostics,
        storeExists: true,
      );
    }

    final planFolders = plansDir.listSync(recursive: false, followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));

    for (final planEntry in planFolders) {
      final planFolderName = _basename(planEntry.path);
      final planEntryType = FileSystemEntity.typeSync(
        planEntry.path,
        followLinks: false,
      );
      if (planEntryType == FileSystemEntityType.link) {
        diagnostics.add(
          Diagnostic(
            location: planFolderName,
            rule: 'store.symlink',
            reason: 'Store entry "${planEntry.path}" must not be a link.',
            repair: 'Remove the link and store the plan directory directly.',
          ),
        );
        continue;
      }
      if (planEntryType != FileSystemEntityType.directory) {
        diagnostics.add(
          Diagnostic(
            location: planEntry.path,
            rule: 'store.layout',
            reason:
                'Unexpected file "${planEntry.path}" inside .dandori/plans.',
            repair: 'Remove unexpected files from .dandori/plans.',
          ),
        );
        continue;
      }
      if (!_isWithin(
        rootCanonical,
        Directory(planEntry.path).resolveSymbolicLinksSync(),
      )) {
        diagnostics.add(
          Diagnostic(
            location: planFolderName,
            rule: 'store.symlink',
            reason:
                'Directory "${planEntry.path}" resolves outside the store root.',
            repair: 'Store all records inside the project root.',
          ),
        );
        continue;
      }

      final folderMatch = fullIdPattern.firstMatch(planFolderName);
      final folderKind = folderMatch == null
          ? null
          : workflow.rootKindForPrefix(folderMatch.group(1)!);
      if (folderKind == null) {
        final expectedFormats = rootKinds
            .map((k) => '"${k.prefix}-<32 lowercase hex>"')
            .join(' or ');
        diagnostics.add(
          Diagnostic(
            location: planFolderName,
            rule: 'store.casing',
            reason:
                'Plan folder "$planFolderName" does not match $expectedFormats.',
            repair: 'Rename the folder to the exact lowercase root ID.',
          ),
        );
      }

      final planChildren = Directory(planEntry.path).listSync(
        recursive: false,
        followLinks: false,
      )..sort((a, b) => a.path.compareTo(b.path));

      for (final child in planChildren) {
        final childName = _basename(child.path);
        final childType = FileSystemEntity.typeSync(
          child.path,
          followLinks: false,
        );
        if (childType == FileSystemEntityType.link) {
          final loc = childName == rootFileName ? planFolderName : child.path;
          diagnostics.add(
            Diagnostic(
              location: loc,
              rule: 'store.symlink',
              reason:
                  'Record or directory "${child.path}" is a symbolic link and will not be read.',
              repair: 'Replace the link with a real file inside the store.',
            ),
          );
          continue;
        }

        if (childType == FileSystemEntityType.file) {
          // Safe to sweep stale temp files left by a crashed writer because
          // we hold the exclusive project lock.
          if (_tempFilePattern.hasMatch(childName)) {
            _deleteStaleTempFile(child.path);
            continue;
          }
          if (childName != rootFileName) {
            diagnostics.add(
              Diagnostic(
                location: planFolderName,
                rule: 'store.layout',
                reason:
                    'Unexpected file "$childName" in plan folder "$planFolderName"; expected "$rootFileName".',
                repair: 'Rename or remove "$childName".',
              ),
            );
            continue;
          }
          if (folderKind != null) {
            _readRecordFile(
              filePath: child.path,
              expectedPlanId: planFolderName,
              expectedKind: folderKind,
              expectedId: planFolderName,
              codec: codec,
              rows: rows,
              pathsById: pathsById,
              diagnostics: diagnostics,
            );
          }
          continue;
        }

        if (childType == FileSystemEntityType.directory) {
          final expectedKind = kindByDirName[childName];
          if (expectedKind == null) {
            diagnostics.add(
              Diagnostic(
                location: child.path,
                rule: 'store.layout',
                reason:
                    'Unexpected directory "$childName" inside "$planFolderName".',
                repair:
                    'Use only workflow kind directories: ${kindByDirName.keys.join(', ')}.',
              ),
            );
            continue;
          }
          if (!_isWithin(
            rootCanonical,
            Directory(child.path).resolveSymbolicLinksSync(),
          )) {
            diagnostics.add(
              Diagnostic(
                location: child.path,
                rule: 'store.symlink',
                reason:
                    'Directory "${child.path}" resolves outside store root.',
                repair: 'Store all records inside the project root.',
              ),
            );
            continue;
          }

          final itemEntries = Directory(child.path).listSync(
            recursive: false,
            followLinks: false,
          )..sort((a, b) => a.path.compareTo(b.path));

          for (final itemEntry in itemEntries) {
            final fileName = _basename(itemEntry.path);
            final itemType = FileSystemEntity.typeSync(
              itemEntry.path,
              followLinks: false,
            );
            if (itemType == FileSystemEntityType.link) {
              final stem = fileName.endsWith('.md')
                  ? fileName.substring(0, fileName.length - 3)
                  : fileName;
              diagnostics.add(
                Diagnostic(
                  location: stem,
                  rule: 'store.symlink',
                  reason:
                      'Record "${itemEntry.path}" is a symbolic link and will not be read.',
                  repair: 'Replace the link with a real file inside the store.',
                ),
              );
              continue;
            }
            if (itemType != FileSystemEntityType.file) {
              diagnostics.add(
                Diagnostic(
                  location: itemEntry.path,
                  rule: 'store.layout',
                  reason:
                      'Unexpected non-file entry "${itemEntry.path}" in "$childName".',
                  repair: 'Remove unexpected directories from "$childName".',
                ),
              );
              continue;
            }
            if (_tempFilePattern.hasMatch(fileName)) {
              _deleteStaleTempFile(itemEntry.path);
              continue;
            }
            if (!fileName.endsWith('.md')) {
              diagnostics.add(
                Diagnostic(
                  location: itemEntry.path,
                  rule: 'store.layout',
                  reason:
                      'Unexpected file "$fileName" in "$childName"; expected "<id>.md".',
                  repair: 'Remove non-Markdown files from "$childName".',
                ),
              );
              continue;
            }
            final stem = fileName.substring(0, fileName.length - 3);
            final idMatch = fullIdPattern.firstMatch(stem);
            if (idMatch == null || idMatch.group(1) != expectedKind.prefix) {
              diagnostics.add(
                Diagnostic(
                  location: stem,
                  rule: 'store.casing',
                  reason:
                      'File "$fileName" in "$childName" does not match "${expectedKind.prefix}-<32 lowercase hex>.md".',
                  repair:
                      'Rename "$fileName" to match its exact lowercase ID and kind folder.',
                ),
              );
            }
            _readRecordFile(
              filePath: itemEntry.path,
              expectedPlanId: planFolderName,
              expectedKind: expectedKind,
              expectedId: stem,
              codec: codec,
              rows: rows,
              pathsById: pathsById,
              diagnostics: diagnostics,
            );
          }
        }
      }
    }

    return _MarkdownSnapshot(
      storeRoot: rootDir.path,
      plansDir: plansDir,
      codec: codec,
      rows: rows,
      pathsById: pathsById,
      storeDiagnostics: diagnostics,
      storeExists: true,
      needsFirstInitGitignore: needsFirstInitGitignore && rows.isEmpty,
    );
  }

  static void _deleteStaleTempFile(String path) {
    try {
      File(path).deleteSync();
    } on FileSystemException catch (error) {
      throw StorageException(
        'Failed to remove stale temporary file "$path": ${error.message}',
        location: path,
      );
    }
  }

  static void _readRecordFile({
    required String filePath,
    required String expectedPlanId,
    required KindSpec expectedKind,
    required String expectedId,
    required DocumentCodec codec,
    required List<Stored> rows,
    required Map<String, String> pathsById,
    required List<Diagnostic> diagnostics,
  }) {
    final List<int> bytes;
    try {
      bytes = File(filePath).readAsBytesSync();
    } on FileSystemException catch (error) {
      throw StorageException(
        'Failed to read "$filePath": ${error.message}',
        location: expectedId,
      );
    }

    final String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } on FormatException catch (error) {
      diagnostics.add(
        Diagnostic(
          location: expectedId,
          rule: 'store.utf8',
          reason: 'Invalid UTF-8 in "$filePath": ${error.message}',
          repair: 'Restore "$filePath" as valid UTF-8.',
        ),
      );
      return;
    }

    final Stored stored;
    try {
      stored = codec.decode(text, allowDraftEdits: true);
    } on FormatException catch (error) {
      diagnostics.add(
        Diagnostic(
          location: expectedId,
          rule: 'store.decode',
          reason: 'Failed to decode "$filePath": ${error.message}',
          repair: 'Repair "$filePath" from a valid revision.',
        ),
      );
      return;
    }

    final actualId = stored.item.fields['id'] as String;
    final actualKind = stored.item.fields['kind'] as String;

    if (actualKind != expectedKind.name) {
      diagnostics.add(
        Diagnostic(
          location: actualId,
          field: 'kind',
          rule: 'store.misplaced',
          reason:
              'Record "$actualId" of kind "$actualKind" is stored under "${expectedKind.directoryName ?? expectedKind.name}" ("$filePath").',
          repair: 'Move "$actualId" to the directory for kind "$actualKind".',
        ),
      );
    }
    if (actualId != expectedId) {
      diagnostics.add(
        Diagnostic(
          location: actualId,
          field: 'id',
          rule: 'store.filename_mismatch',
          reason:
              'Record ID "$actualId" does not match path identifier "$expectedId" ("$filePath").',
          repair: 'Rename the file to "$actualId.md".',
        ),
      );
    }
    if (expectedKind.isRoot && actualId != expectedPlanId) {
      diagnostics.add(
        Diagnostic(
          location: actualId,
          field: 'id',
          rule: 'store.misplaced',
          reason:
              'Root record "$actualId" is placed in folder "$expectedPlanId".',
          repair: 'Move the record into ".dandori/plans/$actualId/".',
        ),
      );
    }

    if (pathsById.containsKey(actualId)) {
      diagnostics.add(
        Diagnostic(
          location: actualId,
          field: 'id',
          rule: 'graph.duplicate_id',
          reason:
              'Duplicate record "$actualId" found at both "${pathsById[actualId]}" and "$filePath".',
          repair: 'Remove the duplicate file so "$actualId" exists only once.',
        ),
      );
    } else {
      pathsById[actualId] = filePath;
    }

    rows.add(stored);
  }

  @override
  Iterable<Stored> list() => rows;

  @override
  Stored? get(String id) {
    for (final row in rows) {
      if (row.item.fields['id'] == id) return row;
    }
    return null;
  }

  @override
  bool prepareForWrite({bool throwOnChanged = true}) {
    if (_storeExists) return false;
    // Acquire the exclusive lock before writing, then reload any records
    // created by a concurrent first-create writer and require the supposed
    // empty view to still be empty and valid.
    final initialized = ensureLockedStore!();
    _plansDir = Directory(_join(initialized.dandoriDir.path, 'plans'));
    final fresh = _MarkdownSnapshot.load(
      rootDir: initialized.rootDir,
      dandoriDir: initialized.dandoriDir,
      codec: codec,
      needsFirstInitGitignore: !initialized.lockExistedBefore,
    );
    rows
      ..clear()
      ..addAll(fresh.rows);
    pathsById
      ..clear()
      ..addAll(fresh.pathsById);
    storeDiagnostics
      ..clear()
      ..addAll(fresh.storeDiagnostics);
    _storeExists = true;
    _needsFirstInitGitignore = fresh._needsFirstInitGitignore;
    if (storeDiagnostics.isNotEmpty) {
      throw StorageException(
        'Store became invalid before first create completed: ${storeDiagnostics.first.reason}',
        location: storeDiagnostics.first.location,
      );
    }
    if (rows.isNotEmpty) {
      if (throwOnChanged) {
        throw StorageException(
          'Store changed before first create completed: expected an empty store.',
          location: storeRoot,
        );
      }
      return true;
    }
    return false;
  }

  @override
  Future<Stored> create(Item item) async {
    prepareForWrite();

    if (_needsFirstInitGitignore) {
      _needsFirstInitGitignore = false;
      MarkdownStore._initializeStoreGitignore(
        Directory(storeRoot),
        _plansDir!.parent,
      );
    }

    final id = item.fields['id'] as String;
    final kindSpec = workflow.resolveKindForItem(item.fields)!;
    if (pathsById.containsKey(id)) {
      throw StorageException('Record "$id" already exists.', location: id);
    }

    final targetPath = _resolveTargetPath(item, kindSpec);
    if (FileSystemEntity.typeSync(targetPath, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw StorageException(
        'Target file "$targetPath" already exists.',
        location: id,
      );
    }

    final encoded = codec.encode(item);
    final revision = codec.sha256Hex(encoded);
    _writeAtomically(targetPath, utf8.encode(encoded), location: id);

    final stored = (item: item, revision: revision, changed: const <String>[]);
    rows.add(stored);
    pathsById[id] = targetPath;
    return stored;
  }

  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async {
    final targetPath = pathsById[id];
    if (targetPath == null) {
      throw StorageException(
        'Record "$id" does not exist in store.',
        location: id,
      );
    }
    final existingIdx = rows.indexWhere((r) => r.item.fields['id'] == id);
    if (existingIdx == -1) {
      throw StorageException(
        'Record "$id" is missing from snapshot.',
        location: id,
      );
    }

    // Recheck on-disk revision immediately before replacing.
    final currentBytes = _readFileBytes(targetPath, id);
    final currentText = utf8
        .decode(currentBytes, allowMalformed: false)
        .replaceAll('\r\n', '\n');
    final actualRevision = codec.sha256Hex(currentText);
    if (actualRevision != expectedRevision) {
      throw StaleRevisionException(
        'Stale revision for "$id": expected "$expectedRevision", found "$actualRevision".',
        location: id,
      );
    }

    final encoded = codec.encode(item);
    final newRevision = codec.sha256Hex(encoded);
    _writeAtomically(targetPath, utf8.encode(encoded), location: id);

    final stored = (
      item: item,
      revision: newRevision,
      changed: const <String>[],
    );
    rows[existingIdx] = stored;
    return stored;
  }

  String _resolveTargetPath(Item item, KindSpec kindSpec) {
    final id = item.fields['id'] as String;
    final plansPath = _plansDir!.path;
    if (kindSpec.isRoot) {
      return _join(_join(plansPath, id), 'plan.md');
    }
    final rootId = _findRootPlanId(item.fields['parent'] as String);
    final dirName = kindSpec.directoryName!;
    return _join(_join(_join(plansPath, rootId), dirName), '$id.md');
  }

  String _findRootPlanId(String parentId) {
    var cursor = parentId;
    final seen = <String>{};
    while (seen.add(cursor)) {
      final stored = get(cursor);
      if (stored == null) {
        throw StorageException(
          'Parent "$cursor" not found while resolving storage path.',
          location: parentId,
        );
      }
      final kindName = stored.item.fields['kind'] as String;
      final kindSpec = workflow.kinds[kindName]!;
      if (kindSpec.isRoot) return cursor;
      cursor = stored.item.fields['parent'] as String;
    }
    throw StorageException(
      'Cyclic parent chain while resolving storage path.',
      location: parentId,
    );
  }

  List<int> _readFileBytes(String path, String location) {
    try {
      return File(path).readAsBytesSync();
    } on FileSystemException catch (error) {
      throw StorageException(
        'Failed to read "$path": ${error.message}',
        location: location,
      );
    }
  }

  void _writeAtomically(
    String targetPath,
    List<int> bytes, {
    required String location,
  }) {
    final targetFile = File(targetPath);
    final parentDir = targetFile.parent;
    try {
      if (!parentDir.existsSync()) {
        parentDir.createSync(recursive: true);
      }
    } on FileSystemException catch (error) {
      throw StorageException(
        'Failed to create directory "${parentDir.path}": ${error.message}',
        location: location,
      );
    }

    final random = Random.secure();
    final nonce = List.generate(
      8,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final tempFile = File(_join(parentDir.path, '.dandori-tmp-$nonce.tmp'));

    RandomAccessFile? handle;
    try {
      handle = tempFile.openSync(mode: FileMode.writeOnly);
      handle.writeFromSync(bytes);
      handle.flushSync();
      handle.closeSync();
      handle = null;

      tempFile.renameSync(targetPath);
    } on FileSystemException catch (error) {
      if (handle != null) {
        try {
          handle.closeSync();
        } on FileSystemException {
          // Best-effort close.
        }
      }
      _cleanupTempFile(tempFile);
      final osCode = error.osError?.errorCode;
      if (Platform.isWindows && (osCode == 32 || osCode == 5)) {
        throw StorageException(
          'Windows sharing violation replacing "$targetPath": ${error.message}',
          location: location,
        );
      }
      throw StorageException(
        'Failed to replace "$targetPath": ${error.message}',
        location: location,
      );
    } catch (error) {
      if (handle != null) {
        try {
          handle.closeSync();
        } on FileSystemException {
          // Best-effort close.
        }
      }
      _cleanupTempFile(tempFile);
      rethrow;
    }
  }

  void _cleanupTempFile(File tempFile) {
    try {
      if (tempFile.existsSync()) {
        tempFile.deleteSync();
      }
    } on FileSystemException {
      // Best-effort cleanup.
    }
  }
}

String _join(String a, String b) {
  final sep = Platform.pathSeparator;
  if (a.endsWith('/') || a.endsWith(r'\')) {
    return '$a$b';
  }
  return '$a$sep$b';
}

String _basename(String path) {
  var end = path.length;
  while (end > 1 && (path[end - 1] == '/' || path[end - 1] == r'\')) {
    end--;
  }
  final trimmed = path.substring(0, end);
  final slash = trimmed.lastIndexOf('/');
  final backslash = trimmed.lastIndexOf(r'\');
  final idx = slash > backslash ? slash : backslash;
  return idx == -1 ? trimmed : trimmed.substring(idx + 1);
}

bool _isWithin(String root, String candidate) {
  final normRoot = (Platform.isWindows || Platform.isMacOS)
      ? root.toLowerCase()
      : root;
  final normCand = (Platform.isWindows || Platform.isMacOS)
      ? candidate.toLowerCase()
      : candidate;
  if (normCand == normRoot) return false;
  final sep = Platform.pathSeparator;
  final prefix = normRoot.endsWith(sep) ? normRoot : '$normRoot$sep';
  return normCand.startsWith(prefix);
}
