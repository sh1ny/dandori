@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/graph.dart' show analyzeGraph;
import 'package:dandori/src/guarded_commit.dart'
    show reconstructPendingChildren;

import 'support/seam_release_binding.dart';
import 'support/seam_release_codec.dart';
import 'support/seam_release_press.dart';
import 'support/seam_release_wire.dart' show wireCases;

Future<void> _refuse(Book b, {String? missing, String field = 'Scenes'}) async {
  final before = b.s.snapshot();
  final result = await b.move('issue', agent: author, code: 1);
  expect(b.s.snapshot(), before);
  expect(b.s.store.rows, hasLength(1));
  final error = rows(jsonDecode(result.out) as Fields, 'errors').first;
  expect(error['rule'], 'record.format', reason: result.out);
  expect(error['location'], b.id);
  if (missing == null) {
    expect(error['field'], field);
    return;
  }
  final machine = {...error}
    ..remove('reason')
    ..remove('repair');
  expect(jsonEncode(machine), contains(missing), reason: result.out);
  expect(error['field'], anyOf(field, missing));
}

void main() {
  wireCases();
  for (final (name, yaml) in [
    ('designProfile', press(sourceSettings: '')),
    ('designBlocks', press(outline: '')),
    ('ratingField', press().replaceFirst('        ratingField: weight\n', '')),
    (
      'descriptionSection',
      press()
          .replaceFirst('        descriptionSection: copy\n', '')
          .replaceFirst(
            'name: Copy, shape: prose',
            'name: Copy, shape: prose, defaultText: Copy',
          ),
    ),
    (
      'designDetail',
      press().replaceFirst(
        '          - {id: plan, name: Plan, shape: designDetail}\n',
        '',
      ),
    ),
  ]) {
    test('red: $name missing at use, not load or record creation', () async {
      final b = await manuscript(yaml: yaml, outline: name != 'designBlocks');
      await b.run(['check']);
      await _refuse(b, missing: name);
    });
  }
  test('red: checklist shadows rated extraction; never publish an empty receipt', () async {
    final b = await manuscript(
      yaml: press(
        extra:
            '          - {id: survey, name: Survey, shape: triageChecklist}\n',
      ),
      checklistFirst: true,
    );
    await b.run(['check']);
    await _refuse(b);
  });
  for (final limit in [240, 16]) {
    final scope = '${'x' * (limit - 1)}\u{10437}';
    test(
      'compat: bullet two uses $limit Unicode scalars, not UTF-16 length',
      () async {
        final b = await manuscript(
          yaml: press(limit: limit),
          scenes: ['Start.', scope],
        );
        await b.move('issue', agent: author);
        final row = b.s.store.rows.last.item;
        expect(row.title, scope);
        expect(row.fields['summary'], scope);
        expect(row.sections['Copy'], scope);
        await b.run(['check']);
      },
    );
    test(
      'red: bullet two exceeds $limit scalars; parent and renamed section identified',
      () async {
        final b = await manuscript(
          yaml: press(limit: limit),
          scenes: ['Start.', '${scope}x'],
        );
        await _refuse(b);
      },
    );
  }
  test(
    'red: first encoding failure identifies source, not a half-published task',
    () async {
      final r = faulty(await compileBook(yaml: press()), (item, n, text) {
        if (item.fields['kind'] == 'proof' && item.title == 'Last.')
          throw const FormatException('unavailable');
        return text;
      });
      await _refuse(await manuscript(runner: r));
    },
  );
  for (final key in ['id', 'format', 'kind', 'status', 'parent', 'history']) {
    test('red: producer cannot supply core field $key', () async {
      await _refuse(await Printer(coreField: key).open());
    });
  }
  test('red: a seal exception is located at the receipt', () async {
    await _refuse(await Printer(throwSeal: true).open(), field: 'release');
  });
  test('red: retained input, drafts, list fields and seal cannot change publication', () async {
    final p = Printer(editDraft: true);
    final b = await p.open();
    await b.move('issue', agent: author);
    expect(b.s.store.rows.skip(1).map((r) => r.item.title), [
      'Proof 1',
      'Proof 2',
    ]);
    expect(b.s.store.rows.last.item.sections['Desk'], 'North');
    final before = b.s.snapshot();
    expect(p.inputs, isNotEmpty);
    expect(p.attempts, isNotEmpty);
    for (final source in p.inputs) {
      expect(() => source.sections.clear(), throwsUnsupportedError);
      expect(() => source.fields.clear(), throwsUnsupportedError);
      expect(
        () => ((source.fields['history'] as List).first as Map).clear(),
        throwsUnsupportedError,
      );
    }
    for (final change in p.attempts) {
      expect(change, throwsUnsupportedError);
    }
    for (final draft in p.outputs) {
      (draft.fields['depends'] as List).add(first);
      (draft.fields['design'] as List).clear();
      draft.fields.clear();
      draft.sections.clear();
    }
    expect(b.s.snapshot(), before);
    await b.run(['check']);
  });
  test(
    'red: repair invokes the same selected producer, not a second mapping',
    () async {
      final p = Printer();
      final b = await p.open();
      await b.move('issue', agent: author);
      expect(b.s.store.rows, hasLength(3));
      final parent = b.s.store.rows.first;
      final before = p.calls;
      final g = analyzeGraph([parent], b.runner.codec);
      final result = reconstructPendingChildren(g, b.id);
      expect(result.errors, isEmpty);
      expect(p.calls, greaterThan(before));
      expect(
        result.missingChildren.map(b.runner.codec.encode),
        b.s.store.rows.skip(1).map((r) => b.runner.codec.encode(r.item)),
      );
      expect(result.missingChildren.map((i) => i.sections['Desk']), [
        'North',
        'North',
      ]);
    },
  );
}
