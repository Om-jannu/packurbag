import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/entry_checklist.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/screens/entry_checklist_screen.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

class _FakeAuth extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

void main() {
  final trip = Trip(
    id: 't1',
    title: 'Japan',
    destination: 'Tokyo',
    startDate: DateTime.utc(2026, 3),
    endDate: DateTime.utc(2026, 3, 9),
  );

  Future<void> open(WidgetTester tester) async {
    setUpStorage();
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(_FakeAuth.new)],
        child: MaterialApp(theme: AppTheme.light(), home: EntryChecklistScreen(trip: trip)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the template and the no-claims note, ticking updates the count', (tester) async {
    await open(tester);
    expect(find.text(entryChecklistDisclaimer), findsOneWidget);
    expect(find.text('Travel insurance'), findsOneWidget);
    expect(find.textContaining('0 of 8 done'), findsOneWidget);
    await tester.tap(find.byKey(const Key('item_insurance')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 8 done'), findsOneWidget);
  });

  testWidgets('adds an item and resets to the template', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('addChecklistField')), 'Print hotel voucher');
    await tester.tap(find.byKey(const Key('addChecklistButton')));
    await tester.pumpAndSettle();
    expect(find.text('Print hotel voucher'), findsOneWidget);
    await tester.tap(find.byKey(const Key('resetChecklist')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Print hotel voucher'), findsNothing);
    expect(find.textContaining('0 of 8 done'), findsOneWidget);
  });
}
