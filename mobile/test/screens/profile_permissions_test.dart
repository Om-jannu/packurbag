import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/screens/profile_page.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  test('Profile lists the phone permission SOS uses, and not photos', () {
    expect(profilePermissions, contains(Permission.phone));
    expect(profilePermissions, isNot(contains(Permission.photos)));
  });
}
