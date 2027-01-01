import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/repositories/trip_repository.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/trip_form_sheet.dart';

import '../helpers/fake_api.dart';

void main() {
  testWidgets('saving an edited trip keeps its budget decimals and its dates', (tester) async {
    setUpStorage(secure: storedTokens());
    final adapter = FakeAdapter((o) async => json(200, {'success': true}));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tripRepositoryProvider.overrideWithValue(
            TripRepository(ApiClient.forTesting(adapter: adapter)),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showTripFormSheet(
                  context,
                  userId: 'u1',
                  tripToEdit: Trip(
                    id: 't1',
                    title: 'Goa',
                    destination: 'Goa, India',
                    startDate: DateTime.utc(2026, 12),
                    endDate: DateTime.utc(2026, 12, 5),
                    budgetAmount: 1234.56,
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, '1234.56'), findsOneWidget);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final puts = adapter.to('/trips/t1');
    expect(puts, hasLength(1));
    expect(puts.single.method, 'PUT');
    final body = puts.single.data as Map;
    expect(body['budgetAmount'], 1234.56);
    expect(body['startDate'], '2026-12-01T00:00:00.000Z');
    expect(body['endDate'], '2026-12-05T00:00:00.000Z');
  });
}
