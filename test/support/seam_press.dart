import 'planning.dart';
import 'seam_editorial.dart';

export 'planning.dart';
export 'seam_editorial.dart';

Future<ConfiguredWorkflow> loadPress({
  String yaml = newsroom,
  List<WorkflowModule>? catalog,
  List<WorkflowSource> patches = const [],
  List<WorkflowHandler> handlers = const [],
}) => loadWorkflow(
  project: source(yaml),
  modules: catalog ?? [press()],
  patches: patches,
  handlers: handlers,
);

Future<String> create(
  Project s,
  String desk, {
  String? parent,
  int code = 0,
}) async {
  final r = await s.run(
    [
      'create',
      '--kind',
      parent == null ? 'edition' : 'article',
      '--summary',
      'Copy',
      '--person',
      owner,
      '--agent',
      author,
      '--text-file',
      '-',
      if (parent != null) ...['--parent', parent, '--assignee', owner],
    ],
    text: '# Copy\n\n## Desk\n\n$desk\n',
    code: code,
  );
  return code == 0 ? data(r)['id'] as String : '';
}
