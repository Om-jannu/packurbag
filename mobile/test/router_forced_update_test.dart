import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/router.dart';

void main() {
  test('nothing is redirected when not blocked', () {
    for (final path in ['/home', '/trips/detail', '/login', '/sos', '/update-required']) {
      expect(forcedUpdateRedirect(blocked: false, location: path), isNull, reason: path);
    }
  });

  test('the blocking screen, splash and safety tools stay reachable', () {
    for (final path in [
      '/update-required',
      '/splash',
      '/sos',
      '/safety/emergency-card',
      '/safety/emergency-numbers',
      '/safety/lost-phone',
    ]) {
      expect(forcedUpdateRedirect(blocked: true, location: path), isNull, reason: path);
    }
  });

  test('every other screen goes to /update-required', () {
    for (final path in [
      '/home',
      '/trips',
      '/trips/detail',
      '/login',
      '/register',
      '/safety/check-in',
      '/profile',
      '/translate',
      '/expenses/from-screenshot',
      '/account/delete',
      '/split-requests',
    ]) {
      expect(forcedUpdateRedirect(blocked: true, location: path), '/update-required', reason: path);
    }
  });
}
