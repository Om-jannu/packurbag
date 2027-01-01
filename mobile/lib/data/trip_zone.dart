import 'package:shared_preferences/shared_preferences.dart';

import '../utils/time_zones.dart';

String tripZoneKey(String userId, String tripId) => 'tripZone_${userId}_$tripId';

/// The destination time zone a user picked for a trip, as an IANA name. On
/// this phone only.
class TripZoneRepository {
  /// The saved zone name, or null when none is saved or the name is unknown.
  Future<String?> load({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(tripZoneKey(userId, tripId));
    if (name == null || locationOrNull(name) == null) return null;
    return name;
  }

  Future<void> save({required String userId, required String tripId, required String zone}) async {
    if (locationOrNull(zone) == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(tripZoneKey(userId, tripId), zone);
  }

  Future<void> deleteForTrip({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(tripZoneKey(userId, tripId));
  }

  Future<void> deleteAllForUser({required String userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = 'tripZone_${userId}_';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await prefs.remove(key);
    }
  }
}
