import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/currency_providers.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/utils/share_service.dart';
import 'package:packurbag/utils/split_settlement.dart';
import 'package:packurbag/widgets/split_export_sheet.dart';

class _FakeShare extends ShareService {
  final texts = <String>[];
  final csvs = <List<({String name, String content, String mimeType})>>[];
  final binary = <({String name, Uint8List bytes, String mime})>[];
  bool fail = false;

  @override
  Future<void> shareText(String text, {String? subject}) async => texts.add(text);

  @override
  Future<void> shareFiles(List<({String name, String content, String mimeType})> files, {String? text}) async {
    if (fail) throw Exception('boom');
    csvs.add(files);
  }

  @override
  Future<void> shareBytes({required String fileName, required Uint8List bytes, required String mimeType}) async {
    if (fail) throw Exception('boom');
    binary.add((name: fileName, bytes: bytes, mime: mimeType));
  }
}

Trip _trip() => Trip(
      id: 't',
      title: 'Goa Escape',
      destination: 'Goa',
      startDate: DateTime.utc(2026, 3),
      endDate: DateTime.utc(2026, 3, 3),
      expenses: [Expense(id: 'e1', title: 'Dinner, "late"', amount: 900, category: 'Food', date: DateTime.utc(2026, 3, 2))],
    );

TripSplit _split(String name) => TripSplit(
      people: [SplitPerson.you, SplitPerson(id: 'a', name: name, upi: 'asha@okbank')],
      splits: {
        'e1': const ExpenseSplit(expenseId: 'e1', paidById: 'a', shares: {'you': 1, 'a': 1}),
      },
    );

void main() {
  late _FakeShare share;

  Future<void> open(WidgetTester tester, {String name = 'Asha', Trip? trip, TripSplit? withSplit}) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    share = _FakeShare();
    final t = trip ?? _trip();
    final split = withSplit ?? _split(name);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shareServiceProvider.overrideWithValue(share),
          usdRatesProvider.overrideWith((ref) async => const {'INR': 1.0}),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showSplitExportSheet(
                  context,
                  trip: t,
                  split: split,
                  summary: computeSettlement(trip: t, split: split, usdRates: const {}),
                  youName: 'Om',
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

  testWidgets('Share as image shares a PNG named after the trip', (tester) async {
    await open(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('exportImage')));
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await tester.pumpAndSettle();
    final file = share.binary.single;
    expect(file.name, 'goa-escape-settle-up.png');
    expect(file.mime, 'image/png');
    expect(file.bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
  });

  testWidgets('Export CSV shares the expenses and payments files with proper quoting', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('exportCsv')));
    await tester.pumpAndSettle();
    final files = share.csvs.single;
    expect(files.map((f) => f.name), ['goa-escape-expenses.csv', 'goa-escape-payments.csv']);
    expect(files.every((f) => f.mimeType == 'text/csv'), isTrue);
    expect(files[0].content, contains('"Dinner, ""late"""'));
    expect(files[0].content, contains('Asha'));
    expect(files[0].content, isNot(contains('okbank')));
    expect(files[1].content, contains('Date,From,To,Amount,Currency,Recorded as,Note'));
  });

  testWidgets('Export PDF with Latin names shares application/pdf', (tester) async {
    await open(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('exportPdf')));
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await tester.pumpAndSettle();
    final file = share.binary.single;
    expect(file.name, 'goa-escape-expenses.pdf');
    expect(file.mime, 'application/pdf');
    expect(String.fromCharCodes(file.bytes.sublist(0, 5)), '%PDF-');
  });

  testWidgets('Export PDF with Devanagari names warns and offers the CSV instead', (tester) async {
    await open(tester, name: 'राज');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('exportPdf')));
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pumpAndSettle();
    expect(find.text('Some characters may not print'), findsOneWidget);
    expect(share.binary, isEmpty);
    // The flow started in the real-async zone, so let it finish there.
    await tester.runAsync(() async {
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Export CSV')));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(share.csvs.single.first.content, contains('राज'));
    expect(share.binary, isEmpty);
  });

  testWidgets('Share spending story opens the story sheet and shares the text', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('exportStory')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('storyText')));
    await tester.pumpAndSettle();
    expect(share.texts.single, contains('Goa Escape · spending story'));
    expect(share.texts.single, contains('Biggest expense: Dinner, "late"'));
    expect(share.texts.single, isNot(contains('okbank')));
  });

  testWidgets('a failing share shows the error message', (tester) async {
    await open(tester);
    share.fail = true;
    await tester.tap(find.byKey(const Key('exportCsv')));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't share. Please try again."), findsOneWidget);
  });

  testWidgets('the sheet notes expenses left out for a missing exchange rate', (tester) async {
    final t = _trip().copyWith(expenses: [
      ..._trip().expenses,
      Expense(id: 'e2', title: 'Sushi', amount: 1000, currency: 'JPY', date: DateTime.utc(2026, 3, 2)),
    ]);
    final split = _split('Asha').copyWith(splits: {
      ..._split('Asha').splits,
      'e2': const ExpenseSplit(expenseId: 'e2', paidById: 'a', shares: {'you': 1, 'a': 1}),
    });
    await open(tester, trip: t, withSplit: split);
    expect(find.byKey(const Key('exportMissingRates')), findsOneWidget);
    expect(find.textContaining('JPY'), findsOneWidget);
  });
}
