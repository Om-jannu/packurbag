import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/emergency_numbers.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/emergency_card_repository.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/screens/emergency_card_screen.dart';
import 'package:packurbag/screens/emergency_numbers_screen.dart';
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

  Future<void> open(WidgetTester tester, Widget screen, {Map<String, Object> prefs = const {}}) async {
    setUpStorage(prefs: prefs);
    LocalVault.resetForTest();
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(_FakeAuth.new)],
        child: MaterialApp(theme: AppTheme.light(), home: screen),
      ),
    );
    await settle(tester);
  }

  testWidgets('empty card, privacy note and the SOS contacts listed from the SOS key', (tester) async {
    await open(
      tester,
      const EmergencyCardScreen(),
      prefs: {
        'emergencyContacts': ['{"name":"Mum","phone":"+911234567890"}'],
      },
    );
    expect(find.byKey(const Key('cardEmpty')), findsOneWidget);
    expect(find.textContaining('not shown on the lock screen'), findsOneWidget);
    expect(find.textContaining('Mum'), findsOneWidget);
    expect(find.byKey(const Key('editContacts')), findsOneWidget);
  });

  testWidgets('from SOS there is no link back into SOS', (tester) async {
    await open(tester, const EmergencyCardScreen(fromSos: true));
    expect(find.byKey(const Key('editContacts')), findsNothing);
    expect(find.textContaining('Go back to the SOS screen'), findsOneWidget);
  });

  testWidgets('edit, save, and the card reads back encrypted', (tester) async {
    await open(tester, const EmergencyCardScreen());
    await tester.tap(find.byKey(const Key('editCard')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Allergies'), 'Peanuts');
    await tester.tap(find.byKey(const Key('saveCard')));
    await settle(tester);
    expect(find.text('Peanuts'), findsOneWidget);
    final raw = (await SharedPreferences.getInstance()).getString(emergencyCardKey('u1'))!;
    expect(raw.startsWith('enc1:'), isTrue);
    expect(raw.contains('Peanuts'), isFalse);
  });

  testWidgets('an unreadable card offers to start over', (tester) async {
    await open(tester, const EmergencyCardScreen(), prefs: {emergencyCardKey('u1'): 'enc1:AAAA'});
    expect(find.text("The saved card can't be read"), findsOneWidget);
    await tester.tap(find.byKey(const Key('startOver')));
    await settle(tester);
    expect(find.byKey(const Key('cardEmpty')), findsOneWidget);
    expect((await SharedPreferences.getInstance()).containsKey(emergencyCardKey('u1')), isFalse);
  });

  testWidgets('numbers screen: wording, source, SOS note, and tapping opens the dialer only', (tester) async {
    final opened = <String>[];
    await open(tester, EmergencyNumbersScreen(openDialer: (n) async => opened.add(n)));
    expect(
      find.text('Emergency numbers, from public listings. Numbers change. Verify locally before you rely on them.'),
      findsOneWidget,
    );
    expect(find.textContaining('Source and date checked'), findsOneWidget);
    expect(find.textContaining(emergencyNumbersChecked), findsOneWidget);
    expect(
      find.text('Packurbag SOS does not contact emergency services. It calls and texts your saved contacts.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('number_GB_Emergency')));
    expect(opened, ['999']);
  });

  testWidgets('has a link row to the lost-phone card', (tester) async {
    await open(tester, const EmergencyCardScreen());
    expect(find.text('Lost-phone card'), findsOneWidget);
  });
}
