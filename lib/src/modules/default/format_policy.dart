/// Shipped `default` module settings that a format binds to its rated work:
/// how many rated bullets the section may hold.
library;

import '../../core/checks.dart' show FormatPolicy;
import '../../core/modules.dart';
import '../../core/workflow.dart';
import '../../integrity.dart' show Diagnostic;
import 'review_config.dart' show defaultModuleId;

const String minWorkKey = 'minWork';
const String maxWorkKey = 'maxWork';

/// The optional format settings. [validateFormatPolicySettings] checks the
/// values for YAML and Dart alike.
final List<ModuleFragment> formatPolicyFragments = [
  for (final key in const [minWorkKey, maxWorkKey])
    ModuleFragment(
      scope: ModuleScope.format,
      key: key,
      scalar: const ModuleField(type: int, patchable: true),
      decode: (node) => node.value,
    ),
];

String _formatPath(KindSpec kind) =>
    'kinds[id=${kind.name}].formats[id=${kind.formatId}]';

/// Returns the limits for each rated section of [kind], keyed by section ID.
FormatPolicy defaultFormatPolicy(
  ModuleWorkflowView view,
  KindSpec kind,
  int version,
) {
  final path = _formatPath(kind);
  final min = view.extension(defaultModuleId, minWorkKey, path: path) as int?;
  final max = view.extension(defaultModuleId, maxWorkKey, path: path) as int?;
  return (
    limits: Map.unmodifiable({
      if (min != null || max != null)
        for (final section in kind.sections)
          if (section.shape == SectionShape.ratedBulletList)
            section.id ?? section.name: (min: min, max: max),
    }),
    production: null,
  );
}

/// Validates every supplied format setting against the format it names.
///
/// Reads the supplied values, not the kinds, so that a null or a path that no
/// format version has is refused too.
Diagnostic? validateFormatPolicySettings(Workflow workflow) {
  final settings = workflow.scopedExtensions[defaultModuleId];
  if (settings == null) return null;
  final supplied = {
    for (final key in const [minWorkKey, maxWorkKey])
      key: settings[key] ?? const <String, Object?>{},
  };
  final formats = _formatsByPath(workflow);
  for (final MapEntry(:key, value: values) in supplied.entries) {
    for (final MapEntry(key: path, :value) in values.entries) {
      Diagnostic bad(String problem, String repair) => Diagnostic(
        location: path,
        field: key,
        rule: 'modules.invalid_value',
        reason: 'Field "$path.$key" $problem.',
        repair: repair,
      );
      final matches = formats[path] ?? const <int, KindSpec>{};
      if (matches.length != 1) {
        return bad(
          matches.isEmpty
              ? 'names no format version of this workflow'
              : 'names ${matches.length} format versions',
          'Use the path of one format version, with a unique format ID.',
        );
      }
      if (value is! int || value < 1) {
        return bad(
          'must be an integer of at least 1, got $value',
          'Set "$key" to at least 1, or remove it.',
        );
      }
      if (matches.values.single.ratedWorkSection == null) {
        return bad(
          'needs a section with shape ratedBulletList',
          'Add a ratedBulletList section to the format, or remove "$key".',
        );
      }
      final max = supplied[maxWorkKey]![path];
      if (key == minWorkKey && max is int && max >= 1 && value > max) {
        return bad(
          '($value) cannot exceed $maxWorkKey ($max)',
          'Lower "$minWorkKey" or raise "$maxWorkKey".',
        );
      }
    }
  }
  return null;
}

/// The format versions a record can resolve to, by definition path and number.
///
/// A Dart host can reach its base kind at the workflow version although the
/// base describes a numbered format, so the base counts under its own number.
Map<String, Map<int, KindSpec>> _formatsByPath(Workflow workflow) {
  final result = <String, Map<int, KindSpec>>{};
  for (final MapEntry(key: name, value: base) in workflow.kinds.entries) {
    for (final version in {
      ...base.versions.keys,
      base.formatNumber ?? workflow.formatVersion,
      workflow.formatVersion,
    }) {
      final kind = workflow.resolveKind(name, version);
      if (kind == null || kind.formatId == null) continue;
      final number = base.versions.containsKey(version)
          ? version
          : base.formatNumber ?? version;
      (result[_formatPath(kind)] ??= {}).putIfAbsent(number, () => kind);
    }
  }
  return result;
}
