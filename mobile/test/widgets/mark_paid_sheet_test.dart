import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/utils/split_settlement.dart';
import 'package:packurbag/widgets/mark_paid_sheet.dart';

const _asha = SplitPerson(id: 'a', name: 'Asha');
const _ravi = SplitPerson(id: 'r', name: 'Ravi');
const _split = TripSplit(people: [SplitPerson.you, _asha, _ravi]);
const _owe = Transfer(from: SplitPerson.you, to: _asha, amount: 40);

void main() {
  late MarkPaidInput? result;
  late bool closed;

  Future<void> open(WidgetTester tester, {Transfer? transfer = _owe}) async {
    result = null;
    closed = false;
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showMarkPaidSheet(
                context,
                split: _split,
                currency: 'INR',
                transfers: const [_owe],
                transfer: transfer,
              );
              closed = true;
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('paySave')));
    await tester.tap(find.byKey(const Key('paySave')));
    await tester.pumpAndSettle();
  }

  testWidgets('prefills the pair and the amount still owed, and says nobody checks it', (tester) async {
    await open(tester);
    expect(find.text('You paid Asha'), findsOneWidget);
    expect(find.text('Only you record this. Packurbag does not check or confirm payments.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('payAmount'))).controller!.text, '40.00');
    await save(tester);
    expect(closed, isTrue);
    expect(result!.fromId, youPersonId);
    expect(result!.toId, 'a');
    expect(result!.amountMinor, 4000);
    final now = DateTime.now();
    expect(result!.date, DateTime(now.year, now.month, now.day));
    expect(result!.note, isNull);
  });

  testWidgets('a partial amount and a note are saved; the note is capped', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('payAmount')), '15,5');
    await tester.enterText(find.byKey(const Key('payNote')), 'x' * 200);
    await tester.pump();
    expect(tester.widget<TextField>(find.byKey(const Key('payNote'))).controller!.text.length, maxSettlementNoteLength);
    await save(tester);
    expect(result!.amountMinor, 1550);
    expect(result!.note!.length, maxSettlementNoteLength);
  });

  testWidgets('more than owed shows a note, not an error, and still saves', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('payAmount')), '50');
    await tester.pump();
    expect(find.text('That is more than the 40.00 INR still owed'), findsOneWidget);
    await save(tester);
    expect(result!.amountMinor, 5000);
  });

  testWidgets('zero or text is refused with a sentence', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('payAmount')), '0');
    await save(tester);
    expect(find.text('Enter an amount above 0.'), findsOneWidget);
    expect(closed, isFalse);
    await tester.enterText(find.byKey(const Key('payAmount')), 'abc');
    await save(tester);
    expect(find.text('Enter an amount above 0.'), findsOneWidget);
  });

  testWidgets('the date picker does not go past tomorrow', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('payDate')));
    await tester.pumpAndSettle();
    final picker = tester.widget<CalendarDatePicker>(find.byType(CalendarDatePicker));
    final now = DateTime.now();
    expect(picker.lastDate, DateTime(now.year, now.month, now.day + 1));
  });

  testWidgets('"Record a payment" picks both people and refuses the same one twice', (tester) async {
    await open(tester, transfer: null);
    await tester.tap(find.byKey(const Key('payFrom')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ravi').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('payAmount')), '10');
    await save(tester);
    expect(find.text('Choose who paid and who got paid.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('payTo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ravi').last);
    await tester.pumpAndSettle();
    await save(tester);
    expect(find.text('Choose two different people.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('payTo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    await save(tester);
    expect(result!.fromId, 'r');
    expect(result!.toId, youPersonId);
    expect(result!.amountMinor, 1000);
  });
}
