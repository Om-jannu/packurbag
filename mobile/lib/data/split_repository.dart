import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/split_share.dart';
import 'split_models.dart';

String tripSplitKey(String userId, String tripId) => 'tripSplit_${userId}_$tripId';

String splitUpiKey(String userId) => 'splitUpiId_$userId';

/// Expense splits live on the phone only, one per account and trip (names and
/// ratios, no contact data). Deleted with the trip and with the account.
class SplitRepository {
  int _counter = 0;

  /// The saved split, or an empty one when none is saved (or it is damaged).
  Future<TripSplit> load({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(tripSplitKey(userId, tripId));
    if (raw == null) return const TripSplit();
    try {
      final decoded = jsonDecode(raw);
      final split = TripSplit.fromJson(decoded);
      // Data saved by 1.5.0 has no 'You': save it back with 'You' added. The
      // splits are written as they are, so old expenses keep their shares.
      if (_lacksYou(decoded)) await _save(userId, tripId, split);
      return split;
    } on Object {
      return const TripSplit();
    }
  }

  bool _lacksYou(Object? decoded) {
    if (decoded is! Map) return false;
    final people = decoded['people'];
    if (people is! List) return true;
    return !people.any((p) => p is Map && p['id'] == youPersonId);
  }

  Future<void> _save(String userId, String tripId, TripSplit split) async {
    final prefs = await SharedPreferences.getInstance();
    if (split.addedCount == 0 && split.splits.isEmpty) {
      await prefs.remove(tripSplitKey(userId, tripId));
      return;
    }
    await prefs.setString(tripSplitKey(userId, tripId), jsonEncode(split.toJson()));
  }

  /// Adds a person. A blank name, a name already used (any letter case) and a
  /// 13th person are ignored; the unchanged split is returned.
  Future<TripSplit> addPerson({
    required String userId,
    required String tripId,
    required String name,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    final clean = cleanSplitName(name);
    if (clean == null || current.addedCount >= maxSplitPeople) return current;
    if (current.people.any((p) => p.name.toLowerCase() == clean.toLowerCase())) return current;
    final id = 'p${DateTime.now().microsecondsSinceEpoch}_${_counter++}';
    final next = TripSplit(
      people: [...current.people, SplitPerson(id: id, name: clean)],
      splits: current.splits,
    );
    await _save(userId, tripId, next);
    return next;
  }

  Future<TripSplit> renamePerson({
    required String userId,
    required String tripId,
    required String personId,
    required String name,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    final clean = cleanSplitName(name);
    if (clean == null || personId == youPersonId) return current;
    if (current.people.any((p) => p.id != personId && p.name.toLowerCase() == clean.toLowerCase())) {
      return current;
    }
    final next = TripSplit(
      people: [for (final p in current.people) p.id == personId ? p.copyWith(name: clean) : p],
      splits: current.splits,
    );
    await _save(userId, tripId, next);
    return next;
  }

  /// Removes a person and takes them out of every split. A split they paid
  /// for, or one nobody is left in, is deleted. 'You' cannot be removed.
  Future<TripSplit> removePerson({
    required String userId,
    required String tripId,
    required String personId,
  }) async {
    if (personId == youPersonId) return load(userId: userId, tripId: tripId);
    final current = await load(userId: userId, tripId: tripId);
    final splits = <String, ExpenseSplit>{};
    for (final entry in current.splits.entries) {
      final split = entry.value;
      if (split.paidById == personId) continue;
      final shares = {
        for (final s in split.shares.entries)
          if (s.key != personId) s.key: s.value,
      };
      if (shares.isEmpty) continue;
      splits[entry.key] = ExpenseSplit(
        expenseId: split.expenseId,
        paidById: split.paidById,
        shares: shares,
      );
    }
    final next = TripSplit(
      people: [for (final p in current.people) if (p.id != personId) p],
      splits: splits,
    );
    await _save(userId, tripId, next);
    return next;
  }

  /// Saves how [expenseId] is split. Shares are clamped to 0.01..1000 and
  /// unknown people are ignored; an invalid split (unknown payer, nobody
  /// taking part) is not saved and the unchanged split is returned.
  Future<TripSplit> setSplit({
    required String userId,
    required String tripId,
    required String expenseId,
    required String paidById,
    required Map<String, double> shares,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    final ids = {for (final p in current.people) p.id};
    final clean = {
      for (final e in shares.entries)
        if (ids.contains(e.key) && e.value.isFinite && e.value > 0) e.key: clampSplitShare(e.value),
    };
    if (!ids.contains(paidById) || clean.isEmpty || expenseId.isEmpty) return current;
    final next = TripSplit(
      people: current.people,
      splits: {
        ...current.splits,
        expenseId: ExpenseSplit(expenseId: expenseId, paidById: paidById, shares: clean),
      },
    );
    await _save(userId, tripId, next);
    return next;
  }

  Future<TripSplit> clearSplit({
    required String userId,
    required String tripId,
    required String expenseId,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    if (!current.splits.containsKey(expenseId)) return current;
    final next = TripSplit(
      people: current.people,
      splits: {...current.splits}..remove(expenseId),
    );
    await _save(userId, tripId, next);
    return next;
  }

  /// Drops splits of expenses that no longer exist.
  Future<TripSplit> pruneExpenses({
    required String userId,
    required String tripId,
    required Set<String> existingExpenseIds,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    final kept = {
      for (final e in current.splits.entries)
        if (existingExpenseIds.contains(e.key)) e.key: e.value,
    };
    if (kept.length == current.splits.length) return current;
    final next = TripSplit(people: current.people, splits: kept);
    await _save(userId, tripId, next);
    return next;
  }

  /// The user's own UPI id, saved on this phone only (never uploaded). Null
  /// when none is saved.
  Future<String?> loadUpiId({required String userId}) async {
    final prefs = await SharedPreferences.getInstance();
    return normalizeUpiId(prefs.getString(splitUpiKey(userId)) ?? '');
  }

  /// Saves [upiId] and returns it, or removes it when blank. An invalid id is
  /// not saved and null is returned.
  Future<String?> saveUpiId({required String userId, required String upiId}) async {
    final prefs = await SharedPreferences.getInstance();
    if (upiId.trim().isEmpty) {
      await prefs.remove(splitUpiKey(userId));
      return null;
    }
    final clean = normalizeUpiId(upiId);
    if (clean == null) return null;
    await prefs.setString(splitUpiKey(userId), clean);
    return clean;
  }

  /// Called when a trip is deleted.
  Future<void> deleteForTrip({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(tripSplitKey(userId, tripId));
  }

  /// Called when the account is deleted: every split of [userId].
  Future<void> deleteAllForUser({required String userId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(splitUpiKey(userId));
    final prefix = 'tripSplit_${userId}_';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await prefs.remove(key);
    }
  }
}
