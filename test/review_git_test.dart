@Timeout(Duration(minutes: 5))
@Tags(['pending'])
library;

import 'support/git_checkout.dart';

import 'package:test/test.dart';

void main() {
  test(
    'local Git reads committed objects, both merge parents and raw bytes outside the work tree',
    () => withCheckout(),
  );
}
