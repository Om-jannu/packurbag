import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

final legacyImport = RegExp(r"^\s*(import|export)\s+'package:flutter/material\.dart'", multiLine: true);

void main() {
  // Flutter's migration guide: mixing package:flutter/material.dart with
  // package:material_ui in one app can lose the theme or MaterialLocalizations
  // for the widgets of the other package, so the app uses material_ui only.
  test('no file in lib or test imports package:flutter/material.dart', () {
    final offenders = <String>[];
    for (final dir in ['lib', 'test']) {
      for (final file in Directory(dir).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart') || file.path.endsWith('no_legacy_material_import_test.dart')) continue;
        if (legacyImport.hasMatch(file.readAsStringSync())) offenders.add(file.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
