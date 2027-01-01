import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Loads the bundled time zone database once. The notification service also
/// loads it; this lets screens use zones without depending on that service
/// having started. No network is involved: the data ships with the app.
void ensureTimeZonesInitialised() {
  if (tz.timeZoneDatabase.locations.isEmpty) tzdata.initializeTimeZones();
}

/// The zone called [name], or null when the database has no such name.
tz.Location? locationOrNull(String name) {
  ensureTimeZonesInitialised();
  try {
    return tz.getLocation(name);
  } on Object {
    return null;
  }
}

/// Every zone name the database knows, sorted, for the manual picker.
List<String> allTimeZoneNames() {
  ensureTimeZonesInitialised();
  return tz.timeZoneDatabase.locations.keys.where((n) => n.contains('/')).toList()..sort();
}
