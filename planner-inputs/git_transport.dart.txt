import 'configuration.dart' show ComparisonSource;

/// Committed-object reader over a checked repository transport.
/// Operations: head, parents, ancestor, tree, size and blob.
ComparisonSource gitObjectReader(
  Future<
    ({List<int> stdout, List<int> stderr, int exitCode, Object? streamError})
  >
  Function(String operation, List<String> objects)
  read, {
  required int objectWidth,
}) => throw UnimplementedError();
