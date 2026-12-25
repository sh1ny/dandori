/// Cached default workflow compiled from the shipped `lib/workflows/default.yaml`.
///
/// Note for library clients: [defaultWorkflow] is a cached `final` value loaded
/// through the same public YAML compiler as custom workflows, not a `const`.
/// Callers that previously wrote `const Workflow w = defaultWorkflow` or
/// `const MarkdownCodec(workflow: defaultWorkflow)` should use `final` instead.
library;

import 'configuration.dart' show composeEffectiveWorkflow;
import 'default_workflow_bundle.dart';
import 'modules/default/shipped_modules.dart';
import 'core/workflow.dart';
import 'workflow_loader.dart';

/// The shipped dandori default workflow compiled from `lib/workflows/default.yaml`.
///
/// Loaded once on first access from [bundledDefaultWorkflowBytes] through the
/// public YAML subset parser and schema compiler. This is a cached `final`
/// value rather than a `const`.
final Workflow defaultWorkflow = compileWorkflowNode(
  composeEffectiveWorkflow().document,
  bundledSkills: bundledDefaultSkills,
  schemaV1Bytes: bundledSchemaV1Bytes,
  modules: shippedModuleCatalog,
  defaultSelection: v1DefaultModuleIds,
).workflow;
