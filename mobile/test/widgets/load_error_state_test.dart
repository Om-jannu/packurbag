import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/load_error_state.dart';

void main() {
  testWidgets('shows the error and retries when "Try again" is tapped', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LoadErrorState(
            error: const AppException('Server unreachable'),
            onRetry: () => retries++,
          ),
        ),
      ),
    );

    expect(find.text("Couldn't load your trips"), findsOneWidget);
    expect(find.text('Server unreachable'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retries, 1);
  });
}
