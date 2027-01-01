import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/screens/booking_import_screen.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

class _FakeAuth extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

class _FakeTrips extends TripsNotifier {
  _FakeTrips(super.userId);
  @override
  Future<List<Trip>> build() async => [];
  @override
  Future<void> refresh({bool afterWrite = false}) async {}
}

void main() {
  late FakeAdapter adapter;
  final trip = Trip(
    id: 't1',
    title: 'Goa trip',
    destination: 'Goa',
    startDate: DateTime.utc(2026, 3, 10),
    endDate: DateTime.utc(2026, 3, 12),
  );
  const drafts = {
    'success': true,
    'data': {
      'items': [
        {'kind': 'flight', 'text': '14:30 Flight AI 101 DEL to GOI', 'date': '2026-03-10', 'location': 'DEL'},
        {'kind': 'hotel', 'text': 'Check in Sea View Resort', 'date': '2026-03-10', 'location': 'Baga'},
        {'kind': 'cab', 'text': 'Airport cab', 'date': '2026-03-20', 'location': ''},
      ],
    },
  };

  /// Pushes the screen from a home page, so leaving it can be seen.
  Future<void> open(WidgetTester tester, {bool accepted = false}) async {
    setUpStorage(
      secure: storedTokens(),
      prefs: accepted ? {bookingImportNoticeKey: true} : const {},
    );
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    adapter = FakeAdapter((o) async {
      if (o.path == '/ai/parse-booking') return json(200, drafts);
      return json(200, {'success': true});
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          tripsProvider('u1').overrideWith(() => _FakeTrips('u1')),
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => BookingImportScreen(trip: trip)),
                  ),
                  child: const Text('home'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  testWidgets('the first use shows the notice; accepting it is remembered', (tester) async {
    await open(tester);
    expect(find.textContaining('sent to Packurbag'), findsOneWidget);
    expect(find.textContaining('(Groq)'), findsOneWidget);
    await tester.tap(find.text('I understand'));
    await tester.pumpAndSettle();
    expect(find.text('Extract'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool(bookingImportNoticeKey), isTrue);
  });

  testWidgets('declining the notice leaves the screen and sends nothing', (tester) async {
    await open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(find.text('Extract'), findsNothing);
    expect(adapter.requests, isEmpty);
    expect((await SharedPreferences.getInstance()).getBool(bookingImportNoticeKey), isNull);
  });

  testWidgets('once accepted the notice is not shown again', (tester) async {
    await open(tester, accepted: true);
    expect(find.textContaining('sent to Packurbag'), findsNothing);
    expect(find.text('Extract'), findsOneWidget);
  });

  testWidgets('extract shows drafts, flags dates outside the trip, and adds only the selected', (tester) async {
    await open(tester, accepted: true);
    await tester.enterText(find.byType(TextFormField), 'Your booking confirmation');
    await tester.tap(find.text('Extract'));
    await tester.pumpAndSettle();
    expect(adapter.to('/ai/parse-booking').single.data, {'text': 'Your booking confirmation'});
    expect(find.text('14:30 Flight AI 101 DEL to GOI'), findsOneWidget);
    expect(find.textContaining('outside the trip dates'), findsOneWidget);
    // Nothing is added until the traveler confirms.
    expect(adapter.to('/trips/t1/itinerary'), isEmpty);

    await tester.tap(find.byType(Checkbox).at(2)); // the cab
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Check in Sea View Resort'), 'Check in Sea View');
    await tester.tap(find.text('Add selected (2)'));
    await tester.pumpAndSettle();
    final posted = adapter.to('/trips/t1/itinerary').single.data as List;
    expect(posted.map((e) => (e as Map)['text']), ['14:30 Flight AI 101 DEL to GOI', 'Check in Sea View']);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('empty text is not sent, and a found-nothing answer is explained', (tester) async {
    await open(tester, accepted: true);
    await tester.tap(find.text('Extract'));
    await tester.pump();
    expect(find.text('Paste a booking email or message first.'), findsOneWidget);
    expect(adapter.requests, isEmpty);

    adapter.handler = (o) async => json(200, {'success': true, 'data': {'items': []}});
    await tester.enterText(find.byType(TextFormField), 'hello');
    await tester.tap(find.text('Extract'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't find a booking in that text."), findsOneWidget);
  });

  testWidgets('the pasted text is limited to 6000 characters and cleared on leaving', (tester) async {
    await open(tester, accepted: true);
    final field = tester.widget<TextFormField>(find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), 'x' * 7000);
    expect(field.controller!.text.length, maxBookingTextLength);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('shows the server message when the AI is not set up', (tester) async {
    await open(tester, accepted: true);
    adapter.handler = (o) async => json(503, {'success': false, 'message': 'AI is not configured on this server'});
    await tester.enterText(find.byType(TextFormField), 'hello');
    await tester.tap(find.text('Extract'));
    await tester.pumpAndSettle();
    expect(find.text('AI is not configured on this server'), findsOneWidget);
  });
}
