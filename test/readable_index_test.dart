@Timeout(Duration(minutes: 5))
library;

import 'support/readable_store.dart';

void main() {
  test(
    'index uses the workflow declaration order, not alphabetical or built-in kinds',
    () => inStore((c) async {
      String custom(List<String> kinds) =>
          '''schema: 1
type: workflow
id: gallery
kinds:
  - id: gallery
    root: true
    prefix: g
    children: [zone, album]
    createFormat: 1
    formats:
      - id: gallery-v1
        format: 1
        initial: exhibiting
        canHaveChildrenIn: [exhibiting]
        sections: [{id: caption, name: Caption, shape: prose}]
${kinds.map((k) => '''  - id: $k
    root: false
    prefix: ${k[0]}
    directory: ${k}s
    children: []
    createFormat: 1
    formats:
      - id: $k-v1
        format: 1
        initial: $k-new
        allowsAssignee: true
        sections: [{id: caption, name: Caption, shape: prose}]''').join('\n')}
steps:
  - {id: exhibiting, formatRef: gallery-v1, status: exhibiting}
  - {id: closed, formatRef: gallery-v1, status: closed, terminal: true, role: done}
${kinds.map((k) => '''  - {id: $k-new, formatRef: $k-v1, status: new}
  - {id: $k-open, formatRef: $k-v1, status: open, role: active}
  - {id: $k-done, formatRef: $k-v1, status: done, terminal: true, role: done}''').join('\n')}
transitions:
  - {id: close, command: close, actor: owner, edges: [{id: shut, from: exhibiting, to: closed}]}
${kinds.map((k) => '''  - {id: open-$k, command: open-$k, actor: assignee, edges: [{id: begin-$k, from: $k-new, to: $k-open}]}
  - {id: finish-$k, command: finish-$k, actor: assignee, edges: [{id: end-$k, from: $k-open, to: $k-done}]}''').join('\n')}
''';
      final runner = await compileBook(yaml: custom(['zone', 'album']));
      Future<String> make(String kind, {String? parent}) async =>
          data(
                await c.run(
                  [
                    'create',
                    '--kind',
                    kind,
                    '--summary',
                    'Gallery',
                    ...delegate,
                    '--text-file',
                    '-',
                    if (parent != null) ...['--parent', parent],
                  ],
                  runner: runner,
                  text: '# Exhibit\n\n## Caption\n\nLight.\n',
                ),
              )['id']
              as String;
      final id = await make('gallery');
      await make('zone', parent: id);
      await make('zone', parent: id);
      void check(List<String> labels, List<String> counts) {
        final lines = c.at(indexPath).readAsLinesSync();
        List<String> cells(String row) => row
            .split('|')
            .map((s) => s.trim())
            .where((v) => v.isNotEmpty)
            .toList();
        final header = cells(
          lines.singleWhere((s) => s.contains('zone') && s.contains('album')),
        );
        final values = cells(lines.singleWhere((s) => s.contains(id)));
        expect(header.sublist(header.length - 2), labels);
        expect(values.sublist(values.length - 2), counts);
        expect(header, isNot(contains('task')));
        expect(values, contains('exhibiting'));
      }

      check(['zone', 'album'], ['2', '0']);
      await c.index(runner: await compileBook(yaml: custom(['album', 'zone'])));
      check(['album', 'zone'], ['0', '2']);
    }),
  );
  test(
    'closed descendants count and links are relative, escaped and deterministic',
    () => inStore((c) async {
      c.put(newRoot, document(plan(title: 'A | [link](x) <b>')));
      c.put(
        '$plans/$parcel/epics/delivery-epic-e-22222222.md',
        document(work(epicId)),
      );
      c.put(
        '$plans/$parcel/stories/delivery-story-s-33333333.md',
        document(work(storyId, parent: epicId)),
      );
      c.put(newTask, document(work(first, parent: storyId, status: 'done')));
      c.put('$plans/$otherPlan/plan.md', document(plan(id: otherPlan)));
      await c.index();
      final index = c.at(indexPath);
      final raw = index.readAsStringSync();
      expect(raw, isNot(contains('\r')));
      expect(raw.endsWith('\n'), isTrue);
      expect(raw.endsWith('\n\n'), isFalse);
      expect(raw.indexOf(planId), lessThan(raw.indexOf(otherPlan)));
      final row = index.readAsLinesSync().singleWhere(
        (s) => s.contains(planId),
      );
      expect(row, contains('(plans/$parcel/$parcel.md)'));
      expect(row, contains(owner));
      expect(row, contains('2025-03-04'));
      expect(row, contains('accepted'));
      expect(row, isNot(contains('[link](x)')));
      expect(row, isNot(contains('<b>')));
      expect(row, matches(RegExp(r'\|\s*1\s*\|\s*1\s*\|\s*1\s*\|?\s*$')));
      await c.index();
      expect(index.readAsStringSync(), raw);
    }),
  );
  test(
    'root-only workflow has no descendant columns',
    () => inStore((c) async {
      final runner = await compileBook();
      final id =
          data(
                await c.run(createChapter(), text: chapterBody, runner: runner),
              )['id']
              as String;
      final row = c
          .at(indexPath)
          .readAsLinesSync()
          .singleWhere((line) => line.contains(id));
      expect(row.split('|').where((v) => v.trim().isNotEmpty), hasLength(6));
    }),
  );
}
