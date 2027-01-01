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

  test('blank and duplicate names are ignored, the 51st person is refused', () async {
    await add('  ');
    await add('Asha');
    await add('asha');
    expect((await repo.load(userId: 'u', tripId: 't')).addedCount, 1);
    await add('you');
    expect((await repo.load(userId: 'u', tripId: 't')).addedCount, 1);
    for (var i = 0; i < 55; i++) {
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

  test('removing a person keeps past expenses intact and hides them as former', () async {
    await add('Asha');
    await add('Ravi');
    final s = await add('Mina');
    final [_, a, r, m] = s.people.map((p) => p.id).toList();
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e1', paidById: a, shares: {a: 1, r: 1, m: 1});
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e2', paidById: r, shares: {a: 1, r: 1});
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e3', paidById: a, shares: {r: 1});
    final next = await repo.removePerson(userId: 'u', tripId: 't', personId: r);
    expect(next.people.map((p) => p.id), [youPersonId, a, m]);
    expect(next.former.map((p) => p.name), ['Ravi']);
    expect(next.splits['e1']!.shares.keys, [a, r, m]);
    expect(next.splits['e2']!.paidById, r);
    expect(next.splits['e3']!.shares.keys, [r]);
    expect(next.addedCount, 2);
    // Survives a reload.
    final loaded = await repo.load(userId: 'u', tripId: 't');
    expect(loaded.former.single.id, r);
    expect(loaded.splits, hasLength(3));
    expect(loaded.person(r)!.name, 'Ravi');
  });

  test('an expense with a removed payer and sharer can be saved again unchanged', () async {
    await add('Asha');
    final s = await add('Ravi');
    final [_, a, r] = s.people.map((p) => p.id).toList();
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e1', paidById: r, shares: {a: 1, r: 2});
    await repo.removePerson(userId: 'u', tripId: 't', personId: r);
    final next = await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e1', paidById: r, shares: {a: 1, r: 2});
    expect(next.splits['e1']!.paidById, r);
    expect(next.splits['e1']!.shares, {a: 1.0, r: 2.0});
  });

  test('removing a person in no expense leaves no trace; re-adding a former person restores them', () async {
    await add('Asha');
    final s = await add('Ravi');
    final [_, a, r] = s.people.map((p) => p.id).toList();
    var next = await repo.removePerson(userId: 'u', tripId: 't', personId: a);
    expect(next.former, isEmpty);
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e1', paidById: r, shares: {r: 1});
    next = await repo.removePerson(userId: 'u', tripId: 't', personId: r);
    expect(next.former.single.id, r);
    final again = await repo.addPeople(userId: 'u', tripId: 't', names: ['ravi']);
    expect(again.split.former, isEmpty);
    expect(again.split.people.last.id, r);
    expect(again.split.splits['e1']!.paidById, r);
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

  group('addPeople', () {
    test('adds several at once, skipping blanks and repeats in any letter case', () async {
      final r = await repo.addPeople(
        userId: 'u',
        tripId: 't',
        names: ['Asha', ' ', 'asha', 'Ravi', 'Meena'],
      );
      expect(r.added, 3);
      expect(r.people.map((p) => p.name), ['Asha', 'Ravi', 'Meena']);
      expect((await repo.load(userId: 'u', tripId: 't')).people.map((p) => p.name), ['You', 'Asha', 'Ravi', 'Meena']);
    });

    test('a name already in the group is returned, not added again', () async {
      await add('Asha');
      final r = await repo.addPeople(userId: 'u', tripId: 't', names: ['ASHA', 'Ravi', 'you']);
      expect(r.added, 1);
      expect(r.skippedExisting, 2);
      expect(r.people.map((p) => p.name), ['Asha', 'Ravi', 'You']);
      expect((await repo.load(userId: 'u', tripId: 't')).addedCount, 2);
    });

    test('stops at the cap and counts what did not fit', () async {
      await repo.addPeople(userId: 'u', tripId: 't', names: [for (var i = 0; i < 48; i++) 'P$i']);
      final r = await repo.addPeople(userId: 'u', tripId: 't', names: ['A', 'B', 'C', 'P1']);
      expect(r.added, 2);
      expect(r.skippedForLimit, 1);
      expect(r.skippedExisting, 1);
      expect(r.split.addedCount, maxSplitPeople);
      // Nothing more can be added, and nothing is written again.
      final again = await repo.addPeople(userId: 'u', tripId: 't', names: ['Z']);
      expect(again.added, 0);
      expect(again.split.addedCount, maxSplitPeople);
    });

    test('ids are unique across a big bulk add', () async {
      final r = await repo.addPeople(userId: 'u', tripId: 't', names: [for (var i = 0; i < 50; i++) 'P$i']);
      expect({for (final p in r.split.people) p.id}, hasLength(51));
    });
  });

  test('people of an old saved split (12 people) keep their expenses after adding more', () async {
    final people = [for (var i = 0; i < 12; i++) '{"id":"p$i","name":"N$i"}'].join(',');
    SharedPreferences.setMockInitialValues({
      tripSplitKey('u', 't'):
          '{"people":[$people],"splits":{"e":{"paidBy":"p0","shares":{"p0":1,"p1":1}}}}',
    });
    final r = await repo.addPeople(userId: 'u', tripId: 't', names: ['New1', 'New2']);
    expect(r.split.addedCount, 14);
    expect(r.split.splits['e']!.shares, {'p0': 1.0, 'p1': 1.0});
  });
}
