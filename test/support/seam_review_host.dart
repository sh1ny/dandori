import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:dandori/src/workflow.dart' show KindSpec, StepSpec;

import 'planning.dart';
import 'seam_contract_types.dart';
export 'planning.dart';
export 'seam_internal.dart';

typedef Slots = Map<String, Map<String, Map<String, Object?>>>;
Workflow host(
  Workflow w, {
  Slots? slots,
  Map<String, Fields>? globals,
  Map<String, StepSpec>? steps,
  Map<String, KindSpec>? kinds,
  bool yaml = false,
}) => Workflow(
  id: w.id,
  formatVersion: w.formatVersion,
  summaryMaxScalarLength: w.summaryMaxScalarLength,
  summaryFieldName: w.summaryFieldName,
  fieldOrder: w.fieldOrder,
  cliChannel: w.cliChannel,
  bootstrapChannel: w.bootstrapChannel,
  createAction: w.createAction,
  editAction: w.editAction,
  editSectionField: w.editSectionField,
  importAction: w.importAction,
  lockExtraFields: w.lockExtraFields,
  identityLockFields: w.identityLockFields,
  evidenceFields: w.evidenceFields,
  kinds: kinds ?? w.kinds,
  readCommands: w.readCommands,
  steps: steps ?? w.steps,
  loops: w.loops,
  gates: w.gates,
  skills: w.skills,
  levels: w.levels,
  triageTriggers: w.triageTriggers,
  designProfiles: w.designProfiles,
  ratingScales: w.ratingScales,
  extensions: globals ?? w.extensions,
  scopedExtensions: slots ?? w.scopedExtensions,
  fromYaml: yaml,
);
Slots slot(
  Workflow w,
  String key,
  Object? value, {
  String path = '',
  String owner = 'default',
}) => {
  ...w.scopedExtensions,
  owner: {
    ...?w.scopedExtensions[owner],
    key: {...?w.scopedExtensions[owner]?[key], path: value},
  },
};
Matcher diagnostic(String code, [List<String> details = const []]) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'diagnostic',
    allOf([contains('[$code]'), for (final s in details) contains(s)]),
  ),
);
WorkflowSource editSetting(
  String path,
  String value, [
  String name = 'edit.yaml',
]) => layer('  - op: set\n    path: "$path"\n    value: $value', name);

// Follow public signatures, including constructor and callback arguments, not
// implementation text. Internal check plumbing is not the module callback API.
Future<void> noReviewApi(Set<String> names) async {
  final library = await contractLibrary('lib/dandori.dart');
  final seen = <InterfaceElement>{};
  final leaks = <String>{};
  void check(String owner, String name) {
    if (names.contains(name)) leaks.add('$owner.$name');
  }

  void visit(DartType type, String owner) {
    if (type is FunctionType) {
      for (final parameter in type.formalParameters) {
        check(owner, parameter.displayName);
        visit(parameter.type, owner);
      }
      visit(type.returnType, owner);
    }
    if (type is RecordType) {
      for (final field in type.namedFields) {
        check(owner, field.name);
        visit(field.type, owner);
      }
      for (final field in type.positionalFields) {
        visit(field.type, owner);
      }
    }
    if (type is! InterfaceType) return;
    for (final arg in type.typeArguments) {
      visit(arg, owner);
    }
    final cls = type.element;
    if (cls.library.isInSdk ||
        !seen.add(cls) ||
        cls.displayName == 'RegisteredCheck')
      return;
    check(owner, cls.displayName);
    for (final base in cls.allSupertypes) {
      visit(base, cls.displayName);
    }
    for (final m in [
      ...cls.constructors,
      ...cls.getters,
      ...cls.setters,
      ...cls.methods,
    ]) {
      if (!m.isPublic) continue;
      check(cls.displayName, m.displayName);
      visit(m.type, cls.displayName);
    }
    for (final field in cls.fields.where((f) => f.isPublic)) {
      check(cls.displayName, field.displayName);
      visit(field.type, cls.displayName);
    }
  }

  for (final entry in library.exportNamespace.definedNames2.entries) {
    check('exports', entry.key);
    switch (entry.value) {
      case InterfaceElement i:
        visit(i.thisType, entry.key);
      case ExecutableElement f:
        visit(f.type, entry.key);
      case TypeAliasElement a:
        visit(a.aliasedType, entry.key);
      case VariableElement v:
        visit(v.type, entry.key);
    }
  }
  expect(leaks, isEmpty);
}
