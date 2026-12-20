import 'package:crypto/crypto.dart';
import 'package:dandori/dandori.dart';
import 'package:dandori/src/graph.dart';
import 'package:dandori/src/integrity.dart';
import 'package:dandori/src/store.dart';
import 'package:dandori/src/test_lock.dart';

typedef SuiteSelection = ({
  List<String> run,
  Map<String, List<String>> skipped,
  Map<String, List<String>> retired,
});

final RegExp _commitShaPattern = RegExp(r'^[0-9a-f]{40}(?:[0-9a-f]{24})?$');
const Set<String> _regularFileModes = {'100644', '100755'};

bool _isDartTestSuitePath(String path) =>
    path.startsWith('test/') && path.endsWith('_test.dart');

void _validateSuitePath(String path) {
  final err = validateTestLockPath(path, 'test');
  if (err != null) {
    throw FormatException('Unsafe test suite path "$path": $err');
  }
  if (!_isDartTestSuitePath(path)) {
    throw FormatException(
      'Discovered path "$path" is not a regular Dart test suite under "test/".',
    );
  }
}

List<String> _formatClaimIds(List<TestLockClaim> claims) {
  final ordered = List<TestLockClaim>.from(claims)
    ..sort((a, b) {
      final byUnit = a.unitId.compareTo(b.unitId);
      if (byUnit != 0) return byUnit;
      return a.taskId.compareTo(b.taskId);
    });
  final ids = <String>[];
  final seen = <String>{};
  for (final claim in ordered) {
    if (seen.add(claim.unitId)) ids.add(claim.unitId);
    if (seen.add(claim.taskId)) ids.add(claim.taskId);
  }
  return List<String>.unmodifiable(ids);
}

/// Claim lists contain the responsible unit and task IDs for each path.
/// Invalid or incomplete evidence throws FormatException before launch.
Future<SuiteSelection> selectSuites({
  required Store store,
  required DocumentCodec codec,
  required ComparisonSource source,
  required String checkout,
  required List<String> discovered,
}) async {
  if (!_commitShaPattern.hasMatch(checkout)) {
    throw FormatException('Invalid checkout commit SHA "$checkout".');
  }

  // Take one consistent locked snapshot and release the store lock before any
  // Git reads.
  final graph = await store.locked((snapshot) async {
    final extra = <Diagnostic>[];
    if (snapshot is DiagnosticSnapshot) {
      if (!snapshot.storeExists) {
        extra.add(
          Diagnostic(
            location: snapshot.storeRoot,
            rule: 'store.not_found',
            reason: 'No ".dandori" store exists under "${snapshot.storeRoot}".',
            repair: 'Ensure the checkout contains a valid ".dandori" store.',
          ),
        );
      }
      extra.addAll(snapshot.storeDiagnostics);
    }
    return analyzeGraph(
      snapshot.list().toList(),
      codec,
      extraDiagnostics: extra,
    );
  });

  if (!graph.isValid) {
    final details = graph.diagnostics
        .map((d) => '${d.location} [${d.rule}]: ${d.reason}')
        .join('; ');
    throw FormatException('Invalid Dandori store: $details');
  }
  if (graph.byId.isEmpty) {
    throw const FormatException('Dandori store contains no records.');
  }

  final committedTree = await source.tree(checkout);

  // Validate discovered suite paths and check for duplicates or case aliases.
  final discoveredExact = <String>{};
  final discoveredLower = <String, String>{};
  for (final path in discovered) {
    _validateSuitePath(path);
    if (!discoveredExact.add(path)) {
      throw FormatException('Duplicate discovered suite path "$path".');
    }
    final lower = path.toLowerCase();
    final prior = discoveredLower[lower];
    if (prior != null) {
      throw FormatException(
        'Case collision between discovered suites "$prior" and "$path".',
      );
    }
    discoveredLower[lower] = path;
    final treeEntry = committedTree[path];
    if (treeEntry == null) {
      throw FormatException(
        'Discovered suite "$path" is missing from committed tree "$checkout".',
      );
    }
    if (!_regularFileModes.contains(treeEntry.mode)) {
      throw FormatException(
        'Discovered suite "$path" has non-regular Git mode "${treeEntry.mode}" in "$checkout".',
      );
    }
  }

  // Reconcile committed test suites with discovered inventory.
  final committedLower = <String, String>{};
  for (final entry in committedTree.entries) {
    final path = entry.key;
    if (!_isDartTestSuitePath(path)) continue;
    _validateSuitePath(path);
    final lower = path.toLowerCase();
    final prior = committedLower[lower];
    if (prior != null) {
      throw FormatException(
        'Case collision between committed suites "$prior" and "$path".',
      );
    }
    committedLower[lower] = path;
    if (!_regularFileModes.contains(entry.value.mode)) {
      throw FormatException(
        'Committed suite "$path" has non-regular Git mode "${entry.value.mode}" in "$checkout".',
      );
    }
    if (!discoveredExact.contains(path)) {
      throw FormatException(
        'Committed suite "$path" in "$checkout" is missing from discovered test inventory.',
      );
    }
  }

  // Index all lock claims once across all units, validating every manifest
  // entry's assignment before filtering (including helpers and terminal units).
  final claimsByPath = <String, List<TestLockClaim>>{};
  final sortedUnitIds = graph.byId.keys.toList()..sort();
  for (final unitId in sortedUnitIds) {
    final lockState = testLockStateOf(graph, unitId);
    final manifest = lockState?.manifest;
    if (lockState == null || manifest == null) continue;
    final files = (manifest['files'] as List).cast<Fields>();
    if (files.isEmpty) continue;

    final unitKind = graph.kindOf(unitId);
    final unitStatus = graph.statusOf(unitId);
    final unitIsLive = unitKind.liveStatuses.contains(unitStatus);
    final directTasks = directTaskChildrenOf(graph, unitId).toSet();

    for (final entry in files) {
      final path = entry['path'] as String;
      final assoc = lockState.effectiveAssociationFor(entry);
      if (assoc.task == null || assoc.introduced == null) {
        throw FormatException(
          'Locked path "$path" on unit "$unitId" has no sealed task ownership or introduction provenance. '
          'Upgrade the lock with explicit direct child task IDs before running CI selection.',
        );
      }
      final taskId = assoc.task!;
      if (!directTasks.contains(taskId) || !graph.byId.containsKey(taskId)) {
        throw FormatException(
          'Locked path "$path" on unit "$unitId" references missing or non-child task "$taskId".',
        );
      }
      final taskKind = graph.kindOf(taskId);
      final taskStatus = graph.statusOf(taskId);
      final taskIsLive = taskKind.liveStatuses.contains(taskStatus);
      final taskIsDropped =
          taskKind.droppedStatus != null &&
          taskStatus == taskKind.droppedStatus;

      claimsByPath.putIfAbsent(path, () => <TestLockClaim>[]).add((
        unitId: unitId,
        unitIsLive: unitIsLive,
        taskId: taskId,
        taskIsLive: taskIsLive,
        taskIsDropped: taskIsDropped,
        introduced: assoc.introduced!,
        lockState: lockState,
        manifestEntry: entry,
      ));
    }
  }

  // Classify missing claimed paths (retired vs missing live suite vs historical
  // finished lock).
  final retired = <String, List<String>>{};
  final sortedClaimedPaths = claimsByPath.keys.toList()..sort();
  for (final path in sortedClaimedPaths) {
    final claims = claimsByPath[path]!;
    if (committedTree.containsKey(path)) continue;
    if (isRetiredLockedPath(
      path: path,
      claims: claims,
      committedTree: committedTree,
      workingPresent: discoveredExact.contains(path),
      isSuitePath: _isDartTestSuitePath,
    )) {
      retired[path] = _formatClaimIds(claims);
      continue;
    }
    for (final claim in claims) {
      if (claim.unitIsLive) {
        throw FormatException(
          'Locked file "$path" under live unit "${claim.unitId}" (task "${claim.taskId}") '
          'is missing from commit "$checkout".',
        );
      }
    }
  }

  // Decide run vs skip for each discovered suite in sorted order.
  final run = <String>[];
  final skipped = <String, List<String>>{};
  final sizeCache = <String, int>{};
  final blobDigestCache = <String, String>{};
  final discoveredSorted = discoveredExact.toList()..sort();

  for (final path in discoveredSorted) {
    final claims = claimsByPath[path];
    if (claims == null || claims.isEmpty) {
      run.add(path);
      continue;
    }
    final canSkip = claims.every(
      (c) => c.introduced && c.unitIsLive && c.taskIsLive,
    );
    if (!canSkip) {
      run.add(path);
      continue;
    }

    // Verify exact regular-file match in the checked-out commit against every
    // effective lock expectation (including latest grants, mode, size limits,
    // and allowed pending-marker deletion).
    final treeEntry = committedTree[path]!;
    for (final claim in claims) {
      final exp = claim.lockState.effectiveExpectationFor(claim.manifestEntry);
      if (treeEntry.mode != exp.mode) {
        throw FormatException(
          'Skip candidate "$path" in "$checkout" has mode "${treeEntry.mode}", '
          'expected "${exp.mode}" for unit "${claim.unitId}".',
        );
      }
      final manifestPolicy = claim.lockState.manifest!['policy'] as Fields;
      final maxFileBytes = manifestPolicy['maxFileBytes'] as int;
      final oid = treeEntry.object;
      var byteSize = sizeCache[oid];
      if (byteSize == null) {
        byteSize = await source.blobSize(oid);
        sizeCache[oid] = byteSize;
      }
      if (byteSize > maxFileBytes) {
        throw FormatException(
          'Skip candidate "$path" in "$checkout" is $byteSize bytes, exceeding limit $maxFileBytes.',
        );
      }
      var observedSha = blobDigestCache[oid];
      if (observedSha == null) {
        final bytes = await source.blob(oid);
        if (bytes.length > maxFileBytes) {
          throw FormatException(
            'Skip candidate "$path" in "$checkout" is ${bytes.length} bytes, exceeding limit $maxFileBytes.',
          );
        }
        observedSha = sha256.convert(bytes).toString();
        blobDigestCache[oid] = observedSha;
      }
      final matches = exp.strippedSha256 != null
          ? (observedSha == exp.sha256 || observedSha == exp.strippedSha256)
          : (observedSha == exp.sha256);
      if (!matches) {
        throw FormatException(
          'Skip candidate "$path" in "$checkout" digest "$observedSha" does not match '
          'locked expectation "${exp.sha256}" for unit "${claim.unitId}".',
        );
      }
    }
    skipped[path] = _formatClaimIds(claims);
  }

  if (run.isEmpty) {
    throw const FormatException(
      'Suite selection left zero runnable test suites.',
    );
  }

  return (
    run: List<String>.unmodifiable(run),
    skipped: Map<String, List<String>>.unmodifiable(skipped),
    retired: Map<String, List<String>>.unmodifiable(retired),
  );
}

String _escapeSummaryPath(String path) {
  final buffer = StringBuffer();
  for (final unit in path.codeUnits) {
    if (unit == 0x5C) {
      buffer.write(r'\\');
    } else if (unit == 0x60) {
      buffer.write(r'\`');
    } else if (unit < 0x20 || unit == 0x7F) {
      buffer.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
    } else {
      buffer.writeCharCode(unit);
    }
  }
  return buffer.toString();
}

String _formatSelectionSummary(String checkout, SuiteSelection selection) {
  final buffer = StringBuffer()
    ..writeln('### CI test selection')
    ..writeln()
    ..writeln('- Checkout SHA: `$checkout`')
    ..writeln('- Run suites: ${selection.run.length}')
    ..writeln('- Skipped suites: ${selection.skipped.length}')
    ..writeln('- Retired suites: ${selection.retired.length}');
  if (selection.skipped.isNotEmpty) {
    buffer.writeln('- Skipped:');
    final paths = selection.skipped.keys.toList()..sort();
    for (final path in paths) {
      final claims = selection.skipped[path]!.join(', ');
      buffer.writeln('  - `${_escapeSummaryPath(path)}` ($claims)');
    }
  }
  if (selection.retired.isNotEmpty) {
    buffer.writeln('- Retired:');
    final paths = selection.retired.keys.toList()..sort();
    for (final path in paths) {
      final claims = selection.retired[path]!.join(', ');
      buffer.writeln('  - `${_escapeSummaryPath(path)}` ($claims)');
    }
  }
  return buffer.toString();
}

List<List<String>> _batchSuitePaths(List<String> paths, int maxArgumentUnits) {
  if (maxArgumentUnits < 1) {
    throw FormatException(
      'maxArgumentUnits must be positive, got $maxArgumentUnits.',
    );
  }
  final batches = <List<String>>[];
  var current = <String>[];
  var currentUnits = 0;
  for (final path in paths) {
    final pathUnits = path.length;
    if (pathUnits > maxArgumentUnits) {
      throw FormatException(
        'Suite path "$path" ($pathUnits units) exceeds maxArgumentUnits ($maxArgumentUnits).',
      );
    }
    final nextUnits = current.isEmpty
        ? pathUnits
        : currentUnits + 1 + pathUnits;
    if (current.isNotEmpty && nextUnits > maxArgumentUnits) {
      batches.add(List<String>.unmodifiable(current));
      current = <String>[path];
      currentUnits = pathUnits;
    } else {
      current.add(path);
      currentUnits = nextUnits;
    }
  }
  if (current.isNotEmpty) {
    batches.add(List<String>.unmodifiable(current));
  }
  return batches;
}

/// CI-only entry, with process and reporting effects supplied by the host.
Future<int> runCiSuites({
  required Store store,
  required DocumentCodec codec,
  required ComparisonSource source,
  required Map<String, String> environment,
  required List<String> discovered,
  required Future<int> Function(List<String> paths) launch,
  required void Function(String message) report,
  int maxArgumentUnits = 24000,
}) async {
  if (environment['CI'] != 'true') {
    report('CI suite selection requires CI=true.');
    return 1;
  }
  final expectedCheckout = environment['DANDORI_CI_CHECKOUT_SHA']?.trim();
  if (expectedCheckout == null ||
      !_commitShaPattern.hasMatch(expectedCheckout)) {
    report(
      'Missing or invalid DANDORI_CI_CHECKOUT_SHA: "${expectedCheckout ?? ''}".',
    );
    return 1;
  }

  final String headBefore;
  try {
    headBefore = await source.head();
  } catch (error) {
    report('Failed to read checkout HEAD before selection: $error');
    return 1;
  }
  if (headBefore != expectedCheckout) {
    report(
      'Checkout HEAD "$headBefore" does not match DANDORI_CI_CHECKOUT_SHA "$expectedCheckout".',
    );
    return 1;
  }

  final SuiteSelection selection;
  try {
    selection = await selectSuites(
      store: store,
      codec: codec,
      source: source,
      checkout: expectedCheckout,
      discovered: discovered,
    );
  } catch (error) {
    report('CI suite selection failed: $error');
    return 1;
  }

  final String headAfter;
  try {
    headAfter = await source.head();
  } catch (error) {
    report('Failed to re-read checkout HEAD after selection: $error');
    return 1;
  }
  if (headAfter != expectedCheckout) {
    report(
      'Checkout HEAD moved from "$expectedCheckout" to "$headAfter" during suite selection.',
    );
    return 1;
  }

  final List<List<String>> batches;
  try {
    batches = _batchSuitePaths(selection.run, maxArgumentUnits);
  } catch (error) {
    report('CI suite batching failed: $error');
    return 1;
  }
  if (batches.isEmpty) {
    report('CI suite selection produced zero runnable batches.');
    return 1;
  }

  report(_formatSelectionSummary(expectedCheckout, selection));

  var exitStatus = 0;
  for (final batch in batches) {
    try {
      final code = await launch(batch);
      if (code != 0 && exitStatus == 0) {
        exitStatus = code;
      }
    } catch (error) {
      report('Failed to launch test batch: $error');
      if (exitStatus == 0) {
        exitStatus = 1;
      }
    }
  }
  return exitStatus;
}
