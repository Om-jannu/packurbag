import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/data/split_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SplitRepository repo;
  late String asha;
  late String ravi;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repo = SplitRepository();
    final r = await repo.addPeople(userId: 'u', tripId: 't', names: ['Asha', 'Ravi']);
    asha = r.people[0].id;
    ravi = r.people[1].id;
  });

  Future<({TripSplit split, Settlement? settlement})> pay({
    String? from,
    String? to,
    int amount = 4000,
    String currency = 'INR',
  }) =>
      repo.addSettlement(
        userId: 'u',
        tripId: 't',
        fromId: from ?? youPersonId,
        toId: to ?? asha,
        amountMinor: amount,
        currency: currency,
        date: DateTime(2030, 1, 3, 18, 30),
        note: '  cash  at dinner ',
      );

  test('adds a settlement, saves it and removes it again', () async {
    final added = await pay();
    final record = added.settlement!;
    expect(record.amountMinor, 4000);
    expect(record.date, DateTime(2030, 1, 3));
    expect(record.note, 'cash at dinner');
    expect(record.source, SettlementSource.manual);
    final loaded = await repo.load(userId: 'u', tripId: 't');
    expect(loaded.settlements.single.id, record.id);
    final removed = await repo.removeSettlement(userId: 'u', tripId: 't', settlementId: record.id);
    expect(removed.settlements, isEmpty);
    expect((await repo.load(userId: 'u', tripId: 't')).settlements, isEmpty);
  });

  test('invalid settlements are not saved', () async {
    expect((await pay(to: youPersonId)).settlement, isNull);
    expect((await pay(to: 'nobody')).settlement, isNull);
    expect((await pay(amount: 0)).settlement, isNull);
    expect((await pay(amount: maxSettlementMinor + 1)).settlement, isNull);
    expect((await pay(currency: 'inr')).settlement, isNull);
    expect((await repo.load(userId: 'u', tripId: 't')).settlements, isEmpty);
  });

  test('refuses more than maxSettlements records', () async {
    final prefs = await SharedPreferences.getInstance();
    final current = await repo.load(userId: 'u', tripId: 't');
    final full = current.copyWith(settlements: [
      for (var i = 0; i < maxSettlements; i++)
        Settlement(id: 's$i', fromId: youPersonId, toId: asha, amountMinor: 1, currency: 'INR', date: DateTime(2030)),
    ]);
    await prefs.setString(tripSplitKey('u', 't'), jsonEncode(full.toJson()));
    final result = await pay();
    expect(result.settlement, isNull);
    expect(result.split.settlements, hasLength(maxSettlements));
  });

  test('a settlement alone keeps the saved data (no people, no splits)', () async {
    await repo.removePerson(userId: 'u', tripId: 't', personId: ravi);
    await pay();
    await repo.removePerson(userId: 'u', tripId: 't', personId: asha);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(tripSplitKey('u', 't')), isNotNull);
    final loaded = await repo.load(userId: 'u', tripId: 't');
    // Asha appears in a settlement, so she moves to the former people.
    expect(loaded.former.map((p) => p.id), [asha]);
    expect(loaded.settlements, hasLength(1));
  });

  test('a person in a settlement only is kept as former when removed; one in nothing is dropped', () async {
    await pay(from: ravi, to: youPersonId);
    await repo.removePerson(userId: 'u', tripId: 't', personId: ravi);
    await repo.removePerson(userId: 'u', tripId: 't', personId: asha);
    final loaded = await repo.load(userId: 'u', tripId: 't');
    expect(loaded.former.map((p) => p.id), [ravi]);
  });

  test('setPersonUpi saves, clears and refuses invalid ids; rename keeps it', () async {
    var split = await repo.setPersonUpi(userId: 'u', tripId: 't', personId: asha, upi: ' asha@okbank ');
    expect(split.person(asha)!.upi, 'asha@okbank');
    split = await repo.setPersonUpi(userId: 'u', tripId: 't', personId: asha, upi: 'not valid');
    expect(split.person(asha)!.upi, 'asha@okbank');
    split = await repo.renamePerson(userId: 'u', tripId: 't', personId: asha, name: 'Asha K');
    expect(split.person(asha)!.upi, 'asha@okbank');
    expect((await repo.load(userId: 'u', tripId: 't')).person(asha)!.upi, 'asha@okbank');
    split = await repo.setPersonUpi(userId: 'u', tripId: 't', personId: asha, upi: '  ');
    expect(split.person(asha)!.upi, isNull);
    split = await repo.setPersonUpi(userId: 'u', tripId: 't', personId: youPersonId, upi: 'me@bank');
    expect(split.person(youPersonId)!.upi, isNull);
  });

  test('setSplit saves mode and several payers, with paidBy the largest payer', () async {
    final split = await repo.setSplit(
      userId: 'u',
      tripId: 't',
      expenseId: 'e1',
      paidById: youPersonId,
      shares: {youPersonId: 50, asha: 50},
      mode: SplitMode.percent,
      payers: {youPersonId: 25, asha: 75},
    );
    final entry = split.splits['e1']!;
    expect(entry.paidById, asha);
    expect(entry.mode, SplitMode.percent);
    expect(entry.payers, {youPersonId: 25.0, asha: 75.0});
    final loaded = (await repo.load(userId: 'u', tripId: 't')).splits['e1']!;
    expect(loaded.payers, entry.payers);
    expect(loaded.mode, SplitMode.percent);
  });

  test('setSplit refuses payers that do not add up to 100', () async {
    final split = await repo.setSplit(
      userId: 'u',
      tripId: 't',
      expenseId: 'e1',
      paidById: youPersonId,
      shares: {youPersonId: 1, asha: 1},
      payers: {youPersonId: 25, asha: 70},
    );
    expect(split.splits, isEmpty);
  });

  test('deleteForTrip and deleteAllForUser remove settlements and UPI ids with the rest', () async {
    await pay();
    await repo.setPersonUpi(userId: 'u', tripId: 't', personId: asha, upi: 'asha@bank');
    await repo.addPerson(userId: 'u', tripId: 't2', name: 'Kim');
    await repo.deleteForTrip(userId: 'u', tripId: 't');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(tripSplitKey('u', 't')), isNull);
    expect(prefs.getString(tripSplitKey('u', 't2')), isNotNull);
    await repo.deleteAllForUser(userId: 'u');
    expect(prefs.getKeys().where((k) => k.startsWith('tripSplit_u_')), isEmpty);
  });

  test('data saved by 1.5.1 loads and re-saves without changes to its splits', () async {
    const saved = '{"people":[{"id":"you","name":"You"},{"id":"a","name":"Asha"}],'
        '"former":[{"id":"r","name":"Ravi"}],'
        '"splits":{"e1":{"paidBy":"r","shares":{"a":1,"r":2,"you":1}}}}';
    SharedPreferences.setMockInitialValues({tripSplitKey('u', 'old'): saved});
    final repo = SplitRepository();
    final loaded = await repo.load(userId: 'u', tripId: 'old');
    expect(loaded.splits['e1']!.shares, {'a': 1.0, 'r': 2.0, 'you': 1.0});
    // A change elsewhere re-saves; the old split keeps its exact fields.
    await repo.addPerson(userId: 'u', tripId: 'old', name: 'Kim');
    final prefs = await SharedPreferences.getInstance();
    final json = jsonDecode(prefs.getString(tripSplitKey('u', 'old'))!) as Map;
    expect(json['splits'], {
      'e1': {
        'paidBy': 'r',
        'shares': {'a': 1.0, 'r': 2.0, 'you': 1.0},
      },
    });
    expect(json['v'], 2);
  });
}
