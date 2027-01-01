import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/split_request.dart';
import 'package:packurbag/services/split_request_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/split_request_fixtures.dart';

void main() {
  final now = DateTime.utc(2030, 1, 1, 12);

  List<SplitRequestNotice> notices(List<SplitRequest> requests, String userId,
          [Map<String, String> seen = const {}]) =>
      noticesFor(requests: requests, seen: seen, userId: userId, now: now);

  group('noticesFor', () {
    test('a new incoming request notifies the payer with a name and an amount only', () {
      final n = notices([makeRequest()], 'u2').single;
      expect(n.title, 'Payment request from asha');
      expect(n.body, 'INR 1,250.00');
      expect(n.requestId, '0123456789abcdef01234567');
    });

    test('never notifies the requester about their own new request', () {
      expect(notices([makeRequest()], 'u1'), isEmpty);
    });

    test('"I paid" notifies the requester, and only to check before confirming', () {
      final r = makeRequest(status: 'paid_claimed', events: [
        {'status': 'pending', 'by': 'requester', 'at': '2030-01-01T09:00:00.000Z'},
        {'status': 'paid_claimed', 'by': 'payer', 'at': '2030-01-01T10:00:00.000Z'},
      ]);
      final n = notices([r], 'u1').single;
      expect(n.title, 'bob says they paid');
      expect(n.body, 'Check your bank or UPI app before confirming');
      expect(notices([r], 'u2'), isEmpty);
    });

    test('a confirmation notifies the payer', () {
      final r = makeRequest(status: 'confirmed', events: [
        {'status': 'pending', 'by': 'requester', 'at': '2030-01-01T09:00:00.000Z'},
        {'status': 'confirmed', 'by': 'requester', 'at': '2030-01-01T10:00:00.000Z'},
      ]);
      expect(notices([r], 'u2').single.title, 'asha confirmed your payment');
      expect(notices([r], 'u1'), isEmpty);
    });

    test('a decline notifies the requester and a cancel notifies the payer', () {
      final declined = makeRequest(status: 'declined', events: [
        {'status': 'pending', 'by': 'requester', 'at': '2030-01-01T09:00:00.000Z'},
        {'status': 'declined', 'by': 'payer', 'at': '2030-01-01T10:00:00.000Z'},
      ]);
      expect(notices([declined], 'u1').single.title, 'bob declined your request');
      expect(notices([declined], 'u2'), isEmpty);
      final cancelled = makeRequest(status: 'cancelled', events: [
        {'status': 'pending', 'by': 'requester', 'at': '2030-01-01T09:00:00.000Z'},
        {'status': 'cancelled', 'by': 'requester', 'at': '2030-01-01T10:00:00.000Z'},
      ]);
      expect(notices([cancelled], 'u2').single.title, 'asha cancelled a request');
      expect(notices([cancelled], 'u1'), isEmpty);
    });

    test('expired, unknown and other people\'s requests give nothing', () {
      expect(notices([makeRequest(status: 'expired')], 'u2'), isEmpty);
      expect(notices([makeRequest(status: 'on_hold')], 'u2'), isEmpty);
      expect(notices([makeRequest()], 'u3'), isEmpty);
    });

    test('a status that was already shown is not shown again', () {
      expect(notices([makeRequest()], 'u2', {'0123456789abcdef01234567': 'pending'}), isEmpty);
      expect(notices([makeRequest()], 'u2', {'0123456789abcdef01234567': 'paidClaimed'}), hasLength(1));
    });

    test('old history gets no notice', () {
      final old = makeRequest(updatedAt: '2029-12-01T10:00:00.000Z');
      expect(notices([old], 'u2'), isEmpty);
    });
  });

  group('SplitRequestSeenStore', () {
    test('keeps at most 200 entries, newest last, and is removed per user', () async {
      setUpStorage();
      final store = SplitRequestSeenStore();
      await store.save('u1', {for (var i = 0; i < 250; i++) 'r$i': 'pending'});
      final seen = await store.load('u1');
      expect(seen, hasLength(200));
      expect(seen.containsKey('r249'), isTrue);
      expect(seen.containsKey('r49'), isFalse);
      await store.save('u2', {'x': 'pending'});
      await store.deleteAllForUser('u1');
      expect(await store.load('u1'), isEmpty);
      expect(await store.load('u2'), {'x': 'pending'});
    });

    test('ignores damaged data', () async {
      setUpStorage(prefs: {SplitRequestSeenStore.key('u1'): 'not json'});
      expect(await SplitRequestSeenStore().load('u1'), isEmpty);
      SharedPreferences.setMockInitialValues({SplitRequestSeenStore.key('u1'): jsonEncode([1, 2])});
      expect(await SplitRequestSeenStore().load('u1'), isEmpty);
    });
  });

  group('SplitRequestNotifier', () {
    late RecordingNotifications notifications;
    late SplitRequestNotifier notifier;

    setUp(() {
      setUpStorage();
      notifications = RecordingNotifications();
      notifier = SplitRequestNotifier(
        notifications: notifications,
        store: SplitRequestSeenStore(),
        clock: () => now,
      );
    });

    test('shows a notice once; a second refresh of the same status shows nothing', () async {
      await notifier.process('u2', [makeRequest()]);
      expect(notifications.notices, hasLength(1));
      expect(notifications.notices.single.title, 'Payment request from asha');
      await notifier.process('u2', [makeRequest()]);
      expect(notifications.notices, hasLength(1));
    });

    test('shows a new notice when the status changes', () async {
      await notifier.process('u1', [makeRequest()]);
      expect(notifications.notices, isEmpty);
      await notifier.process('u1', [
        makeRequest(status: 'paid_claimed', events: [
          {'status': 'pending', 'by': 'requester', 'at': '2030-01-01T09:00:00.000Z'},
          {'status': 'paid_claimed', 'by': 'payer', 'at': '2030-01-01T10:00:00.000Z'},
        ]),
      ]);
      expect(notifications.notices.single.title, 'bob says they paid');
    });

    test('your own action is marked seen and never announced', () async {
      // The payer says "I paid"; the list then returns paid_claimed for them.
      final claimed = makeRequest(status: 'paid_claimed', events: [
        {'status': 'pending', 'by': 'requester', 'at': '2030-01-01T09:00:00.000Z'},
        {'status': 'paid_claimed', 'by': 'payer', 'at': '2030-01-01T10:00:00.000Z'},
      ]);
      await notifier.process('u2', [claimed]);
      expect(notifications.notices, isEmpty);
      expect((await SplitRequestSeenStore().load('u2'))['0123456789abcdef01234567'], 'paidClaimed');
    });

    test('at most five notices per refresh, but all are marked seen', () async {
      final many = [
        for (var i = 0; i < 8; i++) makeRequest(id: '0123456789abcdef0123456$i'),
      ];
      await notifier.process('u2', many);
      expect(notifications.notices, hasLength(maxSplitRequestNoticesPerRefresh));
      await notifier.process('u2', many);
      expect(notifications.notices, hasLength(maxSplitRequestNoticesPerRefresh));
    });

    test('an empty list does nothing', () async {
      await notifier.process('u2', const []);
      expect(notifications.notices, isEmpty);
    });
  });
}
