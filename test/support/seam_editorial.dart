import 'package:dandori/dandori.dart';

// A consumer contract. No imports from src or from the shipped workflow.
const newsroom = '''schema: 1
type: workflow
id: newsroom
modules: [press]
desk: CITY
roles: [editor, publisher]
readCommands:
  - {id: inspect, command: inspect, step: deskRead, actorRole: editor}
kinds:
  - id: edition
    prefix: e
    root: true
    children: [article]
    createFormat: 1
    formats:
      - id: edition-v1
        format: 1
        initial: assembling
        canHaveChildrenIn: [assembling]
        readSteps:
          - {id: inspect-edition, step: deskRead, steps: [assembling]}
        sections:
          - {id: desk, name: Desk, shape: deskCode}
  - id: article
    prefix: a
    root: false
    directory: articles
    children: []
    createFormat: 1
    formats:
      - id: article-v1
        format: 1
        initial: queued
        allowsAssignee: true
        sections:
          - {id: desk, name: Desk, shape: deskCode}
        editRules:
          - {id: correct, actor: author, steps: [queued], sections: [desk]}
steps:
  - {id: assembling, formatRef: edition-v1, status: assembling}
  - {id: printed, formatRef: edition-v1, status: printed, role: done, terminal: true}
  - {id: queued, formatRef: article-v1, status: queued}
  - {id: editing, formatRef: article-v1, status: editing, role: active}
  - {id: filed, formatRef: article-v1, status: filed, role: done, terminal: true}
transitions:
  - id: publish
    command: publish
    actor: owner
    edges: [{id: print, from: assembling, to: printed}]
  - id: take
    command: take
    actor: assignee
    guards: [{id: matching, name: reviewVerdict}]
    edges: [{id: begin, from: queued, to: editing}]
  - id: file
    command: file
    actor: assignee
    edges: [{id: send, from: editing, to: filed}]
''';

Object deskCode(Object? value, String location, String field) {
  if (value is String && RegExp(r'^[A-Z]{2,8}$').hasMatch(value)) return value;
  return Diagnostic(
    rule: value is String ? 'desk.code' : 'desk.type',
    location: location,
    field: field,
    reason: 'Invalid desk code',
    repair: 'Use two to eight uppercase letters',
  );
}

Diagnostic? matchDesk(Item item, String expected) =>
    item.sections['Desk'] == expected
    ? null
    : Diagnostic(
        location: item.fields['id'] as String,
        field: 'Desk',
        rule: 'desk.mismatch',
        reason: 'Wrong desk',
        repair: 'Reassign',
      );

WorkflowModule press({
  String field = 'deskCode',
  bool fail = false,
  String anchor = 'follow_skill_and_checks',
  String id = 'press',
  void Function(Object graph)? inspectGraph,
  String? display,
}) => WorkflowModule(
  id: id,
  workflowFields: {
    'desk': (node) => deskCode(node.value, node.location, 'desk'),
  },
  sectionValidators: {
    'deskCode': (context) => deskCode(context.body, context.location, 'Desk'),
  },
  checks: {
    'reviewVerdict': ModuleCheck(
      snapshot: (ctx) {
        inspectGraph?.call(ctx.graph);
        return matchDesk(
          ctx.graph.byId[ctx.id]!.item,
          ctx.graph.workflow.extension(id, 'desk') as String,
        );
      },
      replay: (ctx) =>
          matchDesk(ctx.item, ctx.workflow.extension(id, 'desk') as String),
    ),
  },
  readSteps: {
    'deskRead': ModuleReadStep(
      run: (ctx) => (
        data: {'assigned': ctx.graph.workflow.extension(id, 'desk')},
        plain: null,
        diagnostics: const [],
      ),
    ),
  },
  descriptions: [
    for (final target in ModuleTarget.values)
      ModuleDescription(
        target: target,
        topLevel: [field],
        namespaced: ['matches'],
        describe: (ctx) {
          if (fail) throw StateError('failed projection');
          final desk = ctx.item.sections['Desk'];
          return (
            topLevel: {field: display ?? desk},
            namespaced: {'matches': desk == ctx.workflow.extension(id, 'desk')},
          );
        },
      ),
  ],
  primeRules: [
    ModuleRule(
      id: 'consult_desk',
      after: anchor,
      text: 'Ask the desk editor.',
      applies: (_) => true,
    ),
  ],
);
