import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/leave_checklist.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/screens/before_you_leave_screen.dart';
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

  Future<void> open(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
    setUpStorage(prefs: prefs);
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(_FakeAuth.new)],
        child: MaterialApp(theme: AppTheme.light(), home: BeforeYouLeaveScreen(trip: trip)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('first open asks for a template, choosing one shows the list and progress', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('template_general')), findsOneWidget);
    expect(find.byKey(const Key('template_international')), findsOneWidget);
    expect(find.byKey(const Key('template_domestic')), findsOneWidget);
    await tester.tap(find.byKey(const Key('template_international')));
    await tester.pumpAndSettle();
    expect(find.text('Passport and visa in hand'), findsOneWidget);
    expect(find.textContaining('0 of 18 done'), findsOneWidget);
  });

  testWidgets('ticking updates progress and survives reopening the screen', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('template_general')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item_windows')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 12 done'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(_FakeAuth.new)],
        child: MaterialApp(theme: AppTheme.light(), home: BeforeYouLeaveScreen(trip: trip)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('template_general')), findsNothing);
    expect(find.textContaining('1 of 12 done'), findsOneWidget);
  });

  testWidgets('adds an item, swipes one away, and resets to the template', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('template_domestic')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('addLeaveField')), 'Water the plants');
    await tester.tap(find.byKey(const Key('addLeaveButton')));
    await tester.pumpAndSettle();
    expect(find.text('Water the plants'), findsOneWidget);
    expect(find.textContaining('0 of 16 done'), findsOneWidget);

    await tester.drag(find.byKey(const ValueKey('id_proof')), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('ID proof'), findsNothing);
    expect(find.textContaining('0 of 15 done'), findsOneWidget);

    await tester.tap(find.byKey(const Key('resetLeave')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Water the plants'), findsNothing);
    expect(find.text('ID proof'), findsOneWidget);
    expect(find.textContaining('0 of 15 done'), findsOneWidget);
  });

  testWidgets('a damaged saved list shows the picker again', (tester) async {
    await open(tester, prefs: {leaveChecklistKey('u1', 't1'): 'garbage'});
    expect(find.byKey(const Key('template_general')), findsOneWidget);
  });
}
