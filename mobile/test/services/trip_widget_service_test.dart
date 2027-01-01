import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/services/trip_widget_service.dart';

import '../helpers/fake_api.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(TripWidgetService.widgetChannelName);
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() {
    setUpStorage();
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Trip trip({String title = 'Goa', DateTime? start, DateTime? end}) => Trip(
        id: 't1',
        title: title,
        destination: 'Secret destination',
        startDate: start ?? DateTime.utc(2026, 7, 1),
        endDate: end ?? DateTime.utc(2026, 7, 5),
        budgetAmount: 50000,
      );

  test('epochDayOf counts calendar days since 1970', () {
    expect(epochDayOf(DateTime.utc(1970, 1, 1)), 0);
    expect(epochDayOf(DateTime.utc(1970, 1, 2, 23, 59)), 1);
    expect(epochDayOf(DateTime.utc(2026, 7, 1)), 20635);
  });

  test('the update payload has only the title and the two day numbers', () async {
    await TripWidgetService().sync(trip());
    expect(calls.single.method, 'update');
    expect(calls.single.arguments, {'title': 'Goa', 'startEpochDay': 20635, 'endEpochDay': 20639});
  });

  test('a long title is cut to 40 characters', () async {
    await TripWidgetService().sync(trip(title: 'x' * 90));
    expect((calls.single.arguments as Map)['title'], 'x' * 40);
  });

  test('no trip, or clear, sends clear', () async {
    await TripWidgetService().sync(null);
    await TripWidgetService().clear();
    expect(calls.map((c) => c.method), ['clear', 'clear']);
    expect(calls.every((c) => c.arguments == null), isTrue);
  });

  test('a missing native side is not an error', () async {
    messenger.setMockMethodCallHandler(channel, null);
    await TripWidgetService().sync(trip());
    await TripWidgetService().clear();
  });

  test('the sync provider pushes the current or next trip when trips load', () async {
    final soon = trip(title: 'Soon', start: DateTime.now().add(const Duration(days: 3)).toUtc(), end: DateTime.now().add(const Duration(days: 6)).toUtc());
    final later = trip(title: 'Later', start: DateTime.now().add(const Duration(days: 30)).toUtc(), end: DateTime.now().add(const Duration(days: 33)).toUtc());
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        tripsProvider('u1').overrideWith(() => _Trips([later, soon])),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    container.read(tripWidgetSyncProvider);
    await container.read(tripsProvider('u1').future);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final updates = calls.where((c) => c.method == 'update').toList();
    expect(updates, isNotEmpty);
    expect((updates.last.arguments as Map)['title'], 'Soon');
  });
}
