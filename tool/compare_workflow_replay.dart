import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Canonical baseline-to-candidate replay state key mapping used by the CLI
/// comparison tool. Every key on both sides must be mapped explicitly.
const Map<String, String> defaultReplayStateMapping = {
  'review': 'review',
  'reviewCycle': 'reviewCycle',
  'proposalPolicy': 'proposalPolicy',
  'codeReview': 'codeReview',
  'testLock': 'testLock',
};

/// Compares prefix replay rows from [baseline] and [candidate] using an
/// explicit [stateMapping] (`baselineKey -> candidateKey`).
///
/// Rejects duplicate `(id, position)` entries on either side, duplicate
/// mapping targets, or any unmapped state key on either side with a
/// [FormatException] naming the offending key/record/position.
///
/// Returns an ordered list of field-level difference maps (`id`, `position`,
/// `field`, `baseline`, `candidate`). An empty list means exact parity.
List<Map<String, Object?>> compareReplayPrefixes(
  List<Map<String, Object?>> baseline,
  List<Map<String, Object?>> candidate,
  Map<String, String> stateMapping,
) {
  final reverseMapping = <String, String>{};
  for (final entry in stateMapping.entries) {
    if (reverseMapping.containsKey(entry.value)) {
      throw FormatException(
        'Duplicate candidate state mapping target "${entry.value}" for '
        '"${reverseMapping[entry.value]}" and "${entry.key}".',
      );
    }
    reverseMapping[entry.value] = entry.key;
  }

  Map<(String, int), Map<String, Object?>> indexRows(
    List<Map<String, Object?>> rows,
    String side,
  ) {
    final indexed = <(String, int), Map<String, Object?>>{};
    for (final row in rows) {
      final id = row['id'];
      final position = row['position'];
      if (id is! String || id.isEmpty || position is! int || position < 1) {
        throw FormatException(
          'Invalid $side replay row key: id="$id", position="$position".',
        );
      }
      final key = (id, position);
      if (indexed.containsKey(key)) {
        throw FormatException(
          'Duplicate $side replay prefix for record "$id" at position $position.',
        );
      }
      final rawState = row['state'];
      if (rawState != null && rawState is! Map) {
        throw FormatException(
          'Invalid $side state map for record "$id" at position $position.',
        );
      }
      if (rawState is Map) {
        for (final stateKey in rawState.keys) {
          final allowed = side == 'baseline'
              ? stateMapping.containsKey(stateKey)
              : reverseMapping.containsKey(stateKey);
          if (!allowed) {
            throw FormatException(
              'Unmapped $side state key "$stateKey" for record "$id" at '
              'position $position.',
            );
          }
        }
      }
      indexed[key] = row;
    }
    return indexed;
  }

  final leftByKey = indexRows(baseline, 'baseline');
  final rightByKey = indexRows(candidate, 'candidate');

  final allKeys =
      <(String, int)>{...leftByKey.keys, ...rightByKey.keys}.toList()
        ..sort((a, b) {
          final idCmp = a.$1.compareTo(b.$1);
          return idCmp != 0 ? idCmp : a.$2.compareTo(b.$2);
        });

  final differences = <Map<String, Object?>>[];

  for (final key in allKeys) {
    final id = key.$1;
    final position = key.$2;
    final left = leftByKey[key];
    final right = rightByKey[key];

    if (left == null || right == null) {
      differences.add(<String, Object?>{
        'id': id,
        'position': position,
        'field': 'prefix',
        'baseline': left,
        'candidate': right,
      });
      continue;
    }

    final topFields = <String>{...left.keys, ...right.keys}
      ..remove('id')
      ..remove('position')
      ..remove('state');
    final sortedTopFields = topFields.toList()..sort();

    for (final field in sortedTopFields) {
      final hasLeft = left.containsKey(field);
      final hasRight = right.containsKey(field);
      if (!hasLeft || !hasRight) {
        differences.add(<String, Object?>{
          'id': id,
          'position': position,
          'field': field,
          'baseline': hasLeft ? left[field] : '<missing>',
          'candidate': hasRight ? right[field] : '<missing>',
        });
        continue;
      }
      _diffValues(
        id: id,
        position: position,
        path: field,
        left: left[field],
        right: right[field],
        out: differences,
      );
    }

    final leftState = (left['state'] as Map?) ?? const <Object?, Object?>{};
    final rightState = (right['state'] as Map?) ?? const <Object?, Object?>{};
    final sortedStateKeys = stateMapping.keys.toList()..sort();
    for (final baselineKey in sortedStateKeys) {
      final candidateKey = stateMapping[baselineKey]!;
      final hasLeft = leftState.containsKey(baselineKey);
      final hasRight = rightState.containsKey(candidateKey);
      if (!hasLeft && !hasRight) continue;
      if (hasLeft != hasRight) {
        differences.add(<String, Object?>{
          'id': id,
          'position': position,
          'field': 'state.$baselineKey',
          'baseline': hasLeft ? leftState[baselineKey] : '<missing>',
          'candidate': hasRight ? rightState[candidateKey] : '<missing>',
        });
        continue;
      }
      _diffValues(
        id: id,
        position: position,
        path: 'state.$baselineKey',
        left: leftState[baselineKey],
        right: rightState[candidateKey],
        out: differences,
      );
    }
  }

  return differences;
}

void _diffValues({
  required String id,
  required int position,
  required String path,
  required Object? left,
  required Object? right,
  required List<Map<String, Object?>> out,
}) {
  if (left is Map && right is Map) {
    final keys = <String>{
      ...left.keys.map((k) => '$k'),
      ...right.keys.map((k) => '$k'),
    }.toList()..sort();
    for (final k in keys) {
      final hasLeft = left.containsKey(k);
      final hasRight = right.containsKey(k);
      if (!hasLeft || !hasRight) {
        out.add(<String, Object?>{
          'id': id,
          'position': position,
          'field': '$path.$k',
          'baseline': hasLeft ? left[k] : '<missing>',
          'candidate': hasRight ? right[k] : '<missing>',
        });
        continue;
      }
      _diffValues(
        id: id,
        position: position,
        path: '$path.$k',
        left: left[k],
        right: right[k],
        out: out,
      );
    }
    return;
  }

  if (left is List && right is List) {
    final maxLen = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < maxLen; i++) {
      if (i >= left.length || i >= right.length) {
        out.add(<String, Object?>{
          'id': id,
          'position': position,
          'field': '$path[$i]',
          'baseline': i < left.length ? left[i] : '<missing>',
          'candidate': i < right.length ? right[i] : '<missing>',
        });
        continue;
      }
      _diffValues(
        id: id,
        position: position,
        path: '$path[$i]',
        left: left[i],
        right: right[i],
        out: out,
      );
    }
    return;
  }

  if (left != right) {
    out.add(<String, Object?>{
      'id': id,
      'position': position,
      'field': path,
      'baseline': left,
      'candidate': right,
    });
  }
}

/// Runs [compareReplayPrefixes] and returns `0` when both sides match
/// identically, or `1` when any prefix or mapped state differs.
Future<int> runReplayComparison(
  List<Map<String, Object?>> baseline,
  List<Map<String, Object?>> candidate,
  Map<String, String> stateMapping,
) async {
  final diffs = compareReplayPrefixes(baseline, candidate, stateMapping);
  return diffs.isEmpty ? 0 : 1;
}

/// Computes a deterministic read-only inventory of all markdown records in
/// [storeDir] (`relativePath -> sha256`), an independent record/prefix count,
/// and an overall digest over every file in [storeDir].
///
/// Refuses an empty store (zero records), duplicate record IDs, or a store
/// containing a custom `workflow.yaml`.
({
  List<Map<String, String>> files,
  int recordCount,
  int expectedPrefixes,
  String digest,
})
inventoryFrozenStore(Directory storeDir) {
  if (!storeDir.existsSync()) {
    throw FormatException('Frozen store path does not exist: ${storeDir.path}');
  }
  final customWorkflow = File(p.join(storeDir.path, 'workflow.yaml'));
  if (customWorkflow.existsSync()) {
    throw FormatException(
      'Frozen store "${storeDir.path}" contains workflow.yaml, which is not '
      'supported by default-workflow replay comparison.',
    );
  }
  final absRoot = p.normalize(storeDir.absolute.path);
  final plansDir = Directory(p.join(storeDir.path, 'plans'));
  if (!plansDir.existsSync()) {
    throw FormatException(
      'Frozen store "${storeDir.path}" is not a store root (missing "plans/" directory).',
    );
  }
  final absPlans = p.normalize(plansDir.absolute.path);

  final allEntries = <Map<String, String>>[];
  final recordEntries = <Map<String, String>>[];
  final pathById = <String, String>{};
  var expectedPrefixes = 0;

  for (final entity in storeDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final absFile = p.normalize(entity.absolute.path);
    final rel = p.relative(absFile, from: absRoot).replaceAll('\\', '/');
    final bytes = entity.readAsBytesSync();
    final blobSha = sha256.convert(bytes).toString();
    allEntries.add({'path': rel, 'sha256': blobSha});

    final isMd = absFile.toLowerCase().endsWith('.md');
    final inRecordTree = p.isWithin(absPlans, absFile);
    if (isMd && inRecordTree) {
      final parsed = _scanFrontMatter(utf8.decode(bytes), rel);
      if (pathById.containsKey(parsed.id)) {
        throw FormatException(
          'Duplicate record ID "${parsed.id}" in "${pathById[parsed.id]}" and "$rel".',
        );
      }
      pathById[parsed.id] = rel;
      recordEntries.add({'id': parsed.id, 'path': rel, 'sha256': blobSha});
      expectedPrefixes += parsed.historyCount;
    }
  }
  if (recordEntries.isEmpty) {
    throw FormatException(
      'Frozen store "${storeDir.path}" contains zero records.',
    );
  }
  allEntries.sort((a, b) => a['path']!.compareTo(b['path']!));
  recordEntries.sort((a, b) => a['id']!.compareTo(b['id']!));
  final overall = sha256
      .convert(
        utf8.encode(
          allEntries.map((e) => '${e['path']}:${e['sha256']}').join('\n'),
        ),
      )
      .toString();
  return (
    files: recordEntries,
    recordCount: recordEntries.length,
    expectedPrefixes: expectedPrefixes,
    digest: overall,
  );
}

({String id, int historyCount}) _scanFrontMatter(
  String content,
  String relPath,
) {
  final lines = content.replaceAll('\r\n', '\n').split('\n');
  if (lines.isEmpty || lines.first != '---') {
    throw FormatException(
      'Record "$relPath" is missing leading "---" front matter.',
    );
  }
  String? id;
  var inHistory = false;
  var count = 0;
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i];
    if (line == '---') break;
    if (line.startsWith('id:')) {
      final raw = line.substring(3).trim();
      id = raw.replaceAll('"', '').replaceAll("'", '');
    }
    if (inHistory) {
      if (line.startsWith('  - ')) {
        count++;
      } else if (line.isNotEmpty && !line.startsWith(' ')) {
        inHistory = false;
      }
    }
    if (line == 'history:') {
      inHistory = true;
    }
  }
  if (id == null || id.isEmpty) {
    throw FormatException('Record "$relPath" is missing an "id" field.');
  }
  if (count == 0) {
    throw FormatException(
      'Record "$relPath" has zero history events in front matter.',
    );
  }
  return (id: id, historyCount: count);
}

/// Validates that [baselineInv], [candidateInv], [baselineRows], and
/// [candidateRows] match the independently counted [expectedRecords] and
/// [expectedPrefixes] from the frozen store inventory.
void verifyInventoryCounts({
  required int expectedRecords,
  required int expectedPrefixes,
  required List<Map<String, Object?>> baselineInv,
  required List<Map<String, Object?>> candidateInv,
  required List<Map<String, Object?>> baselineRows,
  required List<Map<String, Object?>> candidateRows,
}) {
  if (expectedRecords <= 0 || expectedPrefixes <= 0) {
    throw FormatException(
      'Refusing empty replay comparison: expectedRecords=$expectedRecords, '
      'expectedPrefixes=$expectedPrefixes.',
    );
  }
  if (baselineInv.length != expectedRecords ||
      candidateInv.length != expectedRecords) {
    throw FormatException(
      'Record count mismatch against frozen inventory: '
      'expected=$expectedRecords, baseline=${baselineInv.length}, '
      'candidate=${candidateInv.length}.',
    );
  }
  if (baselineRows.length != expectedPrefixes ||
      candidateRows.length != expectedPrefixes) {
    throw FormatException(
      'Prefix count mismatch against frozen inventory: '
      'expected=$expectedPrefixes, baseline=${baselineRows.length}, '
      'candidate=${candidateRows.length}.',
    );
  }
}

Future<void> _exportGitSnapshot({
  required String repoDir,
  required String sha,
  required Directory targetDir,
}) async {
  final archive = await Process.start('git', [
    'archive',
    '--format=tar',
    sha,
  ], workingDirectory: repoDir);
  final extract = await Process.start('tar', [
    '-xf',
    '-',
    '-C',
    targetDir.path,
  ], workingDirectory: repoDir);
  final archiveStderr = archive.stderr.transform(utf8.decoder).join();
  final extractStderr = extract.stderr.transform(utf8.decoder).join();
  await archive.stdout.pipe(extract.stdin);
  final archiveCode = await archive.exitCode;
  final extractCode = await extract.exitCode;
  final aErr = await archiveStderr;
  final eErr = await extractStderr;
  if (archiveCode != 0) {
    throw ProcessException('git', ['archive', sha], aErr, archiveCode);
  }
  if (extractCode != 0) {
    throw ProcessException('tar', ['-xf', '-'], eErr, extractCode);
  }
}

Future<String> _resolveGitSha(String repoDir, String ref) async {
  final result = await Process.run('git', [
    'rev-parse',
    '--verify',
    '$ref^{commit}',
  ], workingDirectory: repoDir);
  if (result.exitCode != 0) {
    throw FormatException(
      'Unable to resolve Git commit "$ref": ${(result.stderr as String).trim()}',
    );
  }
  return (result.stdout as String).trim();
}

String _probeScriptSource({required bool hasShippedPlanVerdict}) {
  final reviewImport = hasShippedPlanVerdict
      ? "import 'package:dandori/src/modules/default/plan_review_verdict.dart';"
      : "import 'package:dandori/src/review.dart';";
  return '''
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dandori/dandori.dart';
import 'package:dandori/src/code_review.dart';
import 'package:dandori/src/graph.dart';
import 'package:dandori/src/integrity.dart';
import 'package:dandori/src/test_lock.dart';
import 'package:dandori/src/triage.dart';
import 'package:path/path.dart' as p;
$reviewImport

Object? _adaptActor(ActorPair? actor) => actor == null
    ? null
    : <String, Object?>{'person': actor.person, 'agent': actor.agent};

Object? _adaptStateValue(String key, Object? value, String id, int position) {
  switch (key) {
    case 'review':
      if (value is! ReviewHistoryState) {
        throw FormatException('Unexpected type for review state on \$id@\$position: \${value.runtimeType}');
      }
      final findingIds = value.findingsById.keys.toList()..sort();
      return <String, Object?>{
        'completedRounds': value.completedRounds,
        'lastSnapshot': value.lastSnapshot,
        'findingsById': <String, Object?>{
          for (final fid in findingIds)
            fid: <String, Object?>{
              'id': value.findingsById[fid]!.id,
              'round': value.findingsById[fid]!.round,
              'position': value.findingsById[fid]!.position,
              'severity': value.findingsById[fid]!.severity,
              'findingClass': value.findingsById[fid]!.findingClass,
              'likelihood': value.findingsById[fid]!.likelihood,
              'trigger': value.findingsById[fid]!.trigger,
              'effect': value.findingsById[fid]!.effect,
              'at': value.findingsById[fid]!.at,
              'disposition': value.findingsById[fid]!.disposition,
              'decisions': value.findingsById[fid]!.decisions,
              'adviceReason': value.findingsById[fid]!.adviceReason,
            },
        },
      };
    case 'reviewCycle':
      if (value is! ReviewCycleReplayState) {
        throw FormatException('Unexpected type for reviewCycle state on \$id@\$position: \${value.runtimeType}');
      }
      final cycleIds = value.byCycle.keys.toList()..sort();
      return <String, Object?>{
        'byCycle': <String, Object?>{
          for (final cid in cycleIds)
            cid: <String, Object?>{
              'pinnedRoundLimit': value.byCycle[cid]!.pinnedRoundLimit,
              'completedVerdicts': value.byCycle[cid]!.completedVerdicts,
              'hasSubmitted': value.byCycle[cid]!.hasSubmitted,
            },
        },
      };
    case 'proposalPolicy':
      if (value is! ProposalPolicyReplayState) {
        throw FormatException('Unexpected type for proposalPolicy state on \$id@\$position: \${value.runtimeType}');
      }
      return <String, Object?>{
        'maxRank': value.maxRank,
        'maxLevel': value.maxLevel,
        'levelSources': value.levelSources,
        'pinnedPolicy': value.pinnedPolicy,
        'ownerAccepted': value.ownerAccepted,
      };
    case 'codeReview':
      if (value is! CodeReviewReplayState) {
        throw FormatException('Unexpected type for codeReview state on \$id@\$position: \${value.runtimeType}');
      }
      final excludedList = value.excluded
          .map((a) => <String, Object?>{'person': a.person, 'agent': a.agent})
          .toList()
        ..sort((a, b) {
          final pCmp = (a['person'] as String).compareTo(b['person'] as String);
          return pCmp != 0
              ? pCmp
              : ((a['agent'] as String?) ?? '').compareTo((b['agent'] as String?) ?? '');
        });
      final roleKeys = value.openBlockersByRole.keys.toList()..sort();
      return <String, Object?>{
        'pinnedBase': value.pinnedBase,
        'implementer': _adaptActor(value.implementer),
        'excluded': excludedList,
        'pinnedRank': value.pinnedRank,
        'pinnedHits': value.pinnedHits,
        'pinnedSupplement': value.pinnedSupplement,
        'pinnedReviewers': value.pinnedReviewers,
        'pinnedPolicy': value.pinnedPolicy,
        'latestSubmission': value.latestSubmission,
        'latestSubmitPosition': value.latestSubmitPosition,
        'latestPassPosition': value.latestPassPosition,
        'latestPassCandidate': value.latestPassCandidate,
        'latestPassTreeDigest': value.latestPassTreeDigest,
        'lastReviewedCandidate': value.lastReviewedCandidate,
        'openBlockersByRole': <String, Object?>{
          for (final r in roleKeys) r: value.openBlockersByRole[r],
        },
        'completedRounds': value.completedRounds,
        'currentRound': value.currentRound,
        'batchRound': value.batchRound,
        'hasSubmitted': value.hasSubmitted,
        'codeAccepted': value.codeAccepted,
      };
    case 'testLock':
      if (value is! TestLockReplayState) {
        throw FormatException('Unexpected type for testLock state on \$id@\$position: \${value.runtimeType}');
      }
      final upgradedPaths = value.upgradedByPath.keys.toList()..sort();
      final grantPaths = value.latestGrantByPath.keys.toList()..sort();
      return <String, Object?>{
        'manifestPosition': value.manifestPosition,
        'manifest': value.manifest,
        'manifestDigest': value.manifestDigest,
        'upgradePosition': value.upgradePosition,
        'upgrade': value.upgrade,
        'upgradeDigest': value.upgradeDigest,
        'upgradedByPath': <String, Object?>{
          for (final path in upgradedPaths)
            path: <String, Object?>{
              'task': value.upgradedByPath[path]!.task,
              'introduced': value.upgradedByPath[path]!.introduced,
            },
        },
        'grants': [
          for (final g in value.grants)
            <String, Object?>{
              'position': g.position,
              'grant': g.grant,
              'reason': g.reason,
            },
        ],
        'latestGrantByPath': <String, Object?>{
          for (final path in grantPaths)
            path: <String, Object?>{
              'position': value.latestGrantByPath[path]!.position,
              'grant': value.latestGrantByPath[path]!.grant,
            },
        },
        'retiredProofClaims': [
          for (final c in value.retiredProofClaims)
            <String, Object?>{
              'position': c.position,
              'path': c.path,
              'task': c.task,
            },
        ],
      };
    default:
      throw FormatException('Unsupported replay state key "\$key" on \$id@\$position.');
  }
}

/// Verifies independent inventory counts against both probe results, compares
/// policy digests, inventories, and prefix rows, and returns the CLI exit code
/// (`0` on exact parity, `1` on any difference) plus the structured summary.
({
  int exitCode,
  List<Map<String, Object?>> differences,
  Map<String, Object?> summary,
})
evaluateReplayComparison({
  required String baselineSha,
  required String candidateSha,
  required String frozenStorePath,
  required ({
    List<Map<String, String>> files,
    int recordCount,
    int expectedPrefixes,
    String digest,
  })
  inventory,
  required Map<String, Object?> baselineResult,
  required Map<String, Object?> candidateResult,
  Map<String, String> stateMapping = defaultReplayStateMapping,
}) {
  final baselinePolicy = (baselineResult['policySources'] as List)
      .cast<Map<String, Object?>>();
  final candidatePolicy = (candidateResult['policySources'] as List)
      .cast<Map<String, Object?>>();
  final baselineInv = (baselineResult['inventory'] as List)
      .cast<Map<String, Object?>>();
  final candidateInv = (candidateResult['inventory'] as List)
      .cast<Map<String, Object?>>();
  final baselineRows = (baselineResult['rows'] as List)
      .cast<Map<String, Object?>>();
  final candidateRows = (candidateResult['rows'] as List)
      .cast<Map<String, Object?>>();

  verifyInventoryCounts(
    expectedRecords: inventory.recordCount,
    expectedPrefixes: inventory.expectedPrefixes,
    baselineInv: baselineInv,
    candidateInv: candidateInv,
    baselineRows: baselineRows,
    candidateRows: candidateRows,
  );

  final inventoryDiffs = <Map<String, Object?>>[];
  _diffValues(
    id: 'policy',
    position: 0,
    path: 'policySources',
    left: baselinePolicy,
    right: candidatePolicy,
    out: inventoryDiffs,
  );
  _diffValues(
    id: 'inventory',
    position: 0,
    path: 'inventory',
    left: baselineInv,
    right: candidateInv,
    out: inventoryDiffs,
  );

  final prefixDiffs = compareReplayPrefixes(
    baselineRows,
    candidateRows,
    stateMapping,
  );
  final allDiffs = [...inventoryDiffs, ...prefixDiffs];
  final summary = <String, Object?>{
    'baseline': baselineSha,
    'candidate': candidateSha,
    'store': frozenStorePath,
    'storeDigest': inventory.digest,
    'records': inventory.recordCount,
    'prefixes': inventory.expectedPrefixes,
    'differences': allDiffs,
    'ok': allDiffs.isEmpty,
  };
  return (
    exitCode: allDiffs.isEmpty ? 0 : 1,
    differences: allDiffs,
    summary: summary,
  );
}

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('Usage: probe <frozen-store-path>');
    exit(2);
  }
  final storeDir = Directory(args[0]);
  final absRoot = p.normalize(storeDir.absolute.path);
  if (File(p.join(storeDir.path, 'workflow.yaml')).existsSync()) {
    throw FormatException(
      'Frozen store "\${storeDir.path}" contains workflow.yaml, which is not supported.',
    );
  }
  final configured = await loadWorkflow();
  final codec = configured.codec;

  final plansDir = Directory(p.join(storeDir.path, 'plans'));
  if (!plansDir.existsSync()) {
    throw FormatException(
      'Frozen store "\${storeDir.path}" is not a store root (missing "plans/" directory).',
    );
  }
  final files = <File>[];
  for (final entity in plansDir.listSync(recursive: true, followLinks: false)) {
    if (entity is File && entity.path.toLowerCase().endsWith('.md')) {
      files.add(entity);
    }
  }
  if (files.isEmpty) {
    throw FormatException('Frozen store "\${storeDir.path}" contains zero records.');
  }
  files.sort((a, b) => a.path.compareTo(b.path));

  final inventory = <Map<String, String>>[];
  final storedRecords = <Stored>[];
  final byId = <String, Stored>{};
  final pathById = <String, String>{};
  final rawSealById = <String, Object?>{};

  for (final file in files) {
    final bytes = file.readAsBytesSync();
    final blobSha = sha256.convert(bytes).toString();
    final text = utf8.decode(bytes);
    final decoded = codec.decode(text);
    final id = decoded.item.fields['id'] as String;
    final rel = p.relative(p.normalize(file.absolute.path), from: absRoot).replaceAll('\\\\', '/');
    if (byId.containsKey(id)) {
      throw FormatException(
        'Duplicate record ID "\$id" in "\${pathById[id]}" and "\$rel".',
      );
    }
    inventory.add({'id': id, 'path': rel, 'blobSha256': blobSha});
    storedRecords.add(decoded);
    byId[id] = decoded;
    pathById[id] = rel;
    rawSealById[id] = decoded.item.fields['seal'];
  }
  inventory.sort((a, b) => a['id']!.compareTo(b['id']!));

  String? ownerFor(String id) {
    var current = byId[id]?.item;
    final seen = <String>{};
    while (current != null) {
      final cid = current.fields['id'] as String?;
      if (cid == null || !seen.add(cid)) break;
      final owner = current.fields['owner'];
      if (owner is String && owner.isNotEmpty) return owner;
      final parent = current.fields['parent'];
      if (parent is! String || parent.isEmpty) break;
      current = byId[parent]?.item;
    }
    return null;
  }

  final graph = analyzeGraph(storedRecords, codec);
  final graphDiagById = <String, List<Map<String, Object?>>>{};
  for (final d in graph.diagnostics) {
    graphDiagById.putIfAbsent(d.location, () => []).add({
      'rule': d.rule,
      'location': d.location,
      'field': d.field,
    });
  }

  final rows = <Map<String, Object?>>[];
  final sortedIds = byId.keys.toList()..sort();
  for (final id in sortedIds) {
    final stored = byId[id]!;
    final item = stored.item;
    final planOwner = ownerFor(id);
    final fullHistory = (item.fields['history'] as List?)?.cast<Object?>() ?? const <Object?>[];
    for (var pos = 1; pos <= fullHistory.length; pos++) {
      final truncatedFields = Map<String, Object?>.of(item.fields)
        ..['history'] = fullHistory.sublist(0, pos);
      final Item prefixItem = (
        title: item.title,
        fields: truncatedFields,
        sections: item.sections,
      );
      final replay = replayRecordHistory(
        prefixItem,
        codec,
        planOwner: planOwner,
      );
      final stateKeys = replay.state.keys.toList()..sort();
      final adaptedState = <String, Object?>{
        for (final k in stateKeys) k: _adaptStateValue(k, replay.state[k], id, pos),
      };
      final isFinal = pos == fullHistory.length;
      rows.add(<String, Object?>{
        'id': id,
        'position': pos,
        'status': replay.status,
        'createAuthor': _adaptActor(replay.createAuthor),
        'lastAuthor': _adaptActor(replay.lastAuthor),
        'hasActiveLocks': replay.hasActiveLocks,
        'activeLocks': replay.activeLocks,
        'currentStatusPosition': replay.currentStatusPosition,
        'latestPassPosition': replay.latestPassPosition,
        'latestPassLocks': replay.latestPassLocks,
        'latestPassReview': replay.latestPassReview,
        'hasGrantedChildren': replay.hasGrantedChildren,
        'hasProposalAcceptance': replay.hasProposalAcceptance,
        'statusBeforeLatestBlock': replay.statusBeforeLatestBlock,
        'diagnostics': [
          for (final d in replay.diagnostics)
            <String, Object?>{
              'rule': d.rule,
              'location': d.location,
              'field': d.field,
            },
        ],
        if (isFinal) 'revision': stored.revision,
        if (isFinal) 'seal': rawSealById[id],
        if (isFinal) 'history': fullHistory,
        if (isFinal) 'graphDiagnostics': graphDiagById[id] ?? const <Map<String, Object?>>[],
        'state': adaptedState,
      });
    }
  }

  stdout.write(jsonEncode({
    'policySources': [
      for (final s in codec.workflow.policySources)
        {'name': s.name, 'sha256': s.sha256},
    ],
    'inventory': inventory,
    'rows': rows,
  }));
}
''';
}

Future<Map<String, Object?>> _runSnapshotProbe({
  required String repoDir,
  required String sha,
  required String frozenStorePath,
  required String label,
}) async {
  final scratch = await Directory.systemTemp.createTemp(
    'dandori-replay-$label-',
  );
  try {
    await _exportGitSnapshot(repoDir: repoDir, sha: sha, targetDir: scratch);

    final pubGet = await Process.run('dart', [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: scratch.path);
    if (pubGet.exitCode != 0) {
      final onlinePubGet = await Process.run('dart', [
        'pub',
        'get',
      ], workingDirectory: scratch.path);
      if (onlinePubGet.exitCode != 0) {
        throw ProcessException(
          'dart',
          ['pub', 'get'],
          '${onlinePubGet.stdout}\n${onlinePubGet.stderr}',
          onlinePubGet.exitCode,
        );
      }
    }

    final hasShippedPlanVerdict = File(
      p.join(
        scratch.path,
        'lib',
        'src',
        'modules',
        'default',
        'plan_review_verdict.dart',
      ),
    ).existsSync();

    final probeFile = File(p.join(scratch.path, '.dandori_replay_probe.dart'));
    await probeFile.writeAsString(
      _probeScriptSource(hasShippedPlanVerdict: hasShippedPlanVerdict),
    );

    final proc = await Process.start('dart', [
      'run',
      probeFile.path,
      frozenStorePath,
    ], workingDirectory: scratch.path);
    final outFuture = proc.stdout.transform(utf8.decoder).join();
    final errFuture = proc.stderr.transform(utf8.decoder).join();
    final exitCode = await proc.exitCode;
    final outText = await outFuture;
    final errText = await errFuture;
    if (exitCode != 0) {
      throw ProcessException(
        'dart',
        ['run', probeFile.path, frozenStorePath],
        errText.isNotEmpty ? errText : outText,
        exitCode,
      );
    }
    return (jsonDecode(outText) as Map).cast<String, Object?>();
  } finally {
    if (scratch.existsSync()) {
      await scratch.delete(recursive: true);
    }
  }
}

/// Verifies independent inventory counts against both probe results, compares
/// policy digests, inventories, and prefix rows, and returns the CLI exit code
/// (`0` on exact parity, `1` on any difference) plus the structured summary.
({
  int exitCode,
  List<Map<String, Object?>> differences,
  Map<String, Object?> summary,
})
evaluateReplayComparison({
  required String baselineSha,
  required String candidateSha,
  required String frozenStorePath,
  required ({
    List<Map<String, String>> files,
    int recordCount,
    int expectedPrefixes,
    String digest,
  })
  inventory,
  required Map<String, Object?> baselineResult,
  required Map<String, Object?> candidateResult,
  Map<String, String> stateMapping = defaultReplayStateMapping,
}) {
  final baselinePolicy = (baselineResult['policySources'] as List)
      .cast<Map<String, Object?>>();
  final candidatePolicy = (candidateResult['policySources'] as List)
      .cast<Map<String, Object?>>();
  final baselineInv = (baselineResult['inventory'] as List)
      .cast<Map<String, Object?>>();
  final candidateInv = (candidateResult['inventory'] as List)
      .cast<Map<String, Object?>>();
  final baselineRows = (baselineResult['rows'] as List)
      .cast<Map<String, Object?>>();
  final candidateRows = (candidateResult['rows'] as List)
      .cast<Map<String, Object?>>();

  verifyInventoryCounts(
    expectedRecords: inventory.recordCount,
    expectedPrefixes: inventory.expectedPrefixes,
    baselineInv: baselineInv,
    candidateInv: candidateInv,
    baselineRows: baselineRows,
    candidateRows: candidateRows,
  );

  final inventoryDiffs = <Map<String, Object?>>[];
  _diffValues(
    id: 'policy',
    position: 0,
    path: 'policySources',
    left: baselinePolicy,
    right: candidatePolicy,
    out: inventoryDiffs,
  );
  _diffValues(
    id: 'inventory',
    position: 0,
    path: 'inventory',
    left: baselineInv,
    right: candidateInv,
    out: inventoryDiffs,
  );

  final prefixDiffs = compareReplayPrefixes(
    baselineRows,
    candidateRows,
    stateMapping,
  );
  final allDiffs = [...inventoryDiffs, ...prefixDiffs];
  final summary = <String, Object?>{
    'baseline': baselineSha,
    'candidate': candidateSha,
    'store': frozenStorePath,
    'storeDigest': inventory.digest,
    'records': inventory.recordCount,
    'prefixes': inventory.expectedPrefixes,
    'differences': allDiffs,
    'ok': allDiffs.isEmpty,
  };
  return (
    exitCode: allDiffs.isEmpty ? 0 : 1,
    differences: allDiffs,
    summary: summary,
  );
}

Future<void> main(List<String> args) async {
  var jsonOutput = false;
  var repoDir = Directory.current.path;
  final positional = <String>[];

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--json') {
      jsonOutput = true;
    } else if (arg == '--repo' && i + 1 < args.length) {
      repoDir = args[++i];
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option: $arg');
      exit(2);
    } else {
      positional.add(arg);
    }
  }

  if (positional.length != 3) {
    stderr.writeln(
      'Usage: dart run tool/compare_workflow_replay.dart '
      '<baseline-sha> <candidate-sha> <frozen-store-path> [--repo <dir>] [--json]',
    );
    exit(2);
  }

  final baselineRef = positional[0];
  final candidateRef = positional[1];
  final frozenStorePath = p.normalize(Directory(positional[2]).absolute.path);
  final storeDir = Directory(frozenStorePath);

  try {
    final baselineSha = await _resolveGitSha(repoDir, baselineRef);
    final candidateSha = await _resolveGitSha(repoDir, candidateRef);
    final beforeInventory = inventoryFrozenStore(storeDir);

    final baselineResult = await _runSnapshotProbe(
      repoDir: repoDir,
      sha: baselineSha,
      frozenStorePath: frozenStorePath,
      label: 'baseline',
    );
    final candidateResult = await _runSnapshotProbe(
      repoDir: repoDir,
      sha: candidateSha,
      frozenStorePath: frozenStorePath,
      label: 'candidate',
    );

    final afterInventory = inventoryFrozenStore(storeDir);
    if (beforeInventory.digest != afterInventory.digest) {
      stderr.writeln(
        'Frozen store digest changed during comparison '
        '(before=${beforeInventory.digest}, after=${afterInventory.digest}).',
      );
      exit(1);
    }

    final eval = evaluateReplayComparison(
      baselineSha: baselineSha,
      candidateSha: candidateSha,
      frozenStorePath: frozenStorePath,
      inventory: beforeInventory,
      baselineResult: baselineResult,
      candidateResult: candidateResult,
    );

    if (jsonOutput) {
      stdout.writeln(jsonEncode(eval.summary));
    } else {
      stdout
        ..writeln('Baseline:  $baselineSha')
        ..writeln('Candidate: $candidateSha')
        ..writeln(
          'Store:     $frozenStorePath (sha256: ${beforeInventory.digest})',
        )
        ..writeln('Records:   ${beforeInventory.recordCount}')
        ..writeln('Prefixes:  ${beforeInventory.expectedPrefixes}')
        ..writeln('Diffs:     ${eval.differences.length}');
      for (final d in eval.differences) {
        stdout.writeln(
          '  - ${d['id']}@${d['position']} ${d['field']}: '
          'baseline=${d['baseline']} candidate=${d['candidate']}',
        );
      }
    }
    exit(eval.exitCode);
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exit(1);
  }
}
