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

String _formatPath(KindSpec kind) =>
    'kinds[id=${kind.name}].formats[id=${kind.formatId}]';

Object? _acceptanceMinimumSetting(Workflow workflow, KindSpec kind) => workflow
    .extension(defaultModuleId, acceptanceMinimumKey, path: _formatPath(kind));

/// Returns the level ID set on exactly the format version [kind] describes, or
/// null when it has none.
String? acceptanceMinimumOf(Workflow workflow, KindSpec kind) {
  final value = _acceptanceMinimumSetting(workflow, kind);
  return value is String ? value : null;
}

/// Validates that every supplied `acceptanceMinimum` names a declared level.
Diagnostic? validateAcceptanceMinimums(Workflow workflow) {
  for (final kind in workflow.allKindSpecs) {
    final value = _acceptanceMinimumSetting(workflow, kind);
    if (value == null) continue;
    final problem = value is! String
        ? 'must be a String, got ${value.runtimeType}'
        : value.trim().isEmpty
        ? 'must not be blank'
        : workflow.levelById(value) == null
        ? 'is "$value", which is not a declared level'
        : null;
    if (problem == null) continue;
    final path = _formatPath(kind);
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
