import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../utils/local_time_zone.dart';

/// What the flutter_timezone plugin says the phone's zone is (IANA), or null
/// when it cannot be read. It may be an older name the database lacks, so use
/// [localTimeZoneProvider] for the zone to work with. Tests override it.
final localTimeZoneNameProvider = Provider<Future<String?> Function()>(
  (ref) => readPluginTimeZoneName,
);

/// The current moment. Tests override it with a fixed clock.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The phone's time zone with the fallback chain applied, and how it was found.
final localTimeZoneProvider = Provider<Future<LocalTimeZone> Function()>(
  (ref) => () => resolveLocalTimeZone(
        readPlugin: ref.read(localTimeZoneNameProvider),
        now: ref.read(clockProvider),
        regionCode: deviceRegionCode(),
      ),
);

/// The plugin's zone name, or null when it cannot be read.
Future<String?> readPluginTimeZoneName() async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  } on Object catch (error) {
    if (kDebugMode) debugPrint('Time zone: flutter_timezone failed (${error.runtimeType})');
    return null;
  }
}

/// The region of the phone's language setting (for example `IN`), if any.
String? deviceRegionCode() => PlatformDispatcher.instance.locale.countryCode;
