import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/speed_dial_fab.dart';

void main() {
  final taps = <String>[];

  Widget app({bool dark = false}) => MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(
          body: const SizedBox.expand(),
          floatingActionButton: SpeedDialFab(
            actions: [
              SpeedDialAction(icon: LucideIcons.briefcase, label: 'New Trip', onTap: () => taps.add('trip')),
              SpeedDialAction(icon: LucideIcons.wallet, label: 'Currency Converter', onTap: () => taps.add('currency')),
              SpeedDialAction(icon: LucideIcons.bot, label: 'AI Chat', onTap: () => taps.add('chat')),
              SpeedDialAction(
                icon: LucideIcons.triangleAlert,
                iconColor: Colors.white,
                backgroundColor: AppTheme.coral,
                label: 'SOS',
                onTap: () => taps.add('sos'),
              ),
            ],
          ),
        ),
      );

  setUp(taps.clear);

  testWidgets('starts closed with only the plus button', (tester) async {
    await tester.pumpWidget(app());
    expect(find.byIcon(LucideIcons.plus), findsOneWidget);
    expect(find.text('New Trip'), findsNothing);
    expect(find.text('SOS'), findsNothing);
  });

  testWidgets('opening shows every label and icon, with the close icon on the button', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    for (final label in ['New Trip', 'Currency Converter', 'AI Chat', 'SOS']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    for (final icon in [LucideIcons.briefcase, LucideIcons.wallet, LucideIcons.bot, LucideIcons.triangleAlert, LucideIcons.x]) {
      expect(find.byIcon(icon), findsOneWidget);
    }
    expect(find.byIcon(LucideIcons.plus).hitTestable(), findsNothing);
  });

  testWidgets('SOS is the action nearest the button and New Trip the top one', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    final ys = [for (final l in ['New Trip', 'Currency Converter', 'AI Chat', 'SOS']) tester.getCenter(find.text(l)).dy];
    expect(ys, orderedEquals([...ys]..sort()));
    expect(ys.last, lessThan(tester.getCenter(find.byIcon(LucideIcons.x)).dy));
  });

  testWidgets('tapping a label closes the menu and runs that action once', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI Chat'));
    await tester.pumpAndSettle();
    expect(taps, ['chat']);
    expect(find.text('AI Chat'), findsNothing);
    expect(find.byIcon(LucideIcons.plus).hitTestable(), findsOneWidget);
  });

  testWidgets('tapping a round button runs its action', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.triangleAlert));
    await tester.pumpAndSettle();
    expect(taps, ['sos']);
  });

  testWidgets('the backdrop and the close button close the menu without running anything', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('SOS'), findsNothing);

    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close menu'));
    await tester.pumpAndSettle();
    expect(find.text('New Trip'), findsNothing);
    expect(taps, isEmpty);
  });

  testWidgets('works in dark mode and can be removed while open', (tester) async {
    await tester.pumpWidget(app(dark: true));
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    expect(find.text('SOS'), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    await tester.pumpAndSettle();
    expect(find.text('SOS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the action runs in the same frame as the tap, and a double tap runs it once', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    final target = tester.getCenter(find.text('SOS'));
    await tester.tapAt(target);
    expect(taps, ['sos']);
    await tester.tapAt(target);
    await tester.pumpAndSettle();
    expect(taps, ['sos']);
    expect(find.text('SOS'), findsNothing);
  });

  testWidgets('the menu closes when a route is pushed over it', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      theme: AppTheme.light(),
      home: Scaffold(
        floatingActionButton: SpeedDialFab(
          actions: [SpeedDialAction(icon: LucideIcons.bot, label: 'AI Chat', onTap: () {})],
        ),
      ),
    ));
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    expect(find.text('AI Chat'), findsOneWidget);
    key.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('next'))));
    await tester.pumpAndSettle();
    expect(find.text('AI Chat'), findsNothing);
    expect(find.text('next'), findsOneWidget);
  });
}
