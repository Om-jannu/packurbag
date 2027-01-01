import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/trip_pick.dart';

Trip trip(String id, DateTime start, DateTime end) => Trip(
      id: id,
      title: id,
      destination: id,
      startDate: start,
      endDate: end,
    );

void main() {
  final today = DateTime(2026, 5, 10, 18, 30);

  test('no trips gives null', () {
    expect(currentOrNextTrip(const [], today), isNull);
  });

  test('only finished trips give null', () {
    final past = trip('past', DateTime.utc(2026, 4, 1), DateTime.utc(2026, 4, 9));
    expect(currentOrNextTrip([past], today), isNull);
  });

  test('an ongoing trip wins over a later one', () {
    final ongoing = trip('ongoing', DateTime.utc(2026, 5, 8), DateTime.utc(2026, 5, 12));
    final later = trip('later', DateTime.utc(2026, 6, 1), DateTime.utc(2026, 6, 5));
    expect(currentOrNextTrip([later, ongoing], today)!.id, 'ongoing');
  });

  test('otherwise the soonest upcoming trip, whatever the list order', () {
    final a = trip('a', DateTime.utc(2026, 7, 1), DateTime.utc(2026, 7, 5));
    final b = trip('b', DateTime.utc(2026, 6, 1), DateTime.utc(2026, 6, 5));
    expect(currentOrNextTrip([a, b], today)!.id, 'b');
  });

  test('a trip still counts on its last day, and not the day after', () {
    final ends = trip('ends', DateTime.utc(2026, 5, 5), DateTime.utc(2026, 5, 10));
    expect(currentOrNextTrip([ends], today)!.id, 'ends');
    expect(currentOrNextTrip([ends], DateTime(2026, 5, 11, 0, 5)), isNull);
  });

  test('a trip starting today counts', () {
    final starts = trip('starts', DateTime.utc(2026, 5, 10), DateTime.utc(2026, 5, 14));
    expect(currentOrNextTrip([starts], today)!.id, 'starts');
  });
}
