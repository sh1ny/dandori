import 'dart:collection';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:test/test.dart';

const _roots = {
  'src/engine.dart',
  'src/workflow_loader.dart',
  'src/codec.dart',
  'src/graph.dart',
  'src/integrity.dart',
  'src/discovery.dart',
  'src/prime.dart',
  'src/core/checks.dart',
  'src/core/workflow.dart',
  'src/core/configuration_types.dart',
  'src/core/modules.dart',
  'src/workflow_patches.dart',
};
const _neutral = {
  ..._roots,
  'src/approval.dart',
  'src/graph_eval.dart',
  'src/guarded_commit.dart',
  'src/json_strict.dart',
  'src/skills.dart',
  'src/store.dart',
  'src/store_index.dart',
  'src/store_layout.dart',
  'src/types.dart',
  'src/yaml_subset.dart',
};
const _release = 'src/release.dart';
const _triage = 'src/triage.dart';
typedef _Pair = (String, String);
final _allowed = <_Pair>{
  ('src/core/checks.dart', _release),
  ('src/discovery.dart', _release),
  ('src/engine.dart', _release),
  ('src/graph.dart', _release),
  ('src/guarded_commit.dart', _release),
  ('src/codec.dart', _triage),
  ('src/engine.dart', _triage),
  (_release, _triage),
};

Iterable<String> _targets(String from, String content) sync* {
  final parsed = parseString(
    content: content,
    path: from,
    throwIfDiagnostics: false,
  );
  if (parsed.errors.isNotEmpty)
    throw FormatException('$from: ${parsed.errors}');
  for (final d in parsed.unit.directives.whereType<UriBasedDirective>()) {
    for (final literal in [
      d.uri,
      if (d is NamespaceDirective)
        for (final branch in d.configurations) branch.uri,
    ]) {
      final uri = Uri.parse(literal.stringValue!);
      if (uri.scheme == 'dart') continue;
      if (uri.scheme == 'package') {
        if (uri.pathSegments.first != 'dandori') continue;
        yield uri.pathSegments.skip(1).join('/');
      } else {
        if (uri.hasScheme || uri.hasAuthority || uri.path.startsWith('/'))
          throw FormatException('$from -> $uri');
        final path = Uri.parse('/lib/$from').resolveUri(uri).path;
        if (!path.startsWith('/lib/')) throw FormatException('$from -> $uri');
        yield path.substring(5);
      }
    }
  }
}

({Set<_Pair> forbidden, Set<_Pair> stale}) _audit(
  String Function(String) read,
) {
  final pending = Queue.of(_roots);
  final visited = <String>{};
  final observed = <_Pair>{};
  while (pending.isNotEmpty) {
    final from = pending.removeFirst();
    if (!visited.add(from)) continue;
    for (final to in _targets(from, read(from))) {
      if (!_neutral.contains(to)) observed.add((from, to));
      if (_neutral.contains(to) || to == _release || to == _triage)
        pending.add(to);
    }
  }
  return (
    forbidden: observed.difference(_allowed),
    stale: _allowed.difference(observed),
  );
}

// Exercise the same entry points and exceptions without deriving fixture
// imports from the allowlist. Both deferred targets lead to further files.
Map<String, String> _fixture() => {
  for (final root in _roots) root: '',
  'src/engine.dart': "import 'release.dart'; export 'triage.dart'; import 'guarded_commit.dart';",
  'src/core/checks.dart': "import '../release.dart';",
  'src/graph.dart': "export 'package:dandori/src/release.dart';",
  'src/discovery.dart': "import 'release.dart';",
  'src/guarded_commit.dart': "import 'release.dart';",
  'src/codec.dart': "import 'triage.dart';",
  _release: "import 'triage.dart';",
  _triage: "import 'engine.dart'; export 'types.dart' if (dart.library.io) 'skills.dart';",
  'src/types.dart':
      "import 'dart:convert'; import 'package:elsewhere/src/review.dart';",
  'src/skills.dart': "part 'store.dart';",
  'src/store.dart': "part of 'skills.dart';",
};

void main() {
  test('core uses exactly the eight remaining direct exceptions', () {
    final audit = _audit((path) => File('lib/$path').readAsStringSync());
    expect(audit.forbidden, isEmpty);
    expect(audit.stale, isEmpty);
  });
  test(
    'cycles and shared destinations do not lose callers or conditional parts',
    () {
      final graph = _fixture();
      final seen = <String>{};
      final audit = _audit((path) {
        expect(seen.add(path), isTrue, reason: path);
        return graph[path]!;
      });
      expect(seen, graph.keys.toSet());
      expect(audit.forbidden, isEmpty);
      expect(audit.stale, isEmpty);
    },
  );
  test('moving an edge reveals both the unused grant and the new caller', () {
    final graph = _fixture()
      ..['src/discovery.dart'] = ''
      ..['src/workflow_patches.dart'] = "import 'release.dart';";
    final audit = _audit((path) => graph[path]!);
    expect(audit.stale, {('src/discovery.dart', _release)});
    expect(audit.forbidden, {('src/workflow_patches.dart', _release)});
  });
  test(
    'follow deferred code, conditional exports, imports and parts by full path',
    () {
      final graph = _fixture();
      graph['src/skills.dart'] = "import 'types.dart' if (dart.library.html) 'package:dandori/src/code_review.dart'; part 'store.dart'; part 'other/types.dart';";
      graph['src/store.dart'] =
          "export 'package:dandori/src/modules/default/types.dart';";
      final audit = _audit((path) => graph[path]!);
      expect(audit.forbidden, {
        ('src/skills.dart', 'src/code_review.dart'),
        ('src/skills.dart', 'src/other/types.dart'),
        ('src/store.dart', 'src/modules/default/types.dart'),
      });
      expect(audit.stale, isEmpty);
    },
  );
  test('unreadable local and malformed sources fail closed', () {
    final graph = _fixture()..remove('src/store.dart');
    expect(
      () => _audit((path) => graph[path] ?? (throw FormatException(path))),
      throwsFormatException,
    );
    graph['src/store.dart'] = "import 'broken";
    expect(() => _audit((path) => graph[path]!), throwsFormatException);
  });
}
