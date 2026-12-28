import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/repositories/check_in_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/fake_api.dart';

void main() {
  late CheckInRepository repo;
  late List<int> cancelled;

  CheckInState state(CheckInStatus status) => CheckInState(
        deadline: DateTime.fromMillisecondsSinceEpoch(2000000),
        started: DateTime.fromMillisecondsSinceEpoch(1000000),
        minutes: 30,
        status: status,
      );

  setUp(() {
    setUpStorage();
    repo = CheckInRepository();
    cancelled = [];
  });

  Future<void> cancel(int id) async => cancelled.add(id);

  test('nothing saved reads as none', () async {
    expect(await repo.load(), isNull);
  });

  test('round trip with the documented fields', () async {
    await repo.save(state(CheckInStatus.active));
    final loaded = (await repo.load())!;
    expect(loaded.minutes, 30);
    expect(loaded.status, CheckInStatus.active);
    expect(loaded.deadline.millisecondsSinceEpoch, 2000000);
    expect(loaded.started.millisecondsSinceEpoch, 1000000);
    final raw = (await SharedPreferences.getInstance()).getString(checkInPrefsKey)!;
    for (final field in ['deadlineMs', 'startedMs', 'minutes', 'status']) {
      expect(raw, contains(field));
    }
  });

  test('clear removes it and damaged data reads as none', () async {
    await repo.save(state(CheckInStatus.active));
    await repo.clear();
    expect(await repo.load(), isNull);
    SharedPreferences.setMockInitialValues({checkInPrefsKey: '{"status":"weird"}'});
    expect(await repo.load(), isNull);
  });

  group('the background "I\'m OK" handler logic', () {
    test('confirms, cancels the alert, and needs no UI', () async {
      await repo.save(state(CheckInStatus.active));
      final done = await confirmCheckInFromTap(
        notificationId: checkInReminderId,
        actionId: checkInOkActionId,
        repository: repo,
        cancel: cancel,
      );
      expect(done, isTrue);
      expect(cancelled, containsAll([checkInAlertId, checkInReminderId]));
      expect((await repo.load())!.status, CheckInStatus.confirmed);
    });

    test('tapping the reminder body does not confirm', () async {
      await repo.save(state(CheckInStatus.active));
      expect(
        await confirmCheckInFromTap(notificationId: checkInReminderId, actionId: null, repository: repo, cancel: cancel),
        isFalse,
      );
      expect((await repo.load())!.status, CheckInStatus.active);
    });

    test('tapping the alert is not a confirmation', () async {
      await repo.save(state(CheckInStatus.active));
      final done = await confirmCheckInFromTap(
        notificationId: checkInAlertId,
        actionId: null,
        repository: repo,
        cancel: cancel,
      );
      expect(done, isFalse);
      expect(cancelled, isEmpty);
      expect((await repo.load())!.status, CheckInStatus.active);
    });

    test('nothing to confirm when there is no active check-in', () async {
      expect(
        await confirmCheckInFromTap(notificationId: 1, actionId: checkInOkActionId, repository: repo, cancel: cancel),
        isFalse,
      );
      await repo.save(state(CheckInStatus.alerted));
      expect(
        await confirmCheckInFromTap(notificationId: 1, actionId: checkInOkActionId, repository: repo, cancel: cancel),
        isFalse,
      );
      expect((await repo.load())!.status, CheckInStatus.alerted);
    });

    test('it reads fresh state written by another isolate', () async {
      await repo.save(state(CheckInStatus.active));
      // Another isolate (the background handler) changes the stored value.
      SharedPreferences.setMockInitialValues({
        checkInPrefsKey: '{"deadlineMs":2000000,"startedMs":1000000,"minutes":30,"status":"confirmed"}',
      });
      expect((await repo.load())!.status, CheckInStatus.confirmed);
    });
  });
}
