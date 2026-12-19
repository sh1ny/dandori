import 'package:dandori/dandori.dart';

typedef SuiteSelection = ({
  List<String> run,
  Map<String, List<String>> skipped,
  Map<String, List<String>> retired,
});

/// Claim lists contain the responsible unit and task IDs for each path.
/// Invalid or incomplete evidence throws FormatException before launch.
Future<SuiteSelection> selectSuites({
  required Store store,
  required DocumentCodec codec,
  required ComparisonSource source,
  required String checkout,
  required List<String> discovered,
}) => throw UnimplementedError();

/// CI-only entry, with process and reporting effects supplied by the host.
Future<int> runCiSuites({
  required Store store,
  required DocumentCodec codec,
  required ComparisonSource source,
  required Map<String, String> environment,
  required List<String> discovered,
  required Future<int> Function(List<String> paths) launch,
  required void Function(String message) report,
  int maxArgumentUnits = 24000,
}) => throw UnimplementedError();
