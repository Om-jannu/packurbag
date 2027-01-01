import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/services/upi_pay_service.dart';

void main() {
  const link = 'upi://pay?pa=asha@okbank&pn=Asha&am=40.00&cu=INR&tn=Goa%20trip';

  test('a launched link reports opened (which never means paid)', () async {
    Uri? seen;
    final service = UpiPayService(launcher: (uri) async {
      seen = uri;
      return true;
    });
    expect(await service.launch(link), UpiLaunch.opened);
    expect(seen.toString(), link);
  });

  test('no app to open the link reports noApp', () async {
    final service = UpiPayService(launcher: (_) async => false);
    expect(await service.launch(link), UpiLaunch.noApp);
  });

  test('an exception reports failed', () async {
    final service = UpiPayService(launcher: (_) async => throw Exception('no activity'));
    expect(await service.launch(link), UpiLaunch.failed);
  });

  test('only upi links are opened', () async {
    var calls = 0;
    final service = UpiPayService(launcher: (_) async {
      calls++;
      return true;
    });
    expect(await service.launch('https://example.com'), UpiLaunch.failed);
    expect(calls, 0);
  });
}
