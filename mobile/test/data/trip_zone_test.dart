import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/trip_zone.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

void main() {
  late TripZoneRepository repo;

  setUp(() {
    setUpStorage();
    repo = TripZoneRepository();
  });

  test('save and load round trip, per trip', () async {
    await repo.save(userId: 'u1', tripId: 't1', zone: 'Asia/Tokyo');
    await repo.save(userId: 'u1', tripId: 't2', zone: 'Europe/London');
    expect(await repo.load(userId: 'u1', tripId: 't1'), 'Asia/Tokyo');
    expect(await repo.load(userId: 'u1', tripId: 't2'), 'Europe/London');
    expect(await repo.load(userId: 'u2', tripId: 't1'), isNull);
  });

  test('an unknown zone name is not saved, and a bad saved name reads as none', () async {
    await repo.save(userId: 'u1', tripId: 't1', zone: 'Mars/Olympus');
    expect(await repo.load(userId: 'u1', tripId: 't1'), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(tripZoneKey('u1', 't1')), isFalse);
    await prefs.setString(tripZoneKey('u1', 't1'), 'Mars/Olympus');
    expect(await repo.load(userId: 'u1', tripId: 't1'), isNull);
  });

  test('deleteForTrip and deleteAllForUser', () async {
    await repo.save(userId: 'u1', tripId: 't1', zone: 'Asia/Tokyo');
    await repo.save(userId: 'u1', tripId: 't2', zone: 'Asia/Tokyo');
    await repo.save(userId: 'u2', tripId: 't1', zone: 'Asia/Tokyo');
    await repo.deleteForTrip(userId: 'u1', tripId: 't1');
    expect(await repo.load(userId: 'u1', tripId: 't1'), isNull);
    expect(await repo.load(userId: 'u1', tripId: 't2'), 'Asia/Tokyo');
    await repo.deleteAllForUser(userId: 'u1');
    expect(await repo.load(userId: 'u1', tripId: 't2'), isNull);
    expect(await repo.load(userId: 'u2', tripId: 't1'), 'Asia/Tokyo');
  });
}
