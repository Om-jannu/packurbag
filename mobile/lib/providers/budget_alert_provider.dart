import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/budget_alerts.dart';
import '../models/trip.dart';
import 'currency_providers.dart';
import 'repository_providers.dart';
import 'trip_providers.dart';

/// What happened after an expense was saved, for the budget alerts.
class BudgetAlertOutcome {
  const BudgetAlertOutcome._(this.percent, this.inApp);

  /// Nothing to tell the user.
  const BudgetAlertOutcome.none() : this._(null, false);

  /// A notification was shown.
  const BudgetAlertOutcome.notified(int percent) : this._(percent, false);

  /// A threshold was crossed but notifications are off, so the caller shows a
  /// SnackBar instead.
  const BudgetAlertOutcome.inAppOnly(int percent) : this._(percent, true);

  final int? percent;
  final bool inApp;

  /// The SnackBar text for [inAppOnly], or null.
  String? get message {
    final p = percent;
    if (!inApp || p == null) return null;
    return p >= 100
        ? "You've reached this trip's budget"
        : "You've used $p% of this trip's budget";
  }
}

const budgetPermissionAskedKey = 'budget_alert_permission_asked';
const _ratesTimeout = Duration(seconds: 3);

final budgetAlertStoreProvider = Provider<BudgetAlertStore>((ref) => BudgetAlertStore());

final budgetAlertServiceProvider = Provider<BudgetAlertService>(
  (ref) => BudgetAlertService(ref),
);

/// Checks a trip's spending after an expense is added or edited and shows the
/// 80% and 100% alerts, once per threshold per trip. Everything stays on the
/// phone. It never throws: an alert must not break saving an expense.
class BudgetAlertService {
  BudgetAlertService(this._ref);

  final Ref _ref;

  /// Looks the saved trip up in the trips already on the phone, runs the check
  /// and, when only an in-app message is possible, shows it on [messenger].
  /// Call it without awaiting, after the expense sheet or screen closed.
  Future<void> checkAndAnnounce({
    required String userId,
    required String tripId,
    required ScaffoldMessengerState messenger,
  }) async {
    try {
      final trips = _ref.read(tripsProvider(userId)).value;
      final trip = trips?.where((t) => t.id == tripId).firstOrNull;
      if (trip == null) return;
      final outcome = await afterExpenseSaved(userId: userId, trip: trip);
      final text = outcome.message;
      if (text != null) messenger.showSnackBar(SnackBar(content: Text(text)));
    } on Object catch (error) {
      if (kDebugMode) debugPrint('Budget alert failed: ${error.runtimeType}');
    }
  }

  /// [trip] is the trip as it is after the save (already patched locally).
  Future<BudgetAlertOutcome> afterExpenseSaved({
    required String userId,
    required Trip trip,
  }) async {
    try {
      final budget = trip.budgetAmount;
      if (budget == null || budget <= 0) return const BudgetAlertOutcome.none();

      Map<String, double> rates;
      try {
        rates = await _ref.read(usdRatesProvider.future).timeout(_ratesTimeout);
      } on Object {
        rates = const {};
      }
      final sum = _ref.read(currencyRepositoryProvider).sumIn(
            currency: trip.budgetCurrency,
            expenses: trip.expenses,
            usdBaseRates: rates,
          );

      final store = _ref.read(budgetAlertStoreProvider);
      final fired = await store.load(
        userId: userId,
        tripId: trip.id,
        budget: budget,
        currency: trip.budgetCurrency,
      );
      final due = thresholdToAlert(budget: budget, spent: sum.total, alreadyFired: fired);
      if (due == null) return const BudgetAlertOutcome.none();

      final notifications = _ref.read(notificationServiceProvider);
      var enabled = await notifications.areNotificationsEnabled();
      if (!enabled) {
        final prefs = await SharedPreferences.getInstance();
        if (!(prefs.getBool(budgetPermissionAskedKey) ?? false)) {
          await prefs.setBool(budgetPermissionAskedKey, true);
          enabled = await notifications.requestPermissionIfNeeded();
        }
      }
      // Nothing is recorded when the alert could not be delivered, so it can
      // still fire after the user allows notifications or on the next expense.
      if (!enabled) return BudgetAlertOutcome.inAppOnly(due);

      final shown = await notifications.showBudgetAlert(
        tripId: trip.id,
        tripTitle: trip.title,
        percent: due,
        spent: sum.total,
        budget: budget,
        currency: trip.budgetCurrency,
        partial: sum.unconverted.isNotEmpty,
      );
      if (!shown) return BudgetAlertOutcome.inAppOnly(due);
      await store.save(
        userId: userId,
        tripId: trip.id,
        budget: budget,
        currency: trip.budgetCurrency,
        fired: firedAfter(due, fired),
      );
      return BudgetAlertOutcome.notified(due);
    } on Object catch (error) {
      if (kDebugMode) debugPrint('Budget alert check failed: ${error.runtimeType}');
      return const BudgetAlertOutcome.none();
    }
  }
}
