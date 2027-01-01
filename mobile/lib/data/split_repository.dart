import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/split_share.dart';
import 'split_models.dart';

String tripSplitKey(String userId, String tripId) => 'tripSplit_${userId}_$tripId';

String splitUpiKey(String userId) => 'splitUpiId_$userId';

/// The outcome of [SplitRepository.addPeople].
class AddPeopleResult {
  const AddPeopleResult({
    required this.split,
    required this.people,
    this.added = 0,
    this.skippedExisting = 0,
    this.skippedForLimit = 0,
  });
  final TripSplit split;

  /// Everyone the names refer to, new and already in the group, in input order.
  final List<SplitPerson> people;
  final int added;
  final int skippedExisting;
  final int skippedForLimit;
}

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
    if (split.addedCount == 0 && split.splits.isEmpty && split.settlements.isEmpty) {
      await prefs.remove(tripSplitKey(userId, tripId));
      return;
    }
    await prefs.setString(tripSplitKey(userId, tripId), jsonEncode(split.toJson()));
  }

  /// Adds a person. A blank name, a name already used (any letter case) and a
  /// person over [maxSplitPeople] are ignored; the unchanged split is returned.
  Future<TripSplit> addPerson({
    required String userId,
    required String tripId,
    required String name,
  }) async {
    return (await addPeople(userId: userId, tripId: tripId, names: [name])).split;
  }

  /// Adds several people with one save. [names] are cleaned and repeats
  /// (any letter case) are dropped; a name already in the group is not added
  /// again but is returned in [AddPeopleResult.people], so a caller can select
  /// them. Names past [maxSplitPeople] are counted in
  /// [AddPeopleResult.skippedForLimit].
  Future<AddPeopleResult> addPeople({
    required String userId,
    required String tripId,
    required List<String> names,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    final byName = {for (final p in current.people) p.name.toLowerCase(): p};
    // A removed person added again by name comes back with their old id, so
    // old expenses and new ones stay under one person.
    final formerByName = {for (final p in current.former) p.name.toLowerCase(): p};
    final added = <SplitPerson>[];
    final matched = <SplitPerson>[];
    var existing = 0;
    var overLimit = 0;
    var addedCount = current.addedCount;
    for (final raw in names) {
      final clean = cleanSplitName(raw);
      if (clean == null) continue;
      final found = byName[clean.toLowerCase()];
      if (found != null) {
        if (!matched.contains(found)) {
          matched.add(found);
          existing++;
        }
        continue;
      }
      if (addedCount >= maxSplitPeople) {
        overLimit++;
        continue;
      }
      final person = formerByName.remove(clean.toLowerCase()) ??
          SplitPerson(id: 'p${DateTime.now().microsecondsSinceEpoch}_${_counter++}', name: clean);
      byName[clean.toLowerCase()] = person;
      added.add(person);
      matched.add(person);
      addedCount++;
    }
    if (added.isEmpty) {
      return AddPeopleResult(split: current, people: matched, skippedExisting: existing, skippedForLimit: overLimit);
    }
    final addedIds = {for (final p in added) p.id};
    final next = current.copyWith(
      people: [...current.people, ...added],
      former: [for (final p in current.former) if (!addedIds.contains(p.id)) p],
    );
    await _save(userId, tripId, next);
    return AddPeopleResult(
      split: next,
      people: matched,
      added: added.length,
      skippedExisting: existing,
      skippedForLimit: overLimit,
    );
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
    final next = current.copyWith(
      people: [for (final p in current.people) p.id == personId ? p.copyWith(name: clean) : p],
    );
    await _save(userId, tripId, next);
    return next;
  }

  /// Removes a person from the group. Past expenses stay as they are: the
  /// person moves to [TripSplit.former], keeping their name and id, so shares,
  /// payers and settle-up of old expenses do not change. They no longer show
  /// in pickers or the people list. 'You' cannot be removed.
  Future<TripSplit> removePerson({
    required String userId,
    required String tripId,
    required String personId,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    if (personId == youPersonId) return current;
    final leaving = current.people.where((p) => p.id == personId).toList();
    if (leaving.isEmpty) return current;
    final used =
        current.splits.values.any((s) => s.payerIds.contains(personId) || s.shares.containsKey(personId)) ||
            current.settlements.any((x) => x.fromId == personId || x.toId == personId);
    final keep = used ? [...current.former, ...leaving] : current.former;
    final next = current.copyWith(
      people: [for (final p in current.people) if (p.id != personId) p],
      former: keep.length > maxFormerSplitPeople ? keep.sublist(keep.length - maxFormerSplitPeople) : keep,
    );
    await _save(userId, tripId, next);
    return next;
  }

  /// Saves how [expenseId] is split. Shares are clamped to 0.01..1000 and
  /// unknown people are ignored; an invalid split (unknown payer, nobody
  /// taking part, several payers that do not add up to 100 percent) is not
  /// saved and the unchanged split is returned. With [payers] (person id to
  /// percent of the total) [paidById] is replaced by the largest payer.
  Future<TripSplit> setSplit({
    required String userId,
    required String tripId,
    required String expenseId,
    required String paidById,
    required Map<String, double> shares,
    SplitMode? mode,
    Map<String, double>? payers,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    final ids = {for (final p in current.everyone) p.id};
    final clean = {
      for (final e in shares.entries)
        if (ids.contains(e.key) && e.value.isFinite && e.value > 0) e.key: clampSplitShare(e.value),
    };
    var payer = paidById;
    Map<String, double>? cleanPayers;
    if (payers != null) {
      cleanPayers = ExpenseSplit.cleanPayers(payers, ids);
      if (cleanPayers == null) return current;
      payer = ExpenseSplit.largestPayer(cleanPayers);
    }
    if (!ids.contains(payer) || clean.isEmpty || expenseId.isEmpty) return current;
    final next = current.copyWith(
      splits: {
        ...current.splits,
        expenseId: ExpenseSplit(
          expenseId: expenseId,
          paidById: payer,
          shares: clean,
          mode: mode,
          payers: cleanPayers,
        ),
      },
    );
    await _save(userId, tripId, next);
    return next;
  }

  /// Saves a person's UPI id on this phone, or removes it when [upi] is null
  /// or blank. An invalid id, an unknown person or 'You' returns the
  /// unchanged split.
  Future<TripSplit> setPersonUpi({
    required String userId,
    required String tripId,
    required String personId,
    required String? upi,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    if (personId == youPersonId || !current.people.any((p) => p.id == personId)) return current;
    final blank = upi == null || upi.trim().isEmpty;
    final clean = blank ? null : normalizeUpiId(upi);
    if (!blank && clean == null) return current;
    final next = current.copyWith(
      people: [
        for (final p in current.people)
          if (p.id != personId) p else if (clean == null) p.copyWith(clearUpi: true) else p.copyWith(upi: clean),
      ],
    );
    await _save(userId, tripId, next);
    return next;
  }

  /// Records that [fromId] paid [toId]. Returns the new split and the record,
  /// or the unchanged split and no record when the row is invalid (the same
  /// person twice, someone unknown, an amount outside 1..100000000000
  /// hundredths, a bad currency) or the trip already has [maxSettlements].
  Future<({TripSplit split, Settlement? settlement})> addSettlement({
    required String userId,
    required String tripId,
    required String fromId,
    required String toId,
    required int amountMinor,
    required String currency,
    required DateTime date,
    String? note,
    SettlementSource source = SettlementSource.manual,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    if (current.settlements.length >= maxSettlements) return (split: current, settlement: null);
    final ids = {for (final p in current.everyone) p.id};
    final record = Settlement.fromJson(
      {
        'id': 's${DateTime.now().microsecondsSinceEpoch}_${_counter++}',
        'from': fromId,
        'to': toId,
        'amount': amountMinor,
        'cur': currency,
        'date': clampSettlementDate(date).toIso8601String(),
        'note': ?note,
        'src': source.name,
      },
      ids,
    );
    if (record == null) return (split: current, settlement: null);
    final next = current.copyWith(settlements: [...current.settlements, record]);
    await _save(userId, tripId, next);
    return (split: next, settlement: record);
  }

  /// Deletes one recorded payment (Undo and the delete button).
  Future<TripSplit> removeSettlement({
    required String userId,
    required String tripId,
    required String settlementId,
  }) async {
    final current = await load(userId: userId, tripId: tripId);
    if (!current.settlements.any((x) => x.id == settlementId)) return current;
    final next = current.copyWith(
      settlements: [for (final x in current.settlements) if (x.id != settlementId) x],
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
    final next = current.copyWith(splits: {...current.splits}..remove(expenseId));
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
    final next = current.copyWith(splits: kept);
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
