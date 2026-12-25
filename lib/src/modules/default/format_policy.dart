/// Shipped `default` module settings that a format binds to its rated work:
/// how many rated bullets the section may hold and which records they become.
library;

import '../../core/checks.dart' show ChildProduction, FormatPolicy;
import '../../core/modules.dart';
import '../../core/workflow.dart';
import '../../integrity.dart' show Diagnostic;
import '../../release.dart'
    show
        draftRatedChildren,
        releaseReceiptKey,
        releaseReceipts,
        sealReleaseReceipt;
import 'review_config.dart' show defaultModuleId;

const String minWorkKey = 'minWork';
const String maxWorkKey = 'maxWork';
const String generatedChildKindKey = 'generatedChildKind';
const String generatedChildFormatKey = 'generatedChildFormat';

const Map<String, Type> _settingTypes = {
  minWorkKey: int,
  maxWorkKey: int,
  generatedChildKindKey: String,
  generatedChildFormatKey: int,
};

/// The optional format settings. [validateFormatPolicySettings] checks the
/// values for YAML and Dart alike.
final List<ModuleFragment> formatPolicyFragments = [
  for (final MapEntry(:key, value: type) in _settingTypes.entries)
    ModuleFragment(
      scope: ModuleScope.format,
      key: key,
      scalar: ModuleField(type: type, patchable: true),
      decode: (node) => node.value,
    ),
];

/// The path that names [kind] in a setting, or null when it has no format ID.
String? _formatPath(KindSpec kind) {
  final id = kind.formatId;
  if (id == null || id.trim().isEmpty) return null;
  return 'kinds[id=${kind.name}].formats[id=$id]';
}

/// Returns the limits for each rated section of [kind], keyed by section ID, and
/// the records it generates.
FormatPolicy defaultFormatPolicy(
  ModuleWorkflowView view,
  KindSpec kind,
  int version,
) {
  final path = _formatPath(kind);
  if (path == null) return (limits: const {}, production: null);
  final min = view.extension(defaultModuleId, minWorkKey, path: path) as int?;
  final max = view.extension(defaultModuleId, maxWorkKey, path: path) as int?;
  final targetKind = view.extension(
    defaultModuleId,
    generatedChildKindKey,
    path: path,
  ) as String?;
  final targetFormat = view.extension(
    defaultModuleId,
    generatedChildFormatKey,
    path: path,
  ) as int?;
  return (
    limits: Map.unmodifiable({
      if (min != null || max != null)
        for (final section in kind.sections)
          if (section.shape == SectionShape.ratedBulletList)
            section.id ?? section.name: (min: min, max: max),
    }),
    production: targetKind == null || targetFormat == null
        ? null
        : _releaseProduction(kind, targetKind, targetFormat, (
            min: min,
            max: max,
          )),
  );
}

ChildProduction _releaseProduction(
  KindSpec kind,
  String targetKind,
  int targetFormat,
  ({int? min, int? max}) limits,
) {
  final open = Set<String>.unmodifiable(kind.canHaveChildrenIn);
  final rated = kind.ratedWorkSection;
  return (
    targetKind: targetKind,
    targetFormat: targetFormat,
    evidenceKey: releaseReceiptKey,
    sourceField: rated?.name ?? releaseReceiptKey,
    requiresEvidence: (from, to) => open.contains(to) && !open.contains(from),
    derive: (source, actor, codec) => rated == null
        ? (
            error: Diagnostic(
              location: source.fields['id'] as String,
              field: generatedChildKindKey,
              rule: 'record.format',
              reason:
                  'Format "${kind.formatId}" has no ratedBulletList section to generate records from.',
              repair: 'Add the section, or remove both generation settings.',
              extra: const {'missing': 'ratedBulletList'},
            ),
            drafts: const [],
          )
        : draftRatedChildren(
            source: source,
            actor: actor,
            codec: codec,
            sourceKind: kind,
            rated: rated,
            limits: limits,
            targetKind: targetKind,
            targetFormat: targetFormat,
          ),
    seal: sealReleaseReceipt,
    receipts: releaseReceipts,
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
    for (final key in _settingTypes.keys)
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
      final matches = formats[path] ?? const <KindSpec>[];
      if (matches.length != 1) {
        return bad(
          matches.isEmpty
              ? 'names no format version of this workflow'
              : 'names ${matches.length} format versions',
          'Use the path of one format version, with a unique format ID.',
        );
      }
      final kind = matches.single;
      if (key == minWorkKey || key == maxWorkKey) {
        if (value is! int || value < 1) {
          return bad(
            'must be an integer of at least 1, got $value',
            'Set "$key" to at least 1, or remove it.',
          );
        }
        final max = supplied[maxWorkKey]![path];
        if (key == minWorkKey && max is int && max >= 1 && value > max) {
          return bad(
            '($value) cannot exceed $maxWorkKey ($max)',
            'Lower "$minWorkKey" or raise "$maxWorkKey".',
          );
        }
      } else {
        final problem = _targetProblem(
          workflow,
          kind,
          key,
          value,
          targetKind: supplied[generatedChildKindKey]![path],
          paired:
              supplied[generatedChildKindKey]!.containsKey(path) &&
              supplied[generatedChildFormatKey]!.containsKey(path),
        );
        if (problem != null) return bad(problem.problem, problem.repair);
      }
      if (kind.ratedWorkSection == null) {
        return bad(
          'needs a section with shape ratedBulletList',
          'Add a ratedBulletList section to the format, or remove "$key".',
        );
      }
    }
  }
  return null;
}

/// What is wrong with [value] as half of the generation target of [kind].
///
/// The kind is checked before the format, so [targetKind] is valid once [key]
/// is the format and both are supplied.
({String problem, String repair})? _targetProblem(
  Workflow workflow,
  KindSpec kind,
  String key,
  Object? value, {
  required Object? targetKind,
  required bool paired,
}) {
  if (key == generatedChildKindKey) {
    if (value is! String ||
        value.trim().isEmpty ||
        !kind.allowedChildren.contains(value)) {
      return (
        problem:
            'must name a kind in the children of "${kind.name}", got $value',
        repair: 'Use one of the declared children, or remove both settings.',
      );
    }
  } else if (value is! int) {
    return (
      problem: 'must be an integer, got $value',
      repair: 'Use a declared format number of the generated kind.',
    );
  }
  if (!paired) {
    return (
      problem:
          'needs both $generatedChildKindKey and $generatedChildFormatKey on the format',
      repair: 'Set both, or remove "$key".',
    );
  }
  if (key == generatedChildKindKey) return null;
  final target = workflow.resolveKind(targetKind as String, value as int);
  if (target == null) {
    return (
      problem: 'names format $value, which kind "$targetKind" does not declare',
      repair: 'Use a declared format number of the generated kind.',
    );
  }
  final hasCriteria = kind.sectionByRole('criteria') != null;
  for (final section in target.sections) {
    if (section.shape == SectionShape.triageChecklist ||
        section.shape == SectionShape.designDetail ||
        section.name == target.descriptionSection ||
        (section.role == 'criteria' && hasCriteria) ||
        section.defaultText != null) {
      continue;
    }
    return (
      problem:
          'targets "${target.formatId ?? targetKind}", where section "${section.name}" has no generation source or defaultText',
      repair: 'Give the section a defaultText, or generate another format.',
    );
  }
  return null;
}

/// The kinds a record can resolve to, by definition path.
///
/// Every version counts, so a base and an override with one format ID are two
/// formats, whatever number the base gives itself.
Map<String, List<KindSpec>> _formatsByPath(Workflow workflow) {
  final result = <String, List<KindSpec>>{};
  for (final MapEntry(key: name, value: base) in workflow.kinds.entries) {
    for (final version in {
      ...base.versions.keys,
      base.formatNumber ?? workflow.formatVersion,
      workflow.formatVersion,
    }) {
      final kind = workflow.resolveKind(name, version);
      final path = kind == null ? null : _formatPath(kind);
      if (path != null) (result[path] ??= []).add(kind!);
    }
  }
  return result;
}
