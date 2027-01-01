import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/expense_receipts_repository.dart';
import 'package:packurbag/data/repositories/expense_repository.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/services/text_recognizer_service.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/expense_form_sheet.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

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

/// Records saved receipt photos without the encrypted storage.
class _RecordingReceipts extends _NoReceipts {
  final saved = <List<XFile>>[];
  @override
  Future<void> saveReceiptPhotos({
    required String userId,
    required String expenseId,
    required List<String> existingPhotoPaths,
    List<XFile> newPhotos = const [],
  }) async =>
      saved.add(newPhotos);
}

class _ReceiptPicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  ImagePickerOptions? options;
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    this.options = options;
    return XFile.fromData(Uint8List.fromList([1, 2, 3]), path: '/picked/receipt.jpg');
  }
}

class _FakeRecognizer implements TextRecognizerService {
  _FakeRecognizer(this.lines, {this.fails = false});
  final List<String> lines;
  final bool fails;
  @override
  Future<List<String>> recognizeLines(String imagePath) async {
    if (fails) throw StateError('no');
    return lines;
  }
}

const _receiptLines = [
  'Spice Route Restaurant',
  'Dt: 25-01-2026',
  'Sub Total   560.00',
  'CGST         14.00',
  'Grand Total Rs. 588.00',
];

void main() {
  group('scan receipt', () {
    late FakeAdapter adapter;
    late _RecordingReceipts receipts;

    Future<void> open(WidgetTester tester, TextRecognizerService recognizer) async {
      setUpStorage(secure: storedTokens());
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      ImagePickerPlatform.instance = _ReceiptPicker();
      receipts = _RecordingReceipts();
      adapter = FakeAdapter((o) async => json(200, {
            'success': true,
            'data': {
              '_id': 'e9',
              'title': 'x',
              'amount': 1,
              'date': '2026-01-25T12:00:00.000Z',
            },
          }));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            expenseRepositoryProvider.overrideWithValue(
              ExpenseRepository(ApiClient.forTesting(adapter: adapter)),
            ),
            expenseReceiptsRepositoryProvider.overrideWithValue(receipts),
            textRecognizerProvider.overrideWithValue(recognizer),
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
                    defaultCurrency: 'USD',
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
    }

    Future<void> scan(WidgetTester tester) async {
      await tester.tap(find.text('Scan receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose receipt from gallery'));
      await tester.pumpAndSettle();
    }

    testWidgets('prefills merchant, total, currency and date, and attaches the photo',
        (tester) async {
      await open(tester, _FakeRecognizer(_receiptLines));
      await scan(tester);
      expect(find.text('Filled from the receipt. Check each field.'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Spice Route Restaurant'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '588'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'INR'), findsOneWidget);
      expect(find.text('25 Jan 2026'), findsOneWidget);
      await tester.tap(find.text('Add expense').last);
      await tester.pumpAndSettle();
      final post = adapter.to('/trips/t1/expenses').single;
      final body = post.data as Map;
      expect(body['amount'], 588.0);
      expect(body['currency'], 'INR');
      expect(body['date'], startsWith('2026-01-25'));
      expect(receipts.saved.single.single.path, '/picked/receipt.jpg');
    });

    testWidgets('never overwrites what the user already typed', (tester) async {
      await open(tester, _FakeRecognizer(_receiptLines));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Dinner');
      await tester.enterText(fields.at(1), '600');
      await tester.enterText(fields.at(2), 'EUR');
      await scan(tester);
      expect(find.widgetWithText(TextFormField, 'Dinner'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '600'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'EUR'), findsOneWidget);
      expect(find.text('Spice Route Restaurant'), findsNothing);
      // The date field was empty, so it is still filled.
      expect(find.text('25 Jan 2026'), findsOneWidget);
    });

    testWidgets('a recognizer failure leaves the form untouched and attaches nothing',
        (tester) async {
      await open(tester, _FakeRecognizer(const [], fails: true));
      await scan(tester);
      expect(find.textContaining("Couldn't read this receipt"), findsOneWidget);
      expect(find.text('Filled from the receipt. Check each field.'), findsNothing);
      final fields = find.byType(TextFormField);
      expect(tester.widget<TextFormField>(fields.at(0)).controller!.text, isEmpty);
      expect(tester.widget<TextFormField>(fields.at(1)).controller!.text, isEmpty);
    });
  });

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
                    date: DateTime.utc(2026, 12),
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
    // The split section loads from the phone and pushes the button further down.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    // The form scrolls; the scan receipt row pushed the button below the fold.
    await tester.ensureVisible(find.text('Save changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final puts = adapter.to('/trips/t1/expenses/e1');
    expect(puts, hasLength(1));
    expect(puts.single.method, 'PUT');
    expect((puts.single.data as Map)['amount'], 12.5);
    expect((puts.single.data as Map)['title'], 'Cab');
  });
}
