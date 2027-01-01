import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/budget_alerts.dart';
import 'package:packurbag/data/leave_checklist.dart';
import 'package:packurbag/data/repositories/trips_cache_repository.dart';
import 'package:packurbag/data/split_repository.dart';
import 'package:packurbag/data/trip_zone.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/currency_providers.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/screens/trips_screen.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_path_provider.dart';

class _SignedIn extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

class _Trips extends TripsNotifier {
  _Trips(this.list) : super('u1');
  final List<Trip> list;
  @override
  Future<List<Trip>> build() async => list;
}

class _NoCache extends TripsCacheRepository {
  @override
  Future<void> write(String userId, List<Trip> trips, {DateTime? now}) async {}
}
void main() {
  testWidgets("deleting a trip removes its split, budget alert, checklist and time zone state, not other trips'", (tester) async {
    final paths = installFakePathProvider();
    addTearDown(paths.dispose);
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        tripSplitKey('u1', 't1'): '{"people":[{"id":"a","name":"Ravi"}],"splits":{}}',
        tripSplitKey('u1', 't2'): '{"people":[{"id":"a","name":"Mina"}],"splits":{}}',
        budgetAlertsKey('u1', 't1'): '{}',
        budgetAlertsKey('u1', 't2'): '{}',
        leaveChecklistKey('u1', 't1'): '{"template":"general","entries":[]}',
        leaveChecklistKey('u1', 't2'): '{"template":"general","entries":[]}',
        tripZoneKey('u1', 't1'): 'Asia/Tokyo',
        tripZoneKey('u1', 't2'): 'Asia/Tokyo',
      },
    );
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final trip = Trip(
      id: 't1',
      title: 'Goa',
      destination: 'Goa',
      startDate: DateTime.utc(2030),
      endDate: DateTime.utc(2030, 1, 5),
    );
    final adapter = FakeAdapter((o) async => json(200, {'success': true}));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_SignedIn.new),
          tripsProvider('u1').overrideWith(() => _Trips([trip])),
          tripsCacheRepositoryProvider.overrideWithValue(_NoCache()),
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
          usdRatesProvider.overrideWith((ref) async => const {'INR': 1}),
          notificationServiceProvider.overrideWithValue(NotificationService(supported: false)),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const Scaffold(body: TripsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Goa').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    // The cleanup reads and writes real files and preferences.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(adapter.requests.any((r) => r.method == 'DELETE'), isTrue);
    expect(prefs.containsKey(tripSplitKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(budgetAlertsKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(tripSplitKey('u1', 't2')), isTrue);
    expect(prefs.containsKey(budgetAlertsKey('u1', 't2')), isTrue);
    expect(prefs.containsKey(leaveChecklistKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(tripZoneKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(leaveChecklistKey('u1', 't2')), isTrue);
    expect(prefs.containsKey(tripZoneKey('u1', 't2')), isTrue);
  });

  group('tripCardBudgetLine', () {
    test('shows spent and budget in one currency', () {
      expect(
        tripCardBudgetLine(spent: 1200, budget: 5000, currency: 'INR', unconverted: {}, ratesLoading: false),
        '1200 / 5000 INR spent',
      );
      expect(
        tripCardBudgetLine(spent: 6000, budget: 5000, currency: 'INR', unconverted: {}, ratesLoading: false),
        '6000 / 5000 INR · over budget',
      );
    });
    test('names the currencies left out instead of mixing them in', () {
      expect(
        tripCardBudgetLine(
          spent: 100,
          budget: 5000,
          currency: 'INR',
          unconverted: {'XYZ', 'USD'},
          ratesLoading: false,
        ),
        '100 / 5000 INR spent · excludes USD, XYZ',
      );
      expect(
        tripCardBudgetLine(spent: 100, budget: 5000, currency: 'INR', unconverted: {'USD'}, ratesLoading: true),
        '100 / 5000 INR spent · converting USD…',
      );
    });
  });
}
