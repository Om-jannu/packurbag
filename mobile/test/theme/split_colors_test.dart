import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/theme/app_theme.dart';

/// WCAG 2 contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Color _blend(Color over, Color under) => Color.alphaBlend(over, under);

void main() {
  const white = Colors.white;
  const paper = Color(0xFFEDF4F5);
  const darkBg = Color(0xFF0F2328);
  // The dark-mode card is the scaffold with white at 6% on top.
  final darkCard = _blend(Colors.white.withValues(alpha: 0.06), darkBg);
  // The light-mode card is black at 3% on white.
  final lightCard = _blend(Colors.black.withValues(alpha: 0.03), white);

  Future<(Color owed, Color owes)> tokens(WidgetTester tester, ThemeData theme) async {
    late Color owed;
    late Color owes;
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: Builder(builder: (context) {
        owed = AppTheme.owedText(context);
        owes = AppTheme.owesText(context);
        return const SizedBox();
      }),
    ));
    return (owed, owes);
  }

  testWidgets('light tokens reach 4.5:1 on white, paper and the card', (tester) async {
    final (owed, owes) = await tokens(tester, AppTheme.light());
    for (final surface in [white, paper, lightCard]) {
      expect(_contrast(owed, surface), greaterThanOrEqualTo(4.5), reason: 'owed on $surface');
      expect(_contrast(owes, surface), greaterThanOrEqualTo(4.5), reason: 'owes on $surface');
    }
    expect(owed, AppTheme.teal);
  });

  testWidgets('dark tokens reach 4.5:1 on the dark background and card', (tester) async {
    final (owed, owes) = await tokens(tester, AppTheme.dark());
    for (final surface in [darkBg, darkCard]) {
      expect(_contrast(owed, surface), greaterThanOrEqualTo(4.5), reason: 'owed on $surface');
      expect(_contrast(owes, surface), greaterThanOrEqualTo(4.5), reason: 'owes on $surface');
    }
    expect(owed, AppTheme.amber);
  });

  test('the brand coral itself is too light for small text, which is why owes is darker', () {
    expect(_contrast(AppTheme.coral, Colors.white), lessThan(4.5));
    expect(_contrast(AppTheme.owesTextLight, Colors.white), greaterThanOrEqualTo(4.5));
  });
}
