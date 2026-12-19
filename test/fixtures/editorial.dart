import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  if (args.isNotEmpty ||
      Platform.environment['DANDORI_PLUGIN'] != 'dandori-v1' ||
      Platform.environment.containsKey('DANDORI_TEST_PRIVATE')) {
    exitCode = 8;
    return;
  }
  final mode = File(Platform.resolvedExecutable).uri.pathSegments.last;
  // The successful copy lives at the project root. Compare resolved ancestors
  // so a nested working directory or a link into the checkout also fails.
  if (mode.startsWith('good')) {
    final root = File(Platform.resolvedExecutable).parent;
    var current = Directory(await Directory('.').resolveSymbolicLinks());
    while (true) {
      if (await FileSystemEntity.identical(current.path, root.path)) {
        exitCode = 10;
        return;
      }
      if (current.parent.path == current.path) break;
      current = current.parent;
    }
  }
  stdout.writeln(
    jsonEncode({
      'magic': 'dandori',
      'protocol': mode.startsWith('bad') ? 9 : 1,
    }),
  );
  await stdout.flush();
  if (mode.startsWith('bad')) return;
  final input = await stdin.transform(utf8.decoder).join();
  if (!input.endsWith('\n') || '\n'.allMatches(input).length != 1) {
    exitCode = 9;
    return;
  }
  final request = jsonDecode(input) as Map<String, dynamic>;
  final method = request['method'];
  final press = mode.startsWith('press');
  final result = switch (method) {
    'describe' => {
      'id': 'editorial',
      if (press)
        'approvals': [
          {'name': 'answer'},
          {'name': 'review'},
        ],
      'checks': [
        {
          'name': 'dirty',
          'params': {
            'marker': {'type': 'string', 'required': true},
          },
        },
      ],
      'actions': [
        if (press)
          {
            'name': 'imprint',
            'params': {},
            'outputs': {
              'sections': [],
              'evidence': ['assurance'],
            },
          },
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
    },
    'check' => {
      'value': request['context'].toString().contains(
        request['params']['marker'] as String,
      ),
    },
    'approve' when press => await lookup(request),
    'action' when press && request['name'] == 'imprint' => {
      'sections': {},
      'evidence': {'assurance': 'press-copy'},
    },
    'action' => {
      'sections': {'notes': 'Receipt: ${request['params']['label']}'},
      'evidence': {},
    },
    _ => throw StateError('Unexpected method'),
  };
  stdout.writeln(jsonEncode({'ok': true, 'result': result}));
  await stdout.flush();
  if (mode.startsWith('fail') && method == 'action') exitCode = 4;
}

Future<Map<String, dynamic>> lookup(Map<String, dynamic> request) async {
  final file = File('${Platform.resolvedExecutable}.json');
  final decision =
      jsonDecode(await file.readAsString()) as Map<String, dynamic>;
  final expected = switch (request['name']) {
    'answer' => 'orca-item',
    'review' => 'github-review',
    _ => throw StateError('Unknown approval source'),
  };
  if (request['channel'] != expected ||
      request['reference'] != decision['reference'] ||
      request['channel'] != decision['channel']) {
    throw StateError('No matching decision');
  }
  return decision;
}
