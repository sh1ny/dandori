import 'package:dandori/src/codec.dart' show CoreMarkdownCodec;

import 'seam_release_press.dart';

// A real codec fault at a chosen encode, not a diagnostic returned by a fixture.
class FaultCodec extends CoreMarkdownCodec {
  FaultCodec(ConfiguredWorkflowRunner runner, this.fault)
    : super(
        workflow: runner.codec.workflow,
        boundRegistry: runner.registry,
        sectionValidators: runner.registry.sectionValidators,
      );
  final String Function(Item, int, String) fault;
  final calls = <String, int>{};
  @override
  String encode(Item item) {
    final text = super.encode(item);
    return fault(
      item,
      calls.update(idOf(item), (n) => n + 1, ifAbsent: () => 1),
      text,
    );
  }
}

ConfiguredWorkflow faulty(
  ConfiguredWorkflow runner,
  String Function(Item, int, String) fault,
) {
  final r = runner as ConfiguredWorkflowRunner;
  return ConfiguredWorkflowRunner(
    codec: FaultCodec(r, fault),
    registry: r.registry,
    comparison: r.comparison,
  );
}

Fields located(Result result, String id, String rule, String? field) {
  expect(result.code, 1, reason: result.out);
  final error = rows(jsonDecode(result.out) as Fields, 'errors').first;
  expect(error['rule'], rule, reason: result.out);
  expect(error['location'], id);
  expect(error['field'], field);
  return error;
}
