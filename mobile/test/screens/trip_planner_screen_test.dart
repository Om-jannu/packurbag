import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/screens/trip_planner_screen.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

class _FakeAuth extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

class _FakeTrips extends TripsNotifier {
  _FakeTrips(super.userId);
  static int refreshes = 0;
  @override
  Future<List<Trip>> build() async => [];
  @override
  Future<void> refresh({bool afterWrite = false}) async => refreshes++;
}

void main() {
  late FakeAdapter adapter;
  final trip = Trip(
    id: 't1',
    title: 'Goa trip',
    destination: 'Goa',
    startDate: DateTime.utc(2026, 3, 10),
    endDate: DateTime.utc(2026, 3, 11),
    budgetAmount: 500,
    budgetCurrency: 'USD',
  );
  final plan = {
    'success': true,
    'data': {
      'days': [
        {
          'date': '2026-03-10',
          'items': [
            {'text': 'Beach morning', 'location': 'Baga', 'priority': 2},
            {'text': 'Spice market', 'location': '', 'priority': 0},
          ],
        },
        {
          'date': '2026-03-11',
          'items': [
            {'text': 'Fort visit', 'location': 'Aguada', 'priority': 1},
          ],
        },
      ],
    },
  };

  Future<void> open(WidgetTester tester, {Trip? withTrip}) async {
    setUpStorage(secure: storedTokens());
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    _FakeTrips.refreshes = 0;
    adapter = FakeAdapter((o) async {
      if (o.path == '/ai/plan-trip') return json(200, plan);
      return json(200, {'success': true});
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          tripsProvider('u1').overrideWith(() => _FakeTrips('u1')),
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TripPlannerScreen(trip: withTrip ?? trip)),
      ),
    );
    await tester.pump();
  }

  testWidgets('prefills from the trip and sends the inputs to the planner', (tester) async {
    await open(tester);
    await tester.tap(find.text('Food'));
    await tester.tap(find.text('Nature'));
    await tester.pump();
    await tester.tap(find.text('Draft my plan'));
    await tester.pumpAndSettle();
    final body = adapter.to('/ai/plan-trip').single.data as Map;
    expect(body['destination'], 'Goa');
    expect(body['startDate'], '2026-03-10');
    expect(body['endDate'], '2026-03-11');
    expect(body['budget'], 500);
    expect(body['budgetCurrency'], 'USD');
    expect((body['interests'] as List).toSet(), {'Food', 'Nature'});
    expect(find.text('Beach morning'), findsOneWidget);
    expect(find.text('Fort visit'), findsOneWidget);
  });

  testWidgets('a long trip is shortened to the planner limit', (tester) async {
    await open(
      tester,
      withTrip: trip.copyWith(endDate: DateTime.utc(2026, 4, 30)),
    );
    await tester.tap(find.text('Draft my plan'));
    await tester.pumpAndSettle();
    expect((adapter.to('/ai/plan-trip').single.data as Map)['endDate'], '2026-03-23');
  });

  testWidgets('does not call the server without a destination', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextFormField).first, '');
    await tester.tap(find.text('Draft my plan'));
    await tester.pump();
    expect(find.text('Enter a destination.'), findsOneWidget);
    expect(adapter.to('/ai/plan-trip'), isEmpty);
  });

  testWidgets('edit, untick and delete: only the selected, edited items are added', (tester) async {
    await open(tester);
    await tester.tap(find.text('Draft my plan'));
    await tester.pumpAndSettle();
    // Nothing is saved yet.
    expect(adapter.to('/trips/t1/itinerary'), isEmpty);

    await tester.enterText(find.widgetWithText(TextField, 'Beach morning'), 'Sunrise at the beach');
    await tester.tap(find.byType(Checkbox).at(1)); // Spice market
    await tester.pump();
    await tester.tap(find.byTooltip('Remove').at(2)); // Fort visit
    await tester.pump();
    expect(find.text('Add selected (1) to Goa trip'), findsOneWidget);

    await tester.tap(find.text('Add selected (1) to Goa trip'));
    await tester.pumpAndSettle();
    final posted = adapter.to('/trips/t1/itinerary').single.data as List;
    expect(posted, hasLength(1));
    expect((posted.single as Map)['text'], 'Sunrise at the beach');
    expect((posted.single as Map)['location'], 'Baga');
    expect((posted.single as Map)['priority'], 2);
    expect((posted.single as Map)['date'], startsWith('2026-03-10'));
    expect(_FakeTrips.refreshes, 1);
  });

  testWidgets('shows the server message when the AI is not set up', (tester) async {
    await open(tester);
    adapter.handler = (o) async => json(503, {'success': false, 'message': 'AI is not configured on this server'});
    await tester.tap(find.text('Draft my plan'));
    await tester.pumpAndSettle();
    expect(find.text('AI is not configured on this server'), findsOneWidget);
  });

  testWidgets('a failed add keeps the drafts and shows the error', (tester) async {
    await open(tester);
    await tester.tap(find.text('Draft my plan'));
    await tester.pumpAndSettle();
    adapter.handler = (o) async => json(400, {'success': false, 'message': 'Too many itinerary items'});
    await tester.tap(find.textContaining('Add selected'));
    await tester.pumpAndSettle();
    expect(find.text('Too many itinerary items'), findsOneWidget);
    expect(find.text('Beach morning'), findsOneWidget);
  });
}
