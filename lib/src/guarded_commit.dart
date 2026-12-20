import 'configuration.dart';
import 'types.dart';

/// Bind the guard's publication store at construction. The returned runner's
/// run(store: ...) receives the read-only view of that same project.
ConfiguredWorkflow guardedCommands(
  ConfiguredWorkflow configured, {
  required Store publicationStore,
  // Supplies full candidate IDs, before checking occupied and reserved IDs.
  String Function(String prefix)? nextId,
}) => throw UnimplementedError();
