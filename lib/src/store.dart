import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'codec.dart';
import 'graph.dart';
import 'integrity.dart';
import 'store_index.dart';
import 'store_layout.dart';
import 'types.dart';
import 'workflow.dart';

const String storeDirName = '.dandori';
const String storePlansDirName = 'plans';
const String storeLockFileName = '.lock';
const String storeIndexFileName = 'INDEX.md';
const String storeIndexRelPath = '$storeDirName/$storeIndexFileName';

/// Optional filesystem fault-injection callback invoked immediately before
/// storage mutations so tests can inject I/O failures at the filesystem
/// boundary without mocking commands.
typedef StoreFaultHook = void Function(String operation, String path);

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

/// Optional interface for snapshots that can preflight batch creation and
/// replacement path budgets and target vacancy before writing any record.
abstract interface class PreflightSnapshot implements Snapshot {
  List<Diagnostic> preflightCreateBatch(List<Item> items);
  List<Diagnostic> preflightReplace(String id);
}

/// Optional read-only index inspection capability implemented by filesystem
/// snapshots (and safely forwarded through read-only wrappers).
abstract interface class IndexReadSnapshot implements Snapshot {
  /// Checks safety and ownership of `.dandori/INDEX.md` before any mutation.
  List<Diagnostic> checkIndexOwnership();

  /// Checks ownership and freshness of `.dandori/INDEX.md` for `check`.
  ({List<Diagnostic> errors, List<Diagnostic> warnings}) inspectIndexFreshness(
    GraphSnapshot graph,
  );
}

/// Optional writable index publication capability implemented only by locked
/// writable filesystem snapshots (never exposed through read-only wrappers).
abstract interface class IndexWriteSnapshot implements IndexReadSnapshot {
  /// Refreshes `.dandori/INDEX.md` from [graph] when bytes differ.
  /// Throws [StorageException] on filesystem I/O failure.
  ({String action, List<Diagnostic> errors}) refreshIndex(
    GraphSnapshot graph, {
    bool dryRun = false,
  });
}

/// Local filesystem store backed by a [DocumentCodec] and [Workflow].
class MarkdownStore implements Store {
  MarkdownStore(this.root, {required this.codec, this.faultHook});

  final String root;
  final DocumentCodec codec;
  final StoreFaultHook? faultHook;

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
          faultHook: faultHook,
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
        faultHook: faultHook,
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

class _MarkdownSnapshot
    implements
        DiagnosticSnapshot,
        WritePreparableSnapshot,
        PreflightSnapshot,
        IndexWriteSnapshot {
  _MarkdownSnapshot({
    required this.storeRoot,
    required Directory? plansDir,
    required this.codec,
    required this.rows,
    required this.pathsById,
    required this.rootDirsById,
    required this.rootLayoutsById,
    required this.storeDiagnostics,
    required bool storeExists,
    this.faultHook,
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
  final StoreFaultHook? faultHook;
  final ({Directory rootDir, Directory dandoriDir, bool lockExistedBefore})
  Function()?
  ensureLockedStore;

  final DocumentCodec codec;
  final List<Stored> rows;
  final Map<String, String> pathsById;
  final Map<String, String> rootDirsById;
  final Map<String, RootLayout> rootLayoutsById;

  @override
  bool get storeExists => _storeExists;

  @override
  final List<Diagnostic> storeDiagnostics;

  Workflow get workflow => codec.workflow;

  static _MarkdownSnapshot uncreated({
    required String rootPath,
    required Directory dandoriDir,
    required DocumentCodec codec,
    StoreFaultHook? faultHook,
    required ({Directory rootDir, Directory dandoriDir, bool lockExistedBefore})
    Function()
    ensureLockedStore,
  }) => _MarkdownSnapshot(
    storeRoot: rootPath,
    plansDir: null,
    codec: codec,
    rows: <Stored>[],
    pathsById: <String, String>{},
    rootDirsById: <String, String>{},
    rootLayoutsById: <String, RootLayout>{},
    storeDiagnostics: <Diagnostic>[],
    storeExists: false,
    faultHook: faultHook,
    needsFirstInitGitignore: true,
    ensureLockedStore: ensureLockedStore,
  );

  static _MarkdownSnapshot load({
    required Directory rootDir,
    required Directory dandoriDir,
    required DocumentCodec codec,
    StoreFaultHook? faultHook,
    bool needsFirstInitGitignore = false,
  }) {
    final workflow = codec.workflow;
    final rootKinds = workflow.rootKinds;
    final kindByDirName = <String, KindSpec>{
      for (final kind in workflow.kinds.values)
        if (!kind.isRoot && kind.directoryName != null)
          kind.directoryName!: kind,
    };

    final plansDir = Directory(_join(dandoriDir.path, 'plans'));
    final rows = <Stored>[];
    final pathsById = <String, String>{};
    final rootDirsById = <String, String>{};
    final rootLayoutsById = <String, RootLayout>{};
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
        rootDirsById: rootDirsById,
        rootLayoutsById: rootLayoutsById,
        storeDiagnostics: diagnostics,
        storeExists: true,
        faultHook: faultHook,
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
        rootDirsById: rootDirsById,
        rootLayoutsById: rootLayoutsById,
        storeDiagnostics: diagnostics,
        storeExists: true,
        faultHook: faultHook,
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
        rootDirsById: rootDirsById,
        rootLayoutsById: rootLayoutsById,
        storeDiagnostics: diagnostics,
        storeExists: true,
        faultHook: faultHook,
      );
    }

    final planFolders = plansDir.listSync(recursive: false, followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    final seenRootLower = <String, String>{};
    final loadedChildren =
        <
          ({
            String id,
            String filePath,
            String folderPath,
            String? folderRootId,
          })
        >[];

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

      final folderLower = planFolderName.toLowerCase();
      final priorFolder = seenRootLower[folderLower];
      if (priorFolder != null) {
        diagnostics.add(
          Diagnostic(
            location: planFolderName,
            rule: 'store.case_alias',
            reason:
                'Folder "$planFolderName" conflicts by case with "$priorFolder" in .dandori/plans.',
            repair: 'Remove or rename the case-colliding directory.',
          ),
        );
      } else {
        seenRootLower[folderLower] = planFolderName;
      }

      final classifiedFolder = classifyRootFolder(planFolderName, workflow);
      if (classifiedFolder == null) {
        final expectedFormats = rootKinds
            .map(
              (k) =>
                  '"${k.prefix}-<32 lowercase hex>" or "<slug>-${k.prefix}-<8..32 lowercase hex>"',
            )
            .join(' or ');
        diagnostics.add(
          Diagnostic(
            location: planFolderName,
            rule: 'store.casing',
            reason:
                'Root folder "$planFolderName" does not match $expectedFormats.',
            repair:
                'Rename the folder to a valid legacy or readable root stem.',
          ),
        );
      }

      final expectedRootFileName =
          classifiedFolder?.layout == RootLayout.readable
          ? '$planFolderName.md'
          : legacyRootFileName;

      final planChildren = Directory(planEntry.path).listSync(
        recursive: false,
        followLinks: false,
      )..sort((a, b) => a.path.compareTo(b.path));

      final childDirs = <FileSystemEntity>[];
      String? folderRootId;

      // Decode the sole root first, then child directories.
      for (final child in planChildren) {
        final childName = _basename(child.path);
        final childType = FileSystemEntity.typeSync(
          child.path,
          followLinks: false,
        );
        if (childType == FileSystemEntityType.link) {
          final loc = childName == expectedRootFileName
              ? planFolderName
              : child.path;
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

        if (childType == FileSystemEntityType.directory) {
          childDirs.add(child);
          continue;
        }

        if (childType == FileSystemEntityType.file) {
          if (_tempFilePattern.hasMatch(childName)) {
            _deleteStaleTempFile(child.path);
            continue;
          }
          if (childName != expectedRootFileName) {
            diagnostics.add(
              Diagnostic(
                location: planFolderName,
                rule: 'store.layout',
                reason:
                    'Unexpected file "$childName" in root folder "$planFolderName"; expected "$expectedRootFileName".',
                repair: 'Rename or remove "$childName".',
              ),
            );
            continue;
          }
          if (classifiedFolder != null) {
            final decodedId = _readRecordFile(
              filePath: child.path,
              expectedPlanFolder: planFolderName,
              expectedKind: classifiedFolder.kind,
              expectedStem: planFolderName,
              expectedLayout: classifiedFolder.layout,
              readableStem: classifiedFolder.readable,
              codec: codec,
              rows: rows,
              pathsById: pathsById,
              diagnostics: diagnostics,
            );
            if (decodedId != null) {
              folderRootId = decodedId;
              rootDirsById.putIfAbsent(decodedId, () => planEntry.path);
              rootLayoutsById.putIfAbsent(
                decodedId,
                () => classifiedFolder.layout,
              );
            }
          }
          continue;
        }

        diagnostics.add(
          Diagnostic(
            location: child.path,
            rule: 'store.layout',
            reason:
                'Unexpected entry "${child.path}" inside "$planFolderName".',
            repair: 'Remove unexpected entries from "$planFolderName".',
          ),
        );
      }

      for (final child in childDirs) {
        final childName = _basename(child.path);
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
              reason: 'Directory "${child.path}" resolves outside store root.',
              repair: 'Store all records inside the project root.',
            ),
          );
          continue;
        }

        final itemEntries = Directory(child.path).listSync(
          recursive: false,
          followLinks: false,
        )..sort((a, b) => a.path.compareTo(b.path));
        final seenFileLower = <String, String>{};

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
                    'Unexpected file "$fileName" in "$childName"; expected "<stem>.md".',
                repair: 'Remove non-Markdown files from "$childName".',
              ),
            );
            continue;
          }
          final fileLower = fileName.toLowerCase();
          final priorFile = seenFileLower[fileLower];
          if (priorFile != null) {
            diagnostics.add(
              Diagnostic(
                location: fileName.substring(0, fileName.length - 3),
                rule: 'store.case_alias',
                reason:
                    'File "$fileName" conflicts by case with "$priorFile" in "$childName".',
                repair: 'Remove or rename the case-colliding file.',
              ),
            );
          } else {
            seenFileLower[fileLower] = fileName;
          }

          final stem = fileName.substring(0, fileName.length - 3);
          final classifiedChild = classifyChildStem(stem, expectedKind);
          if (classifiedChild == null) {
            diagnostics.add(
              Diagnostic(
                location: stem,
                rule: 'store.casing',
                reason:
                    'File "$fileName" in "$childName" does not match "${expectedKind.prefix}-<32 lowercase hex>.md" or "<slug>-${expectedKind.prefix}-<8..32 lowercase hex>.md".',
                repair:
                    'Rename "$fileName" to match its exact lowercase ID or readable stem and kind folder.',
              ),
            );
          } else if (classifiedFolder != null &&
              classifiedChild.layout != classifiedFolder.layout) {
            diagnostics.add(
              Diagnostic(
                location: stem,
                rule: 'store.mixed_layout',
                reason:
                    'Record "$fileName" uses ${classifiedChild.layout.name} naming inside ${classifiedFolder.layout.name} root "$planFolderName".',
                repair: 'Keep all records under a root in one layout, or run "dandori migrate-store".',
              ),
            );
          }

          final decodedId = _readRecordFile(
            filePath: itemEntry.path,
            expectedPlanFolder: planFolderName,
            expectedKind: expectedKind,
            expectedStem: stem,
            expectedLayout: classifiedChild?.layout,
            readableStem: classifiedChild?.readable,
            codec: codec,
            rows: rows,
            pathsById: pathsById,
            diagnostics: diagnostics,
          );
          if (decodedId != null) {
            loadedChildren.add((
              id: decodedId,
              filePath: itemEntry.path,
              folderPath: planEntry.path,
              folderRootId: folderRootId,
            ));
          }
        }
      }
    }

    // Verify logical root membership for every loaded child.
    final rowsById = <String, Stored>{};
    for (final row in rows) {
      final id = row.item.fields['id'] as String;
      rowsById.putIfAbsent(id, () => row);
    }
    for (final child in loadedChildren) {
      final logicalRootId = _findLogicalRootId(child.id, rowsById, workflow);
      if (logicalRootId == null) continue;
      final expectedFolder = rootDirsById[logicalRootId];
      if ((child.folderRootId != null && logicalRootId != child.folderRootId) ||
          (expectedFolder != null && expectedFolder != child.folderPath)) {
        diagnostics.add(
          Diagnostic(
            location: child.id,
            field: 'parent',
            rule: 'store.misplaced',
            reason:
                'Record "${child.id}" belongs to root "$logicalRootId" but is stored in "${child.filePath}".',
            repair: 'Move "${child.id}" under root "$logicalRootId".',
          ),
        );
      }
    }

    rows.sort(
      (a, b) => (a.item.fields['id'] as String).compareTo(
        b.item.fields['id'] as String,
      ),
    );

    return _MarkdownSnapshot(
      storeRoot: rootDir.path,
      plansDir: plansDir,
      codec: codec,
      rows: rows,
      pathsById: pathsById,
      rootDirsById: rootDirsById,
      rootLayoutsById: rootLayoutsById,
      storeDiagnostics: diagnostics,
      storeExists: true,
      faultHook: faultHook,
      needsFirstInitGitignore: needsFirstInitGitignore && rows.isEmpty,
    );
  }

  static String? _findLogicalRootId(
    String startId,
    Map<String, Stored> rowsById,
    Workflow workflow,
  ) {
    final start = rowsById[startId];
    if (start == null) return null;
    var cursor = start.item.fields['parent'] as String?;
    final seen = <String>{startId};
    while (cursor != null && seen.add(cursor)) {
      final parentRow = rowsById[cursor];
      if (parentRow == null) return null;
      final kindName = parentRow.item.fields['kind'] as String;
      final kindSpec = workflow.kinds[kindName];
      if (kindSpec == null) return null;
      if (kindSpec.isRoot) return cursor;
      cursor = parentRow.item.fields['parent'] as String?;
    }
    return null;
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

  static String? _readRecordFile({
    required String filePath,
    required String expectedPlanFolder,
    required KindSpec expectedKind,
    required String expectedStem,
    required RootLayout? expectedLayout,
    required ParsedReadableStem? readableStem,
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
        location: expectedStem,
      );
    }

    final String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } on FormatException catch (error) {
      diagnostics.add(
        Diagnostic(
          location: expectedStem,
          rule: 'store.utf8',
          reason: 'Invalid UTF-8 in "$filePath": ${error.message}',
          repair: 'Restore "$filePath" as valid UTF-8.',
        ),
      );
      return null;
    }

    final Stored stored;
    try {
      stored = codec.decode(text, allowDraftEdits: true);
    } on FormatException catch (error) {
      diagnostics.add(
        Diagnostic(
          location: expectedStem,
          rule: 'store.decode',
          reason: 'Failed to decode "$filePath": ${error.message}',
          repair: 'Repair "$filePath" from a valid revision.',
        ),
      );
      return null;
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

    final bool idMatchesStem;
    if (expectedLayout == RootLayout.readable && readableStem != null) {
      idMatchesStem = readableStemMatchesId(readableStem, actualId);
    } else {
      idMatchesStem = actualId == expectedStem;
    }
    if (!idMatchesStem) {
      diagnostics.add(
        Diagnostic(
          location: actualId,
          field: 'id',
          rule: 'store.filename_mismatch',
          reason:
              'Record ID "$actualId" does not match path stem "$expectedStem" ("$filePath").',
          repair: 'Rename the file to match "$actualId".',
        ),
      );
    }
    if (expectedKind.isRoot &&
        expectedLayout == RootLayout.legacy &&
        actualId != expectedPlanFolder) {
      diagnostics.add(
        Diagnostic(
          location: actualId,
          field: 'id',
          rule: 'store.misplaced',
          reason:
              'Root record "$actualId" is placed in folder "$expectedPlanFolder".',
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
    return actualId;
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
      faultHook: faultHook,
      needsFirstInitGitignore: !initialized.lockExistedBefore,
    );
    rows
      ..clear()
      ..addAll(fresh.rows);
    pathsById
      ..clear()
      ..addAll(fresh.pathsById);
    rootDirsById
      ..clear()
      ..addAll(fresh.rootDirsById);
    rootLayoutsById
      ..clear()
      ..addAll(fresh.rootLayoutsById);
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

  String _checkoutPrefix() {
    if (_storeExists) return storeRoot;
    final dir = Directory(storeRoot);
    try {
      if (dir.existsSync()) return dir.resolveSymbolicLinksSync();
    } on FileSystemException {
      // Fall back to absolute path when root cannot be resolved yet.
    }
    return dir.absolute.path;
  }

  Set<String> _existingStemsLower(String dirPath, {required bool stripMd}) {
    final result = <String>{};
    final dir = Directory(dirPath);
    if (FileSystemEntity.typeSync(dirPath, followLinks: false) !=
        FileSystemEntityType.directory) {
      return result;
    }
    for (final entry in dir.listSync(recursive: false, followLinks: false)) {
      var name = _basename(entry.path);
      if (_tempFilePattern.hasMatch(name)) continue;
      if (stripMd && name.toLowerCase().endsWith('.md')) {
        name = name.substring(0, name.length - 3);
      } else if (!stripMd && name.startsWith(stagingDirPrefix)) {
        result.add(name.substring(stagingDirPrefix.length).toLowerCase());
      }
      result.add(name.toLowerCase());
    }
    return result;
  }

  @override
  List<Diagnostic> preflightCreateBatch(List<Item> items) {
    if (items.isEmpty) return const <Diagnostic>[];
    final checkoutPrefix = _checkoutPrefix();
    final budget = PathBudget.forPlatform(
      isWindows: Platform.isWindows,
      isMacOS: Platform.isMacOS,
    );
    final diagnostics = <Diagnostic>[
      ...budget.checkFile(checkoutPrefix, const [storeDirName, 'INDEX.md']),
    ];

    final plansPath =
        _plansDir?.path ??
        _join(_join(checkoutPrefix, storeDirName), storePlansDirName);
    final simRootDirs = Map<String, String>.from(rootDirsById);
    final simRootLayouts = Map<String, RootLayout>.from(rootLayoutsById);
    final simItemsById = <String, Item>{
      for (final row in rows) row.item.fields['id'] as String: row.item,
    };
    final simReservedByDir = <String, Set<String>>{};

    Set<String> reservedFor(String dirPath, {required bool stripMd}) =>
        simReservedByDir.putIfAbsent(
          dirPath,
          () => _existingStemsLower(dirPath, stripMd: stripMd),
        );

    final ordered = items.toList()
      ..sort((a, b) {
        final aKind = workflow.resolveKindForItem(a.fields);
        final bKind = workflow.resolveKindForItem(b.fields);
        final aRoot = aKind?.isRoot == true ? 0 : 1;
        final bRoot = bKind?.isRoot == true ? 0 : 1;
        if (aRoot != bRoot) return aRoot.compareTo(bRoot);
        return (a.fields['id'] as String).compareTo(b.fields['id'] as String);
      });

    for (final item in ordered) {
      final id = item.fields['id'] as String;
      final kindSpec = workflow.resolveKindForItem(item.fields);
      if (kindSpec == null) continue;
      simItemsById[id] = item;

      if (kindSpec.isRoot) {
        final reserved = reservedFor(plansPath, stripMd: false);
        final stem = allocateReadableStem(
          fullId: id,
          title: item.title,
          reservedLower: reserved,
        );
        if (stem == null) {
          diagnostics.add(
            Diagnostic(
              location: id,
              rule: 'store.target_occupied',
              reason:
                  'No available readable directory stem for "$id" under .dandori/plans.',
              repair: 'Remove conflicting entries in .dandori/plans and retry.',
            ),
          );
          continue;
        }
        diagnostics.addAll(
          budget.checkFile(checkoutPrefix, [
            storeDirName,
            storePlansDirName,
            stem,
            '$stem.md',
          ]),
        );
        simRootDirs[id] = _join(plansPath, stem);
        simRootLayouts[id] = RootLayout.readable;
      } else {
        final parentId = item.fields['parent'] as String?;
        final rootId = parentId == null
            ? null
            : _findRootPlanIdIn(parentId, simItemsById);
        if (rootId == null) continue;
        final rootDir = simRootDirs[rootId];
        final rootLayout = simRootLayouts[rootId];
        if (rootDir == null || rootLayout == null) continue;
        final rootFolderName = _basename(rootDir);
        final dirName = kindSpec.directoryName!;
        final childDir = _join(rootDir, dirName);
        final reserved = reservedFor(childDir, stripMd: true);

        if (rootLayout == RootLayout.legacy) {
          if (!reserved.add(id.toLowerCase())) {
            diagnostics.add(
              Diagnostic(
                location: id,
                rule: 'store.target_occupied',
                reason:
                    'Target file "$id.md" already exists under "$rootFolderName/$dirName".',
                repair: 'Remove the conflicting file and retry.',
              ),
            );
            continue;
          }
          diagnostics.addAll(
            budget.checkFile(checkoutPrefix, [
              storeDirName,
              storePlansDirName,
              rootFolderName,
              dirName,
              '$id.md',
            ]),
          );
        } else {
          final stem = allocateReadableStem(
            fullId: id,
            title: item.title,
            reservedLower: reserved,
          );
          if (stem == null) {
            diagnostics.add(
              Diagnostic(
                location: id,
                rule: 'store.target_occupied',
                reason:
                    'No available readable filename stem for "$id" under "$rootFolderName/$dirName".',
                repair:
                    'Remove conflicting entries in "$rootFolderName/$dirName" and retry.',
              ),
            );
            continue;
          }
          diagnostics.addAll(
            budget.checkFile(checkoutPrefix, [
              storeDirName,
              storePlansDirName,
              rootFolderName,
              dirName,
              '$stem.md',
            ]),
          );
        }
      }
    }

    return diagnostics;
  }

  @override
  List<Diagnostic> preflightReplace(String id) {
    final targetPath = pathsById[id];
    if (targetPath == null) return const <Diagnostic>[];
    final checkoutPrefix = _checkoutPrefix();
    final budget = PathBudget.forPlatform(
      isWindows: Platform.isWindows,
      isMacOS: Platform.isMacOS,
    );
    final diagnostics = <Diagnostic>[
      ...budget.checkFile(checkoutPrefix, const [storeDirName, 'INDEX.md']),
    ];
    final normPrefix = checkoutPrefix.endsWith(Platform.pathSeparator)
        ? checkoutPrefix
        : '$checkoutPrefix${Platform.pathSeparator}';
    final caseInsensitive = Platform.isWindows || Platform.isMacOS;
    final prefixMatch = caseInsensitive
        ? targetPath.toLowerCase().startsWith(normPrefix.toLowerCase())
        : targetPath.startsWith(normPrefix);
    if (prefixMatch) {
      final rel = targetPath.substring(normPrefix.length);
      final segments = rel
          .split(RegExp(r'[/\\]'))
          .where((s) => s.isNotEmpty)
          .toList();
      if (segments.isNotEmpty) {
        diagnostics.addAll(budget.checkFile(checkoutPrefix, segments));
      }
    } else {
      final parentPath = File(targetPath).parent.path;
      diagnostics.addAll(budget.checkFile(parentPath, [_basename(targetPath)]));
    }
    return diagnostics;
  }

  String _indexFilePath() {
    final dandoriPath =
        _plansDir?.parent.path ?? _join(_checkoutPrefix(), storeDirName);
    return _join(dandoriPath, storeIndexFileName);
  }

  Map<String, String> _relativeRootPathsById() {
    final result = <String, String>{};
    for (final entry in rootDirsById.entries) {
      final rootId = entry.key;
      final filePath = pathsById[rootId];
      if (filePath == null) continue;
      final folderName = _basename(entry.value);
      final fileName = _basename(filePath);
      result[rootId] = '$storePlansDirName/$folderName/$fileName';
    }
    return result;
  }

  @override
  List<Diagnostic> checkIndexOwnership() {
    final indexPath = _indexFilePath();
    final type = FileSystemEntity.typeSync(indexPath, followLinks: false);
    if (type == FileSystemEntityType.notFound) return const <Diagnostic>[];
    if (type == FileSystemEntityType.link) {
      return const [
        Diagnostic(
          location: storeIndexRelPath,
          rule: 'store.symlink',
          reason:
              'Index path "$storeIndexRelPath" must not be a symbolic link or junction.',
          repair: 'Remove the link at "$storeIndexRelPath" and retry.',
        ),
      ];
    }
    if (type != FileSystemEntityType.file) {
      return const [
        Diagnostic(
          location: storeIndexRelPath,
          rule: 'store.layout',
          reason:
              'Index path "$storeIndexRelPath" exists and is not a regular file.',
          repair:
              'Remove or rename the non-file entry at "$storeIndexRelPath" and retry.',
        ),
      ];
    }
    final bytes = _readFileBytes(indexPath, storeIndexRelPath);
    if (classifyIndexBytes(bytes) == IndexOwnership.userOwned) {
      return const [
        Diagnostic(
          location: storeIndexRelPath,
          rule: 'store.index_occupied',
          reason:
              '"$storeIndexRelPath" is a user-owned file without the Dandori generated-index marker.',
          repair:
              'Rename or remove "$storeIndexRelPath", commit that change if tracked, and retry.',
        ),
      ];
    }
    return const <Diagnostic>[];
  }

  @override
  ({List<Diagnostic> errors, List<Diagnostic> warnings}) inspectIndexFreshness(
    GraphSnapshot graph,
  ) {
    if (!_storeExists) {
      return (errors: const <Diagnostic>[], warnings: const <Diagnostic>[]);
    }
    final ownershipErrors = checkIndexOwnership();
    if (ownershipErrors.isNotEmpty) {
      return (errors: ownershipErrors, warnings: const <Diagnostic>[]);
    }

    final indexPath = _indexFilePath();
    final type = FileSystemEntity.typeSync(indexPath, followLinks: false);
    if (rows.isEmpty) {
      if (type == FileSystemEntityType.notFound) {
        return (errors: const <Diagnostic>[], warnings: const <Diagnostic>[]);
      }
      final expected = renderStoreIndex(
        graph: graph,
        relativeRootPathsById: _relativeRootPathsById(),
      );
      final actual = _readFileBytes(indexPath, storeIndexRelPath);
      if (!_bytesEqual(actual, expected)) {
        return (
          errors: const [
            Diagnostic(
              location: storeIndexRelPath,
              rule: 'store.index_stale',
              reason: 'Generated "$storeIndexRelPath" is out of date.',
              repair:
                  'Run "dandori reindex" to regenerate "$storeIndexRelPath".',
            ),
          ],
          warnings: const <Diagnostic>[],
        );
      }
      return (errors: const <Diagnostic>[], warnings: const <Diagnostic>[]);
    }

    final expected = renderStoreIndex(
      graph: graph,
      relativeRootPathsById: _relativeRootPathsById(),
    );

    if (type == FileSystemEntityType.notFound) {
      final allLegacy =
          rootLayoutsById.isNotEmpty &&
          rootLayoutsById.values.every((layout) => layout == RootLayout.legacy);
      const stale = Diagnostic(
        location: storeIndexRelPath,
        rule: 'store.index_stale',
        reason: 'Generated "$storeIndexRelPath" is missing.',
        repair: 'Run "dandori reindex" to generate "$storeIndexRelPath".',
      );
      if (allLegacy && graph.isValid && storeDiagnostics.isEmpty) {
        return (errors: const <Diagnostic>[], warnings: const [stale]);
      }
      return (errors: const [stale], warnings: const <Diagnostic>[]);
    }

    final actual = _readFileBytes(indexPath, storeIndexRelPath);
    if (!_bytesEqual(actual, expected)) {
      return (
        errors: const [
          Diagnostic(
            location: storeIndexRelPath,
            rule: 'store.index_stale',
            reason:
                'Generated "$storeIndexRelPath" is stale, edited, or has merge conflicts.',
            repair: 'Run "dandori reindex" to regenerate "$storeIndexRelPath".',
          ),
        ],
        warnings: const <Diagnostic>[],
      );
    }
    return (errors: const <Diagnostic>[], warnings: const <Diagnostic>[]);
  }

  @override
  ({String action, List<Diagnostic> errors}) refreshIndex(
    GraphSnapshot graph, {
    bool dryRun = false,
  }) {
    final ownershipErrors = checkIndexOwnership();
    if (ownershipErrors.isNotEmpty) {
      return (action: 'refused', errors: ownershipErrors);
    }

    final budget = PathBudget.forPlatform(
      isWindows: Platform.isWindows,
      isMacOS: Platform.isMacOS,
    );
    final budgetErrors = budget.checkFile(_checkoutPrefix(), const [
      storeDirName,
      storeIndexFileName,
    ]);
    if (budgetErrors.isNotEmpty) {
      return (action: 'refused', errors: budgetErrors);
    }

    final indexPath = _indexFilePath();
    final expected = renderStoreIndex(
      graph: graph,
      relativeRootPathsById: _relativeRootPathsById(),
    );
    final type = FileSystemEntity.typeSync(indexPath, followLinks: false);
    if (type == FileSystemEntityType.file) {
      final actual = _readFileBytes(indexPath, storeIndexRelPath);
      if (_bytesEqual(actual, expected)) {
        return (action: 'unchanged', errors: const <Diagnostic>[]);
      }
      if (dryRun) {
        return (action: 'update', errors: const <Diagnostic>[]);
      }
      // Recheck ownership right before replacing.
      final recheck = checkIndexOwnership();
      if (recheck.isNotEmpty) {
        return (action: 'refused', errors: recheck);
      }
      _writeAtomically(
        indexPath,
        expected,
        location: storeIndexRelPath,
        faultOp: 'index.write',
      );
      return (action: 'updated', errors: const <Diagnostic>[]);
    }

    if (dryRun) {
      return (action: 'create', errors: const <Diagnostic>[]);
    }
    _writeAtomically(
      indexPath,
      expected,
      location: storeIndexRelPath,
      faultOp: 'index.write',
    );
    return (action: 'created', errors: const <Diagnostic>[]);
  }

  String? _findRootPlanIdIn(String parentId, Map<String, Item> itemsById) {
    var cursor = parentId;
    final seen = <String>{};
    while (seen.add(cursor)) {
      final item = itemsById[cursor];
      if (item == null) return null;
      final kindName = item.fields['kind'] as String;
      final kindSpec = workflow.kinds[kindName];
      if (kindSpec == null) return null;
      if (kindSpec.isRoot) return cursor;
      final next = item.fields['parent'] as String?;
      if (next == null) return null;
      cursor = next;
    }
    return null;
  }

  @override
  Future<Stored> create(Item item) async {
    final id = item.fields['id'] as String;
    final kindSpec = workflow.resolveKindForItem(item.fields)!;
    if (pathsById.containsKey(id)) {
      throw StorageException('Record "$id" already exists.', location: id);
    }

    final preflight = preflightCreateBatch([item]);
    if (preflight.isNotEmpty) {
      throw StorageException(
        '[${preflight.first.rule}] ${preflight.first.reason}',
        location: preflight.first.location,
      );
    }

    prepareForWrite();

    if (_needsFirstInitGitignore) {
      _needsFirstInitGitignore = false;
      MarkdownStore._initializeStoreGitignore(
        Directory(storeRoot),
        _plansDir!.parent,
      );
    }

    final placement = _resolveTargetPlacement(item, kindSpec);
    if (FileSystemEntity.typeSync(placement.filePath, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw StorageException(
        'Target file "${placement.filePath}" already exists.',
        location: id,
      );
    }

    final encoded = codec.encode(item);
    final revision = codec.sha256Hex(encoded);
    _writeAtomically(placement.filePath, utf8.encode(encoded), location: id);

    final stored = (item: item, revision: revision, changed: const <String>[]);
    rows.add(stored);
    pathsById[id] = placement.filePath;
    if (kindSpec.isRoot) {
      rootDirsById[id] = placement.rootDirPath;
      rootLayoutsById[id] = RootLayout.readable;
    }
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

  ({String filePath, String rootDirPath}) _resolveTargetPlacement(
    Item item,
    KindSpec kindSpec,
  ) {
    final id = item.fields['id'] as String;
    final plansPath = _plansDir!.path;
    if (kindSpec.isRoot) {
      final reserved = _existingStemsLower(plansPath, stripMd: false);
      final stem = allocateReadableStem(
        fullId: id,
        title: item.title,
        reservedLower: reserved,
      );
      if (stem == null) {
        throw StorageException(
          'No available readable directory stem for "$id" under "$plansPath".',
          location: id,
        );
      }
      final rootDirPath = _join(plansPath, stem);
      return (
        filePath: _join(rootDirPath, '$stem.md'),
        rootDirPath: rootDirPath,
      );
    }
    final rootId = _findRootPlanId(item.fields['parent'] as String);
    final rootDirPath = rootDirsById[rootId];
    final rootLayout = rootLayoutsById[rootId];
    if (rootDirPath == null || rootLayout == null) {
      throw StorageException(
        'Root directory for "$rootId" not found while resolving storage path.',
        location: id,
      );
    }
    final dirName = kindSpec.directoryName!;
    final childDir = _join(rootDirPath, dirName);
    if (rootLayout == RootLayout.legacy) {
      return (filePath: _join(childDir, '$id.md'), rootDirPath: rootDirPath);
    }
    final reserved = _existingStemsLower(childDir, stripMd: true);
    final stem = allocateReadableStem(
      fullId: id,
      title: item.title,
      reservedLower: reserved,
    );
    if (stem == null) {
      throw StorageException(
        'No available readable filename stem for "$id" under "$childDir".',
        location: id,
      );
    }
    return (filePath: _join(childDir, '$stem.md'), rootDirPath: rootDirPath);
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
    String faultOp = 'record.write',
  }) {
    faultHook?.call(faultOp, targetPath);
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

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
