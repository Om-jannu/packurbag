import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

const checkInPrefsKey = 'safetyCheckIn_v1';

/// Notification ids of the check-in. They sit below the document reminder id
/// range, so the two kinds never collide.
const checkInReminderId = 0x20000001;
const checkInAlertId = 0x20000002;

/// The action button on the reminder.
const checkInOkActionId = 'checkin_ok';

/// Payload of the alert notification: opening it goes to the SOS screen.
const checkInAlertPayload = 'sos';

enum CheckInStatus { active, confirmed, alerted }

/// A running (or finished) safety check-in. Local to this phone and not tied
/// to an account.
class CheckInState {
  const CheckInState({
    required this.deadline,
    required this.started,
    required this.minutes,
    required this.status,
  });

  final DateTime deadline;
  final DateTime started;
  final int minutes;
  final CheckInStatus status;

  CheckInState withStatus(CheckInStatus next) =>
      CheckInState(deadline: deadline, started: started, minutes: minutes, status: next);

  Map<String, dynamic> toJson() => {
        'deadlineMs': deadline.millisecondsSinceEpoch,
        'startedMs': started.millisecondsSinceEpoch,
        'minutes': minutes,
        'status': status.name,
      };

  static CheckInState? fromJson(Object? json) {
    if (json is! Map) return null;
    final deadline = json['deadlineMs'];
    final started = json['startedMs'];
    final minutes = json['minutes'];
    final status = CheckInStatus.values.where((s) => s.name == json['status']).firstOrNull;
    if (deadline is! int || started is! int || minutes is! int || status == null) return null;
    return CheckInState(
      deadline: DateTime.fromMillisecondsSinceEpoch(deadline),
      started: DateTime.fromMillisecondsSinceEpoch(started),
      minutes: minutes,
      status: status,
    );
  }
}

/// Stores the check-in in SharedPreferences. `load` re-reads from disk first,
/// because the "I'm OK" button can change the state from a background isolate
/// while this isolate holds an older copy.
class CheckInRepository {
  Future<CheckInState?> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(checkInPrefsKey);
    if (raw == null) return null;
    try {
      return CheckInState.fromJson(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  Future<void> save(CheckInState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(checkInPrefsKey, jsonEncode(state.toJson()));
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(checkInPrefsKey);
  }
}

/// What the "I'm OK" button on the reminder does. It works with
/// the app process dead: it reads the saved state, marks it confirmed and
/// cancels the pending alert. It is free of UI and of Riverpod so it can run
/// in the plugin's background isolate. It never calls or texts anyone.
Future<bool> confirmCheckInFromTap({
  required int? notificationId,
  required String? actionId,
  required CheckInRepository repository,
  required Future<void> Function(int id) cancel,
}) async {
  // Only the "I'm OK" button confirms; a stray tap on the reminder body must not end the timer.
  if (actionId != checkInOkActionId) return false;
  final state = await repository.load();
  if (state == null || state.status != CheckInStatus.active) return false;
  await cancel(checkInAlertId);
  await cancel(checkInReminderId);
  await repository.save(state.withStatus(CheckInStatus.confirmed));
  return true;
}
