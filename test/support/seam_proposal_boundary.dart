import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:test/test.dart';

import 'seam_contract_types.dart';

void proposalBoundary({required bool threshold}) {
  final policy = threshold
      ? RegExp('acceptanceMinimum', caseSensitive: false)
      : RegExp(
          'proposalPolicy|proposalAcceptance|proposalAccepted|ownerAccepted|codeAccepted|pinnedPolicy|acceptanceMinimum|needsCodeAcceptance|acceptancePolicy|proposal\\.',
          caseSensitive: false,
        );
  test(
    'core neither names nor reads ${threshold ? 'the format threshold' : 'private proposal evidence'}',
    () {
      final leaks = <String>{};
      for (final path in [
        for (final f in Directory(
          'lib/src/core',
        ).listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart')) f.path,
        for (final name in [
          'workflow_loader',
          'workflow_patches',
          'integrity',
          'graph',
          'graph_eval',
          'configuration',
          'approval',
          'engine',
          'discovery',
          'prime',
          'guarded_commit',
          'codec',
          'triage',
          if (!threshold) 'release',
        ])
          'lib/src/$name.dart',
      ]) {
        final unit = parseString(
          content: File(path).readAsStringSync(),
          path: path,
        ).unit;
        for (var t = unit.beginToken; !t.isEof; t = t.next!) {
          if (policy.hasMatch(t.lexeme)) leaks.add('$path:${t.lexeme}');
        }
      }
      expect(leaks, isEmpty);
    },
  );
  test(
    'no ${threshold ? 'threshold' : 'proposal state'} on exports or callback inputs',
    () async {
      final exports = (await contractLibrary('lib/dandori.dart'))
          .exportNamespace
          .definedNames2;
      final seen = <InterfaceElement>{};
      final leaks = <String>{};
      void check(String n) {
        if (policy.hasMatch(n)) leaks.add(n);
      }

      void walk(DartType type) {
        if (type is FunctionType) {
          for (final p in type.formalParameters) {
            check(p.displayName);
            walk(p.type);
          }
          walk(type.returnType);
        } else if (type is RecordType) {
          for (final f in type.namedFields) {
            check(f.name);
            walk(f.type);
          }
          for (final f in type.positionalFields) {
            walk(f.type);
          }
        } else if (type is InterfaceType) {
          for (final arg in type.typeArguments) {
            walk(arg);
          }
          final cls = type.element;
          if (cls.library.isInSdk || !seen.add(cls)) return;
          check(cls.displayName);
          for (final parent in cls.allSupertypes) {
            walk(parent);
          }
          for (final m in [
            ...cls.constructors,
            ...cls.methods,
            ...cls.getters,
            ...cls.setters,
          ]) {
            if (m.isPublic) {
              check(m.displayName);
              walk(m.type);
            }
          }
          for (final f in cls.fields.where((e) => e.isPublic)) {
            check(f.displayName);
            walk(f.type);
          }
        }
      }

      for (final e in exports.entries) {
        check(e.key);
        switch (e.value) {
          case InterfaceElement cls:
            walk(cls.thisType);
          case ExecutableElement f:
            walk(f.type);
          case TypeAliasElement a:
            walk(a.aliasedType);
          case VariableElement v:
            walk(v.type);
        }
      }
      expect(
        seen.map((e) => e.displayName),
        containsAll([
          'Workflow',
          'KindSpec',
          'ModuleCheck',
          'ModuleGraphView',
          'ModuleReadStep',
        ]),
      );
      expect(leaks, isEmpty);
    },
  );
}
