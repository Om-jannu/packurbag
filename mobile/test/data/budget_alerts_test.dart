import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/budget_alerts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('thresholdToAlert', () {
    test('below 80 percent gives nothing', () {
      expect(thresholdToAlert(budget: 100, spent: 79.9, alreadyFired: {}), isNull);
    });
    test('80 percent gives 80', () {
      expect(thresholdToAlert(budget: 100, spent: 80, alreadyFired: {}), 80);
      expect(thresholdToAlert(budget: 100, spent: 99.99, alreadyFired: {}), 80);
    });
    test('100 percent gives 100', () {
      expect(thresholdToAlert(budget: 100, spent: 100, alreadyFired: {80}), 100);
      expect(thresholdToAlert(budget: 100, spent: 250, alreadyFired: {80}), 100);
    });
    test('both newly crossed gives only 100, and records both', () {
      final due = thresholdToAlert(budget: 100, spent: 120, alreadyFired: {});
      expect(due, 100);
      expect(firedAfter(due!, {}), {80, 100});
    });
    test('already fired gives nothing', () {
      expect(thresholdToAlert(budget: 100, spent: 85, alreadyFired: {80}), isNull);
      expect(thresholdToAlert(budget: 100, spent: 120, alreadyFired: {80, 100}), isNull);
      expect(thresholdToAlert(budget: 100, spent: 85, alreadyFired: {80, 100}), isNull);
    });
    test('no usable budget gives nothing', () {
      expect(thresholdToAlert(budget: null, spent: 500, alreadyFired: {}), isNull);
      expect(thresholdToAlert(budget: 0, spent: 500, alreadyFired: {}), isNull);
      expect(thresholdToAlert(budget: -5, spent: 500, alreadyFired: {}), isNull);
    });
  });

  group('BudgetAlertStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    final store = BudgetAlertStore();

    test('round trip', () async {
      await store.save(userId: 'u', tripId: 't', budget: 1000, currency: 'INR', fired: {80});
      expect(await store.load(userId: 'u', tripId: 't', budget: 1000, currency: 'INR'), {80});
    });
    test('a changed budget or currency re-arms the alerts', () async {
      await store.save(userId: 'u', tripId: 't', budget: 1000, currency: 'INR', fired: {80, 100});
      expect(await store.load(userId: 'u', tripId: 't', budget: 2000, currency: 'INR'), isEmpty);
      expect(await store.load(userId: 'u', tripId: 't', budget: 1000, currency: 'USD'), isEmpty);
    });
    test('spending dropping back does not re-arm (state is only budget based)', () async {
      await store.save(userId: 'u', tripId: 't', budget: 1000, currency: 'INR', fired: {80});
      final fired = await store.load(userId: 'u', tripId: 't', budget: 1000, currency: 'INR');
      expect(thresholdToAlert(budget: 1000, spent: 900, alreadyFired: fired), isNull);
    });
    test('damaged data is treated as empty', () async {
      SharedPreferences.setMockInitialValues({budgetAlertsKey('u', 't'): '{oops'});
      expect(await store.load(userId: 'u', tripId: 't', budget: 1, currency: 'INR'), isEmpty);
    });
    test('deleteForTrip and deleteAllForUser', () async {
      await store.save(userId: 'u', tripId: 't1', budget: 1, currency: 'INR', fired: {80});
      await store.save(userId: 'u', tripId: 't2', budget: 1, currency: 'INR', fired: {80});
      await store.save(userId: 'other', tripId: 't1', budget: 1, currency: 'INR', fired: {80});
      await store.deleteForTrip(userId: 'u', tripId: 't1');
      expect(await store.load(userId: 'u', tripId: 't1', budget: 1, currency: 'INR'), isEmpty);
      expect(await store.load(userId: 'u', tripId: 't2', budget: 1, currency: 'INR'), {80});
      await store.deleteAllForUser(userId: 'u');
      expect(await store.load(userId: 'u', tripId: 't2', budget: 1, currency: 'INR'), isEmpty);
      expect(await store.load(userId: 'other', tripId: 't1', budget: 1, currency: 'INR'), {80});
    });
  });
}
