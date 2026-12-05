import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/repositories/trips_cache_repository.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/itinerary_item.dart';
import 'package:packurbag/models/packing_item.dart';
import 'package:packurbag/models/trip.dart';

import '../helpers/fake_path_provider.dart';

Trip _trip(String id) => Trip(
      id: id,
      title: 'Goa',
      destination: 'Goa',
      startDate: DateTime.utc(2025, 1, 1),
      endDate: DateTime.utc(2025, 1, 5),
      budgetAmount: 1200.5,
      itinerary: [
        ItineraryItem(id: 'i1', text: 'Beach', date: DateTime.utc(2025, 1, 2), completed: true),
      ],
      packingItems: const [PackingItem(id: 'p1', text: 'Towel', packed: true)],
      expenses: [
        Expense(id: 'e1', title: 'Taxi', amount: 300, date: DateTime.utc(2025, 1, 1, 9, 30)),
      ],
    );

void main() {
  late FakePathProvider paths;
  late TripsCacheRepository cache;

  setUp(() {
    paths = installFakePathProvider();
    cache = TripsCacheRepository();
  });
  tearDown(() => paths.dispose());

  File fileFor(String userId) => File('${paths.documents.path}/trips_cache/$userId.json');

  test('keeps nested items and UTC dates through a save and read', () async {
    final savedAt = DateTime.utc(2025, 3, 1, 8);
    await cache.write('u1', [_trip('t1')], now: savedAt);

    final read = await cache.read('u1');

    expect(read, isNotNull);
    expect(read!.savedAt, savedAt);
    expect(read.trips, [_trip('t1')]);
    expect(read.trips.single.startDate.isUtc, isTrue);
    expect(read.trips.single.expenses.single.date, DateTime.utc(2025, 1, 1, 9, 30));
    expect(File('${fileFor('u1').path}.tmp').existsSync(), isFalse);
  });

  test('two saves started together leave the second list', () async {
    // E.g. two checklist items ticked quickly: neither save is awaited.
    final first = cache.write('u1', [_trip('t1'), _trip('t2'), _trip('t3')]);
    final second = cache.write('u1', [_trip('t1')]);
    await Future.wait([first, second]);
    final read = await cache.read('u1');
    expect(read, isNotNull);
    expect(read!.trips.map((t) => t.id), ['t1']);
    expect(File('${fileFor('u1').path}.tmp').existsSync(), isFalse);
  });

  test('deleting the account waits for a save already running', () async {
    final saving = cache.write('u1', [_trip('t1')]);
    await cache.deleteForUser(userId: 'u1');
    await saving;
    expect(fileFor('u1').existsSync(), isFalse);
    expect(await cache.read('u1'), isNull);
  });

  test("one account never reads another's copy", () async {
    await cache.write('u1', [_trip('t1')]);
    await cache.write('u2', [_trip('t2')]);

    expect((await cache.read('u1'))!.trips.single.id, 't1');
    expect((await cache.read('u2'))!.trips.single.id, 't2');
    expect(await cache.read('u3'), isNull);
  });

  test('a damaged file reads as missing and is deleted', () async {
    fileFor('u1')
      ..createSync(recursive: true)
      ..writeAsStringSync('{not json');

    expect(await cache.read('u1'), isNull);
    expect(fileFor('u1').existsSync(), isFalse);
  });

  test('a file whose inner user id differs is not shown', () async {
    await cache.write('u2', [_trip('t2')]);
    fileFor('u1')
      ..createSync(recursive: true)
      ..writeAsStringSync(fileFor('u2').readAsStringSync());
    final inner = jsonDecode(fileFor('u1').readAsStringSync()) as Map;
    expect(inner['userId'], 'u2');

    expect(await cache.read('u1'), isNull);
  });

  test('deleteForUser removes the file and later writes create nothing', () async {
    await cache.write('u1', [_trip('t1')]);

    await cache.deleteForUser(userId: 'u1');
    expect(fileFor('u1').existsSync(), isFalse);

    // A refresh that was still running when the account was deleted.
    await cache.write('u1', [_trip('t1')]);
    expect(fileFor('u1').existsSync(), isFalse);
    expect(await cache.read('u1'), isNull);
  });

  test('an id that could leave the folder writes nothing', () async {
    await cache.write('../u1', [_trip('t1')]);
    await cache.write('a/b', [_trip('t1')]);

    expect(Directory('${paths.documents.path}/trips_cache').existsSync(), isFalse);
    expect(File('${paths.documents.path}/u1.json').existsSync(), isFalse);
    expect(await cache.read('../u1'), isNull);
  });
}
