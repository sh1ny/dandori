/// Shipped `default` module proposal acceptance policy: the per-format
/// `acceptanceMinimum` setting.
library;

import '../../core/modules.dart';
import '../../core/workflow.dart';
import '../../integrity.dart';
import '../../triage.dart' show defaultModuleId;

const String acceptanceMinimumKey = 'acceptanceMinimum';

/// The level at which a format's proposals need owner acceptance.
final ModuleFragment acceptanceMinimumFragment = ModuleFragment(
  scope: ModuleScope.format,
  key: acceptanceMinimumKey,
  scalar: const ModuleField(type: String, patchable: true),
  // [validateAcceptanceMinimums] checks the value for YAML and Dart alike.
  decode: (node) => node.value,
);

/// Returns the level ID set on exactly the format version [kind] describes, or
/// null when it has none.
String? acceptanceMinimumOf(Workflow workflow, KindSpec kind) {
  final value = workflow.extension(
    defaultModuleId,
    acceptanceMinimumKey,
    path: 'kinds[id=${kind.name}].formats[id=${kind.formatId}]',
  );
  return value is String ? value : null;
}

/// Validates that every supplied `acceptanceMinimum` names a declared level.
///
/// Reads the supplied values, not the kinds, so that a null or a value on any
/// format version a Dart host can resolve is checked too.
Diagnostic? validateAcceptanceMinimums(Workflow workflow) {
  final supplied =
      workflow.scopedExtensions[defaultModuleId]?[acceptanceMinimumKey];
  if (supplied == null) return null;
  for (final MapEntry(key: path, :value) in supplied.entries) {
    final problem = value is! String
        ? 'must be a String, got ${value.runtimeType}'
        : value.trim().isEmpty
        ? 'must not be blank'
        : workflow.levelById(value) == null
        ? 'is "$value", which is not a declared level'
        : null;
    if (problem == null) continue;
    return Diagnostic(
      location: path,
      field: acceptanceMinimumKey,
      rule: 'proposal.invalid_minimum',
      reason: 'Field "$path.$acceptanceMinimumKey" $problem.',
      repair:
          'Set "$acceptanceMinimumKey" to a level ID declared in "levels", or remove it.',
    );
  }
  return null;
}
