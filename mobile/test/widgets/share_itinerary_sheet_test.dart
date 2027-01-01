import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/itinerary_item.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/utils/share_service.dart';
import 'package:packurbag/widgets/share_itinerary_sheet.dart';

class _FakeShare extends ShareService {
  final texts = <String>[];
  final files = <({String name, String content, String mime})>[];
  final pdfs = <({String name, Uint8List bytes, String mime})>[];

  @override
  Future<void> shareText(String text, {String? subject}) async => texts.add(text);

  @override
  Future<void> shareFile({
    required String fileName,
    required String content,
    required String mimeType,
    String? text,
  }) async =>
      files.add((name: fileName, content: content, mime: mimeType));

  @override
  Future<void> shareBytes({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async =>
      pdfs.add((name: fileName, bytes: bytes, mime: mimeType));
}

Trip _tripWith(String place) => _trip.copyWith(itinerary: [
      ItineraryItem(id: 'i9', text: 'Temple', date: DateTime.utc(2026, 12, 2), location: place),
    ]);

final _trip = Trip(
  id: 't1',
  title: 'Goa Escape',
  destination: 'Goa',
  startDate: DateTime.utc(2026, 12),
  endDate: DateTime.utc(2026, 12, 5),
  budgetAmount: 98765,
  expenses: [
    Expense(id: 'e1', title: 'SECRET deposit', amount: 4321, date: DateTime.utc(2026, 12)),
  ],
  itinerary: [
    ItineraryItem(id: 'i1', text: 'Beach', date: DateTime.utc(2026, 12, 2), location: 'Baga'),
    ItineraryItem(id: 'i2', text: 'Fort', date: DateTime.utc(2026, 12, 4)),
  ],
);

void main() {
  late _FakeShare share;

  Future<void> open(WidgetTester tester, {Trip? trip}) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    share = _FakeShare();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareServiceProvider.overrideWithValue(share)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showShareItinerarySheet(context, trip ?? _trip),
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

  testWidgets('shares the whole trip as text without budget or expenses', (tester) async {
    await open(tester);
    await tester.tap(find.text('Share as text'));
    await tester.pumpAndSettle();

    final text = share.texts.single;
    expect(text, contains('Goa Escape'));
    expect(text, contains('Beach (Baga)'));
    expect(text, contains('Fort'));
    for (final secret in ['SECRET', '98765', '4321']) {
      expect(text, isNot(contains(secret)));
    }
  });

  testWidgets('one day lists only days that have items and shares only that day', (tester) async {
    await open(tester);
    await tester.tap(find.text('One day'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<DateTime>));
    await tester.pumpAndSettle();
    expect(find.text('Wednesday, 2 December'), findsWidgets);
    expect(find.text('Friday, 4 December'), findsOneWidget);
    expect(find.text('Thursday, 3 December'), findsNothing);
    await tester.tap(find.text('Friday, 4 December').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Share as text'));
    await tester.pumpAndSettle();
    expect(share.texts.single, contains('Fort'));
    expect(share.texts.single, isNot(contains('Beach')));
  });

  testWidgets('shares a calendar file named after the trip', (tester) async {
    await open(tester);
    await tester.tap(find.text('Share calendar file (.ics)'));
    await tester.pumpAndSettle();

    final file = share.files.single;
    expect(file.name, 'itinerary-goa-escape.ics');
    expect(file.mime, 'text/calendar');
    expect(file.content, startsWith('BEGIN:VCALENDAR'));
    expect(file.content, isNot(contains('SECRET')));
  });

  testWidgets('shares a PDF named after the trip', (tester) async {
    await open(tester);
    await tester.runAsync(() async {
      await tester.tap(find.text('Share as PDF'));
      for (var i = 0; i < 100 && share.pdfs.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    final pdf = share.pdfs.single;
    expect(pdf.name, 'itinerary-goa-escape.pdf');
    expect(pdf.mime, 'application/pdf');
    expect(latin1.decode(pdf.bytes.sublist(0, 5)), '%PDF-');
  });

  testWidgets('warns before printing characters the font lacks and can share text instead',
      (tester) async {
    await open(tester, trip: _tripWith('लाल किला'));
    await tester.runAsync(() async {
      await tester.tap(find.text('Share as PDF'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await tester.pump();
    });
    expect(find.text('Some characters may not print'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Share as text')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(share.pdfs, isEmpty);
    expect(share.texts.single, contains('Temple'));
  });
}
