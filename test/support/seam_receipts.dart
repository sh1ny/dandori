import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;
import 'package:dandori/src/core/checks.dart'
    show SnapshotCheckContext, InternalWorkflowModule, buildRegistryForModules;
import 'package:dandori/src/graph.dart';
import 'package:dandori/src/guarded_commit.dart';

import 'guard.dart';
import 'seam_release_press.dart';
export 'guard.dart';
export 'seam_release_press.dart';

const chapterId = 'c-11111111111111111111111111111111';
const proofA = 'f-88888888888888888888888888888888';
const proofB = 'f-33333333333333333333333333333333';
Fields entry(String id) => {'id': id, 'digest': 'a' * 64};
Fields receipt(Object children) => {
  'at': '2028-02-29T23:59:59Z',
  'children': children,
};
final shapes = <String, Fields>{
  'ticket': {'ticket': 7},
  'empty': receipt([]),
  'missing': receipt([entry(proofA)]),
  'duplicate': receipt([entry(proofA), entry(proofA), entry(proofB)]),
  'tail': receipt([entry(proofA), false, entry(proofB)]),
  'nonlist': receipt(7),
};

String chapterWorkflow(bool producing) => press(settings: producing ? pair : '')
    .replaceFirst('kinds:\n', '''evidenceFields:
  - {id: release, kind: structuredJson}
  - {id: sections, kind: orderedSectionList}
kinds:
''')
    .replaceFirst('        initial: draft', '''        initial: draft
        import:
          steps: [ready]
          actor: directPerson
          requiredFields: [sections]''')
    .replaceFirst(
      '    command: issue',
      '    command: issue\n    optionalFields: [release]',
    )
    .replaceFirst(
      '    command: pause',
      '    command: pause\n    optionalFields: [release]',
    );

// Start from real commands. Replace only the declared structured evidence to
// exercise older and damaged receipts without a second, unrelated replay fault.
Future<Book> edition(
  bool producing, [
  Fields? evidence,
  String id = chapterId,
  bool keepProofs = false,
]) async {
  final runner = await compileBook(yaml: chapterWorkflow(producing));
  final book = Book(runner);
  final ids = [id, proofA, proofB].iterator;
  Future<void> run(List<String> args, [String text = '']) async {
    final out = await command(
      runner,
      book.s.store,
      book.s,
      args,
      split: true,
      text: text,
      nextId: (prefix) {
        expect(ids.moveNext(), isTrue);
        expect(ids.current, startsWith('$prefix-'));
        return ids.current;
      },
    );
    expect(out.code, 0, reason: out.out);
  }

  await run(
    [
      'create',
      '--kind',
      'chapter',
      '--person',
      owner,
      '--summary',
      'Edition',
      '--text-file',
      '-',
    ],
    '# Edition\n\n## Scenes\n\n- simple | One.\n- simple | Two.\n\n## Outline\n\n${design()}\n\n## Checks\n\n- Inspect.\n',
  );
  await run([
    'issue',
    id,
    '--person',
    owner,
    '--revision',
    book.s.revision(id),
  ]);
  if (evidence != null) {
    final events = history(book.item);
    final parent = change(
      book.item,
      fields: {
        'history': [
          events.first,
          {...events.last, 'release': evidence},
        ],
      },
    );
    final stored = book.s.store.rows;
    stored[0] = runner.codec.decode(runner.codec.encode(parent));
    if (!keepProofs) stored.length = 1;
  }
  return book;
}

GraphSnapshot graphOf(Book b) => analyzeGraph(
  b.s.store.rows,
  b.runner.codec,
  registry: (b.runner as ConfiguredWorkflowRunner).registry,
);
String? completion(Book b) {
  final g = graphOf(b);
  return g.registry
      .lookup('parentChildrenComplete')
      .snapshot!(SnapshotCheckContext(graph: g, id: b.id, action: 'close'))
      ?.rule;
}

Future<GuardedView> inspectClaims(Book b) async {
  final runner = b.runner as ConfiguredWorkflowRunner;
  late GuardedView seen;
  final guard = GuardedCommit(
    codec: runner.codec,
    registry: runner.registry,
    initialSourceDigests: null,
    rereadSources: null,
    errorResult: ({required code, required json, required diagnostics, data}) =>
        fail('$code: ${diagnostics.map((d) => d.rule)}'),
  );
  await guard.execute(
    readStore: b.s.store,
    publicationStore: b.s.store,
    mode: GuardedMode.standard,
    dryRun: true,
    json: true,
    location: b.id,
    decide: (view) {
      seen = view;
      return GuardedDone((code: 0, out: '', err: ''));
    },
  );
  return seen;
}

List<String> manual(Book b) => [
  'create',
  '--kind',
  'proof',
  '--parent',
  b.id,
  '--person',
  owner,
  '--summary',
  'Proof',
  '--text-file',
  '-',
  '--dry-run',
];
const proofText = '# Proof\n\n## Notes\n\nNorth.\n';
// Keep the reader's input and return type names out of the test contract.
// With the pre-III.B record there is no reader to intercept: run the command
// on that original policy instead of failing before dispatch.
Book withReceipts(
  Book b, {
  Never Function(String, List<dynamic>)? read,
  String? label,
  String? evidence,
  String? key,
}) {
  final runner = b.runner as ConfiguredWorkflowRunner;
  final w = runner.codec.workflow;
  final registry = buildRegistryForModules([
    InternalWorkflowModule(
      id: 'probe',
      internalFormatPolicy: (_, kind, version) {
        final policy = runner.registry.formatPolicyFor(w, kind, version)!;
        final Object? p = policy.production;
        if (p case (
          :final targetKind,
          :final targetFormat,
          :final evidenceKey,
          :final requiresEvidence,
          :final derive,
          :final seal,
          :final sourceField,
          receipts: final dynamic r,
        )) {
          return (
            limits: policy.limits,
            production: (
              targetKind: targetKind,
              targetFormat: targetFormat,
              evidenceKey: evidence ?? evidenceKey,
              requiresEvidence: requiresEvidence,
              derive: derive,
              seal: seal,
              sourceField: sourceField,
              receipts: (
                read: read ?? r.read,
                validateParent: r.validateParent,
                incomplete: r.incomplete,
                pendingLabel: label ?? r.pendingLabel,
                pendingKey: key ?? r.pendingKey,
              ),
            ) as dynamic,
          );
        }
        // The old record already has evidenceKey. Keep replay valid so the
        // probe fails on the literal read, not on an undeclared event field.
        if (evidence != null && policy.production != null) {
          final old = policy.production!;
          return (
            limits: policy.limits,
            production: (
              targetKind: old.targetKind,
              targetFormat: old.targetFormat,
              evidenceKey: evidence,
              requiresEvidence: old.requiresEvidence,
              derive: old.derive,
              seal: old.seal,
            ) as dynamic,
          );
        }
        return policy;
      },
    ),
  ]);
  final codec = CoreMarkdownCodec(workflow: w, boundRegistry: registry);
  return Book(
    ConfiguredWorkflowRunner(codec: codec, registry: registry),
    session: b.s,
  );
}

// Internal probe for literal reads, not support for custom receipt keys.
Future<Book> probeKeys() async {
  final source = await edition(true, shapes['missing']);
  final yaml = chapterWorkflow(true)
      .replaceAll('id: release,', 'id: note,')
      .replaceAll('[release]', '[note]');
  final b = withReceipts(
    Book(await compileBook(yaml: yaml), session: source.s),
    evidence: 'note',
    key: 'pressPending',
  );
  final events = history(b.item);
  final issued = {...events.last};
  issued['note'] = issued.remove('release');
  final item = change(
    b.item,
    fields: {
      'history': [events.first, issued],
    },
  );
  final codec = b.runner.codec;
  b.s.store.rows[0] = codec.decode(codec.encode(item));
  return b;
}

void editChecks(Book b) {
  final codec = b.runner.codec;
  b.s.store.rows[0] = codec.decode(
    codec.encode(b.item).replaceFirst('- Inspect.', '- Inspect twice.'),
    allowDraftEdits: true,
  );
  expect(b.s.store.rows.first.changed, ['Checks']);
}
