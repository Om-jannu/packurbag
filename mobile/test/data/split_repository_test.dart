import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/data/split_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SplitRepository repo;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repo = SplitRepository();
  });

  Future<TripSplit> add(String name, {String user = 'u', String trip = 't'}) =>
      repo.addPerson(userId: user, tripId: trip, name: name);

  test('adds, persists and reloads people', () async {
    await add('Asha');
    await add('Ravi');
    final loaded = await repo.load(userId: 'u', tripId: 't');
    expect(loaded.people.map((p) => p.name), ['You', 'Asha', 'Ravi']);
    expect({for (final p in loaded.people) p.id}, hasLength(3));
  });

  test('blank and duplicate names are ignored, the 13th person is refused', () async {
    await add('  ');
    await add('Asha');
    await add('asha');
    expect((await repo.load(userId: 'u', tripId: 't')).addedCount, 1);
    await add('you');
    expect((await repo.load(userId: 'u', tripId: 't')).addedCount, 1);
    for (var i = 0; i < 20; i++) {
      await add('P$i');
    }
    expect((await repo.load(userId: 'u', tripId: 't')).addedCount, maxSplitPeople);
  });

  test('rename keeps the id and refuses a taken name', () async {
    final s = await add('Asha');
    await add('Ravi');
    final id = s.people[1].id;
    var next = await repo.renamePerson(userId: 'u', tripId: 't', personId: id, name: 'Ravi');
    expect(next.people[1].name, 'Asha');
    next = await repo.renamePerson(userId: 'u', tripId: 't', personId: id, name: 'Asha K');
    expect(next.people[1].name, 'Asha K');
    expect(next.people[1].id, id);
    next = await repo.renamePerson(userId: 'u', tripId: 't', personId: youPersonId, name: 'Me');
    expect(next.people.first.name, 'You');
  });

  test('removing a person drops them from splits and deletes splits they paid', () async {
    await add('Asha');
    await add('Ravi');
    final s = await add('Mina');
    final [_, a, r, m] = s.people.map((p) => p.id).toList();
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e1', paidById: a, shares: {a: 1, r: 1, m: 1});
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e2', paidById: r, shares: {a: 1, r: 1});
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e3', paidById: a, shares: {r: 1});
    final next = await repo.removePerson(userId: 'u', tripId: 't', personId: r);
    expect(next.people.map((p) => p.id), [youPersonId, a, m]);
    expect(next.splits['e1']!.shares.keys, [a, m]);
    expect(next.splits.containsKey('e2'), isFalse); // Ravi paid
    expect(next.splits.containsKey('e3'), isFalse); // nobody left
  });

  test('setSplit validates payer, people and shares', () async {
    final s = await add('Asha');
    final a = s.people.last.id;
    var next = await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e', paidById: 'nope', shares: {a: 1});
    expect(next.splits, isEmpty);
    next = await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e', paidById: a, shares: {'zz': 1});
    expect(next.splits, isEmpty);
    next = await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e', paidById: a, shares: {a: 5000});
    expect(next.splits['e']!.shares[a], 1000);
    next = await repo.clearSplit(userId: 'u', tripId: 't', expenseId: 'e');
    expect(next.splits, isEmpty);
  });

  test('pruneExpenses drops splits of deleted expenses', () async {
    final s = await add('Asha');
    final a = s.people.last.id;
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e1', paidById: a, shares: {a: 1});
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e2', paidById: a, shares: {a: 1});
    final next = await repo.pruneExpenses(userId: 'u', tripId: 't', existingExpenseIds: {'e2'});
    expect(next.splits.keys, ['e2']);
  });

  test('damaged saved data loads with only You', () async {
    SharedPreferences.setMockInitialValues({tripSplitKey('u', 't'): '{{{'});
    expect((await repo.load(userId: 'u', tripId: 't')).people, [SplitPerson.you]);
  });

  test('deleteForTrip and deleteAllForUser only touch the right data', () async {
    await add('Asha', trip: 't1');
    await add('Asha', trip: 't2');
    await add('Asha', user: 'other', trip: 't1');
    await repo.deleteForTrip(userId: 'u', tripId: 't1');
    expect((await repo.load(userId: 'u', tripId: 't1')).addedCount, 0);
    expect((await repo.load(userId: 'u', tripId: 't2')).addedCount, 1);
    await repo.deleteAllForUser(userId: 'u');
    expect((await repo.load(userId: 'u', tripId: 't2')).addedCount, 0);
    expect((await repo.load(userId: 'other', tripId: 't1')).addedCount, 1);
  });

  group('migration of data saved by 1.5.0 (no You)', () {
    const oldJson =
        '{"people":[{"id":"a","name":"Asha"},{"id":"r","name":"Ravi"}],'
        '"splits":{"e1":{"paidBy":"a","shares":{"a":1,"r":2}}}}';

    test('You is added first, people and old splits are unchanged, and it is saved back', () async {
      SharedPreferences.setMockInitialValues({tripSplitKey('u', 't'): oldJson});
      final loaded = await repo.load(userId: 'u', tripId: 't');
      expect(loaded.people.map((p) => p.id), [youPersonId, 'a', 'r']);
      expect(loaded.people.first.name, 'You');
      final e1 = loaded.splits['e1']!;
      expect(e1.paidById, 'a');
      expect(e1.shares, {'a': 1.0, 'r': 2.0}); // You is not added to old expenses
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(tripSplitKey('u', 't')), contains('"id":"you"'));
      // A second load gives the same result.
      final again = await repo.load(userId: 'u', tripId: 't');
      expect(again.people, loaded.people);
      expect(again.splits['e1']!.shares, e1.shares);
    });

    test('a full old group of 12 keeps all 12 and gains You', () async {
      final people = [for (var i = 0; i < 12; i++) '{"id":"p$i","name":"N$i"}'].join(',');
      SharedPreferences.setMockInitialValues({tripSplitKey('u', 't'): '{"people":[$people],"splits":{}}'});
      final loaded = await repo.load(userId: 'u', tripId: 't');
      expect(loaded.people, hasLength(13));
      expect(loaded.people.first.isYou, isTrue);
    });

    test('old data with only splits and nothing else still loads', () async {
      SharedPreferences.setMockInitialValues({tripSplitKey('u', 't'): '{"people":[],"splits":{}}'});
      expect((await repo.load(userId: 'u', tripId: 't')).people, [SplitPerson.you]);
    });

    test('the group can add people after migration and You cannot be removed', () async {
      SharedPreferences.setMockInitialValues({tripSplitKey('u', 't'): oldJson});
      await add('Mina');
      var loaded = await repo.removePerson(userId: 'u', tripId: 't', personId: youPersonId);
      expect(loaded.people.map((p) => p.name), ['You', 'Asha', 'Ravi', 'Mina']);
      loaded = await repo.removePerson(userId: 'u', tripId: 't', personId: 'r');
      expect(loaded.people.first.isYou, isTrue);
    });

    test('You can pay and take part in a new split', () async {
      final s = await add('Asha');
      final a = s.people.last.id;
      final next = await repo.setSplit(
        userId: 'u',
        tripId: 't',
        expenseId: 'e',
        paidById: youPersonId,
        shares: {youPersonId: 1, a: 1},
      );
      expect(next.splits['e']!.paidById, youPersonId);
      expect(next.splits['e']!.shares.keys, [youPersonId, a]);
    });
  });
}
