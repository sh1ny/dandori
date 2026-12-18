import 'dart:convert';

import 'package:dandori/dandori.dart';
import 'package:test/test.dart';

import 'records.dart';

export 'package:dandori/dandori.dart';
export 'package:test/test.dart';

export 'records.dart';

Stored saved(Item item, [List<String> changes = const []]) =>
    (item: item, revision: digest(document(item)), changed: changes);

class Memory implements Store, Snapshot {
  Memory(Iterable<Item> initial) : rows = initial.map((i) => saved(i)).toList();
  final List<Stored> rows;
  bool held = false;
  int writes = 0;

  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) async {
    expect(held, isFalse, reason: 'Nested project lock');
    held = true;
    try {
      return await use(this);
    } finally {
      held = false;
    }
  }

  @override
  Iterable<Stored> list() => rows;
  @override
  Stored? get(String id) => rows.where((r) => idOf(r.item) == id).firstOrNull;
  @override
  Future<Stored> create(Item item) async {
    expect(held, isTrue);
    expect(get(idOf(item)), isNull);
    writes++;
    rows.add(saved(item));
    return rows.last;
  }

  @override
  Future<Stored> replace(String id, String expectedRevision, Item item) async {
    expect(held, isTrue);
    expect(idOf(item), id);
    expect(
      get(id)!.revision,
      expectedRevision,
      reason: 'A stale write reached storage',
    );
    writes++;
    final index = rows.indexWhere((r) => idOf(r.item) == id);
    return rows[index] = saved(item);
  }
}

class Session implements Terminal {
  Session([List<Item> initial = const []]) : store = Memory(initial);
  final Memory store;
  DateTime now = DateTime.utc(2028, 2, 29, 23, 59, 59);
  @override
  bool interactive = true;
  String? answer;
  void Function()? duringPrompt;
  final prompts = <String>[];
  @override
  Future<String?> confirm(String prompt) async {
    expect(store.held, isFalse, reason: 'The owner may leave a prompt open');
    prompts.add(prompt);
    duringPrompt?.call();
    return answer;
  }

  Item item(String id) => store.get(id)!.item;
  String revision(String id) => store.get(id)!.revision;
  String snapshot() => store.rows.map((r) => document(r.item)).join();

  Future<Result> run(
    List<String> args, {
    String? text,
    bool json = true,
    int code = 0,
  }) async {
    final result = await runDandori(
      [...args, if (json) '--json'],
      store: store,
      now: () => now,
      terminal: this,
      readText: (path) async {
        expect(path, '-');
        return utf8.encode(text!);
      },
    );
    expect(result.code, code, reason: '$args: ${result.err} ${result.out}');
    if (json) {
      final response = jsonDecode(result.out) as Fields;
      expect(response['ok'], code == 0);
      expect(response['errors'], code == 0 ? isEmpty : isNotEmpty);
      if (code != 0) expect(response['data'], isNull);
    }
    return result;
  }

  Future<Result> write(
    String action,
    String id, {
    String person = owner,
    String? agent,
    String? rev,
    String? text,
    String? reason,
    List<String> args = const [],
    int code = 0,
    bool json = true,
    bool preview = false,
  }) async {
    final before = snapshot();
    final writes = store.writes;
    final result = await run(
      [
        action,
        id,
        '--person',
        person,
        if (agent != null) ...['--agent', agent],
        if (action != 'import') ...['--revision', rev ?? revision(id)],
        if (reason != null) ...['--reason', reason],
        if (text != null) ...['--text-file', '-'],
        if (preview) '--dry-run',
        ...args,
      ],
      text: text,
      json: json,
      code: code,
    );
    if (code != 0 || preview) {
      expect(store.writes, writes);
      if (duringPrompt == null) expect(snapshot(), before);
    } else {
      expect(store.writes, writes + 1);
    }
    return result;
  }

  Future<String> create(
    Item fixture, {
    String? parent,
    List<String> args = const [],
    int code = 0,
    String? text,
  }) async {
    final before = snapshot();
    final result = await run(
      [
        'create',
        '--kind',
        fixture.fields['kind'] as String,
        '--summary',
        fixture.fields['summary'] as String,
        '--text-file',
        '-',
        '--person',
        owner,
        '--agent',
        author,
        if (parent != null) ...['--parent', parent],
        ...args,
      ],
      text: text ?? body(fixture),
      code: code,
    );
    if (code != 0) {
      expect(snapshot(), before);
      return '';
    }
    final id = data(result)['id'] as String;
    expect(data(result)['revision'], revision(id));
    return id;
  }
}

Fields data(Result result) =>
    (jsonDecode(result.out) as Fields)['data'] as Fields;
