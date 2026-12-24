/// Shipped `default` module declaration and binding rules for the per-format
/// `testLock` setting.
library;

import '../../core/modules.dart';
import '../../core/workflow.dart';
import '../../integrity.dart';
import '../../test_lock.dart';

/// The closed `testLock` map a format may declare to lock its tests.
final ModuleFragment testLockFragment = ModuleFragment(
  scope: ModuleScope.format,
  key: testLockPolicyKey,
  fields: const {
    'directory': ModuleField(type: String, required: true, patchable: true),
    'marker': ModuleField(type: String, required: true, patchable: true),
    'maxFiles': ModuleField(type: int, patchable: true),
    'maxFileBytes': ModuleField(type: int, patchable: true),
    'maxTotalBytes': ModuleField(type: int, patchable: true),
    'excludeLockedFromSize': ModuleField(type: bool, patchable: true),
  },
  decode: (node) {
    final setting = <String, Object?>{
      'maxFiles': 128,
      'maxFileBytes': 2097152,
      'maxTotalBytes': 16777216,
      'excludeLockedFromSize': false,
      ...node.value as Map<String, Object?>,
    };
    final policy = TestLockPolicy(setting);
    Diagnostic bad(String key, String problem, String repair) => Diagnostic(
      location: node.location,
      field: '${node.path}.$key',
      rule: 'test_lock.invalid_policy',
      reason: problem,
      repair: repair,
    );
    final directoryProblem = policy.directory.trim().isEmpty
        ? 'directory must not be blank.'
        : validateTestLockDirectory(policy.directory);
    if (directoryProblem != null) {
      return bad(
        'directory',
        directoryProblem,
        'Set "directory" to a relative path with forward slashes, such as "test".',
      );
    }
    final markerProblem = policy.marker.trim().isEmpty
        ? 'marker must not be blank.'
        : validateTestLockMarker(policy.marker);
    if (markerProblem != null) {
      return bad(
        'marker',
        markerProblem,
        'Set "marker" to a single line of text.',
      );
    }
    for (final (key, value) in [
      ('maxFiles', policy.maxFiles),
      ('maxFileBytes', policy.maxFileBytes),
    ]) {
      if (value < 1) {
        return bad(key, '$key must be >= 1.', 'Set "$key" to at least 1.');
      }
    }
    if (policy.maxTotalBytes < policy.maxFileBytes) {
      return bad(
        'maxTotalBytes',
        'maxTotalBytes must be >= maxFileBytes.',
        'Set "maxTotalBytes" to at least ${policy.maxFileBytes}, or lower "maxFileBytes".',
      );
    }
    return setting;
  },
);

/// Validates, for every format version of [workflow], that a `testLock` setting
/// has exactly one manifest transition and that each manifest, grant and
/// upgrade guard has the setting it reads.
Diagnostic? validateTestLockBindings(Workflow workflow) {
  for (final kind in workflow.allKindSpecs) {
    final path = testLockFormatPath(kind.name, kind.formatId);
    final format = 'format "${kind.formatId ?? kind.name}" ($path)';
    final locked = testLockPolicyOf(workflow, kind) != null;
    var manifests = 0;
    for (final transition in kind.effectiveTransitions) {
      final id = transition.id;
      final at = id == null ? path : 'transitions[id=$id]';
      Diagnostic bad(String guard, String problem, String repair) => Diagnostic(
        location: at,
        field: 'guards',
        rule: 'test_lock.invalid_binding',
        reason:
            'Transition "${id ?? transition.action}" ($at) carries "$guard" $problem',
        repair: repair,
      );
      for (final guard in const [
        testLockManifestCheckName,
        testLockGrantCheckName,
        testLockUpgradeCheckName,
      ]) {
        if (!transition.checks.contains(guard)) continue;
        if (!locked) {
          return bad(
            guard,
            'on $format which does not declare testLock.',
            'Declare testLock on that format, or remove the guard.',
          );
        }
        if (guard == testLockManifestCheckName && ++manifests > 1) {
          return bad(
            guard,
            'on $format which already has another transition carrying it.',
            'Keep the guard on one transition of that format.',
          );
        }
        if (guard == testLockGrantCheckName &&
            transition.approvalPurpose == null) {
          return bad(
            guard,
            'without declaring approvalPurpose.',
            'Set approvalPurpose on the transition.',
          );
        }
      }
    }
    if (locked && manifests == 0) {
      return Diagnostic(
        location: path,
        field: testLockPolicyKey,
        rule: 'test_lock.invalid_binding',
        reason:
            'Format "${kind.formatId}" ($path) declares testLock without a transition carrying "$testLockManifestCheckName".',
        repair:
            'Add the "$testLockManifestCheckName" guard to one transition of that format, or remove testLock.',
      );
    }
  }
  return null;
}
