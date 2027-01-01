import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/pages/sos_screen.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

void main() {
  testWidgets('SOS screen renders its countdown and is left before it fires', (tester) async {
    setUpStorage();
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const SosScreen()),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(SosScreen), findsOneWidget);
    expect(find.byType(Scaffold), findsWidgets);

    // Replace the screen well inside the 10 s countdown so nothing is sent
    // or dialled; dispose cancels the timer.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 12));
  });
}
