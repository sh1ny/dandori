@Timeout(Duration(minutes: 5))
library;

import 'support/prime_host.dart';
import 'support/triage.dart';

class Counted extends Memory {
  Counted(super.initial);
  int snapshots = 0;
  @override
  Future<T> locked<T>(Future<T> Function(Snapshot) use) {
    snapshots++;
    return super.locked(use);
  }
}

Fields row(Fields brief, String group, String id) =>
    (brief[group] as List).cast<Fields>().singleWhere((r) => r['id'] == id);
Fields step(Fields brief, String group, String id) =>
    row(brief, group, id)['next'] as Fields;

void main() {
  test(
    'one snapshot routes review, owner decisions, breakdown and blocked tasks',
    () async {
      final root = await sandbox();
      final empty = 'p-${'b' * 32}';
      final passed = 'p-${'c' * 32}';
      final memory = Counted([
        reviewPlan(),
        plan(id: otherPlan),
        plan(id: empty),
        plan(id: passed, status: 'passed'),
        work(first, parent: otherPlan),
        work(second, parent: otherPlan, depends: [first]),
        work(third, parent: otherPlan, status: 'done'),
      ]);
      final info = data(
        await host(root, [
          'prime',
          '--root',
          root.path,
          '--person',
          owner,
        ], store: memory),
      );
      expect(memory.snapshots, 1);
      expect(memory.writes, 0);
      final ids = [
        for (final group in ['agent', 'personOnly', 'waiting'])
          for (final item in info[group] as List) item['id'],
      ];
      expect(
        ids,
        unorderedEquals([planId, otherPlan, empty, passed, first, second]),
      );
      final review = step(info, 'agent', planId);
      expect(review['command'], 'review');
      expect(review['argv'], containsAll([planId, '--json']));
      expect(
        (row(info, 'agent', planId)['skill'] as Fields)['id'],
        'dandori-plan-review',
      );
      final decision = step(info, 'personOnly', passed);
      expect(decision['command'], 'accept');
      expect(decision['terminal'], isTrue);
      expect(
        decision['argv'],
        containsAllInOrder([
          passed,
          '--person',
          owner,
          '--revision',
          memory.get(passed)!.revision,
        ]),
      );
      expect(decision['argv'], isNot(contains('--agent')));
      expect(row(info, 'personOnly', passed)['skill'], isNull);
      expect(step(info, 'agent', empty)['command'], 'create');
      expect(step(info, 'agent', first)['command'], 'start');
      expect(
        step(info, 'agent', first)['argv'],
        containsAll(['--person', owner, '--agent']),
      );
      expect(step(info, 'waiting', second)['command'], isNot('start'));
      expect(step(info, 'waiting', otherPlan)['command'], isNot('finish'));
      expect(
        row(info, 'agent', first)['revision'],
        memory.get(first)!.revision,
      );
      final picked = data(
        await host(root, ['next', '--root', root.path], store: memory),
      );
      expect(picked['id'], first);
    },
  );

  test(
    'renamed actions and exact creator pairs are not guessed from owner names',
    () async {
      final root = await sandbox();
      final config = at(root, '.dandori/workflow.yaml');
      await config.parent.create();
      final renamed = chapter.replaceFirst(
        'command: submit',
        'command: deliver',
      );
      final b = Book(await compileBook(yaml: renamed));
      await b.run(createChapter());
      Future<Fields> project(String yaml) async {
        await config.writeAsString(yaml);
        return data(
          await host(root, ['prime', '--person', 'sam'], store: b.s.store),
        );
      }

      final free = await project(renamed);
      expect(step(free, 'agent', b.id)['command'], 'deliver');
      expect(row(free, 'agent', b.id)['skill'], isNull);
      final fixed = await project(
        renamed.replaceFirst('actor: author', 'actor: creator'),
      );
      expect(step(fixed, 'waiting', b.id)['command'], isNot('deliver'));
      final direct = await project(
        renamed.replaceFirst('actor: author', 'actor: directPerson'),
      );
      expect(step(direct, 'personOnly', b.id)['command'], 'deliver');
      expect(b.s.store.writes, 1);
    },
  );
}
