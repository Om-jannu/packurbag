import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/repositories/currency_repository.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/itinerary_item.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/screens/trip_recap_screen.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/utils/share_service.dart';
import '../helpers/fake_api.dart';

class _FakeShare extends ShareService {
  final texts = <String>[];

  @override
  Future<void> shareText(String text, {String? subject}) async => texts.add(text);
}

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
  final start = DateTime.utc(2026, 3, 1);
  final trip = Trip(
    id: 't1',
    title: 'Goa trip',
    destination: 'Goa',
    startDate: start,
    endDate: DateTime.utc(2026, 3, 3),
    budgetAmount: 5000,
    budgetCurrency: 'INR',
    itinerary: [ItineraryItem(id: 'i1', text: 'Beach', date: start, completed: true)],
    expenses: [
      Expense(id: 'e1', title: 'Lunch', amount: 400, currency: 'INR', category: 'Food', date: start),
      Expense(id: 'e2', title: 'Taxi', amount: 5, currency: 'EUR', category: 'Transport', date: start),
    ],
  );

  testWidgets('renders the recap offline with the destination and spending', (tester) async {
    setUpStorage(secure: storedTokens());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          tripsProvider('u1').overrideWith(() => _FakeTrips('u1')),
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: FakeAdapter(unreachable))),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TripRecapScreen(trip: trip)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Goa'), findsWidgets);
    expect(find.text('3'), findsOneWidget); // days
    expect(find.text('Spent 400 INR of 5,000 INR'), findsOneWidget);
    expect(find.textContaining('Rates unavailable'), findsOneWidget);
    expect(find.textContaining('5 EUR (not converted, no saved rate)'), findsOneWidget);
    expect(find.text('No rate'), findsOneWidget);
    expect(find.textContaining('EUR'), findsWidgets);
    expect(find.text('1 of 3 days have something planned.'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Transport'), findsOneWidget);
  });

  testWidgets('a trip with no expenses says so', (tester) async {
    setUpStorage(secure: storedTokens());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          tripsProvider('u1').overrideWith(() => _FakeTrips('u1')),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: TripRecapScreen(trip: trip.copyWith(expenses: [], itinerary: [])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recapNoExpenses')), findsOneWidget);
    expect(find.text('Nothing planned in the itinerary.'), findsOneWidget);
  });

  testWidgets('with saved rates every figure is in the budget currency', (tester) async {
    setUpStorage(secure: storedTokens(), prefs: {
      storedRatesKey: jsonEncode({
        'timestamp': DateTime(2026, 12, 12).millisecondsSinceEpoch,
        'rates': {'USD': 1.0, 'INR': 80.0},
      }),
    });
    final mixed = trip.copyWith(expenses: [
      Expense(id: 'e1', title: 'Hike', amount: 100, currency: 'INR', category: 'Activities', date: start),
      Expense(id: 'e2', title: 'Kayak', amount: 25, currency: 'USD', category: 'Activities', date: start),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          tripsProvider('u1').overrideWith(() => _FakeTrips('u1')),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TripRecapScreen(trip: mixed)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Spent 2,100 INR of 5,000 INR'), findsOneWidget);
    expect(find.text('2,100 INR'), findsOneWidget);
    expect(find.text('100 INR + 25 USD'), findsOneWidget);
    expect(find.textContaining('Rates unavailable'), findsNothing);
  });
  testWidgets('Share spending story shares the recap as text', (tester) async {
    setUpStorage(secure: storedTokens());
    final share = _FakeShare();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          tripsProvider('u1').overrideWith(() => _FakeTrips('u1')),
          shareServiceProvider.overrideWithValue(share),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TripRecapScreen(trip: trip)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('shareStory')));
    await tester.tap(find.byKey(const Key('shareStory')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('storyText')));
    await tester.pumpAndSettle();
    final text = share.texts.single;
    expect(text, contains('Goa trip · spending story'));
    expect(text, contains('Spent 400.00 INR over 3 days'));
    expect(text, contains('Biggest expense: Lunch'));
    expect(text, contains('Not included: expenses in EUR'));
  });

  testWidgets('no story button when there are no expenses', (tester) async {
    setUpStorage(secure: storedTokens());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          tripsProvider('u1').overrideWith(() => _FakeTrips('u1')),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TripRecapScreen(trip: trip.copyWith(expenses: []))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shareStory')), findsNothing);
  });
}
