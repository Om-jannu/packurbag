import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/trip_providers.dart';
import '../utils.dart';
import '../utils/trip_pick.dart';

const _maxTitleLength = 40;

/// Days since 1970-01-01 for a stored trip date's calendar day.
int epochDayOf(DateTime stored) => calendarDayOf(stored).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

/// Sends the next trip to the home-screen widget through the
/// `com.packurbag.app/widget` channel. The widget gets the trip title (cut
/// to 40 characters) and two day numbers, nothing else. Without a widget, or
/// off Android, every call does nothing.
class TripWidgetService {
  TripWidgetService({MethodChannel channel = const MethodChannel(widgetChannelName)}) : _channel = channel;

  static const widgetChannelName = 'com.packurbag.app/widget';

  final MethodChannel _channel;

  Future<void> sync(Trip? trip) async {
    if (trip == null) return clear();
    final title = trip.title.trim();
    await _call('update', {
      'title': title.length > _maxTitleLength ? title.substring(0, _maxTitleLength) : title,
      'startEpochDay': epochDayOf(trip.startDate),
      'endEpochDay': epochDayOf(trip.endDate),
    });
  }

  /// Forgets the trip and shows "Open Packurbag" (signed out).
  Future<void> clear() => _call('clear', null);

  Future<void> _call(String method, Object? arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Not Android (or a test without a handler): nothing to update.
    } on PlatformException catch (error) {
      if (kDebugMode) debugPrint('Widget update failed: ${error.code}');
    }
  }
}

final tripWidgetServiceProvider = Provider<TripWidgetService>((ref) => TripWidgetService());

/// Keeps the widget in step with the signed-in user's trips. Watched once from
/// the main screen. Signing out clears the widget (the auth notifier does it
/// too, so it also works when this provider is not alive).
final tripWidgetSyncProvider = Provider<void>((ref) {
  final userId = ref.watch(authProvider.select((auth) => auth.value?.id));
  final service = ref.read(tripWidgetServiceProvider);
  if (userId == null) return;
  void push(List<Trip>? trips) {
    if (trips == null) return;
    service.sync(currentOrNextTrip(trips, DateTime.now()));
  }

  ref.listen(tripsProvider(userId), (previous, next) => push(next.value), fireImmediately: true);
});
