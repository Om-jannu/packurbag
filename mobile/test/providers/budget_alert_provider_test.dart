import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/budget_alert_provider.dart';
import 'package:packurbag/providers/currency_providers.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

import '../helpers/fake_api.dart';

class _Backend with NoCheckInBackend implements NotificationBackend {
  var enabled = true;
  var permissionAnswer = false;
  var permissionAsked = 0;
  var showThrows = false;
  final shown = <({int id, String title, String body})>[];

  @override
  Future<void> initialize({required void Function(NotificationTap tap) onTap}) async {}
  @override
  Future<bool> requestPermission() async {
    permissionAsked++;
    enabled = permissionAnswer;
    return permissionAnswer;
  }

  @override
  Future<bool> areEnabled() async => enabled;
  @override
  Future<List<int>> pendingIds() async => const [];
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
  }) async {}
  @override
  Future<void> show({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required bool private,
  }) async {
    if (showThrows) throw StateError('boom');
    shown.add((id: id, title: title, body: body));
  }
}

Trip _trip({required List<Expense> expenses, double? budget = 1000, String currency = 'INR'}) => Trip(
      id: 't1',
      title: 'Goa',
      destination: 'Goa',
      startDate: DateTime.utc(2030, 1, 1),
      endDate: DateTime.utc(2030, 1, 5),
      budgetAmount: budget,
      budgetCurrency: currency,
      expenses: expenses,
    );

Expense _e(double amount, {String currency = 'INR', String id = 'e'}) => Expense(
      id: id,
      title: 'x',
      amount: amount,
      currency: currency,
      date: DateTime.utc(2030, 1, 2),
    );

void main() {
  late _Backend backend;
  late ProviderContainer container;
  late Future<Map<String, double>> Function() ratesLoader;

  setUp(() {
    setUpStorage();
    backend = _Backend();
    ratesLoader = () async => {'INR': 80.0, 'USD': 1.0};
    container = ProviderContainer(
      overrides: [
        notificationServiceProvider.overrideWithValue(
          NotificationService(
            backend: backend,
            supported: true,
            localTimeZone: () async => 'UTC',
          ),
        ),
        usdRatesProvider.overrideWith((ref) => ratesLoader()),
      ],
    );
  });
  tearDown(() => container.dispose());

  Future<BudgetAlertOutcome> run(Trip trip) =>
      container.read(budgetAlertServiceProvider).afterExpenseSaved(userId: 'u', trip: trip);

  test('79 percent shows nothing', () async {
    final outcome = await run(_trip(expenses: [_e(790)]));
    expect(outcome.percent, isNull);
    expect(backend.shown, isEmpty);
  });

  test('no budget means no alert', () async {
    expect((await run(_trip(expenses: [_e(5000)], budget: null))).percent, isNull);
    expect((await run(_trip(expenses: [_e(5000)], budget: 0))).percent, isNull);
    expect(backend.shown, isEmpty);
  });

  test('80 percent shows one alert and the same save again shows none', () async {
    final trip = _trip(expenses: [_e(800)]);
    final first = await run(trip);
    expect(first.percent, 80);
    expect(backend.shown, hasLength(1));
    expect(backend.shown.single.title, 'Trip budget 80% used');
    expect(backend.shown.single.body, 'Goa: 800 of 1,000 INR');
    await run(_trip(expenses: [_e(850)]));
    expect(backend.shown, hasLength(1));
  });

  test('100 percent shows one more alert, once', () async {
    await run(_trip(expenses: [_e(800)]));
    final hundred = await run(_trip(expenses: [_e(1000)]));
    expect(hundred.percent, 100);
    expect(backend.shown.last.title, 'Trip budget reached');
    await run(_trip(expenses: [_e(1200)]));
    expect(backend.shown, hasLength(2));
  });

  test('a jump past both thresholds gives a single 100 alert', () async {
    await run(_trip(expenses: [_e(1500)]));
    expect(backend.shown, hasLength(1));
    expect(backend.shown.single.title, 'Trip budget reached');
    await run(_trip(expenses: [_e(1500)]));
    expect(backend.shown, hasLength(1));
  });

  test('changing the budget re-arms the alerts', () async {
    await run(_trip(expenses: [_e(800)]));
    await run(_trip(expenses: [_e(1700)], budget: 2000));
    expect(backend.shown, hasLength(2));
  });

  test('denied permission returns an in-app outcome and asks only once', () async {
    backend.enabled = false;
    backend.permissionAnswer = false;
    final first = await run(_trip(expenses: [_e(800)]));
    expect(first.inApp, isTrue);
    expect(first.message, "You've used 80% of this trip's budget");
    expect(backend.permissionAsked, 1);
    expect(backend.shown, isEmpty);
    final second = await run(_trip(expenses: [_e(1000)]));
    expect(second.inApp, isTrue);
    expect(second.message, "You've reached this trip's budget");
    expect(backend.permissionAsked, 1);
  });

  test('permission granted when asked shows the notification', () async {
    backend.enabled = false;
    backend.permissionAnswer = true;
    final outcome = await run(_trip(expenses: [_e(900)]));
    expect(outcome.inApp, isFalse);
    expect(outcome.percent, 80);
    expect(backend.shown, hasLength(1));
  });

  test('a rates failure only counts same-currency expenses and notes it', () async {
    ratesLoader = () async => throw StateError('offline');
    final outcome = await run(_trip(expenses: [_e(900), _e(50000, currency: 'JPY', id: 'j')]));
    expect(outcome.percent, 80);
    expect(backend.shown.single.body, 'Goa: 900 of 1,000 INR (some currencies not counted)');
  });

  test('slow rates do not block longer than the timeout', () async {
    final never = Completer<Map<String, double>>();
    ratesLoader = () => never.future;
    final outcome = await run(_trip(expenses: [_e(900)]));
    expect(outcome.percent, 80);
  });

  test('foreign expenses are converted with the rates', () async {
    // 10 USD = 800 INR at 80 INR per USD.
    final outcome = await run(_trip(expenses: [_e(10, currency: 'USD')]));
    expect(outcome.percent, 80);
  });

  test('a throwing backend is swallowed', () async {
    backend.showThrows = true;
    final outcome = await run(_trip(expenses: [_e(900)]));
    expect(outcome.inApp, isTrue);
  });

  test('a failed show is not recorded and is retried on the next expense', () async {
    backend.showThrows = true;
    final first = await run(_trip(expenses: [_e(900)]));
    expect(first.inApp, isTrue);
    expect(backend.shown, isEmpty);
    backend.showThrows = false;
    final second = await run(_trip(expenses: [_e(950)]));
    expect(second.percent, 80);
    expect(second.inApp, isFalse);
    expect(backend.shown, hasLength(1));
    // Now recorded: no repeat.
    await run(_trip(expenses: [_e(960)]));
    expect(backend.shown, hasLength(1));
  });

  test('denied permission is not recorded, so the alert fires after it is granted', () async {
    backend.enabled = false;
    backend.permissionAnswer = false;
    final denied = await run(_trip(expenses: [_e(900)]));
    expect(denied.inApp, isTrue);
    expect(backend.shown, isEmpty);
    // The user allows notifications later in system settings.
    backend.enabled = true;
    final granted = await run(_trip(expenses: [_e(920)]));
    expect(granted.percent, 80);
    expect(granted.inApp, isFalse);
    expect(backend.shown, hasLength(1));
    await run(_trip(expenses: [_e(930)]));
    expect(backend.shown, hasLength(1));
  });
}
