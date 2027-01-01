import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;

import 'time_zones.dart';

/// How the phone's time zone was found. Everything except [plugin] and
/// [alias] is a fallback the app should say out loud.
enum LocalTimeZoneSource {
  /// The plugin returned a name the time zone database knows.
  plugin,

  /// The plugin returned an older name for a zone (Android says
  /// `Asia/Calcutta`, the database says `Asia/Kolkata`). Same zone, so this
  /// is not a fallback.
  alias,

  /// The plugin failed or gave an unknown name, so a zone with the phone's
  /// current UTC offset was picked. The offset is right, the city may not be.
  offsetGuess,

  /// Nothing matched. UTC is used.
  utc,
}

class LocalTimeZone {
  const LocalTimeZone(this.name, this.source);

  /// A name the time zone database knows.
  final String name;
  final LocalTimeZoneSource source;

  bool get isFallback => source == LocalTimeZoneSource.offsetGuess || source == LocalTimeZoneSource.utc;

  @override
  String toString() => 'LocalTimeZone($name, ${source.name})';
}

/// Older zone names that Android (and other systems) still report. The
/// bundled `timezone` database only has the current names, so
/// `tz.getLocation('Asia/Calcutta')` throws. This was the cause of "This
/// phone's time zone could not be read" on an Indian phone in 1.5.0 and 1.6.0.
/// A test checks that every target exists in the database.
const Map<String, String> legacyTimeZoneAliases = {
  'Asia/Calcutta': 'Asia/Kolkata',
  'Asia/Saigon': 'Asia/Ho_Chi_Minh',
  'Asia/Katmandu': 'Asia/Kathmandu',
  'Asia/Rangoon': 'Asia/Yangon',
  'Asia/Dacca': 'Asia/Dhaka',
  'Asia/Thimbu': 'Asia/Thimphu',
  'Asia/Macao': 'Asia/Macau',
  'Asia/Ulan_Bator': 'Asia/Ulaanbaatar',
  'Asia/Istanbul': 'Europe/Istanbul',
  'Asia/Chongqing': 'Asia/Shanghai',
  'Asia/Kashgar': 'Asia/Urumqi',
  'Asia/Ujung_Pandang': 'Asia/Makassar',
  'Asia/Tel_Aviv': 'Asia/Jerusalem',
  'Europe/Kiev': 'Europe/Kyiv',
  'Atlantic/Faeroe': 'Atlantic/Faroe',
  'America/Buenos_Aires': 'America/Argentina/Buenos_Aires',
  'America/Indianapolis': 'America/Indiana/Indianapolis',
  'America/Godthab': 'America/Nuuk',
  'Australia/ACT': 'Australia/Sydney',
  'US/Pacific': 'America/Los_Angeles',
  'US/Mountain': 'America/Denver',
  'US/Central': 'America/Chicago',
  'US/Eastern': 'America/New_York',
};

/// The zone used first for a device region when its offset matches. Only
/// regions with one obvious zone, or a sensible default, are listed.
const Map<String, String> _regionZones = {
  'IN': 'Asia/Kolkata',
  'LK': 'Asia/Colombo',
  'NP': 'Asia/Kathmandu',
  'BD': 'Asia/Dhaka',
  'PK': 'Asia/Karachi',
  'AE': 'Asia/Dubai',
  'SA': 'Asia/Riyadh',
  'TH': 'Asia/Bangkok',
  'VN': 'Asia/Ho_Chi_Minh',
  'SG': 'Asia/Singapore',
  'MY': 'Asia/Kuala_Lumpur',
  'ID': 'Asia/Jakarta',
  'PH': 'Asia/Manila',
  'CN': 'Asia/Shanghai',
  'HK': 'Asia/Hong_Kong',
  'JP': 'Asia/Tokyo',
  'KR': 'Asia/Seoul',
  'AU': 'Australia/Sydney',
  'NZ': 'Pacific/Auckland',
  'GB': 'Europe/London',
  'IE': 'Europe/Dublin',
  'FR': 'Europe/Paris',
  'DE': 'Europe/Berlin',
  'ES': 'Europe/Madrid',
  'IT': 'Europe/Rome',
  'NL': 'Europe/Amsterdam',
  'CH': 'Europe/Zurich',
  'TR': 'Europe/Istanbul',
  'RU': 'Europe/Moscow',
  'EG': 'Africa/Cairo',
  'ZA': 'Africa/Johannesburg',
  'KE': 'Africa/Nairobi',
  'NG': 'Africa/Lagos',
  'BR': 'America/Sao_Paulo',
  'AR': 'America/Argentina/Buenos_Aires',
  'MX': 'America/Mexico_City',
  'CA': 'America/Toronto',
  'US': 'America/New_York',
};

/// Tried in this order when the region does not decide. After these, the
/// remaining matches are sorted by name so the answer never changes between runs.
const List<String> _preferredZones = [
  'Asia/Kolkata',
  'Asia/Dubai',
  'Europe/London',
  'Europe/Paris',
  'Europe/Berlin',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'Asia/Tokyo',
  'Asia/Singapore',
  'Asia/Bangkok',
  'Asia/Shanghai',
  'Australia/Sydney',
  'Pacific/Auckland',
  'America/Sao_Paulo',
  'Africa/Johannesburg',
  'Africa/Cairo',
];

const _utcNames = {'UTC', 'Etc/UTC', 'GMT', 'Etc/GMT', 'Zulu', 'Etc/Zulu', 'Universal', 'Etc/Universal'};

/// [name] as a name the database knows, or null. Follows [legacyTimeZoneAliases].
/// The second value says whether an alias was used.
(String, bool)? _known(String? name) {
  if (name == null) return null;
  final trimmed = name.trim();
  if (trimmed.isEmpty) return null;
  // The database has no plain "UTC" entry, but tz.UTC is always available and
  // phones set to UTC report exactly this.
  if (_utcNames.contains(trimmed)) return ('UTC', false);
  if (locationOrNull(trimmed) != null) return (trimmed, false);
  final alias = legacyTimeZoneAliases[trimmed];
  if (alias != null && locationOrNull(alias) != null) return (alias, true);
  return null;
}

/// Finds the phone's time zone. The chain is:
///
/// 1. [readPlugin] (the flutter_timezone name), if the database knows it, also
///    through [legacyTimeZoneAliases].
/// 2. A zone whose current UTC offset equals the phone's offset at [now].
///    A zone for the device [regionCode] wins, then a fixed list of common
///    zones, then the first name in alphabetical order.
/// 3. UTC.
///
/// Never throws. Every fallback is logged with [debugPrint].
Future<LocalTimeZone> resolveLocalTimeZone({
  required Future<String?> Function() readPlugin,
  DateTime Function()? now,
  String? regionCode,
}) async {
  String? raw;
  try {
    raw = await readPlugin();
  } on Object catch (error) {
    if (kDebugMode) debugPrint('Time zone: plugin failed (${error.runtimeType})');
  }
  final known = _known(raw);
  if (known != null) {
    return LocalTimeZone(known.$1, known.$2 ? LocalTimeZoneSource.alias : LocalTimeZoneSource.plugin);
  }
  if (kDebugMode && raw != null) debugPrint('Time zone: unknown name from plugin ($raw)');

  try {
    final guess = zoneMatchingOffset((now ?? DateTime.now)(), regionCode: regionCode);
    if (guess != null) {
      if (kDebugMode) debugPrint('Time zone: guessed $guess from the phone offset');
      return LocalTimeZone(guess, LocalTimeZoneSource.offsetGuess);
    }
  } on Object catch (error) {
    if (kDebugMode) debugPrint('Time zone: offset match failed (${error.runtimeType})');
  }
  if (kDebugMode) debugPrint('Time zone: falling back to UTC');
  return const LocalTimeZone('UTC', LocalTimeZoneSource.utc);
}

/// A zone whose UTC offset at [moment] equals [moment]'s own offset, or null
/// when the offset is zero with no region to decide (UTC is then the honest
/// answer) or nothing matches.
@visibleForTesting
String? zoneMatchingOffset(DateTime moment, {String? regionCode}) {
  ensureTimeZonesInitialised();
  final offset = moment.timeZoneOffset;
  final instant = moment.toUtc();
  bool matches(String name) {
    final location = locationOrNull(name);
    if (location == null) return false;
    return tz.TZDateTime.from(instant, location).timeZoneOffset == offset;
  }

  final region = regionCode == null ? null : _regionZones[regionCode.toUpperCase()];
  if (region != null && matches(region)) return region;
  if (offset == Duration.zero) return null;
  for (final name in _preferredZones) {
    if (matches(name)) return name;
  }
  final names = allTimeZoneNames();
  for (final name in names) {
    if (matches(name)) return name;
  }
  return null;
}
