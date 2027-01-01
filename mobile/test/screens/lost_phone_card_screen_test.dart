import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/lost_phone_card_repository.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/screens/lost_phone_card_screen.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

class _FakeAuth extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

void main() {
  // The vault's crypto runs on real async work, so give it real time.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  var settingsOpened = 0;
  String? clipboard;

  Future<void> open(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
    setUpStorage(prefs: prefs);
    LocalVault.resetForTest();
    settingsOpened = 0;
    clipboard = null;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(_FakeAuth.new)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: LostPhoneCardScreen(openSettings: () async => settingsOpened++),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> fill(WidgetTester tester, {String name = '', String phone = '', String email = '', String reward = ''}) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Your name'), name);
    await tester.enterText(find.widgetWithText(TextFormField, 'Phone number'), phone);
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Reward note (optional)'), reward);
  }

  testWidgets('with no card the form opens, and the lock-screen copy is shown', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('saveLostCard')), findsOneWidget);
    expect(find.byKey(const Key('lockScreenNote')), findsOneWidget);
    expect(find.textContaining("Android doesn't let apps show anything on the lock screen"), findsOneWidget);
    expect(find.textContaining('never uploaded'), findsOneWidget);
  });

  testWidgets('validation: name, a contact, phone digits, email shape', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('saveLostCard')));
    await settle(tester);
    expect(find.text('Enter your name'), findsOneWidget);
    expect(find.text('Add a phone number or an email'), findsOneWidget);

    await fill(tester, name: 'Asha', phone: '12345', email: 'nope');
    await tester.tap(find.byKey(const Key('saveLostCard')));
    await settle(tester);
    expect(find.text('A phone number has 7 to 15 digits'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString(lostPhoneCardKey('u1')), isNull);
  });

  testWidgets('save stores it encrypted, shows the preview, copies the text and opens settings', (tester) async {
    await open(tester);
    await fill(tester, name: 'Asha Rao', phone: '+91 98765 43210', reward: 'Dinner on me');
    await tester.tap(find.byKey(const Key('saveLostCard')));
    await settle(tester);

    final raw = (await SharedPreferences.getInstance()).getString(lostPhoneCardKey('u1'))!;
    expect(raw.startsWith('enc1:'), isTrue);
    expect(raw.contains('Asha'), isFalse);

    const expected = 'If found, please contact Asha Rao at +91 98765 43210. Reward: Dinner on me';
    expect(find.text(expected), findsOneWidget);

    await tester.tap(find.byKey(const Key('copyText')));
    await settle(tester);
    expect(clipboard, expected);

    await tester.tap(find.byKey(const Key('openLockSettings')));
    await settle(tester);
    expect(settingsOpened, 1);
    expect(find.byKey(const Key('lockScreenNote')), findsOneWidget);
  });

  testWidgets('edit and delete', (tester) async {
    await open(tester);
    await fill(tester, name: 'Asha', email: 'a@b.co');
    await tester.tap(find.byKey(const Key('saveLostCard')));
    await settle(tester);

    await tester.tap(find.byKey(const Key('editLostCard')));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Your name'), 'Asha R');
    await tester.tap(find.byKey(const Key('saveLostCard')));
    await settle(tester);
    expect(find.textContaining('Asha R'), findsOneWidget);

    await tester.tap(find.byKey(const Key('deleteLostCard')));
    await settle(tester);
    expect(find.byKey(const Key('saveLostCard')), findsOneWidget);
    expect((await SharedPreferences.getInstance()).containsKey(lostPhoneCardKey('u1')), isFalse);
  });

  testWidgets('an unreadable card offers to start over', (tester) async {
    await open(tester, prefs: {lostPhoneCardKey('u1'): 'enc1:AAAA'});
    expect(find.text("The saved card can't be read"), findsOneWidget);
    await tester.tap(find.byKey(const Key('startOverLost')));
    await settle(tester);
    expect(find.byKey(const Key('saveLostCard')), findsOneWidget);
    expect((await SharedPreferences.getInstance()).containsKey(lostPhoneCardKey('u1')), isFalse);
  });
}
