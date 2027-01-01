import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/repositories/check_in_repository.dart';
import 'package:packurbag/models/travel_document.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../helpers/fake_api.dart';

class _Scheduled {
  _Scheduled(this.id, this.title, this.body, this.when);
  final int id;
  final String title;
  final String body;
  final tz.TZDateTime when;
}

class _FakeBackend implements NotificationBackend {
  final scheduled = <_Scheduled>[];
  final cancelled = <int>[];
  final pending = <int>[];
  var enabled = true;
  var permissionAnswer = true;
  var permissionAsked = 0;
  var initialized = 0;

  final checkIns = <CheckInNotification>[];
  void Function(NotificationTap tap)? onTap;
  NotificationTap? launch;
  var exactAllowed = true;
  var exactGranted = false;
  var exactAsked = 0;
  var fullScreenAsked = 0;

  @override
  Future<void> initialize({required void Function(NotificationTap tap) onTap}) async {
    initialized++;
    this.onTap = onTap;
  }

  @override
  Future<NotificationTap?> launchTap() async => launch;

  @override
  Future<bool> canScheduleExact() async => exactAllowed;

  @override
  Future<bool> requestExactAlarms() async {
    exactAsked++;
    exactAllowed = exactGranted;
    return exactGranted;
  }

  @override
  Future<bool> requestFullScreenIntent() async {
    fullScreenAsked++;
    return true;
  }

  @override
  Future<void> scheduleCheckIn(CheckInNotification notification) async => checkIns.add(notification);

  @override
  Future<bool> requestPermission() async {
    permissionAsked++;
    enabled = permissionAnswer;
    return permissionAnswer;
  }

  @override
  Future<bool> areEnabled() async => enabled;

  @override
  Future<List<int>> pendingIds() async => List.of(pending);
  final active = <int>[];
  final shown = <({int id, String channelId, String title, String body, bool private})>[];
  @override
  Future<List<int>> activeIds() async => List.of(active);
  @override
  Future<void> show({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required bool private,
  }) async =>
      shown.add((id: id, channelId: channelId, title: title, body: body, private: private));

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
  }) async {
    scheduled.add(_Scheduled(id, title, body, when));
  }
}

TravelDocument doc(String id, String title, DateTime? expiry, int? lead, {String notes = ''}) =>
    TravelDocument(
      id: id,
      tripId: 't1',
      title: title,
      notes: notes,
      imagePaths: const ['/secret/photo.jpg.enc'],
      expiryDate: expiry,
      reminderLeadDays: lead,
    );

void main() {
  tzdata.initializeTimeZones();

  final ny = tz.getLocation('America/New_York');
  final kolkata = tz.getLocation('Asia/Kolkata');

  group('documentReminderTime', () {
    test('is 09:00 local, lead days before the expiry', () {
      final now = tz.TZDateTime(kolkata, 2030, 1, 1, 12);
      final when = documentReminderTime(expiry: DateTime.utc(2030, 3, 12), leadDays: 30, now: now)!;
      expect(when, tz.TZDateTime(kolkata, 2030, 2, 10, 9));
    });

    test('crosses a month and year boundary', () {
      final now = tz.TZDateTime(kolkata, 2030, 1, 1, 12);
      final when = documentReminderTime(expiry: DateTime.utc(2031, 1, 10), leadDays: 30, now: now)!;
      expect(when, tz.TZDateTime(kolkata, 2030, 12, 11, 9));
    });

    test('when the lead time has passed but the document is still valid, uses the next 09:00', () {
      final now = tz.TZDateTime(kolkata, 2030, 3, 5, 14);
      final when = documentReminderTime(expiry: DateTime.utc(2030, 3, 12), leadDays: 30, now: now)!;
      expect(when, tz.TZDateTime(kolkata, 2030, 3, 6, 9));
    });

    test('when it is before 09:00 on the day, fires that morning', () {
      final now = tz.TZDateTime(kolkata, 2030, 3, 5, 7);
      final when = documentReminderTime(expiry: DateTime.utc(2030, 3, 12), leadDays: 30, now: now)!;
      expect(when, tz.TZDateTime(kolkata, 2030, 3, 5, 9));
    });

    test('an expired document gets none', () {
      final now = tz.TZDateTime(kolkata, 2030, 3, 13, 7);
      expect(documentReminderTime(expiry: DateTime.utc(2030, 3, 12), leadDays: 30, now: now), isNull);
    });

    test('expiring today after 09:00 gets none, because tomorrow is too late', () {
      final now = tz.TZDateTime(kolkata, 2030, 3, 12, 10);
      expect(documentReminderTime(expiry: DateTime.utc(2030, 3, 12), leadDays: 30, now: now), isNull);
    });

    test('expiring today before 09:00 fires this morning', () {
      final now = tz.TZDateTime(kolkata, 2030, 3, 12, 6);
      expect(
        documentReminderTime(expiry: DateTime.utc(2030, 3, 12), leadDays: 30, now: now),
        tz.TZDateTime(kolkata, 2030, 3, 12, 9),
      );
    });

    test('stays at 09:00 local across a daylight saving change', () {
      // US clocks go forward on 10 Mar 2030: 30 days before 12 Apr is 13 Mar (EDT),
      // while 60 days before is 11 Feb (EST).
      final now = tz.TZDateTime(ny, 2030, 1, 1, 12);
      final summer = documentReminderTime(expiry: DateTime.utc(2030, 4, 12), leadDays: 30, now: now)!;
      final winter = documentReminderTime(expiry: DateTime.utc(2030, 4, 12), leadDays: 60, now: now)!;
      expect(summer.hour, 9);
      expect(winter.hour, 9);
      expect(summer.timeZoneOffset, const Duration(hours: -4));
      expect(winter.timeZoneOffset, const Duration(hours: -5));
    });

    test('crossing the change on the day itself keeps 09:00', () {
      final now = tz.TZDateTime(ny, 2030, 3, 1, 12);
      final when = documentReminderTime(expiry: DateTime.utc(2030, 3, 11), leadDays: 1, now: now)!;
      expect(when, tz.TZDateTime(ny, 2030, 3, 10, 9));
      expect(when.hour, 9);
    });
  });

  group('documentNotificationId', () {
    test('is stable for a document and differs between documents', () {
      expect(documentNotificationId('1712000000000000'), documentNotificationId('1712000000000000'));
      expect(documentNotificationId('a'), isNot(documentNotificationId('b')));
    });

    test('always lies in the reserved document range, below 2^31', () {
      for (final id in ['a', '1712345678901234', 'ü', '', 'x' * 500]) {
        final value = documentNotificationId(id);
        expect(isDocumentNotificationId(value), isTrue, reason: id);
        expect(value, lessThan(0x80000000));
      }
    });

    test('a known value stays the same between releases', () {
      expect(documentNotificationId('d1'), 1209865190);
    });
  });

  group('NotificationService', () {
    late _FakeBackend backend;
    late NotificationService service;
    final fixedNow = tz.TZDateTime(kolkata, 2030, 1, 1, 12);

    setUp(() {
      backend = _FakeBackend();
      service = NotificationService(backend: backend, now: () => fixedNow, supported: true);
    });

    test('schedules only the title and the date, never notes or photos', () async {
      await service.rescheduleDocumentReminders([
        doc('a', 'Passport', DateTime.utc(2030, 3, 12), 30, notes: 'number X1234567'),
      ]);
      final n = backend.scheduled.single;
      expect(n.title, 'Document expiring soon');
      expect(n.body, 'Passport expires on 12 Mar 2030');
      expect(n.body, isNot(contains('X1234567')));
      expect(n.body, isNot(contains('photo')));
      expect(n.when, tz.TZDateTime(kolkata, 2030, 2, 10, 9));
      expect(n.id, documentNotificationId('a'));
    });

    test('reminders use the phone zone even when Android reports the old name Asia/Calcutta', () async {
      final real = NotificationService(
        backend: backend,
        localTimeZone: () async => 'Asia/Calcutta',
        supported: true,
      );
      await real.rescheduleDocumentReminders([doc('a', 'Passport', DateTime.utc(2099, 3, 12), 30)]);
      final when = backend.scheduled.single.when;
      expect(when.location.name, 'Asia/Kolkata');
      expect(when.hour, 9);
      expect(when.timeZoneOffset, const Duration(hours: 5, minutes: 30));
    });
    test('a zone name the plugin gives as is, is used for the 09:00 reminder', () async {
      final real = NotificationService(
        backend: backend,
        localTimeZone: () async => 'America/New_York',
        supported: true,
      );
      await real.rescheduleDocumentReminders([doc('a', 'Passport', DateTime.utc(2099, 1, 12), 30)]);
      final when = backend.scheduled.single.when;
      expect(when.location.name, 'America/New_York');
      expect(when.hour, 9);
    });
    test('a failing zone lookup never stops reminders from being scheduled', () async {
      final real = NotificationService(
        backend: backend,
        localTimeZone: () async => throw StateError('no plugin'),
        supported: true,
      );
      await real.rescheduleDocumentReminders([doc('a', 'Passport', DateTime.utc(2099, 3, 12), 30)]);
      expect(backend.scheduled, hasLength(1));
      expect(backend.scheduled.single.when.hour, 9);
    });
    test('skips documents with no expiry, no reminder, or already expired', () async {
      await service.rescheduleDocumentReminders([
        doc('a', 'No expiry', null, null),
        doc('b', 'No reminder', DateTime.utc(2030, 3, 12), null),
        doc('c', 'Expired', DateTime.utc(2029, 12, 31), 30),
        doc('d', 'Fine', DateTime.utc(2031, 1, 1), 30),
      ]);
      expect(backend.scheduled.map((n) => n.id), [documentNotificationId('d')]);
    });

    test('cancels earlier document reminders first, and only those', () async {
      final mine = documentNotificationId('old');
      backend.pending.addAll([mine, 7, 1000]);
      await service.rescheduleDocumentReminders([]);
      expect(backend.cancelled, [mine]);
    });

    test('cancelAllDocumentReminders cancels the document range only', () async {
      final mine = documentNotificationId('x');
      backend.pending.addAll([mine, 5]);
      await service.cancelAllDocumentReminders();
      expect(backend.cancelled, [mine]);
    });

    test('a failing plugin never throws into the caller', () async {
      final failing = NotificationService(
        backend: _ThrowingBackend(),
        now: () => fixedNow,
        supported: true,
      );
      await failing.rescheduleDocumentReminders([doc('a', 'Passport', DateTime.utc(2031, 1, 1), 30)]);
      expect(await failing.requestPermissionIfNeeded(), isFalse);
    });

    test('asks for permission only when notifications are off', () async {
      expect(await service.requestPermissionIfNeeded(), isTrue);
      expect(backend.permissionAsked, 0);
      backend.enabled = false;
      backend.permissionAnswer = false;
      expect(await service.requestPermissionIfNeeded(), isFalse);
      expect(backend.permissionAsked, 1);
    });

    test('does nothing on a platform without notifications', () async {
      final unsupported = NotificationService(backend: backend, now: () => fixedNow, supported: false);
      await unsupported.rescheduleDocumentReminders([doc('a', 'Passport', DateTime.utc(2031, 1, 1), 30)]);
      expect(await unsupported.requestPermissionIfNeeded(), isFalse);
      expect(backend.scheduled, isEmpty);
      expect(backend.initialized, 0);
    });
  });

  group('budget alerts', () {
    final fixedNow = tz.TZDateTime(kolkata, 2030, 1, 1, 12);
    late _FakeBackend backend;
    late NotificationService service;
    setUp(() {
      backend = _FakeBackend();
      service = NotificationService(backend: backend, now: () => fixedNow, supported: true);
    });

    test('ids stay in the budget range and are stable per trip', () {
      final id = budgetNotificationId('trip-1');
      expect(isBudgetNotificationId(id), isTrue);
      expect(id, budgetNotificationId('trip-1'));
      expect(isDocumentNotificationId(id), isFalse);
      expect(id, isNot(checkInReminderId));
      expect(id, lessThan(checkInReminderId));
      expect(id, isNot(budgetNotificationId('trip-2')));
    });

    test('shows a private notification on the budget channel with only title and amounts', () async {
      final shown = await service.showBudgetAlert(
        tripId: 't1',
        tripTitle: 'Goa',
        percent: 80,
        spent: 8000,
        budget: 10000,
        currency: 'INR',
        partial: false,
      );
      expect(shown, isTrue);
      final n = backend.shown.single;
      expect(n.channelId, 'budget_alerts');
      expect(n.private, isTrue);
      expect(n.title, 'Trip budget 80% used');
      expect(n.body, 'Goa: 8,000 of 10,000 INR');
    });

    test('100 percent title and partial note', () {
      final text = budgetAlertText(
        tripTitle: 'Goa',
        percent: 100,
        spent: 10500.5,
        budget: 10000,
        currency: 'INR',
        partial: true,
      );
      expect(text.title, 'Trip budget reached');
      expect(text.body, 'Goa: 10,500.5 of 10,000 INR (some currencies not counted)');
    });

    test('unsupported platform shows nothing', () async {
      final off = NotificationService(backend: backend, now: () => fixedNow, supported: false);
      expect(
        await off.showBudgetAlert(
          tripId: 't',
          tripTitle: 'x',
          percent: 80,
          spent: 1,
          budget: 1,
          currency: 'INR',
          partial: false,
        ),
        isFalse,
      );
      expect(backend.shown, isEmpty);
    });

    test('cancelAllBudgetAlerts removes only budget notifications', () async {
      final budgetId = budgetNotificationId('t1');
      backend.active.addAll([budgetId, documentNotificationId('d1'), checkInAlertId]);
      await service.cancelAllBudgetAlerts();
      expect(backend.cancelled, [budgetId]);
    });
  });

  group('split request notices', () {
    final fixedNow = tz.TZDateTime(kolkata, 2030, 1, 1, 12);
    late _FakeBackend backend;
    late NotificationService service;
    setUp(() {
      backend = _FakeBackend();
      service = NotificationService(backend: backend, now: () => fixedNow, supported: true);
    });

    test('ids stay in their own range, stable per request', () {
      final id = splitRequestNotificationId('0123456789abcdef01234567');
      expect(isSplitRequestNotificationId(id), isTrue);
      expect(id, splitRequestNotificationId('0123456789abcdef01234567'));
      expect(id, isNot(splitRequestNotificationId('0123456789abcdef01234568')));
      expect(isBudgetNotificationId(id), isFalse);
      expect(isDocumentNotificationId(id), isFalse);
      expect(id, greaterThan(budgetIdBase + 0x0FFFFFFF));
      expect(id, greaterThan(checkInReminderId));
      expect(id, greaterThan(checkInAlertId));
      expect(id, lessThan(documentIdBase));
    });

    test('shows a private notification on the split_requests channel', () async {
      final shown = await service.showSplitRequestNotice(
        requestId: 'r1',
        title: 'Payment request from Asha',
        body: 'INR 1,250.00',
      );
      expect(shown, isTrue);
      final n = backend.shown.single;
      expect(n.channelId, 'split_requests');
      expect(n.private, isTrue);
      expect(n.title, 'Payment request from Asha');
      expect(n.body, 'INR 1,250.00');
    });

    test('unsupported platform shows nothing', () async {
      final off = NotificationService(backend: backend, now: () => fixedNow, supported: false);
      expect(await off.showSplitRequestNotice(requestId: 'r', title: 't', body: 'b'), isFalse);
      expect(backend.shown, isEmpty);
    });

    test('cancelAllSplitRequestNotices removes only payment request notices', () async {
      final id = splitRequestNotificationId('r1');
      backend.active.addAll([id, budgetNotificationId('t1'), documentNotificationId('d1')]);
      await service.cancelAllSplitRequestNotices();
      expect(backend.cancelled, [id]);
    });
  });

  group('safety check-in', () {
    late _FakeBackend backend;
    late NotificationService service;
    var now = tz.TZDateTime(kolkata, 2030, 1, 1, 12);
    setUp(() {
      setUpStorage();
      now = tz.TZDateTime(kolkata, 2030, 1, 1, 12);
      backend = _FakeBackend();
      service = NotificationService(backend: backend, now: () => now, supported: true);
    });

    test('schedules a reminder 5 minutes before and an alert at the deadline', () async {
      final result = await service.startCheckIn(30);
      expect(result.started, isTrue);
      expect(result.exact, isTrue);
      final reminder = backend.checkIns.firstWhere((n) => n.id == checkInReminderId);
      final alert = backend.checkIns.firstWhere((n) => n.id == checkInAlertId);
      expect(reminder.when, now.add(const Duration(minutes: 25)));
      expect(reminder.channelId, 'checkin_reminder');
      expect(reminder.isAlert, isFalse);
      expect(reminder.title, 'Safety check-in');
      expect(reminder.body, "Confirm you're OK within 5 minutes.");
      expect(alert.when, now.add(const Duration(minutes: 30)));
      expect(alert.channelId, 'checkin_alarm');
      expect(alert.isAlert, isTrue);
      expect(alert.title, 'Check-in missed');
      expect(alert.body, "Opening SOS countdown. Slide to cancel if you're fine.");
      expect(alert.payload, 'sos');
      expect(reminder.id, isNot(alert.id));
    });

    test('a timer under 15 minutes has a 2 minute lead', () async {
      await service.startCheckIn(10);
      final reminder = backend.checkIns.firstWhere((n) => n.id == checkInReminderId);
      expect(reminder.when, now.add(const Duration(minutes: 8)));
      expect(reminder.body, "Confirm you're OK within 2 minutes.");
      expect(checkInReminderLeadMinutes(14), 2);
      expect(checkInReminderLeadMinutes(15), 5);
    });

    test('rejects minutes outside 5 to 720 and schedules nothing', () async {
      for (final minutes in [0, 4, 721]) {
        final result = await service.startCheckIn(minutes);
        expect(result.outcome, CheckInStartOutcome.invalidMinutes);
      }
      expect(backend.checkIns, isEmpty);
      expect((await service.startCheckIn(5)).started, isTrue);
      expect((await service.startCheckIn(720)).started, isTrue);
    });

    test('uses exact alarms when allowed and inexact when not', () async {
      await service.startCheckIn(30);
      expect(backend.checkIns.every((n) => n.exact), isTrue);
      backend.checkIns.clear();
      backend.exactAllowed = false;
      final result = await service.startCheckIn(30);
      expect(result.exact, isFalse);
      expect(backend.checkIns.every((n) => !n.exact), isTrue);
      expect(backend.exactAsked, 0);
    });

    test('asks for exact alarms and full-screen only when told to', () async {
      backend.exactAllowed = false;
      backend.exactGranted = true;
      final result = await service.startCheckIn(30, askAlarmPermissions: true);
      expect(backend.exactAsked, 1);
      expect(backend.fullScreenAsked, 1);
      expect(result.exact, isTrue);
      expect(result.fullScreenAllowed, isTrue);
    });

    test('without the notification permission nothing is scheduled', () async {
      backend.enabled = false;
      backend.permissionAnswer = false;
      final result = await service.startCheckIn(30);
      expect(result.outcome, CheckInStartOutcome.notificationsBlocked);
      expect(backend.checkIns, isEmpty);
      expect(await service.currentCheckIn(), isNull);
    });

    test('state is saved as active; confirming cancels both and marks confirmed', () async {
      await service.startCheckIn(30);
      final state = (await service.currentCheckIn())!;
      expect(state.status, CheckInStatus.active);
      expect(state.minutes, 30);
      expect(state.deadline.millisecondsSinceEpoch, now.add(const Duration(minutes: 30)).millisecondsSinceEpoch);
      await service.confirmCheckIn();
      expect(backend.cancelled, containsAll([checkInReminderId, checkInAlertId]));
      expect((await service.currentCheckIn())!.status, CheckInStatus.confirmed);
    });

    test('cancelCheckIn forgets the check-in', () async {
      await service.startCheckIn(30);
      await service.cancelCheckIn();
      expect(await service.currentCheckIn(), isNull);
    });

    test('adding 15 minutes moves the deadline and reschedules', () async {
      await service.startCheckIn(30);
      backend.checkIns.clear();
      await service.extendCheckIn(15);
      final alert = backend.checkIns.firstWhere((n) => n.id == checkInAlertId);
      expect(alert.when, now.add(const Duration(minutes: 45)));
      expect(
        (await service.currentCheckIn())!.deadline.millisecondsSinceEpoch,
        now.add(const Duration(minutes: 45)).millisecondsSinceEpoch,
      );
    });

    test('tapping the alert marks it alerted and asks for the SOS screen once', () async {
      var requests = 0;
      service.onSosRequested = () => requests++;
      await service.startCheckIn(30);
      backend.onTap!(const NotificationTap(id: checkInAlertId, payload: 'sos'));
      await pumpEventQueue();
      expect(requests, 1);
      expect((await service.currentCheckIn())!.status, CheckInStatus.alerted);
      // The alarm stops ringing once the SOS countdown opens.
      expect(backend.cancelled, containsAll([checkInAlertId, checkInReminderId]));
    });

    test('the "I\'m OK" action confirms and never asks for the SOS screen', () async {
      var requests = 0;
      service.onSosRequested = () => requests++;
      await service.startCheckIn(30);
      backend.onTap!(const NotificationTap(id: checkInReminderId, actionId: checkInOkActionId));
      await pumpEventQueue();
      expect(requests, 0);
      expect((await service.currentCheckIn())!.status, CheckInStatus.confirmed);
      expect(backend.cancelled, contains(checkInAlertId));
    });

    test('a launch from the alert is handled at start-up', () async {
      var requests = 0;
      service.onSosRequested = () => requests++;
      await service.startCheckIn(30);
      backend.launch = const NotificationTap(id: checkInAlertId, payload: 'sos');
      await service.handleLaunchTap();
      expect(requests, 1);
    });

    test('a deadline that passed while the app was closed opens SOS once', () async {
      await service.startCheckIn(30);
      expect(await service.consumeMissedCheckIn(), isFalse);
      now = now.add(const Duration(minutes: 31));
      expect(await service.consumeMissedCheckIn(), isTrue);
      expect(await service.consumeMissedCheckIn(), isFalse);
      expect((await service.currentCheckIn())!.status, CheckInStatus.alerted);
    });

    test('a confirmed check-in is not reported as missed', () async {
      await service.startCheckIn(30);
      await service.confirmCheckIn();
      now = now.add(const Duration(hours: 2));
      expect(await service.consumeMissedCheckIn(), isFalse);
    });
  });
}

class _ThrowingBackend extends _FakeBackend {
  @override
  Future<List<int>> pendingIds() => throw StateError('boom');

  @override
  Future<bool> areEnabled() => throw StateError('boom');
}
