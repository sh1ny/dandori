import 'package:file/file.dart';

/// Checkout returns the actual commit ID of the temporary source directory.
Future<void> installSkills({
  required Directory root,
  required Future<String> Function(
    String source,
    String commit,
    Directory directory,
  )
  checkout,
}) => throw UnimplementedError();
