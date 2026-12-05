import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/expense_receipts_repository.dart';
import 'package:packurbag/data/repositories/expense_repository.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/expense_form_sheet.dart';

import '../helpers/fake_api.dart';

/// No receipt photos, without touching the device's encrypted storage.
class _NoReceipts extends ExpenseReceiptsRepository {
  _NoReceipts() : super(LocalVault());

  @override
  Future<List<String>> fetchReceiptPhotos({
    required String userId,
    required String expenseId,
  }) async =>
      const [];
}

void main() {
  testWidgets('editing only the title keeps the amount\'s decimals', (tester) async {
    setUpStorage(secure: storedTokens());
    final adapter = FakeAdapter((o) async => json(200, {'success': true}));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expenseRepositoryProvider.overrideWithValue(
            ExpenseRepository(ApiClient.forTesting(adapter: adapter)),
          ),
          expenseReceiptsRepositoryProvider.overrideWithValue(_NoReceipts()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showExpenseFormSheet(
                  context,
                  userId: 'u1',
                  tripId: 't1',
                  defaultCurrency: 'INR',
                  expenseToEdit: Expense(
                    id: 'e1',
                    title: 'Taxi',
                    amount: 12.5,
                    date: DateTime.utc(2026, 12, 1),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, '12.5'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Taxi'), 'Cab');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final puts = adapter.to('/trips/t1/expenses/e1');
    expect(puts, hasLength(1));
    expect(puts.single.method, 'PUT');
    expect((puts.single.data as Map)['amount'], 12.5);
    expect((puts.single.data as Map)['title'], 'Cab');
  });
}
