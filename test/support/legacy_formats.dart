import 'dart:io';

import 'triage.dart';

final legacyFormats = layer(
  '''  - {op: set, path: "kinds[id=plan].createFormat", value: 2}
  - {op: set, path: "kinds[id=story].createFormat", value: 1}
  - {op: set, path: "kinds[id=task].createFormat", value: 1}''',
  'legacy-formats.yaml',
);

Future<Project> legacyProject([List<Item> initial = const []]) async =>
    Project(await loadWorkflow(patches: [legacyFormats]), initial);

Future<List<String>> legacyPatchArgs(Directory sandbox) async {
  final patch = File.fromUri(sandbox.absolute.uri.resolve(legacyFormats.name));
  await patch.writeAsBytes(legacyFormats.bytes);
  return ['--patch', patch.path];
}
