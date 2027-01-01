import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

/// The phone's own time zone name (IANA), or null when it cannot be read.
/// Tests override it.
final localTimeZoneNameProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    try {
      return (await FlutterTimezone.getLocalTimezone()).identifier;
    } on Object {
      return null;
    }
  },
);

/// The current moment. Tests override it with a fixed clock.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
