import '../models/trip.dart';
import '../utils.dart';

/// The trip happening today, else the soonest one still ahead. Days are
/// compared as calendar days, so a trip still counts on its last day. The
/// same rule as the "next trip" card on the home screen.
Trip? currentOrNextTrip(List<Trip> trips, DateTime today) {
  final day = todayDate(today);
  final candidates = trips.where((t) => !calendarDayOf(t.endDate).isBefore(day)).toList()
    ..sort((a, b) => a.startDate.compareTo(b.startDate));
  return candidates.isEmpty ? null : candidates.first;
}
