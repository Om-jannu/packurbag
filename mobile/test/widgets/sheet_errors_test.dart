import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/data/repositories/trip_repository.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/trip_form_sheet.dart';

import '../helpers/fake_api.dart';

class _OfflineTripRepository extends TripRepository {
  _OfflineTripRepository() : super(ApiClient.forTesting(adapter: FakeAdapter((o) async => json(200, {}))));
  var calls = 0;
  @override
  Future<String?> addTrip({
    required String userId,
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    String? coverColor,
    double? budgetAmount,
    String? budgetCurrency,
  }) async {
    calls++;
    throw const AppException('offline', kind: AppErrorKind.offline);
  }
}

void main() {
  testWidgets('a failed save shows its message while the sheet is still open', (tester) async {
    setUpStorage(secure: storedTokens());
    final repo = _OfflineTripRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tripRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showTripFormSheet(context, userId: 'u1'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Trip name'), 'Goa');
    await tester.enterText(find.widgetWithText(TextFormField, 'Destination'), 'Goa');
    await tester.tap(find.text('Create trip'));
    await tester.pumpAndSettle();

    expect(repo.calls, 1);
    expect(find.textContaining("You're offline, so this change wasn't saved"), findsOneWidget);
    // The sheet is still open, the typed text is kept and the button is back.
    expect(find.text('Create trip'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Goa'), findsNWidgets(2));
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.textContaining("You're offline"), findsNothing);
  });
}
