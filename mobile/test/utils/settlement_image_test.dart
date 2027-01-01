import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/settlement_image.dart';
import 'package:packurbag/utils/split_settlement.dart';

Trip _trip(int people) => Trip(
      id: 't',
      title: 'Goa Escape',
      destination: 'Goa',
      startDate: DateTime.utc(2026, 3, 1),
      endDate: DateTime.utc(2026, 3, 5),
      expenses: [
        for (var i = 0; i < people; i++)
          Expense(id: 'e$i', title: 'Item $i', amount: 100.0 + i * 7, date: DateTime.utc(2026, 3, 2)),
      ],
    );

TripSplit _split(int people) {
  final list = [
    SplitPerson.you,
    for (var i = 0; i < people; i++) SplitPerson(id: 'p$i', name: 'Friend $i', upi: 'friend$i@okbank'),
  ];
  return TripSplit(
    people: list,
    splits: {
      for (var i = 0; i < people; i++)
        'e$i': ExpenseSplit(
          expenseId: 'e$i',
          paidById: 'p$i',
          shares: {for (final p in list) p.id: 1},
        ),
    },
    settlements: [
      Settlement(id: 's', fromId: 'you', toId: 'p0', amountMinor: 100, currency: 'INR', date: DateTime(2026, 3, 3), note: 'secret note'),
    ],
  );
}

SettlementCard _card(int people, {Trip? trip}) {
  final t = trip ?? _trip(people);
  final split = _split(people);
  return SettlementCard.fromSummary(
    trip: t,
    split: split,
    summary: computeSettlement(trip: t, split: split, usdRates: const {}),
    youName: 'Om',
  );
}

Future<(Uint8List, ui.Image)> _render(WidgetTester tester, SettlementCard card) async {
  late Uint8List bytes;
  late ui.Image image;
  await tester.runAsync(() async {
    bytes = await renderSettlementPng(card);
    final codec = await ui.instantiateImageCodec(bytes);
    image = (await codec.getNextFrame()).image;
  });
  return (bytes, image);
}

void main() {
  test('the card lists balances and who pays whom, with the footer', () {
    final card = _card(2);
    expect(card.title, 'Goa Escape');
    expect(card.footer, 'Made with Packurbag');
    final text = card.allText;
    expect(text, contains('Om'));
    expect(text, contains('Friend 0'));
    expect(text, contains('Who pays whom'));
    expect(text, contains('+'));
    expect(text, contains('\u2212'));
    expect(text, contains('Payments recorded by the sender are already subtracted.'));
  });

  test('no UPI id, note or expense title ends up in the card', () {
    final text = _card(3).allText;
    expect(text, isNot(contains('okbank')));
    expect(text, isNot(contains('secret note')));
    expect(text, isNot(contains('Item 0')));
  });

  test('a missing rate adds a Not included line', () {
    final trip = _trip(2).copyWith(expenses: [
      ..._trip(2).expenses,
      Expense(id: 'eu', title: 'x', amount: 5, currency: 'JPY', date: DateTime.utc(2026, 3, 2)),
    ]);
    final split = _split(2).copyWith(splits: {
      ..._split(2).splits,
      'eu': const ExpenseSplit(expenseId: 'eu', paidById: 'p0', shares: {'you': 1, 'p0': 1}),
    });
    final card = SettlementCard.fromSummary(
      trip: trip,
      split: split,
      summary: computeSettlement(trip: trip, split: split, usdRates: const {}),
    );
    expect(card.allText, contains('Not included: 1 expense in JPY'));
  });

  test('a big group is cut under the height cap with an "and N more" line', () {
    final card = _card(51);
    expect(card.height, lessThanOrEqualTo(settlementImageMaxHeight));
    expect(card.rows.where((r) => r.kind == SettlementRowKind.more), hasLength(1));
    expect(card.rows.last.text, isNotEmpty);
  });

  testWidgets('renders a PNG 1080 wide for 2 people', (tester) async {
    final card = _card(2);
    final (bytes, image) = await _render(tester, card);
    expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    expect(image.width, 1080);
    expect(image.height, card.height.ceil());
    expect(image.height, lessThan(settlementImageMaxHeight));
  });

  testWidgets('renders a PNG within the cap for 51 people and non-Latin names', (tester) async {
    final card = _card(51);
    final (bytes, image) = await _render(tester, card);
    expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    expect(image.width, 1080);
    expect(image.height, lessThanOrEqualTo(settlementImageMaxHeight));

    final t = _trip(1);
    final split = TripSplit(
      people: const [SplitPerson.you, SplitPerson(id: 'h', name: 'राज'), SplitPerson(id: 'j', name: '李雷')],
      splits: {
        'e0': const ExpenseSplit(expenseId: 'e0', paidById: 'h', shares: {'you': 1, 'h': 1, 'j': 1}),
      },
    );
    final hindi = SettlementCard.fromSummary(
      trip: t,
      split: split,
      summary: computeSettlement(trip: t, split: split, usdRates: const {}),
    );
    final (png, _) = await _render(tester, hindi);
    expect(png, isNotEmpty);
  });
}
