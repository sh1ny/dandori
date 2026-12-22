/// Public contracts for the local workflow and its storage adapters.
library;

import 'src/checks.dart' show CheckRegistry, defaultCheckRegistry;
import 'src/codec.dart';
import 'src/core/modules.dart' show ModuleSectionContext;
import 'src/default_workflow.dart' show defaultWorkflow;
import 'src/engine.dart';
import 'src/integrity.dart';
import 'src/store.dart';
import 'src/types.dart';
import 'src/workflow.dart';

export 'src/codec.dart' show DocumentCodec;
export 'src/integrity.dart' show ActorPair, Diagnostic;
export 'src/core/modules.dart'
    show
        ModuleCheck,
        ModuleDescribeContext,
        ModuleDescription,
        ModuleDescriptionOutput,
        ModuleField,
        ModuleFragment,
        ModuleGraphNode,
        ModuleGraphView,
        ModuleReadContext,
        ModuleReadOutput,
        ModuleReadStep,
        ModuleReplayContext,
        ModuleRule,
        ModuleSchemaNode,
        ModuleScope,
        ModuleSectionContext,
        ModuleSnapshotContext,
        ModuleTarget,
        ModuleWorkflowView,
        WorkflowModule;
export 'src/default_workflow.dart' show defaultWorkflow;
export 'src/types.dart';
export 'src/workflow.dart' show Workflow;
export 'src/configuration.dart'
    hide
        EffectiveWorkflow,
        WorkflowComposer,
        composeEffectiveWorkflow,
        loadComposedWorkflow;

/// Host Markdown codec that defaults to [defaultWorkflow] and the shipped
/// [defaultCheckRegistry] section validators when omitted.
class MarkdownCodec extends CoreMarkdownCodec {
  const MarkdownCodec({
    Workflow? workflow,
    super.validateRecord,
    Map<String, Object? Function(ModuleSectionContext)>? sectionValidators,
  }) : _explicitWorkflow = workflow,
       _explicitSectionValidators = sectionValidators,
       super.deferred(workflow: workflow);

  final Workflow? _explicitWorkflow;
  final Map<String, Object? Function(ModuleSectionContext)>?
  _explicitSectionValidators;

  @override
  Workflow get workflow => _explicitWorkflow ?? defaultWorkflow;

  @override
  Map<String, Object? Function(ModuleSectionContext)> get sectionValidators =>
      _explicitSectionValidators ?? defaultCheckRegistry.sectionValidators;

  @override
  CheckRegistry? get defaultRegistry => defaultCheckRegistry;
}

final DocumentCodec _defaultCodec = MarkdownCodec(
  workflow: defaultWorkflow,
  validateRecord: (item, codec, {planOwner}) => assertRecordIntegrity(
    item,
    codec,
    planOwner: planOwner,
    registry: defaultCheckRegistry,
  ),
);
final DandoriEngine _defaultEngine = DandoriEngine(
  codec: _defaultCodec,
  registry: defaultCheckRegistry,
);

/// Bodies exclude their heading and separator lines. Invalid input throws
/// FormatException. Only otherwise valid draft body edits may be recovered.
Stored decodeMarkdown(String text, {bool allowDraftEdits = false}) =>
    _defaultCodec.decode(text, allowDraftEdits: allowDraftEdits);

String encodeMarkdown(Item item) => _defaultCodec.encode(item);

Store markdownStore(String root) => MarkdownStore(root, codec: _defaultCodec);

/// A shell-free invocation. The host resolves --root before opening the store.
Future<Result> runDandori(
  List<String> arguments, {
  required Store store,
  required DateTime Function() now,
  required Terminal terminal,
  required Future<List<int>> Function(String path) readText,
}) => _defaultEngine.run(
  arguments,
  store: store,
  now: now,
  terminal: terminal,
  readText: readText,
);
