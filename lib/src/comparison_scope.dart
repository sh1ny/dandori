import 'code_review.dart' show TreeComparisonResult;
import 'configuration.dart';
import 'integrity.dart';
import 'types.dart';
import 'workflow.dart';

Future<({TreeComparisonResult? result, Diagnostic? error})> comparePinnedRound({
  required ComparisonSource comparison,
  required Workflow workflow,
  required String id,
  required Fields submission,
}) => throw UnimplementedError();

/// Null for an invalid citation, otherwise whether it changed this round.
typedef CitationLookup = bool? Function(
  String path,
  String kind,
  String side,
  int line,
);

Future<({CitationLookup? lookup, Diagnostic? error})> verdictCitations({
  required ComparisonSource comparison,
  required Workflow workflow,
  required String id,
  required Fields submission,
}) => throw UnimplementedError();

/// A non-null PR head selects PR merge evidence rather than a direct checkout.
Future<
  ({
    Fields? ancestry,
    String? passTreeDigest,
    String? testedTreeDigest,
    Diagnostic? error,
  })
>
finishEvidence({
  required ComparisonSource comparison,
  required String id,
  required String candidate,
  required String tested,
  String? prHead,
}) => throw UnimplementedError();

Future<({bool Function(String path)? preExisting, Diagnostic? error})>
lockBaseline({
  required ComparisonSource comparison,
  required String id,
  required String commit,
}) => throw UnimplementedError();
