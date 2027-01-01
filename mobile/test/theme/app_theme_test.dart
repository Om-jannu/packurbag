import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<TextStyle?> allStyles(TextTheme t) => [
        t.displayLarge, t.displayMedium, t.displaySmall,
        t.headlineLarge, t.headlineMedium, t.headlineSmall,
        t.titleLarge, t.titleMedium, t.titleSmall,
        t.bodyLarge, t.bodyMedium, t.bodySmall,
        t.labelLarge, t.labelMedium, t.labelSmall,
      ];

  test('every theme text style uses the bundled font', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final styles = allStyles(theme.textTheme);
      expect(styles, hasLength(15));
      for (final style in styles) {
        expect(style?.fontFamily, AppTheme.fontFamily);
      }
    }
  });

  test('every AppTextStyles style uses the bundled font', () {
    final styles = [
      AppTextStyles.display(),
      AppTextStyles.appBarTitle(),
      AppTextStyles.sectionTitle(),
      AppTextStyles.body(),
      AppTextStyles.bodyBold(),
      AppTextStyles.label(),
      AppTextStyles.caption(),
      AppTextStyles.tag(),
      AppTextStyles.micro(),
    ];
    for (final style in styles) {
      expect(style.fontFamily, AppTheme.fontFamily);
    }
  });

  test('the font files are bundled, including the italics', () async {
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    final family = manifest.cast<Map<String, dynamic>>().singleWhere(
          (f) => f['family'] == AppTheme.fontFamily,
        );
    final fonts = (family['fonts'] as List).cast<Map<String, dynamic>>();
    expect(fonts, hasLength(7));
    expect(fonts.where((f) => f['style'] == 'italic'), hasLength(2));
    expect(
      fonts.where((f) => f['weight'] == 500 && f['style'] == 'italic'),
      hasLength(1),
    );
    for (final font in fonts) {
      final data = await rootBundle.load(font['asset'] as String);
      expect(data.lengthInBytes, greaterThan(0));
    }
  });

  test('the font license is bundled', () async {
    expect(
      await rootBundle.loadString('assets/fonts/OFL.txt'),
      contains('SIL Open Font License'),
    );
  });

  // google_fonts downloads fonts from Google's servers at runtime. The app
  // bundles its font instead, so that package must not come back.
  test('no package that fetches fonts at runtime is a dependency', () {
    expect(File('pubspec.lock').readAsStringSync(), isNot(contains('\n  google_fonts:')));
  });
}
