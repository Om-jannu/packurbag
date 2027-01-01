import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/trip_zone.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/time_zone_providers.dart';
import 'package:packurbag/screens/time_zone_screen.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/utils/local_time_zone.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

class _FakeAuth extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

void main() {
  // 08:30 UTC on 1 March 2026: Kolkata 14:00, Tokyo 17:30.
  final fixedNow = DateTime.utc(2026, 3, 1, 8, 30);

  Trip trip(String destination) => Trip(
        id: 't1',
        title: 'Trip',
        destination: destination,
        startDate: DateTime.utc(2026, 3),
        endDate: DateTime.utc(2026, 3, 9),
      );

  Future<void> open(
    WidgetTester tester,
    Trip trip, {
    String? home = 'Asia/Kolkata',
    Map<String, Object> prefs = const {},
  }) async {
    setUpStorage(prefs: prefs);
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          clockProvider.overrideWithValue(() => fixedNow),
          localTimeZoneNameProvider.overrideWithValue(() async => home),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TimeZoneScreen(trip: trip)),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Removes the screen so its clock timer is cancelled before the test ends.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('shows both clocks, the difference and the jet-lag card for a known city', (tester) async {
    await open(tester, trip('Tokyo, Japan'));
    expect(tester.widget<Text>(find.byKey(const Key('homeClockTime'))).data, '14:00');
    expect(tester.widget<Text>(find.byKey(const Key('destinationClockTime'))).data, '17:30');
    expect(find.text('3 h 30 min ahead of home'), findsOneWidget);
    expect(find.byKey(const Key('jetLagCard')), findsOneWidget);
    expect(find.textContaining('not medical advice'), findsOneWidget);
    expect(find.byKey(const Key('zoneGuessed')), findsOneWidget);
    await close(tester);
  });

  testWidgets('an unknown destination asks the user to pick, and the pick is saved and shown', (tester) async {
    await open(tester, trip('Atlantis'));
    expect(find.byKey(const Key('pickZonePrompt')), findsOneWidget);
    expect(find.byKey(const Key('destinationClock')), findsNothing);

    await tester.tap(find.byKey(const Key('changeZone')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('zoneSearch')), 'tokyo');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('zone_Asia/Tokyo')));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(find.byKey(const Key('destinationClockTime'))).data, '17:30');
    expect(find.byKey(const Key('zoneGuessed')), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(tripZoneKey('u1', 't1')), 'Asia/Tokyo');
    await close(tester);
  });

  testWidgets('a saved choice beats the built-in guess', (tester) async {
    await open(tester, trip('Tokyo'), prefs: {tripZoneKey('u1', 't1'): 'Europe/London'});
    expect(tester.widget<Text>(find.byKey(const Key('destinationClockTime'))).data, '08:30');
    expect(find.byKey(const Key('zoneGuessed')), findsNothing);
    await close(tester);
  });

  testWidgets('the picker finds a place that has no zone name of its own, such as Amsterdam', (tester) async {
    await open(tester, trip('Atlantis'));
    await tester.tap(find.byKey(const Key('changeZone')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('zoneSearch')), 'amsterdam');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('place_amsterdam')));
    await tester.pumpAndSettle();
    // 08:30 UTC in March 2026 is CET (UTC+1) in Europe.
    expect(tester.widget<Text>(find.byKey(const Key('destinationClockTime'))).data, '09:30');
    await close(tester);
  });

  testWidgets('the old name Asia/Calcutta shows Asia/Kolkata as home with no warning', (tester) async {
    await open(tester, trip('Tokyo'), home: 'Asia/Calcutta');
    expect(find.byKey(const Key('homeFallback')), findsNothing);
    expect(find.byKey(const Key('homeGuessed')), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('homeClockTime'))).data, '14:00');
    expect(find.text('Asia/Kolkata'), findsOneWidget);
    await close(tester);
  });

  testWidgets('when only the offset is known, the zone is guessed and the note says so', (tester) async {
    setUpStorage();
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          clockProvider.overrideWithValue(() => fixedNow),
          localTimeZoneProvider.overrideWithValue(
            () async => const LocalTimeZone('Asia/Kolkata', LocalTimeZoneSource.offsetGuess),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TimeZoneScreen(trip: trip('Tokyo'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('homeGuessed')), findsOneWidget);
    expect(find.textContaining('Asia/Kolkata was picked'), findsOneWidget);
    expect(find.byKey(const Key('homeFallback')), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('homeClockTime'))).data, '14:00');
    await close(tester);
  });

  testWidgets('when the phone zone cannot be read, UTC is used with a note', (tester) async {
    await open(tester, trip('Tokyo'), home: null);
    expect(find.byKey(const Key('homeFallback')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('homeClockTime'))).data, '08:30');
    await close(tester);
  });
}
