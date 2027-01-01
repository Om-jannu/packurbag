import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/screens/safety_checkin_screen.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../helpers/fake_api.dart';

class _Backend with NoCheckInBackend implements NotificationBackend {
  final scheduled = <CheckInNotification>[];
  final cancelled = <int>[];
  var enabled = true;
  var exact = true;

  @override
  Future<void> initialize({required void Function(NotificationTap tap) onTap}) async {}
  @override
  Future<bool> requestPermission() async => enabled;
  @override
  Future<bool> areEnabled() async => enabled;
  @override
  Future<List<int>> pendingIds() async => [];
  @override
  Future<void> cancel(int id) async => cancelled.add(id);
  @override
  Future<void> schedule({required int id, required String title, required String body, required tz.TZDateTime when}) async {}
  @override
  Future<bool> canScheduleExact() async => exact;
  @override
  Future<void> scheduleCheckIn(CheckInNotification notification) async => scheduled.add(notification);
}

void main() {
  tzdata.initializeTimeZones();
  late _Backend backend;
  var batteryOpened = 0;

  Future<void> open(WidgetTester tester) async {
    setUpStorage();
    backend = _Backend();
    batteryOpened = 0;
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = NotificationService(
      backend: backend,
      supported: true,
      localTimeZone: () async => 'UTC',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [notificationServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: SafetyCheckInScreen(openBatterySettingsPage: () async => batteryOpened++),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('setup shows the presets, a custom field and the honest limitations note', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('checkInSetup')), findsOneWidget);
    for (final key in ['chip15', 'chip30', 'chip60', 'chipCustom']) {
      expect(find.byKey(Key(key)), findsOneWidget);
    }
    expect(find.text(checkInLimitationsNote), findsOneWidget);
    expect(find.textContaining('does not contact anyone by itself'), findsOneWidget);
    expect(find.textContaining('not a substitute for emergency services'), findsOneWidget);
    await tester.tap(find.byKey(const Key('batterySettings')));
    expect(batteryOpened, 1);
  });

  testWidgets('starting schedules both notifications and shows the active state', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('chip15')));
    await tester.tap(find.byKey(const Key('startCheckIn')));
    await settle(tester);
    expect(backend.scheduled.map((n) => n.id).toSet().length, 2);
    expect(find.byKey(const Key('checkInActive')), findsOneWidget);
    expect(find.text("I'm OK"), findsOneWidget);
    expect(find.text('Add 15 minutes'), findsOneWidget);
    expect(find.text('Cancel check-in'), findsOneWidget);
  });

  testWidgets("'I'm OK' ends the check-in and cancels the alert", (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('startCheckIn')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('imOk')));
    await settle(tester);
    expect(find.byKey(const Key('checkInSetup')), findsOneWidget);
    expect(find.text('Last check-in: confirmed OK.'), findsOneWidget);
    expect(backend.cancelled, isNotEmpty);
  });

  testWidgets('a custom value outside 5 to 720 is refused', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('chipCustom')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('customMinutes')), '2');
    await tester.tap(find.byKey(const Key('startCheckIn')));
    await settle(tester);
    expect(find.textContaining('Enter 5 to 720'), findsOneWidget);
    expect(backend.scheduled, isEmpty);
  });

  testWidgets('blocked notifications stop the timer with a clear message', (tester) async {
    await open(tester);
    backend.enabled = false;
    await tester.tap(find.byKey(const Key('startCheckIn')));
    await settle(tester);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    expect(find.byKey(const Key('checkInActive')), findsNothing);
    expect(backend.scheduled, isEmpty);
  });

  testWidgets('without exact alarms the user is asked, and told alerts may be late', (tester) async {
    await open(tester);
    backend.exact = false;
    await tester.tap(find.byKey(const Key('startCheckIn')));
    await settle(tester);
    expect(find.text('Allow exact alarms?'), findsOneWidget);
    await tester.tap(find.text('Continue anyway'));
    await settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('checkInMessage'))).data, contains('may deliver the alert a few minutes late'));
    expect(backend.scheduled.every((n) => !n.exact), isTrue);
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 10));
  }
}
