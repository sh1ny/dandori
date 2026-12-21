import 'package:dandori/src/store.dart' show MarkdownStore;
import 'package:file/memory.dart';

import 'guard.dart';
import 'native.dart';

export 'guard.dart';
export 'native.dart';

const plans = '.dandori/plans';
const indexPath = '.dandori/INDEX.md';
const parcel = 'parcel-tracking-p-12345678';
const delivery = 'delivery-task-t-44444444';
const oldRoot = '$plans/$planId/plan.md';
const oldTask = '$plans/$planId/tasks/$first.md';
const newRoot = '$plans/$parcel/$parcel.md';
const newTask = '$plans/$parcel/tasks/$delivery.md';
const delegate = ['--person', owner, '--agent', author];

/// The memory backend lacks byte-range locking. Keep the actual lock on disk,
/// isolated per test, and route the record tree through dart:io overrides.
Future<void> inStore(Future<void> Function(Checkout) run) async {
  final lock = File.fromUri((await sandbox()).uri.resolve('project.lock'));
  final fs = MemoryFileSystem.test(
    style: Platform.isWindows ? FileSystemStyle.windows : FileSystemStyle.posix,
  );
  final dir = fs.directory(Platform.isWindows ? r'C:\project' : '/project')
    ..createSync();
  await IOOverrides.runZoned(
    () => run(Checkout(dir)),
    createFile: (path) =>
        path.endsWith('${Platform.pathSeparator}.lock') ? lock : fs.file(path),
    createDirectory: fs.directory,
    createLink: fs.link,
    fseGetTypeSync: (path, follow) => fs.typeSync(path, followLinks: follow),
    fseGetType: (path, follow) => fs.type(path, followLinks: follow),
    fseIdenticalSync: fs.identicalSync,
  );
}

class Checkout {
  Checkout(this.root);
  final Directory root;
  final session = Session();
  File at(String path) => File(
    '${root.path}${Platform.pathSeparator}${path.replaceAll('/', Platform.pathSeparator)}',
  );
  File put(String path, String content) {
    final f = at(path);
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(utf8.encode(content));
    return f;
  }

  Map<String, List<int>> files() => {
    for (final f
        in root.listSync(recursive: true, followLinks: false).whereType<File>())
      if (!f.path.endsWith('${Platform.pathSeparator}.lock'))
        f.path.substring(root.path.length + 1).replaceAll('\\', '/'): f
            .readAsBytesSync(),
  };
  Store get store => markdownStore(root.path);
  Future<Result> run(
    List<String> args, {
    int? code = 0,
    String text = '',
    ConfiguredWorkflow? runner,
    bool json = true,
  }) async {
    final config = runner ?? await loadWorkflow();
    final result = await command(
      config,
      MarkdownStore(root.path, codec: config.codec),
      session,
      args,
      text: text,
      json: json,
    );
    if (code != null)
      expect(result.code, code, reason: '$args ${result.out} ${result.err}');
    return result;
  }

  Future<Result> maintain(
    String verb, {
    bool preview = false,
    int? code = 0,
    ConfiguredWorkflow? runner,
    bool json = true,
  }) => run(
    [verb, ...delegate, if (preview) '--dry-run'],
    code: code,
    runner: runner,
    json: json,
  );
  Future<Result> migrate({
    bool preview = false,
    int? code = 0,
    ConfiguredWorkflow? runner,
    bool json = true,
  }) => maintain(
    'migrate-store',
    preview: preview,
    code: code,
    runner: runner,
    json: json,
  );
  Future<Result> index({
    bool preview = false,
    int? code = 0,
    ConfiguredWorkflow? runner,
  }) => maintain('reindex', preview: preview, code: code, runner: runner);
  Future<String> create(Item item, {String? parent}) async {
    final result = await run([
      'create',
      '--kind',
      item.fields['kind'] as String,
      '--summary',
      item.fields['summary'] as String,
      ...delegate,
      '--text-file',
      '-',
      if (parent != null) ...['--parent', parent],
    ], text: body(item));
    return data(result)['id'] as String;
  }
}

void diagnostic(Result result, String rule, {String? path}) {
  final errors = rows(jsonDecode(result.out) as Fields, 'errors');
  expect(
    errors.any(
      (e) => e['rule'] == rule && (path == null || e['location'] == path),
    ),
    isTrue,
    reason: result.out,
  );
}
