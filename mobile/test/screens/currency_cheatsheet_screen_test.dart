import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/repositories/currency_repository.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/screens/currency_cheatsheet_screen.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

void main() {
  Future<void> open(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
    setUpStorage(secure: storedTokens(), prefs: prefs);
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        // Every request fails: the screen has to work from the saved rates.
        overrides: [apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: FakeAdapter(unreachable)))],
        child: MaterialApp(theme: AppTheme.light(), home: const CurrencyCheatSheetScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the table and the date of the saved rates with no network', (tester) async {
    final at = DateTime(2026, 12, 12, 14);
    await open(tester, prefs: {
      storedRatesKey: jsonEncode({
        'timestamp': at.millisecondsSinceEpoch,
        'rates': {'USD': 1.0, 'INR': 80.0, 'EUR': 0.5},
      }),
    });
    expect(find.text('Rates from 12 Dec 2026, 14:00'), findsOneWidget);
    expect(find.textContaining('Indicative'), findsOneWidget);
    // Default pair USD to INR.
    expect(find.text('1 USD'), findsOneWidget);
    expect(find.text('80.00 INR'), findsOneWidget);
    expect(find.text('1,000 USD'), findsOneWidget);
    expect(find.text('80,000.00 INR'), findsOneWidget);
    for (final amount in cheatSheetAmounts) {
      expect(find.byKey(Key('row$amount')), findsOneWidget);
    }
  });

  testWidgets('says so when no rates were ever saved', (tester) async {
    await open(tester);
    expect(find.text('No saved rates yet'), findsOneWidget);
    expect(find.byKey(const Key('ratesDate')), findsNothing);
  });

  test('formatting', () {
    expect(formatCheatAmount(0.0125), '0.0125');
    expect(formatCheatAmount(1234.5), '1,234.50');
    expect(ratesDateLabel(DateTime(2026, 1, 5, 9, 7)), 'Rates from 5 Jan 2026, 09:07');
  });
}
