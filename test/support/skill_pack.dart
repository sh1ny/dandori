import 'publishing.dart';
export 'publishing.dart';

String resource(String id, String content) =>
    '---\nname: $id\ndescription: Fixture\n---\n$content\n';
String entry(String id, String version, String content, {String? directory}) =>
    jsonEncode({
      'id': id,
      'version': version,
      'directory': directory ?? id,
      'sha256': digest(resource(id, content)),
    });
String skillBook =
    chapter
        .replaceFirst('status: draft}', 'status: draft, skill: crossing}')
        .replaceFirst(
          'status: checking}',
          'status: checking, skill: proofing}',
        ) +
    'skills:\n  - ${entry('crossing', '1.0.0', 'A')}\n  - ${entry('proofing', '1.2.0', 'B')}\n';
List<WorkflowSource> bookFiles() => [
  source(resource('crossing', 'A'), 'crossing/SKILL.md'),
  source(resource('proofing', 'B'), 'proofing/SKILL.md'),
];
WorkflowSource replacement(String version, String content) => layer(
  '  - {op: remove, path: "skills[id=crossing]"}\n  - {op: append, path: skills, value: ${entry('crossing', version, content)}}',
  'team/change.yaml',
);
