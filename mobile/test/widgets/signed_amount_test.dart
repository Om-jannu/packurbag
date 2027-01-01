import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/signed_amount.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: Scaffold(body: Center(child: child))),
      );

  Color colorOf(WidgetTester tester, String text) => tester.widget<Text>(find.text(text)).style!.color!;

  testWidgets('positive: plus sign, teal, down arrow, "gets back"', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, const SignedAmountText(amount: 40, currency: 'INR'));
    expect(find.text('+40.00 INR'), findsOneWidget);
    expect(colorOf(tester, '+40.00 INR'), AppTheme.teal);
    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    expect(find.bySemanticsLabel('gets back 40.00 INR'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('negative: minus sign, dark coral, up arrow, "owes"', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, const SignedAmountText(amount: -40, currency: 'INR'));
    expect(find.text('\u221240.00 INR'), findsOneWidget);
    expect(colorOf(tester, '\u221240.00 INR'), AppTheme.owesTextLight);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    expect(find.bySemanticsLabel('owes 40.00 INR'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('zero: no sign, no icon, "settled"', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, const SignedAmountText(amount: 0.001, currency: 'INR'));
    expect(find.text('0.00 INR'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
    expect(find.bySemanticsLabel('settled, 0.00 INR'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a word is shown and spoken', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, const SignedAmountText(amount: -12.5, currency: 'USD', word: 'owe'));
    expect(find.text('owe'), findsOneWidget);
    expect(find.bySemanticsLabel('owe 12.50 USD'), findsOneWidget);
    handle.dispose();
  });
}
