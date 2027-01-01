import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/packing_item.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/packing_suggestions_card.dart';

import '../helpers/fake_api.dart';

final today = DateTime(2026, 6);

Trip trip({int start = 2, int end = 3, List<PackingItem> items = const []}) => Trip(
      id: 't1',
      title: 'Goa',
      destination: 'Goa',
      startDate: DateTime.utc(2026, 6, start),
      endDate: DateTime.utc(2026, 6, end),
      packingItems: items,
    );

Map<String, dynamic> forecast(List<Map<String, dynamic>> days) =>
    {'success': true, 'data': {'cityName': 'Goa', 'days': days}};

final rainy = forecast([
  {'date': '2026-06-02', 'minC': 24, 'maxC': 31, 'rainChance': 0.8, 'rainMm': 4, 'condition': 'Rain'},
  {'date': '2026-06-03', 'minC': 24, 'maxC': 29, 'rainChance': 0.2, 'rainMm': 0, 'condition': 'Clouds'},
]);

final currentRain = {
  'success': true,
  'data': {'tempCelsius': 8, 'feelsLikeCelsius': 6, 'condition': 'Rain', 'cityName': 'Goa'},
};

void main() {
  late FakeAdapter adapter;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> pump(
    WidgetTester tester,
    Trip t, {
    Object? forecastBody,
    Object? currentBody,
    int forecastStatus = 200,
    int currentStatus = 200,
  }) async {
    setUpStorage(secure: storedTokens());
    adapter = FakeAdapter((o) async {
      if (o.path == '/weather/forecast') return json(forecastStatus, forecastBody ?? rainy);
      if (o.path == '/weather') return json(currentStatus, currentBody ?? currentRain);
      return json(201, {'success': true});
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter))],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: PackingSuggestionsCard(userId: 'u1', trip: t, today: today)),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('shows forecast suggestions collapsed, and adds one with a tap', (tester) async {
    await pump(tester, trip());
    expect(find.text('Suggestions for your trip (5)'), findsOneWidget);
    expect(find.text('Based on the forecast for Goa'), findsOneWidget);
    expect(find.text('Umbrella'), findsNothing);
    // Nothing is added without a tap.
    expect(adapter.to('/trips/t1/packing'), isEmpty);
    await tester.tap(find.text('Suggestions for your trip (5)'));
    await tester.pump();
    expect(find.text('Umbrella'), findsOneWidget);
    expect(find.text('Rain likely on 2 Jun'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('Add Umbrella'));
    await settle(tester);
    final posts = adapter.to('/trips/t1/packing');
    expect(posts, hasLength(1));
    expect(posts.single.data, [
      {'text': 'Umbrella', 'category': 'Accessories'},
    ]);
  });

  testWidgets('Add all sends every suggestion in one request', (tester) async {
    await pump(tester, trip());
    await tester.tap(find.text('Suggestions for your trip (5)'));
    await tester.pump();
    await tester.tap(find.text('Add all 5'));
    await settle(tester);
    final data = adapter.to('/trips/t1/packing').single.data as List;
    expect(data.map((e) => (e as Map)['text']),
        ['Umbrella', 'Rain jacket', 'Sunscreen', 'Hat', 'Water bottle']);
  });

  testWidgets('leaves out what is already packed', (tester) async {
    await pump(tester, trip(items: const [PackingItem(id: 'p', text: 'umbrella'), PackingItem(id: 'q', text: 'Hat')]));
    expect(find.text('Suggestions for your trip (3)'), findsOneWidget);
  });

  testWidgets('a trip beyond the forecast says it is based on current weather', (tester) async {
    await pump(tester, trip(start: 20, end: 24));
    expect(find.text('Based on current weather in Goa'), findsOneWidget);
    await tester.tap(find.textContaining('Suggestions for your trip'));
    await tester.pump();
    expect(find.text('Warm jacket'), findsOneWidget);
    expect(find.text('Rain likely now'), findsWidgets);
  });

  testWidgets('weather errors hide the card without an error dialog', (tester) async {
    await pump(tester, trip(), forecastStatus: 503, currentStatus: 503,
        forecastBody: {'success': false, 'message': 'Weather is not configured'},
        currentBody: {'success': false, 'message': 'Weather is not configured'});
    expect(find.textContaining('Suggestions'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('nothing to suggest hides the card', (tester) async {
    await pump(tester, trip(), forecastBody: forecast([
      {'date': '2026-06-02', 'minC': 18, 'maxC': 24, 'rainChance': 0, 'condition': 'Clear'},
      {'date': '2026-06-03', 'minC': 18, 'maxC': 24, 'rainChance': 0, 'condition': 'Clear'},
    ]));
    expect(find.textContaining('Suggestions'), findsNothing);
  });
}
