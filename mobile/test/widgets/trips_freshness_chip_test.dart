import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/widgets/trips_freshness_chip.dart';

void main() {
  final now = DateTime(2026, 3, 20, 12);
  final threeHoursAgo = now.subtract(const Duration(hours: 3));

  group('tripsFreshnessLabel', () {
    test('nothing once the server has confirmed the list', () {
      expect(tripsFreshnessLabel(TripsFreshness(lastUpdated: threeHoursAgo), now), isNull);
    });

    test('updating while the saved copy is being refreshed', () {
      expect(
        tripsFreshnessLabel(
          TripsFreshness(lastUpdated: threeHoursAgo, fromCache: true, refreshing: true),
          now,
        ),
        'Updating… · last updated 3 h ago',
      );
    });

    test('offline when the refresh had no connection', () {
      expect(
        tripsFreshnessLabel(
          TripsFreshness(
            lastUpdated: threeHoursAgo,
            fromCache: true,
            refreshFailure: AppErrorKind.offline,
          ),
          now,
        ),
        'Offline · last updated 3 h ago',
      );
    });

    test("couldn't refresh for any other failure", () {
      for (final kind in [AppErrorKind.serverWaking, AppErrorKind.other]) {
        expect(
          tripsFreshnessLabel(
            TripsFreshness(lastUpdated: threeHoursAgo, fromCache: true, refreshFailure: kind),
            now,
          ),
          "Couldn't refresh · last updated 3 h ago",
        );
      }
    });

    test('a quiet refresh of a confirmed list shows nothing', () {
      expect(
        tripsFreshnessLabel(TripsFreshness(lastUpdated: threeHoursAgo, refreshing: true), now),
        isNull,
      );
    });

    test('a failed refresh of a confirmed list still says so', () {
      expect(
        tripsFreshnessLabel(
          TripsFreshness(lastUpdated: threeHoursAgo, refreshFailure: AppErrorKind.offline),
          now,
        ),
        'Offline · last updated 3 h ago',
      );
      expect(
        tripsFreshnessLabel(
          TripsFreshness(lastUpdated: threeHoursAgo, refreshFailure: AppErrorKind.other),
          now,
        ),
        "Couldn't refresh · last updated 3 h ago",
      );
    });

    test('retrying after a failure shows updating', () {
      expect(
        tripsFreshnessLabel(
          TripsFreshness(
            lastUpdated: threeHoursAgo,
            refreshing: true,
            refreshFailure: AppErrorKind.offline,
          ),
          now,
        ),
        'Updating… · last updated 3 h ago',
      );
    });
  });

  testWidgets('shows the offline note for the saved copy', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(tripsFreshnessProvider('u1').notifier).set(TripsFreshness(
          lastUpdated: DateTime.now().subtract(const Duration(minutes: 5)),
          fromCache: true,
          refreshFailure: AppErrorKind.offline,
        ));

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: TripsFreshnessChip(userId: 'u1'))),
    ));

    expect(find.text('Offline · last updated 5 min ago'), findsOneWidget);
  });

  testWidgets('shows nothing when the list is fresh', (tester) async {
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(home: Scaffold(body: TripsFreshnessChip(userId: 'u1'))),
    ));

    expect(find.textContaining('last updated'), findsNothing);
  });
}
