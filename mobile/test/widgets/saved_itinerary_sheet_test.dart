import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/shared_itinerary.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/saved_itinerary_sheet.dart';

import '../helpers/fake_api.dart';

final _shared = SharedItinerary.tryParse({
  'v': 1,
  'title': 'Goa Escape',
  'destination': 'Goa',
  'startDate': '2026-12-01',
  'endDate': '2026-12-05',
  'items': [
    {'text': 'Beach', 'date': '2026-12-02', 'location': 'Baga', 'priority': 2},
    {'text': 'Fort', 'date': '2026-12-04'},
  ],
})!;

void main() {
  late FakeAdapter adapter;

  Future<void> pump(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> open(
    WidgetTester tester,
    Future<ResponseBodyLike> Function(String path, String method) handle,
  ) async {
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
      },
    );
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    adapter = FakeAdapter((o) async {
      final r = await handle(o.path, o.method);
      return json(r.status, r.body);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter))],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showSharedItinerarySheet(context, _shared),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    // The signed-in user loads from storage.
    await pump(tester);
  }

  testWidgets('shows the activities by day', (tester) async {
    await open(tester, (p, m) async => (status: 200, body: {'success': true}));
    expect(find.text('Goa Escape'), findsOneWidget);
    expect(find.text('Wednesday, 2 December'), findsOneWidget);
    expect(find.text('Friday, 4 December'), findsOneWidget);
    expect(find.text('Baga'), findsOneWidget);
  });

  testWidgets('saves a trip and its activities, with no budget', (tester) async {
    await open(tester, (path, method) async {
      if (path == '/trips' && method == 'POST') {
        return (status: 201, body: {'success': true, 'data': {'_id': 't9'}});
      }
      if (path == '/trips') return (status: 200, body: {'success': true, 'data': []});
      return (status: 201, body: {'success': true});
    });
    await tester.tap(find.text('Save as my trip'));
    await pump(tester);

    final created = adapter.to('/trips').firstWhere((r) => r.method == 'POST').data as Map;
    expect(created['title'], 'Goa Escape');
    expect(created['destination'], 'Goa');
    expect(created['startDate'], '2026-12-01T00:00:00.000Z');
    expect(created['endDate'], '2026-12-05T00:00:00.000Z');
    expect(created['budgetAmount'], isNull);

    final items = adapter.to('/trips/t9/itinerary').single.data as List;
    expect(items, hasLength(2));
    expect((items.first as Map)['text'], 'Beach');
    expect((items.first as Map)['date'], '2026-12-02T00:00:00.000Z');
    expect((items.first as Map)['location'], 'Baga');
    expect((items.first as Map)['priority'], 2);
    await tester.pumpAndSettle();
    expect(find.text('Save as my trip'), findsNothing);
    expect(find.text('Saved to your trips'), findsOneWidget);
  });

  testWidgets("won't guess when the server returns no trip id", (tester) async {
    await open(tester, (path, method) async => (status: 201, body: {'success': true}));
    await tester.tap(find.text('Save as my trip'));
    await pump(tester);

    expect(adapter.requests.where((r) => r.path.endsWith('/itinerary')), isEmpty);
    expect(find.text("Couldn't save the trip. Please try again."), findsOneWidget);
    expect(find.text('Save as my trip'), findsOneWidget);
  });

  testWidgets('tells the user when the trip exists but its activities failed', (tester) async {
    await open(tester, (path, method) async {
      if (path == '/trips' && method == 'POST') {
        return (status: 201, body: {'success': true, 'data': {'_id': 't9'}});
      }
      if (path == '/trips/t9/itinerary') {
        return (status: 400, body: {'success': false, 'message': 'A trip can have up to 200 activities'});
      }
      return (status: 200, body: {'success': true, 'data': []});
    });
    await tester.tap(find.text('Save as my trip'));
    await pump(tester);

    expect(adapter.to('/trips').where((r) => r.method == 'POST'), hasLength(1));
    expect(find.textContaining('The trip was saved, but its activities could not be added'), findsOneWidget);
  });
}

typedef ResponseBodyLike = ({int status, Object body});
