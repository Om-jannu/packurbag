import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/local_time_zone.dart';
import 'package:packurbag/utils/time_zones.dart';

void main() {
  // 08:30 UTC on 1 March 2026. Offsets are given by the fake phone clocks below.
  final instant = DateTime.utc(2026, 3, 1, 8, 30);

  /// A DateTime whose [timeZoneOffset] is fixed, like a phone in another zone.
  DateTime Function() clockWithOffset(Duration offset) =>
      () => _OffsetClock(instant, offset);

  Future<String?> throwing() async => throw StateError('no plugin');

  test('a name the database knows is used as it is', () async {
    final zone = await resolveLocalTimeZone(readPlugin: () async => 'Asia/Tokyo');
    expect(zone.name, 'Asia/Tokyo');
    expect(zone.source, LocalTimeZoneSource.plugin);
    expect(zone.isFallback, isFalse);
  });

  test('Asia/Calcutta (what Android reports) becomes Asia/Kolkata and is not a fallback', () async {
    final zone = await resolveLocalTimeZone(readPlugin: () async => 'Asia/Calcutta');
    expect(zone.name, 'Asia/Kolkata');
    expect(zone.source, LocalTimeZoneSource.alias);
    expect(zone.isFallback, isFalse);
  });

  test('every alias points at a zone the database has, and no alias is itself in the database', () {
    ensureTimeZonesInitialised();
    legacyTimeZoneAliases.forEach((legacy, current) {
      expect(locationOrNull(current), isNotNull, reason: '$legacy -> $current');
      expect(locationOrNull(legacy), isNull, reason: '$legacy is already known, drop the alias');
    });
  });

  test('when the plugin throws, a zone with the phone offset is guessed', () async {
    final zone = await resolveLocalTimeZone(
      readPlugin: throwing,
      now: clockWithOffset(const Duration(hours: 5, minutes: 30)),
      regionCode: 'IN',
    );
    expect(zone.name, 'Asia/Kolkata');
    expect(zone.source, LocalTimeZoneSource.offsetGuess);
    expect(zone.isFallback, isTrue);
  });

  test('an unknown name from the plugin also falls back to the offset', () async {
    final zone = await resolveLocalTimeZone(
      readPlugin: () async => 'Mars/Olympus_Mons',
      now: clockWithOffset(const Duration(hours: 9)),
    );
    expect(zone.name, 'Asia/Tokyo');
    expect(zone.source, LocalTimeZoneSource.offsetGuess);
  });

  test('a null name from the plugin falls back to the offset', () async {
    final zone = await resolveLocalTimeZone(
      readPlugin: () async => null,
      now: clockWithOffset(const Duration(hours: 5, minutes: 30)),
    );
    expect(zone.name, 'Asia/Kolkata');
  });

  test('the device region wins over the common-zone list when its offset matches', () async {
    final zone = await resolveLocalTimeZone(
      readPlugin: throwing,
      now: clockWithOffset(const Duration(hours: 4)),
      regionCode: 'AE',
    );
    expect(zone.name, 'Asia/Dubai');
  });

  test('a region whose zone has another offset is ignored', () async {
    final zone = await resolveLocalTimeZone(
      readPlugin: throwing,
      now: clockWithOffset(const Duration(hours: 9)),
      regionCode: 'IN',
    );
    expect(zone.name, 'Asia/Tokyo');
  });

  test('the guess is stable and obeys daylight saving at the given moment', () async {
    // Europe/London is UTC+1 in July, UTC+0 in January.
    final july = await resolveLocalTimeZone(
      readPlugin: throwing,
      now: () => _OffsetClock(DateTime.utc(2026, 7, 1, 12), const Duration(hours: 1)),
      regionCode: 'GB',
    );
    expect(july.name, 'Europe/London');
    final january = await resolveLocalTimeZone(
      readPlugin: throwing,
      now: () => _OffsetClock(DateTime.utc(2026, 1, 1, 12), Duration.zero),
      regionCode: 'GB',
    );
    expect(january.name, 'Europe/London');
    final odd = await resolveLocalTimeZone(readPlugin: throwing, now: clockWithOffset(const Duration(hours: 3, minutes: 30)));
    expect(odd.name, 'Asia/Tehran');
  });

  test('UTC is used only when the offset is zero with no region, or nothing matches', () async {
    final zero = await resolveLocalTimeZone(readPlugin: throwing, now: clockWithOffset(Duration.zero));
    expect(zero.name, 'UTC');
    expect(zero.source, LocalTimeZoneSource.utc);
    expect(zero.isFallback, isTrue);
    final odd = await resolveLocalTimeZone(readPlugin: throwing, now: clockWithOffset(const Duration(hours: 5, minutes: 17)));
    expect(odd.name, 'UTC');
    expect(odd.source, LocalTimeZoneSource.utc);
  });

  // Regression guard. The Dart code must keep reading the plugin through
  // TimezoneInfo.identifier, and the alias table must stay wired in. The
  // release R8 rules must not be needed for this plugin: it is registered by
  // GeneratedPluginRegistrant and uses no reflection.
  group('regression guard', () {
    test('the only place that calls the plugin reads .identifier', () {
      final source = File('lib/providers/time_zone_providers.dart').readAsStringSync();
      expect(source, contains('FlutterTimezone.getLocalTimezone()).identifier'));
    });

    test('nothing outside the helper maps the plugin name to a location directly', () {
      for (final path in ['lib/services/notification_service.dart', 'lib/screens/time_zone_screen.dart']) {
        final source = File(path).readAsStringSync();
        expect(source, isNot(contains('getLocalTimezone')), reason: path);
        expect(source, isNot(contains('tz.getLocation(await')), reason: path);
      }
    });

    test('the plugin ships no reflection, so proguard-rules.pro needs no rule for it', () {
      final rules = File('android/app/proguard-rules.pro').readAsStringSync();
      expect(rules, isNot(contains('flutter_timezone')));
    });
  });
}

/// A moment with a chosen UTC offset, as seen by `DateTime.timeZoneOffset`.
class _OffsetClock implements DateTime {
  _OffsetClock(this._instant, this._offset);
  final DateTime _instant;
  final Duration _offset;

  @override
  Duration get timeZoneOffset => _offset;
  @override
  DateTime toUtc() => _instant;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}
