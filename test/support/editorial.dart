import 'dart:async';
import 'dart:io';

import 'publishing.dart';

export 'publishing.dart';

final toolPath = Platform.isWindows
    ? r'C:\tools\editorial.exe'
    : '/tools/editorial';
final grants = {'editorial': toolPath};
final editorial =
    chapter
        .replaceFirst(
          '    command: submit',
          '''    command: submit
    writesSections: [notes]
    triggers:
      - id: receipt
        on: transition
        actions:
          - {id: mark, name: editorial.stamp, params: {label: sent}, outputs: {sections: [notes]}}''',
        )
        .replaceFirst('to: checking}', 'to: checking, gates: [clean]}') +
    '''providers:
  - {id: editorial}
gates:
  - id: clean
    checks:
      - {id: clean-copy, name: "!editorial.dirty", params: {marker: FIXME}}
''';

Fields description([String id = 'editorial']) => {
  'id': id,
  'checks': [
    {
      'name': 'dirty',
      'params': {
        'marker': {'type': 'string', 'required': true},
      },
    },
  ],
  'actions': [
    {
      'name': 'stamp',
      'params': {
        'label': {'type': 'string', 'required': true},
      },
      'outputs': {
        'evidence': [],
        'sections': ['notes'],
      },
    },
  ],
};

class EditorialHost implements PluginHost {
  final calls = <Fields>[];
  final children = <EditorialChild>[];
  final launches = <String>[];
  final events = <String>[];
  final ready = Completer<void>();
  final killed = Completer<void>();
  final releaseExit = Completer<void>();
  void Function()? expire;
  String fault = '';
  void Function(Fields)? onCall;
  Fields Function(Fields)? response;
  bool Function()? locked;

  @override
  void Function() deadline(Duration duration, void Function() fire) {
    expect(duration, const Duration(seconds: 10));
    expect(expire, isNull);
    expire = fire;
    return () => expire = null;
  }

  @override
  Future<PluginProcess> start(
    String executable, {
    required String workingDirectory,
    required Map<String, String> environment,
  }) async {
    expect(expire, isNotNull, reason: 'Launch is part of the call deadline');
    expect(locked?.call(), isNot(true));
    expect(environment['DANDORI_PLUGIN'], 'dandori-v1');
    for (final name in ['GH_TOKEN', 'GITHUB_TOKEN', 'AWS_SECRET_ACCESS_KEY']) {
      expect(environment, isNot(contains(name)));
    }
    expect(workingDirectory, isNotEmpty);
    launches.add(executable);
    final child = EditorialChild(this);
    children.add(child);
    return child;
  }

  Future<ConfiguredWorkflow> load({
    String? yaml,
    Map<String, String>? mapping,
    Future<List<WorkflowSource>> Function()? reread,
  }) => compileBook(
    yaml: yaml ?? editorial,
    plugins: mapping ?? grants,
    host: this,
    rereadSources: reread,
  );
}

class EditorialChild implements PluginProcess {
  EditorialChild(this.host) {
    output.onListen = () {
      host.events.add('listening');
      if (host.fault == 'handshake hang') {
        host.ready.complete();
        return;
      }
      final greeting = switch (host.fault) {
        'magic' => '{"magic":"other","protocol":1}',
        'version' => '{"magic":"dandori","protocol":2}',
        'banner' => 'Welcome!',
        _ => '{"magic":"dandori","protocol":1}',
      };
      output.add(utf8.encode('$greeting\r'));
      output.add([10]);
    };
    output.onCancel = () => host.events.add('stdout closed');
    errors.onCancel = () => host.events.add('stderr closed');
  }
  final EditorialHost host;
  final output = StreamController<List<int>>();
  final errors = StreamController<List<int>>();
  final exit = Completer<int>();
  final input = <int>[];
  bool inputClosed = false;
  @override
  Stream<List<int>> get stdout => output.stream;
  @override
  Stream<List<int>> get stderr => errors.stream;
  @override
  Future<int> get exitCode => exit.future;
  @override
  Future<void> send(List<int> bytes) async {
    expect(inputClosed, isFalse);
    expect(host.locked?.call(), isNot(true));
    input.addAll(bytes);
  }

  @override
  Future<void> closeInput() async {
    if (inputClosed) return;
    inputClosed = true;
    if (input.isEmpty) return;
    final line = utf8.decode(input);
    expect(line, endsWith('\n'));
    expect('\n'.allMatches(line), hasLength(1));
    final request = jsonDecode(line) as Fields;
    host.calls.add(request);
    host.onCall?.call(request);
    if (host.fault == 'reply hang') {
      host.ready.complete();
      return;
    }
    final result =
        host.response?.call(request) ??
        switch (request['method']) {
          'describe' => description(),
          'check' => {'value': false, 'reason': 'Clean'},
          'action' => {
            'evidence': {},
            'sections': {'notes': 'Sent'},
          },
          _ => throw StateError('Unknown request $request'),
        };
    final ok = jsonEncode({'ok': true, 'result': result});
    final reply = switch (host.fault) {
      'duplicate' => '{"ok":false,"ok":true,"result":${jsonEncode(result)}}',
      'extra' => '$ok\n$ok',
      'error' => jsonEncode({'ok': false, 'error': 'bad\u001b[31m'}),
      'unknown key' => jsonEncode({'ok': true, 'result': result, 'extra': 1}),
      'oversize' => '$ok${' ' * 1048576}',
      'truncated' => '{',
      _ => ok,
    };
    if (host.fault == 'stderr') errors.add(List.filled(65537, 65));
    output.add(host.fault == 'utf8' ? [255, 10] : utf8.encode('$reply\r\n'));
    finish(host.fault == 'exit' ? 7 : 0);
  }

  void finish(int code) {
    if (exit.isCompleted) return;
    unawaited(output.close());
    unawaited(errors.close());
    host.events.add('exit');
    exit.complete(code);
  }

  @override
  void kill() {
    host.events.add('kill');
    if (!host.killed.isCompleted) host.killed.complete();
    if (host.fault.endsWith('hang')) {
      unawaited(host.releaseExit.future.then((_) => finish(-1)));
    } else {
      finish(-1);
    }
  }
}
