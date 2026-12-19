import 'code_review.dart';

Future<void> reject(Scene c, int count) async {
  for (var i = 1; i <= count; i++) {
    await c.submit();
    final packet = await c.packet();
    expect(packet['round'], i);
    expect(await c.packet(), packet);
    await c.verdict(
      request: true,
      findings: i == 1 ? [issue()] : [],
      decisions: i == 1 ? [] : [decision('1.correctness.1', 'open')],
    );
  }
}
