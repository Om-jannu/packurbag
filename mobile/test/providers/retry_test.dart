import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/providers/retry.dart';

void main() {
  test('a failing provider is called exactly once, with no automatic retry', () async {
    var calls = 0;
    final failing = FutureProvider<int>((ref) async {
      calls++;
      throw Exception('boom');
    });
    final container = ProviderContainer(retry: appRetry);
    addTearDown(container.dispose);
    final sub = container.listen(failing, (_, _) {});
    addTearDown(sub.close);

    // The default retry starts at 200 ms and doubles, so 10 s covers several.
    await Future<void>.delayed(const Duration(seconds: 10));
    expect(container.read(failing).hasError, isTrue);
    expect(calls, 1);
  });
}
