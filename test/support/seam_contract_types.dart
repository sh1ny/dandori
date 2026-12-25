import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:test/test.dart';

Future<LibraryElement> contractLibrary(String file) async {
  final path = File.fromUri(Directory.current.uri.resolve(file)).path;
  final contexts = AnalysisContextCollection(includedPaths: [path]);
  addTearDown(contexts.dispose);
  return (await contexts
              .contextFor(path)
              .currentSession
              .getResolvedLibrary(path)
          as ResolvedLibraryResult)
      .element;
}

Set<String> policyLeaks(
  Iterable<InterfaceElement> roots, {
  bool rolesOnly = false,
}) {
  final seen = <InterfaceElement>{};
  final found = <String>{};
  final words = RegExp(r'[A-Z]+(?=[A-Z][a-z]|$)|[A-Z]?[a-z]+|[A-Z]+');
  void name(String id) {
    // Generic identity rules (creatorPair, rootOwner, etc.) are not role
    // labels. directPerson is also a valid name for an identity rule.
    final tokens = words.allMatches(id).map((m) => m[0]!.toLowerCase());
    if (rolesOnly) {
      if (const {
        'author',
        'creator',
        'owner',
        'assignee',
        'authorOrOwner',
        'reviewer',
      }.contains(id))
        found.add(id);
      return;
    }
    const policy = {
      'reviewer',
      'reviewers',
      'author',
      'owner',
      'assignee',
      'creator',
      'review',
      'reviews',
      'cycle',
      'cycles',
      'pass',
      'passes',
      'round',
      'rounds',
      'verdict',
      'verdicts',
      'plan',
      'plans',
      'task',
      'tasks',
      'story',
      'stories',
      'proposal',
      'proposals',
      'risk',
      'tier',
      'triage',
      'codec',
      'registry',
    };
    if (tokens.any(policy.contains) ||
        id == 'directPerson' ||
        tokens.join(' ').contains('open questions') ||
        id == 'requiresOptionalStructuredField') {
      found.add(id);
    }
  }

  void walk(DartType type) {
    if (type is FunctionType) {
      for (final p in type.formalParameters) {
        if (!rolesOnly) name(p.displayName);
        walk(p.type);
      }
      walk(type.returnType);
    } else if (type is RecordType) {
      for (final f in type.namedFields) {
        if (!rolesOnly) name(f.name);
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
      name(cls.displayName);
      for (final parent in cls.allSupertypes) {
        walk(parent);
      }
      for (final member in [
        ...cls.constructors,
        ...cls.getters,
        ...cls.setters,
        ...cls.methods,
      ]) {
        if (!member.isPublic) continue;
        if (!rolesOnly || member.isStatic) name(member.displayName);
        walk(member.type);
      }
      for (final field in cls.fields.where((f) => f.isPublic)) {
        if (!rolesOnly || field.isStatic) name(field.displayName);
        walk(field.type);
      }
    }
  }

  for (final root in roots) {
    walk(root.thisType);
  }
  return found;
}
