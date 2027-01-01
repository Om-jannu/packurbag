import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../data/repositories/check_in_repository.dart';
import '../models/travel_document.dart';
import '../providers/time_zone_providers.dart';
import '../utils/local_time_zone.dart';
import '../utils/time_zones.dart';
import '../utils.dart';

// Local reminders only: everything is scheduled on the phone and nothing is
// sent to a server. A document reminder says the entry's title and its expiry
// date and nothing else (no notes, no photo, no document number).

/// The lead times offered for a document reminder, in days.
const documentReminderLeadChoices = [7, 14, 30, 60, 90];
const defaultDocumentReminderLeadDays = 30;

/// The reminder fires at this hour, local time.
const documentReminderHour = 9;

/// Document reminder ids live in [documentIdBase, documentIdBase + 2^30), so
/// they never collide with other kinds of notification and can be cancelled
/// as a group.
const documentIdBase = 0x40000000;
const _documentIdMask = 0x3FFFFFFF;

/// A stable id for a document, the same on every launch (String.hashCode is
/// not stable across runs, so this is FNV-1a over the UTF-16 code units).
int documentNotificationId(String documentId) {
  var hash = 0x811C9DC5;
  for (final unit in documentId.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return documentIdBase + (hash & _documentIdMask);
}

bool isDocumentNotificationId(int id) => id >= documentIdBase && id <= documentIdBase + _documentIdMask;

/// Budget alert ids live in [budgetIdBase, budgetIdBase + 2^28): one per trip,
/// so a second alert for the same trip replaces the first on screen. The range
/// stays below the check-in ids (0x20000001 and up).
const budgetIdBase = 0x10000000;
const _budgetIdMask = 0x0FFFFFFF;
const budgetAlertChannelId = 'budget_alerts';

int budgetNotificationId(String tripId) {
  var hash = 0x811C9DC5;
  for (final unit in tripId.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return budgetIdBase + (hash & _budgetIdMask);
}

bool isBudgetNotificationId(int id) => id >= budgetIdBase && id <= budgetIdBase + _budgetIdMask;

/// Split request notices live in [splitRequestIdBase, + 2^28). They are
/// fired only while the app is open (after a foreground refresh); nothing
/// here runs in the background.
const splitRequestIdBase = 0x30000000;
const _splitRequestIdMask = 0x0FFFFFFF;
const splitRequestChannelId = 'split_requests';

int splitRequestNotificationId(String requestId) {
  var hash = 0x811C9DC5;
  for (final unit in requestId.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return splitRequestIdBase + (hash & _splitRequestIdMask);
}

bool isSplitRequestNotificationId(int id) =>
    id >= splitRequestIdBase && id <= splitRequestIdBase + _splitRequestIdMask;

/// The text of a budget alert: trip title and the two amounts, nothing else.
({String title, String body}) budgetAlertText({
  required String tripTitle,
  required int percent,
  required double spent,
  required double budget,
  required String currency,
  required bool partial,
}) {
  final fmt = NumberFormat('#,##0.##');
  final title = percent >= 100 ? 'Trip budget reached' : 'Trip budget $percent% used';
  final body = '$tripTitle: ${fmt.format(spent)} of ${fmt.format(budget)} $currency'
      '${partial ? ' (some currencies not counted)' : ''}';
  return (title: title, body: body);
}

/// When the reminder for [expiry] (a calendar day) with [leadDays] should
/// fire, or null when there is nothing left to remind about.
///
/// It is 09:00 local on `expiry - leadDays`. If that moment has passed but the
/// document has not expired yet, it is the next 09:00 that is not after the
/// expiry day. A document that expired earlier than today gets none.
tz.TZDateTime? documentReminderTime({
  required DateTime expiry,
  required int leadDays,
  required tz.TZDateTime now,
}) {
  final location = now.location;
  final day = calendarDayOf(expiry);
  final today = DateTime.utc(now.year, now.month, now.day);
  if (day.isBefore(today)) return null;
  // The tz constructor normalises day underflow across months and years, and
  // picks the right UTC offset for that date, so DST changes are handled.
  final due = tz.TZDateTime(location, day.year, day.month, day.day - leadDays, documentReminderHour);
  if (due.isAfter(now)) return due;
  var next = tz.TZDateTime(location, now.year, now.month, now.day, documentReminderHour);
  if (!next.isAfter(now)) {
    next = tz.TZDateTime(location, now.year, now.month, now.day + 1, documentReminderHour);
  }
  final nextDay = DateTime.utc(next.year, next.month, next.day);
  return nextDay.isAfter(day) ? null : next;
}

String documentReminderBody(TravelDocument document, DateTime expiry) =>
    '${document.title} expires on ${DateFormat('d MMM yyyy').format(calendarDayOf(expiry))}';

/// A tap on a notification or on one of its buttons.
class NotificationTap {
  const NotificationTap({this.id, this.actionId, this.payload});

  final int? id;
  final String? actionId;
  final String? payload;
}

/// One of the two safety check-in notifications, described without the
/// plugin so tests can check it.
class CheckInNotification {
  const CheckInNotification({
    required this.id,
    required this.channelId,
    required this.title,
    required this.body,
    required this.when,
    required this.exact,
    required this.isAlert,
    this.payload,
  });

  final int id;
  final String channelId;
  final String title;
  final String body;
  final tz.TZDateTime when;

  /// Exact (`exactAllowWhileIdle`) or inexact (`inexactAllowWhileIdle`).
  final bool exact;

  /// True for the loud full-screen alert at the deadline, false for the
  /// reminder before it (which carries the "I'm OK" button).
  final bool isAlert;
  final String? payload;
}

const checkInReminderChannelId = 'checkin_reminder';
const checkInAlarmChannelId = 'checkin_alarm';

/// Shortest and longest check-in, in minutes.
const checkInMinMinutes = 5;
const checkInMaxMinutes = 720;
const checkInPresetMinutes = [15, 30, 60];

/// How long before the deadline the reminder comes: 5 minutes, or 2 for a
/// timer under 15 minutes.
int checkInReminderLeadMinutes(int minutes) => minutes < 15 ? 2 : 5;

/// What [NotificationService.startCheckIn] did.
enum CheckInStartOutcome { started, notificationsBlocked, invalidMinutes, failed }

class CheckInStartResult {
  const CheckInStartResult(this.outcome, {this.exact = false, this.fullScreenAllowed});

  final CheckInStartOutcome outcome;

  /// True when the alerts were scheduled as exact alarms; false when Android
  /// may deliver them a few minutes late.
  final bool exact;

  /// Whether the full-screen alert permission is known to be granted. Null
  /// when it was not asked about.
  final bool? fullScreenAllowed;

  bool get started => outcome == CheckInStartOutcome.started;
}

/// What the service needs from the notification plugin, so tests can use a fake.
abstract class NotificationBackend {
  /// [onTap] gets taps on a notification or a button that opens the app (or
  /// that arrive while it runs).
  Future<void> initialize({required void Function(NotificationTap tap) onTap});

  /// The notification that launched the app from a closed state, if any.
  Future<NotificationTap?> launchTap();
  Future<bool> canScheduleExact();

  /// Opens the system page for exact alarms. True when allowed afterwards.
  Future<bool> requestExactAlarms();

  /// Asks for the full-screen intent permission (Android 14+ settings page).
  Future<bool> requestFullScreenIntent();
  Future<void> scheduleCheckIn(CheckInNotification notification);

  /// Asks for the Android 13+ notification permission. True when granted (or
  /// not needed on this Android version).
  Future<bool> requestPermission();
  Future<bool> areEnabled();
  Future<List<int>> pendingIds();

  /// Ids of notifications currently shown in the shade.
  Future<List<int>> activeIds();
  Future<void> cancel(int id);

  /// Shows a notification now (budget alerts).
  Future<void> show({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required bool private,
  });
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
  });
}

/// For fakes that only care about document reminders: the check-in parts of
/// [NotificationBackend] do nothing.
@visibleForTesting
mixin NoCheckInBackend {
  Future<NotificationTap?> launchTap() async => null;
  Future<bool> canScheduleExact() async => false;
  Future<bool> requestExactAlarms() async => false;
  Future<bool> requestFullScreenIntent() async => false;
  Future<void> scheduleCheckIn(CheckInNotification notification) async {}
  Future<List<int>> activeIds() async => const [];
  Future<void> show({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required bool private,
  }) async {}
}

class PluginNotificationBackend implements NotificationBackend {
  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> initialize({required void Function(NotificationTap tap) onTap}) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/launcher_icon'),
      ),
      onDidReceiveNotificationResponse: (response) => onTap(
        NotificationTap(
          id: response.id,
          actionId: response.actionId,
          payload: response.payload,
        ),
      ),
      onDidReceiveBackgroundNotificationResponse: checkInBackgroundHandler,
    );
  }

  @override
  Future<NotificationTap?> launchTap() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    final response = details?.notificationResponse;
    if (details == null || !details.didNotificationLaunchApp || response == null) return null;
    return NotificationTap(
      id: response.id,
      actionId: response.actionId,
      payload: response.payload,
    );
  }

  @override
  Future<bool> canScheduleExact() async => await _android?.canScheduleExactNotifications() ?? false;

  @override
  Future<bool> requestExactAlarms() async => await _android?.requestExactAlarmsPermission() ?? false;

  @override
  Future<bool> requestFullScreenIntent() async =>
      await _android?.requestFullScreenIntentPermission() ?? false;

  @override
  Future<void> scheduleCheckIn(CheckInNotification n) {
    final details = n.isAlert
        ? AndroidNotificationDetails(
            n.channelId,
            'Missed safety check-in',
            channelDescription: 'Loud alert that opens the SOS countdown when a check-in is missed',
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            sound: const UriAndroidNotificationSound('content://settings/system/alarm_alert'),
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
            fullScreenIntent: true,
            ongoing: true,
            autoCancel: false,
            // FLAG_INSISTENT: the sound repeats until the notification is
            // opened or times out.
            additionalFlags: Int32List.fromList([4]),
            timeoutAfter: 10 * 60 * 1000,
            visibility: NotificationVisibility.public,
          )
        : AndroidNotificationDetails(
            n.channelId,
            'Safety check-in',
            channelDescription: 'Asks you to confirm you are OK before a check-in runs out',
            importance: Importance.high,
            priority: Priority.high,
            actions: const [
              AndroidNotificationAction(checkInOkActionId, "I'm OK"),
            ],
          );
    return _plugin.zonedSchedule(
      id: n.id,
      title: n.title,
      body: n.body,
      scheduledDate: n.when,
      payload: n.payload,
      notificationDetails: NotificationDetails(android: details),
      androidScheduleMode: n.exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<bool> requestPermission() async =>
      await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<bool> areEnabled() async => await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<List<int>> pendingIds() async =>
      [for (final request in await _plugin.pendingNotificationRequests()) request.id];

  @override
  Future<List<int>> activeIds() async =>
      [for (final n in await _plugin.getActiveNotifications()) ?n.id];

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> show({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required bool private,
  }) {
    return _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'Tells you when a trip has used most of its budget',
          visibility: private ? NotificationVisibility.private : NotificationVisibility.public,
        ),
      ),
    );
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
  }) {
    return _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'doc_expiry',
          'Document expiry',
          channelDescription: 'Reminders before a travel document expires',
        ),
      ),
      // Inexact on purpose: a document reminder may arrive a little late, and
      // this needs no exact-alarm permission. The plugin's boot receiver
      // schedules it again after a restart.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}

/// Schedules the document expiry reminders. Android only: on web and other
/// platforms every call quietly does nothing.
class NotificationService {
  NotificationService({
    NotificationBackend? backend,
    CheckInRepository? checkIns,
    tz.TZDateTime Function()? now,
    Future<String?> Function()? localTimeZone,
    bool? supported,
  })  : _backend = backend ?? PluginNotificationBackend(),
        _checkIns = checkIns ?? CheckInRepository(),
        _now = now,
        _localTimeZone = localTimeZone ?? readPluginTimeZoneName,
        _supported = supported ?? (!kIsWeb && Platform.isAndroid);


  final NotificationBackend _backend;
  final CheckInRepository _checkIns;
  final Future<String?> Function() _localTimeZone;
  final tz.TZDateTime Function()? _now;
  final bool _supported;
  Future<void>? _init;

  /// Called when the user opens the missed-check-in alert. The app root sets
  /// it to ask the main screen to open the SOS screen (with its countdown).
  void Function()? onSosRequested;

  tz.TZDateTime _current() => _now?.call() ?? tz.TZDateTime.now(tz.local);

  /// Sets up the plugin and the phone's time zone. Safe to call repeatedly;
  /// a failure leaves reminders off instead of breaking the app.
  Future<void> init() {
    if (!_supported) return Future.value();
    return _init ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      tzdata.initializeTimeZones();
      // Same lookup and fallback chain as the time zone screen. Reminders at
      // a fixed local hour use this zone.
      final zone = await resolveLocalTimeZone(
        readPlugin: _localTimeZone,
        now: _now,
        regionCode: deviceRegionCode(),
      );
      tz.setLocalLocation(locationOrNull(zone.name) ?? tz.UTC);
      await _backend.initialize(onTap: _handleTap);
    } on Object catch (error) {
      _init = null;
      if (kDebugMode) debugPrint('Notifications unavailable: ${error.runtimeType}');
    }
  }

  /// Asks for the notification permission. Call it only when the user sets a
  /// reminder. Returns whether notifications can be shown.
  Future<bool> requestPermissionIfNeeded() async {
    if (!_supported) return false;
    await init();
    try {
      if (await _backend.areEnabled()) return true;
      return await _backend.requestPermission();
    } on Object {
      return false;
    }
  }

  Future<bool> areNotificationsEnabled() async {
    if (!_supported) return false;
    await init();
    try {
      return await _backend.areEnabled();
    } on Object {
      return false;
    }
  }

  /// Replaces every document reminder with the ones [documents] ask for.
  Future<void> rescheduleDocumentReminders(List<TravelDocument> documents) async {
    if (!_supported) return;
    await init();
    try {
      await _cancelDocumentReminders();
      final now = _current();
      for (final document in documents) {
        final expiry = document.expiryDate;
        final lead = document.reminderLeadDays;
        if (expiry == null || lead == null) continue;
        final when = documentReminderTime(expiry: expiry, leadDays: lead, now: now);
        if (when == null) continue;
        await _backend.schedule(
          id: documentNotificationId(document.id),
          title: 'Document expiring soon',
          body: documentReminderBody(document, expiry),
          when: when,
        );
      }
    } on Object catch (error) {
      // Reminders are a convenience; never fail a save because of them.
      if (kDebugMode) debugPrint('Could not schedule reminders: ${error.runtimeType}');
    }
  }

  /// Removes every document reminder (account deletion).
  Future<void> cancelAllDocumentReminders() async {
    if (!_supported) return;
    await init();
    try {
      await _cancelDocumentReminders();
    } on Object {
      // Nothing to do if the plugin is unavailable.
    }
  }

  /// Shows the 80% or 100% budget alert for a trip. The text holds the trip
  /// title and the two amounts only, and is marked private so the amounts do
  /// not show on a locked screen. Returns false when it could not be shown.
  Future<bool> showBudgetAlert({
    required String tripId,
    required String tripTitle,
    required int percent,
    required double spent,
    required double budget,
    required String currency,
    required bool partial,
  }) async {
    if (!_supported) return false;
    await init();
    try {
      final text = budgetAlertText(
        tripTitle: tripTitle,
        percent: percent,
        spent: spent,
        budget: budget,
        currency: currency,
        partial: partial,
      );
      await _backend.show(
        id: budgetNotificationId(tripId),
        channelId: budgetAlertChannelId,
        channelName: 'Budget alerts',
        title: text.title,
        body: text.body,
        private: true,
      );
      return true;
    } on Object catch (error) {
      if (kDebugMode) debugPrint('Could not show the budget alert: ${error.runtimeType}');
      return false;
    }
  }

  /// Shows a notice about a split request. The text holds a name and an
  /// amount only, and is marked private so it stays off a locked screen.
  /// One id per request, so a newer notice replaces the older one.
  Future<bool> showSplitRequestNotice({
    required String requestId,
    required String title,
    required String body,
  }) async {
    if (!_supported) return false;
    await init();
    try {
      await _backend.show(
        id: splitRequestNotificationId(requestId),
        channelId: splitRequestChannelId,
        channelName: 'Payment requests',
        title: title,
        body: body,
        private: true,
      );
      return true;
    } on Object catch (error) {
      if (kDebugMode) debugPrint('Could not show the payment request notice: ${error.runtimeType}');
      return false;
    }
  }

  /// Removes shown payment request notices (account deletion).
  Future<void> cancelAllSplitRequestNotices() async {
    if (!_supported) return;
    await init();
    try {
      for (final id in await _backend.activeIds()) {
        if (isSplitRequestNotificationId(id)) await _backend.cancel(id);
      }
    } on Object {
      // Nothing to do if the plugin is unavailable.
    }
  }

  /// Removes shown budget alerts (account deletion).
  Future<void> cancelAllBudgetAlerts() async {
    if (!_supported) return;
    await init();
    try {
      for (final id in await _backend.activeIds()) {
        if (isBudgetNotificationId(id)) await _backend.cancel(id);
      }
    } on Object {
      // Nothing to do if the plugin is unavailable.
    }
  }

  // ---- Safety check-in ----------------------------------------------------
  //
  // Nothing here calls, texts or contacts anyone. A missed check-in only opens
  // the app on the SOS screen, whose own countdown and slide to cancel apply.

  Future<void> _handleTap(NotificationTap tap) async {
    try {
      final confirmed = await confirmCheckInFromTap(
        notificationId: tap.id,
        actionId: tap.actionId,
        repository: _checkIns,
        cancel: _cancelQuietly,
      );
      if (confirmed) return;
      if (tap.payload == checkInAlertPayload || tap.id == checkInAlertId) {
        await _markAlerted();
        // Stop the insistent alarm; the SOS countdown takes over.
        await _cancelCheckInNotifications();
        onSosRequested?.call();
      }
    } on Object catch (error) {
      if (kDebugMode) debugPrint('Could not handle a notification tap: ${error.runtimeType}');
    }
  }

  Future<void> _cancelQuietly(int id) async {
    try {
      await _backend.cancel(id);
    } on Object {
      // Nothing to cancel if the plugin is unavailable.
    }
  }

  Future<void> _markAlerted() async {
    final state = await _checkIns.load();
    if (state != null && state.status == CheckInStatus.active) {
      await _checkIns.save(state.withStatus(CheckInStatus.alerted));
    }
  }

  /// Handles the notification that launched the app (cold start). Call once
  /// after start-up.
  Future<void> handleLaunchTap() async {
    if (!_supported) return;
    await init();
    try {
      final tap = await _backend.launchTap();
      if (tap != null) await _handleTap(tap);
    } on Object {
      // No launch details: nothing to do.
    }
  }

  /// The saved check-in, or null.
  Future<CheckInState?> currentCheckIn() => _checkIns.load();

  /// Whether exact alarms are allowed, so the screen can explain before asking.
  Future<bool> canScheduleExactAlarms() async {
    if (!_supported) return false;
    await init();
    try {
      return await _backend.canScheduleExact();
    } on Object {
      return false;
    }
  }

  /// Starts a check-in of [minutes] (5 to 720). The notification permission is
  /// required: a timer that cannot alert would be unsafe, so without it
  /// nothing starts. With [askAlarmPermissions] the exact-alarm and
  /// full-screen pages are offered first.
  Future<CheckInStartResult> startCheckIn(int minutes, {bool askAlarmPermissions = false}) async {
    if (minutes < checkInMinMinutes || minutes > checkInMaxMinutes) {
      return const CheckInStartResult(CheckInStartOutcome.invalidMinutes);
    }
    final now = _current();
    return _scheduleCheckIn(
      deadline: now.add(Duration(minutes: minutes)),
      started: now,
      minutes: minutes,
      askAlarmPermissions: askAlarmPermissions,
    );
  }

  /// Moves the deadline of the running check-in later by [minutes].
  Future<CheckInStartResult> extendCheckIn(int minutes) async {
    final state = await _checkIns.load();
    if (state == null || state.status != CheckInStatus.active) {
      return const CheckInStartResult(CheckInStartOutcome.failed);
    }
    final deadline = tz.TZDateTime.from(state.deadline, _current().location).add(Duration(minutes: minutes));
    final total = deadline.difference(state.started).inMinutes;
    if (total > checkInMaxMinutes) return const CheckInStartResult(CheckInStartOutcome.invalidMinutes);
    return _scheduleCheckIn(
      deadline: deadline,
      started: tz.TZDateTime.from(state.started, _current().location),
      minutes: total,
      askAlarmPermissions: false,
    );
  }

  Future<CheckInStartResult> _scheduleCheckIn({
    required tz.TZDateTime deadline,
    required tz.TZDateTime started,
    required int minutes,
    required bool askAlarmPermissions,
  }) async {
    if (!_supported) return const CheckInStartResult(CheckInStartOutcome.failed);
    await init();
    try {
      if (!await requestPermissionIfNeeded()) {
        return const CheckInStartResult(CheckInStartOutcome.notificationsBlocked);
      }
      bool? fullScreen;
      var exact = await _backend.canScheduleExact();
      if (askAlarmPermissions) {
        if (!exact) exact = await _backend.requestExactAlarms();
        fullScreen = await _backend.requestFullScreenIntent();
      }
      await _cancelCheckInNotifications();
      final remaining = deadline.difference(_current()).inMinutes;
      final lead = checkInReminderLeadMinutes(minutes);
      final reminderAt = deadline.subtract(Duration(minutes: lead));
      if (remaining > lead && reminderAt.isAfter(_current())) {
        await _backend.scheduleCheckIn(CheckInNotification(
          id: checkInReminderId,
          channelId: checkInReminderChannelId,
          title: 'Safety check-in',
          body: "Confirm you're OK within $lead minutes.",
          when: reminderAt,
          exact: exact,
          isAlert: false,
        ));
      }
      await _backend.scheduleCheckIn(CheckInNotification(
        id: checkInAlertId,
        channelId: checkInAlarmChannelId,
        title: 'Check-in missed',
        body: "Opening SOS countdown. Slide to cancel if you're fine.",
        when: deadline,
        exact: exact,
        isAlert: true,
        payload: checkInAlertPayload,
      ));
      await _checkIns.save(CheckInState(
        deadline: deadline,
        started: started,
        minutes: minutes,
        status: CheckInStatus.active,
      ));
      return CheckInStartResult(CheckInStartOutcome.started, exact: exact, fullScreenAllowed: fullScreen);
    } on Object catch (error) {
      await _cancelCheckInNotifications();
      if (kDebugMode) debugPrint('Could not start the check-in: ${error.runtimeType}');
      return const CheckInStartResult(CheckInStartOutcome.failed);
    }
  }

  /// "I'm OK": stops the alerts and records the check-in as confirmed.
  Future<void> confirmCheckIn() async {
    await _cancelCheckInNotifications();
    final state = await _checkIns.load();
    if (state != null) await _checkIns.save(state.withStatus(CheckInStatus.confirmed));
  }

  /// Stops the alerts and forgets the check-in.
  Future<void> cancelCheckIn() async {
    await _cancelCheckInNotifications();
    await _checkIns.clear();
  }

  /// True once when a check-in ran out while the app was not able to show it
  /// (phone off, alarm delayed): the caller then opens the SOS screen. The
  /// check-in becomes "alerted" so this does not repeat.
  Future<bool> consumeMissedCheckIn() async {
    final state = await _checkIns.load();
    if (state == null || state.status != CheckInStatus.active) return false;
    if (_current().isBefore(tz.TZDateTime.from(state.deadline, _current().location))) return false;
    await _checkIns.save(state.withStatus(CheckInStatus.alerted));
    await _cancelCheckInNotifications();
    return true;
  }

  Future<void> _cancelCheckInNotifications() async {
    await _cancelQuietly(checkInReminderId);
    await _cancelQuietly(checkInAlertId);
  }

  Future<void> _cancelDocumentReminders() async {
    for (final id in await _backend.pendingIds()) {
      if (isDocumentNotificationId(id)) await _backend.cancel(id);
    }
  }
}

/// Runs when "I'm OK" is pressed on the reminder while the app is closed.
/// Top level and free of UI and Riverpod, because the plugin runs it in a
/// background isolate. It never calls or texts anyone.
@pragma('vm:entry-point')
Future<void> checkInBackgroundHandler(NotificationResponse response) async {
  final plugin = FlutterLocalNotificationsPlugin();
  await confirmCheckInFromTap(
    notificationId: response.id,
    actionId: response.actionId,
    repository: CheckInRepository(),
    cancel: (id) => plugin.cancel(id: id),
  );
}
