import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/split_request.dart';
import 'notification_service.dart';

// Payment request notices are local notifications fired only by a refresh
// that runs while the app is open (the chat poll, the Requests screen or the
// throttled refresh in the main screen). There is no background service: a
// closed app never shows one.

/// A request not touched for this long gets no notice, so the first refresh
/// on a new phone doesn't announce old history.
const splitRequestNoticeMaxAge = Duration(days: 3);

/// At most this many notices per refresh; the rest are still marked seen.
const maxSplitRequestNoticesPerRefresh = 5;

/// What to show for one request. The text holds a name and an amount only.
class SplitRequestNotice {
  const SplitRequestNotice({
    required this.requestId,
    required this.status,
    required this.title,
    required this.body,
  });

  final String requestId;
  final SplitRequestStatus status;
  final String title;
  final String body;
}

String formatRequestAmount(SplitRequest r) =>
    '${r.currency} ${NumberFormat('#,##0.00').format(r.amount)}';

/// The notices to show for [requests], given which status of each request was
/// last shown ([seen], request id to status name). Never for something the
/// user did themselves, never twice for the same status, and never for
/// requests that are not theirs.
List<SplitRequestNotice> noticesFor({
  required List<SplitRequest> requests,
  required Map<String, String> seen,
  required String userId,
  required DateTime now,
}) {
  final notices = <SplitRequestNotice>[];
  for (final r in requests) {
    if (seen[r.id] == r.status.name) continue;
    if (now.difference(r.updatedAt) > splitRequestNoticeMaxAge) continue;
    final role = r.roleOf(userId);
    if (role == SplitRequestRole.none) continue;
    final amount = formatRequestAmount(r);
    final lastBy = r.events.isEmpty ? null : r.events.last.by;
    // Something the user did is never announced back to them.
    final byMe = lastBy == (role == SplitRequestRole.requester ? 'requester' : 'payer');
    if (byMe) continue;
    switch ((role, r.status)) {
      case (SplitRequestRole.payer, SplitRequestStatus.pending):
        notices.add(SplitRequestNotice(
          requestId: r.id,
          status: r.status,
          title: 'Payment request from ${r.requesterName}',
          body: amount,
        ));
      case (SplitRequestRole.requester, SplitRequestStatus.paidClaimed):
        notices.add(SplitRequestNotice(
          requestId: r.id,
          status: r.status,
          title: '${r.payerName} says they paid',
          body: 'Check your bank or UPI app before confirming',
        ));
      case (SplitRequestRole.payer, SplitRequestStatus.confirmed):
        notices.add(SplitRequestNotice(
          requestId: r.id,
          status: r.status,
          title: '${r.requesterName} confirmed your payment',
          body: amount,
        ));
      case (SplitRequestRole.requester, SplitRequestStatus.declined):
        notices.add(SplitRequestNotice(
          requestId: r.id,
          status: r.status,
          title: '${r.payerName} declined your request',
          body: amount,
        ));
      case (SplitRequestRole.payer, SplitRequestStatus.cancelled):
        notices.add(SplitRequestNotice(
          requestId: r.id,
          status: r.status,
          title: '${r.requesterName} cancelled a request',
          body: amount,
        ));
      default:
        break;
    }
  }
  return notices;
}

/// Remembers, per request, the last status a notice was considered for, so a
/// refresh never repeats one. Kept on the phone and removed with the account.
class SplitRequestSeenStore {
  static const maxEntries = 200;

  static String key(String userId) => 'splitRequestSeen_$userId';

  Future<Map<String, String>> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key(userId));
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final e in decoded.entries)
          if (e.key is String && e.value is String) e.key as String: e.value as String,
      };
    } on FormatException {
      return {};
    }
  }

  Future<void> save(String userId, Map<String, String> seen) async {
    final prefs = await SharedPreferences.getInstance();
    var entries = seen.entries.toList();
    if (entries.length > maxEntries) entries = entries.sublist(entries.length - maxEntries);
    await prefs.setString(key(userId), jsonEncode({for (final e in entries) e.key: e.value}));
  }

  Future<void> deleteAllForUser(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key(userId));
  }
}

/// Shows notices for freshly loaded requests. Call [process] after every
/// successful list or poll while the app is open.
class SplitRequestNotifier {
  SplitRequestNotifier({
    required this.notifications,
    required this.store,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final NotificationService notifications;
  final SplitRequestSeenStore store;
  final DateTime Function() _clock;

  // Refreshes can overlap (chat poll and Requests screen); run them one
  // after another so two never announce the same change.
  Future<void> _queue = Future.value();

  Future<void> process(String userId, List<SplitRequest> requests) {
    final run = _queue.then((_) => _process(userId, requests));
    _queue = run.catchError((_) {});
    return run;
  }

  Future<void> _process(String userId, List<SplitRequest> requests) async {
    if (requests.isEmpty) return;
    final seen = await store.load(userId);
    final notices = noticesFor(requests: requests, seen: seen, userId: userId, now: _clock());
    for (final notice in notices.take(maxSplitRequestNoticesPerRefresh)) {
      await notifications.showSplitRequestNotice(
        requestId: notice.requestId,
        title: notice.title,
        body: notice.body,
      );
    }
    var changed = false;
    for (final r in requests) {
      if (seen[r.id] != r.status.name) {
        // Re-insert so the newest entries survive the cap.
        seen.remove(r.id);
        seen[r.id] = r.status.name;
        changed = true;
      }
    }
    if (changed) await store.save(userId, seen);
  }
}
