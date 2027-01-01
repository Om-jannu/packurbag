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
    expect(loaded.people.map((p) => p.name), ['Asha', 'Ravi']);
    expect({for (final p in loaded.people) p.id}, hasLength(2));
  });

  test('blank and duplicate names are ignored, the 13th person is refused', () async {
    await add('  ');
    await add('Asha');
    await add('asha');
    expect((await repo.load(userId: 'u', tripId: 't')).people, hasLength(1));
    for (var i = 0; i < 20; i++) {
      await add('P$i');
    }
    expect((await repo.load(userId: 'u', tripId: 't')).people, hasLength(maxSplitPeople));
  });

  test('rename keeps the id and refuses a taken name', () async {
    final s = await add('Asha');
    await add('Ravi');
    final id = s.people.first.id;
    var next = await repo.renamePerson(userId: 'u', tripId: 't', personId: id, name: 'Ravi');
    expect(next.people.first.name, 'Asha');
    next = await repo.renamePerson(userId: 'u', tripId: 't', personId: id, name: 'Asha K');
    expect(next.people.first.name, 'Asha K');
    expect(next.people.first.id, id);
  });

  test('removing a person drops them from splits and deletes splits they paid', () async {
    await add('Asha');
    await add('Ravi');
    final s = await add('Mina');
    final [a, r, m] = s.people.map((p) => p.id).toList();
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e1', paidById: a, shares: {a: 1, r: 1, m: 1});
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e2', paidById: r, shares: {a: 1, r: 1});
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e3', paidById: a, shares: {r: 1});
    final next = await repo.removePerson(userId: 'u', tripId: 't', personId: r);
    expect(next.people.map((p) => p.id), [a, m]);
    expect(next.splits['e1']!.shares.keys, [a, m]);
    expect(next.splits.containsKey('e2'), isFalse); // Ravi paid
    expect(next.splits.containsKey('e3'), isFalse); // nobody left
  });

  test('setSplit validates payer, people and shares', () async {
    final s = await add('Asha');
    final a = s.people.single.id;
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
    final a = s.people.single.id;
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e1', paidById: a, shares: {a: 1});
    await repo.setSplit(userId: 'u', tripId: 't', expenseId: 'e2', paidById: a, shares: {a: 1});
    final next = await repo.pruneExpenses(userId: 'u', tripId: 't', existingExpenseIds: {'e2'});
    expect(next.splits.keys, ['e2']);
  });

  test('damaged saved data loads as empty', () async {
    SharedPreferences.setMockInitialValues({tripSplitKey('u', 't'): '{{{'});
    expect((await repo.load(userId: 'u', tripId: 't')).people, isEmpty);
  });

  test('deleteForTrip and deleteAllForUser only touch the right data', () async {
    await add('Asha', trip: 't1');
    await add('Asha', trip: 't2');
    await add('Asha', user: 'other', trip: 't1');
    await repo.deleteForTrip(userId: 'u', tripId: 't1');
    expect((await repo.load(userId: 'u', tripId: 't1')).people, isEmpty);
    expect((await repo.load(userId: 'u', tripId: 't2')).people, hasLength(1));
    await repo.deleteAllForUser(userId: 'u');
    expect((await repo.load(userId: 'u', tripId: 't2')).people, isEmpty);
    expect((await repo.load(userId: 'other', tripId: 't1')).people, hasLength(1));
  });
}
