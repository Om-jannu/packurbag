import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/pages/login_page.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

void main() {
  testWidgets('login page renders and blocks an empty submit', (tester) async {
    setUpStorage();
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: AppTheme.light(), home: const LoginPage()),
      ),
    );

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.byType(TextFormField), findsAtLeastNWidgets(2));

    await tester.tap(find.text('Sign In'));
    await tester.pump();
    // Validation failed, so the form is still on screen.
    expect(find.text('Welcome back'), findsOneWidget);
  });
}
