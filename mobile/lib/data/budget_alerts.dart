import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Which budget alert is due, if any. [alreadyFired] holds thresholds (80 and
/// 100) already shown for this budget. When both are newly crossed in one
/// step (a big expense), only 100 is returned and both are meant to be
/// recorded, so the user gets one notification, not two.
int? thresholdToAlert({
  required double? budget,
  required double spent,
  required Set<int> alreadyFired,
}) {
  if (budget == null || budget <= 0 || spent.isNaN) return null;
  if (spent >= budget && !alreadyFired.contains(100)) return 100;
  if (spent >= budget * 0.8 && spent < budget && !alreadyFired.contains(80) && !alreadyFired.contains(100)) {
    return 80;
  }
  return null;
}

/// The thresholds to record after [alerted] was shown: crossing 100 also
/// uses up 80, since 80 is behind the user.
Set<int> firedAfter(int alerted, Set<int> previous) =>
    {...previous, alerted, if (alerted == 100) 80};

String budgetAlertsKey(String userId, String tripId) => 'budgetAlerts_${userId}_$tripId';

/// Which thresholds have fired for a trip's current budget.
class BudgetAlertState {
  const BudgetAlertState({required this.budget, required this.currency, required this.fired});

  final double budget;
  final String currency;
  final Set<int> fired;
}

/// Alert state lives on the phone only, one entry per account and trip.
class BudgetAlertStore {
  /// The fired thresholds for [budget] in [currency]. A different saved budget
  /// or currency means the user set a new budget, so the alerts start again.
  Future<Set<int>> load({
    required String userId,
    required String tripId,
    required double budget,
    required String currency,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(budgetAlertsKey(userId, tripId));
    if (raw == null) return {};
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return {};
      if ((json['budget'] as num?)?.toDouble() != budget || json['currency'] != currency) return {};
      final fired = json['fired'];
      if (fired is! List) return {};
      return {
        for (final v in fired)
          if (v == 80 || v == 100) v as int,
      };
    } on Object {
      return {};
    }
  }

  Future<void> save({
    required String userId,
    required String tripId,
    required double budget,
    required String currency,
    required Set<int> fired,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      budgetAlertsKey(userId, tripId),
      jsonEncode({'budget': budget, 'currency': currency, 'fired': fired.toList()..sort()}),
    );
  }

  Future<void> deleteForTrip({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(budgetAlertsKey(userId, tripId));
  }

  Future<void> deleteAllForUser({required String userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = 'budgetAlerts_${userId}_';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await prefs.remove(key);
    }
  }
}
