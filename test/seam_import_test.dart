import 'dart:collection';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:test/test.dart';

const roots = [
  'engine',
  'workflow',
  'workflow_loader',
  'checks',
  'codec',
  'graph',
  'integrity',
  'discovery',
  'prime',
];
const host = {
  'dandori.dart',
  'src/default_workflow.dart',
  'src/default_workflow_bundle.dart',
  'src/cli.dart',
  'src/configuration.dart',
  'src/review.dart',
};

Iterable<String> _links(String file, String text) sync* {
  final source = Uri.parse('package:dandori/$file');
  final parsed = parseString(
    content: text,
    path: file,
    throwIfDiagnostics: false,
  );
  expect(parsed.errors, isEmpty, reason: file);
  for (final d in parsed.unit.directives.whereType<UriBasedDirective>()) {
    final names = [
      d.uri,
      if (d is NamespaceDirective)
        for (final c in d.configurations) c.uri,
    ];
    for (final node in names) {
      final target = source.resolve(node.stringValue!);
      if (target.scheme == 'dart') continue;
      if (target.scheme == 'package' && target.pathSegments.first != 'dandori')
        continue;
      expect(target.toString(), startsWith('package:dandori/'), reason: file);
      yield target.pathSegments.skip(1).join('/');
    }
  }
}

List<String> _violations(List<String> start, String Function(String) read) {
  final todo = Queue<List<String>>.of(start.map((s) => [s]));
  final seen = <String>{};
  final bad = <String>[];
  while (todo.isNotEmpty) {
    final path = todo.removeFirst();
    final file = path.last;
    if (!seen.add(file)) continue;
    if (host.contains(file) || file.startsWith('src/modules/default/')) {
      bad.add(path.join(' -> '));
      continue;
    }
    for (final next in _links(file, read(file))) {
      todo.add([...path, next]);
    }
  }
  return bad;
}

// Split identifiers at word boundaries, not at arbitrary substrings: preview
// and background are neutral, but latestPassLocks and reviewCycles are not.
final _words = RegExp(r'[A-Z]+(?=[A-Z][a-z]|$)|[A-Z]?[a-z]+|[A-Z]+');
const _forbidden = {
  'cycle',
  'cycles',
  'review',
  'reviews',
  'reviewer',
  'reviewers',
  'round',
  'rounds',
  'pass',
  'passes',
  'verdict',
  'verdicts',
  'codec',
  'registry',
  'plan',
  'plans',
  'story',
  'stories',
  'task',
  'tasks',
  'risk',
  'tier',
  'triage',
  'proposal',
  'proposals',
};

Set<String> _leaks(InterfaceElement registration) {
  final seen = <InterfaceElement>{};
  final leaks = <String>{};
  void check(String name) {
    final words = _words
        .allMatches(name)
        .map((m) => m[0]!.toLowerCase())
        .toList();
    if (name == 'requiresOptionalStructuredField' ||
        words.any(_forbidden.contains) ||
        words.join(' ').contains(RegExp(r'\bopen questions\b'))) {
      leaks.add(name);
    }
  }

  void visit(DartType type) {
    if (type is FunctionType) {
      for (final parameter in type.formalParameters) {
        check(parameter.displayName);
        visit(parameter.type);
      }
      visit(type.returnType);
    } else if (type is RecordType) {
      for (final field in type.namedFields) {
        check(field.name);
        visit(field.type);
      }
      for (final field in type.positionalFields) {
        visit(field.type);
      }
    } else if (type is InterfaceType) {
      for (final argument in type.typeArguments) {
        visit(argument);
      }
      final owner = type.element;
      if (owner.library.isInSdk || !seen.add(owner)) return;
      check(owner.displayName);
      for (final parent in owner.allSupertypes) {
        visit(parent);
      }
      for (final member in [
        ...owner.getters,
        ...owner.setters,
        ...owner.methods,
      ]) {
        if (!member.isPublic || member.isStatic) continue;
        check(member.displayName);
        visit(member.type);
      }
    }
  }

  for (final ctor in registration.constructors.where((c) => c.isPublic)) {
    for (final parameter in ctor.formalParameters) {
      check(parameter.displayName);
      visit(parameter.type);
    }
  }
  visit(registration.thisType);
  return leaks;
}

abstract class _ParentView {
  bool get preview;
  int get latestPassPosition;
}

abstract class _NestedView extends _ParentView {
  Map<String, ({String verdictRole, _NestedView item})> get byId;
  int get roundLimit;
  Object get codec;
  bool get background;
  bool get explanation;
  bool get history;
  bool get openQuestionsSection;
  bool get reopenQuestions;
  bool get plan;
  bool get parentStory;
  bool get taskId;
  bool get risk;
  bool get tier;
  bool get triage;
  bool get proposal;
}

abstract class CallbackProbe {
  CallbackProbe(Map<String, void Function(_NestedView)> handlers);
}

Future<LibraryElement> _library(String relative) async {
  final path = File.fromUri(Directory.current.uri.resolve(relative)).path;
  final contexts = AnalysisContextCollection(includedPaths: [path]);
  addTearDown(contexts.dispose);
  final session = contexts.contextFor(path).currentSession;
  return (await session.getResolvedLibrary(
    path,
  ) as ResolvedLibraryResult).element;
}

void main() {
  test('callback guard follows inherited, recursive and record members without matching preview', () async {
    final fixture = await _library('test/seam_import_test.dart');
    expect(_leaks(fixture.getClass('CallbackProbe')!), {
      'latestPassPosition',
      'verdictRole',
      'roundLimit',
      'codec',
      'openQuestionsSection',
      'plan',
      'parentStory',
      'taskId',
      'risk',
      'tier',
      'triage',
      'proposal',
    });
  });
  test(
    'public module registrations have no inherited or constructor policy knobs',
    () async {
      final exports = (await _library('lib/dandori.dart'))
          .exportNamespace
          .definedNames2;
      expect(exports['ModuleTarget'], isA<EnumElement>());
      for (final id in [
        'WorkflowModule',
        'ModuleCheck',
        'ModuleReadStep',
        'ModuleDescription',
        'ModuleRule',
      ]) {
        expect(exports[id], isA<InterfaceElement>(), reason: id);
        final type = exports[id]! as InterfaceElement;
        expect(_leaks(type), isEmpty, reason: id);
        if (id == 'ModuleReadStep') {
          expect(
            type.constructors
                .expand((c) => c.formalParameters)
                .map((p) => p.displayName),
            isNot(contains('actorRole')),
          );
          expect(
            [
              type,
              ...type.allSupertypes.map((t) => t.element),
            ].expand((t) => t.getters).map((g) => g.displayName),
            isNot(contains('actorRole')),
          );
        }
        if (id == 'ModuleDescription') {
          final target = type.constructors
              .where((c) => c.isPublic)
              .expand((c) => c.formalParameters)
              .where((p) => p.displayName == 'target');
          expect(target, isNotEmpty);
          expect(
            target.map((p) => p.type.element),
            everyElement(exports['ModuleTarget']),
          );
        }
      }
      expect(exports.keys, isNot(contains('RegisteredCheck')));
      expect(exports.keys, isNot(contains('RegisteredReadStep')));
    },
  );
  test('conditional exports and parts cannot hide paths into a host', () {
    final files = {
      'src/root.dart': "import 'other.dart'; part 'piece.dart';",
      'src/other.dart': "export 'root.dart' if (dart.library.io) 'package:dandori/src/modules/default/entry.dart';",
      'src/piece.dart': "import '../dandori.dart'; import 'review.dart';",
    };
    expect(
      _violations(['src/root.dart'], (p) => files[p]!),
      unorderedEquals([
        'src/root.dart -> src/other.dart -> src/modules/default/entry.dart',
        'src/root.dart -> src/piece.dart -> dandori.dart',
        'src/root.dart -> src/piece.dart -> src/review.dart',
      ]),
    );
  });
  test(
    'execution never imports the host, default bundle or shipped module',
    () {
      final lib = Directory('lib').absolute.uri;
      File file(String name) => File.fromUri(lib.resolve(name));
      // An extracted implementation keeps its basename under src/core. The
      // original path can then remain a host entry point for legacy callers.
      final start = <String>[];
      final legacy = <String>{};
      for (final name in roots) {
        final extracted = 'src/core/$name.dart';
        final original = 'src/$name.dart';
        if (file(extracted).existsSync()) {
          start.add(extracted);
          legacy.add(original);
        } else {
          start.add(original);
        }
      }
      final paths = _violations(start, (name) {
        expect(
          legacy,
          isNot(contains(name)),
          reason: 'Core reached legacy entry $name',
        );
        return file(name).readAsStringSync();
      });
      expect(paths, isEmpty);
    },
  );
}
