import 'package:dandori/src/release.dart' show releaseReceipts;
import 'package:dandori/src/core/checks.dart' show InternalWorkflowModule;

import 'seam_release_press.dart';

// Only this adapter knows the internal callback and record signatures.
WorkflowModule limited(String id) => InternalWorkflowModule(
  id: id,
  internalFormatPolicy: (view, kind, version) =>
      (limits: {'story': (min: null, max: 1)}, production: null),
);

class Printer {
  Printer({
    this.count = 2,
    this.coreField,
    this.badSeal = false,
    this.throwSeal = false,
    this.issue = true,
    this.failOnRepeat = false,
    this.editDraft = false,
  });
  final bool editDraft;
  final int count;
  final String? coreField;
  final bool badSeal, throwSeal, issue, failOnRepeat;
  final inputs = <Item>[], outputs = <Item>[], attempts = <void Function()>[];
  final edges = <(String, String)>[];
  int calls = 0;
  WorkflowModule get module => InternalWorkflowModule(
    id: 'printer',
    internalFormatPolicy: (view, kind, version) {
      if (kind.name != 'chapter' || version != 1)
        return (limits: const {}, production: null);
      return (
        limits: const {},
        production: (
          targetKind: 'proof',
          targetFormat: 2,
          evidenceKey: 'release',
          sourceField: 'Scenes',
          receipts: releaseReceipts,
          requiresEvidence: (from, to) {
            edges.add((from, to));
            return issue && from == 'draft' && to == 'ready';
          },
          derive: (source, actor, codec) {
            calls++;
            inputs.add(source);
            if (failOnRepeat && calls > 1) throw StateError('unavailable');
            final drafts = <Item>[];
            for (var i = 0; i < count; i++) {
              final title = 'Proof ${i + 1}';
              final id = idOf(source);
              final item = (
                fields: <String, Object?>{
                  if (coreField case final key?)
                    key: switch (key) {
                      'id' => 'f-${'4' * 32}',
                      'format' => 2,
                      'kind' => 'proof',
                      'status' => 'bound',
                      'parent' => id,
                      'history' => source.fields['history'],
                      _ => throw ArgumentError.value(key),
                    },
                  'summary': title,
                  'depends': <String>[],
                  'design': [for (final k in light) '$id#$k'],
                  'weight': 'simple',
                },
                title: title,
                sections: {
                  'List': checklist(),
                  'Plan': [for (final k in light) '$k: $id#$k'].join('\n'),
                  'Copy': title,
                  'QA': source.sections['Checks']!,
                  'Desk': 'North',
                },
              );
              drafts.add(item);
              outputs.add(item);
            }
            return (error: null, drafts: drafts);
          },
          seal: (creator, at, entries) {
            if (throwSeal) throw StateError('unavailable');
            attempts.add(() => entries.clear());
            if (editDraft)
              outputs.last.sections['Desk'] = 'Changed after encoding';
            return <String, Object?>{
              if (creator != null)
                'sourceAuthor': {
                  'person': creator.person,
                  if (creator.agent != null) 'agent': creator.agent,
                },
              'at': at,
              'children': [
                for (final e in entries)
                  <String, Object?>{
                    'id': e.id,
                    'digest': badSeal ? '0' * 64 : e.digest,
                  },
              ],
            };
          },
        ),
      );
    },
  );
  Future<Book> open() async {
    final yaml = press(settings: '');
    // An eligible parent without any receipt would independently violate the
    // existing graph rule. Keep the predicate-only restore fixture outside it.
    final text = issue
        ? yaml
        : yaml.replaceFirst(
            'canHaveChildrenIn: [ready, paused]',
            'canHaveChildrenIn: []',
          );
    final runner = await loadWorkflow(
      project: source('${text}modules: [printer]\n'),
      modules: [module],
    );
    return manuscript(runner: runner);
  }
}
