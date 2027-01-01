import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../data/split_models.dart';
import 'share_name.dart';
import '../models/trip.dart';
import 'split_settlement.dart';

/// A branded picture of the settle-up, drawn on the phone with `dart:ui`.
/// It carries only the trip title, the names the user typed and amounts: no
/// UPI ids, no payment notes, no receipts. Characters outside Latin draw with
/// Android's system font fallback.

const settlementImageWidth = 1080;
const settlementImageMaxHeight = 6000;

const _headerHeight = 230.0;
const _footerHeight = 120.0;
const _rowHeight = 84.0;
const _headingHeight = 96.0;
const _noteHeight = 110.0;
const _padding = 48.0;

const _paper = ui.Color(0xFFEDF4F5);
const _headerColor = ui.Color(0xFF043A47);
const _ink = ui.Color(0xFF0B2530);
const _muted = ui.Color(0xFF4A5D66);
const _owed = ui.Color(0xFF075E72);
const _owes = ui.Color(0xFFD12B11);
const _white = ui.Color(0xFFFFFFFF);

enum SettlementRowKind { heading, balance, transfer, note, more }

/// One line of the picture. [amount] is the right-hand text, [word] the muted
/// word before it ("gets back", "owes"), [sign] the colour: above 0 teal,
/// below 0 coral, 0 neutral.
class SettlementRow {
  const SettlementRow(this.kind, this.text, {this.amount, this.word, this.sign = 0});

  final SettlementRowKind kind;
  final String text;
  final String? amount;
  final String? word;
  final int sign;

  double get height => switch (kind) {
        SettlementRowKind.heading => _headingHeight,
        SettlementRowKind.note => _noteHeight,
        _ => _rowHeight,
      };
}

/// What the picture says, worked out before any drawing so it can be tested
/// without a canvas.
class SettlementCard {
  const SettlementCard({required this.title, required this.subtitle, required this.rows, required this.footer});

  final String title;
  final String subtitle;
  final List<SettlementRow> rows;
  final String footer;

  double get height => _headerHeight + rows.fold<double>(0, (sum, r) => sum + r.height) + _footerHeight;

  /// Every string drawn, for checks on what the picture contains.
  String get allText => [
        title,
        subtitle,
        for (final r in rows) ...[r.text, r.amount ?? '', r.word ?? ''],
        footer,
      ].join('\n');

  factory SettlementCard.fromSummary({
    required Trip trip,
    required TripSplit split,
    required SplitSummary summary,
    String? youName,
  }) {
    final currency = summary.currency;
    String who(SplitPerson p) => p.isYou ? (youName ?? shareFallbackName) : p.name;

    final notes = <SettlementRow>[
      if (summary.missingRates.isNotEmpty)
        SettlementRow(
          SettlementRowKind.note,
          'Not included: ${_missingText(summary.missingRates)} (no exchange rate)',
          sign: -1,
        ),
      if (summary.settlements.isNotEmpty)
        const SettlementRow(SettlementRowKind.note, 'Payments recorded by the sender are already subtracted.'),
    ];

    final body = <SettlementRow>[
      SettlementRow(SettlementRowKind.heading, 'Balances ($currency)'),
      for (final b in summary.balances)
        SettlementRow(
          SettlementRowKind.balance,
          split.former.contains(b.person) ? '${who(b.person)} (removed)' : who(b.person),
          amount: _isZero(b.balance) ? 'settled' : _signed(b.balance, currency),
          word: _isZero(b.balance) ? null : (b.balance > 0 ? 'gets back' : 'owes'),
          sign: _isZero(b.balance) ? 0 : (b.balance > 0 ? 1 : -1),
        ),
      const SettlementRow(SettlementRowKind.heading, 'Who pays whom'),
      if (summary.transfers.isEmpty)
        const SettlementRow(SettlementRowKind.transfer, 'Everyone is settled up.')
      else
        for (final t in summary.transfers)
          SettlementRow(
            SettlementRowKind.transfer,
            '${who(t.from)} pays ${who(t.to)}',
            amount: '${t.amount.toStringAsFixed(2)} $currency',
          ),
    ];

    // Keep the picture under the height cap: drop rows from the end and say
    // how many went.
    final fixed = _headerHeight + _footerHeight + notes.fold<double>(0, (s, r) => s + r.height);
    final room = settlementImageMaxHeight - fixed - _rowHeight;
    final rows = <SettlementRow>[];
    var used = 0.0;
    var dropped = 0;
    for (final r in body) {
      if (dropped == 0 && used + r.height <= room) {
        rows.add(r);
        used += r.height;
      } else {
        if (r.kind != SettlementRowKind.heading) dropped++;
      }
    }
    if (dropped > 0) rows.add(SettlementRow(SettlementRowKind.more, 'and $dropped more'));
    rows.addAll(notes);

    return SettlementCard(
      title: trip.title,
      subtitle: 'Who owes whom',
      rows: rows,
      footer: 'Made with Packurbag',
    );
  }
}

/// "2 expenses in USD, 1 expense in EUR".
String _missingText(Map<String, int> missing) {
  final codes = missing.keys.toList()..sort();
  return codes.map((c) => '${missing[c]} ${missing[c] == 1 ? 'expense' : 'expenses'} in $c').join(', ');
}

bool _isZero(double v) => v.abs() < 0.005;

String _signed(double v, String currency) =>
    '${v > 0 ? '+' : '\u2212'}${v.abs().toStringAsFixed(2)} $currency';

TextPainter _painter(
  String text,
  double size,
  ui.Color color, {
  FontWeight weight = FontWeight.w500,
  double? maxWidth,
  int maxLines = 1,
}) {
  final p = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: size, color: color, fontWeight: weight),
    ),
    textDirection: TextDirection.ltr,
    maxLines: maxLines,
    ellipsis: '…',
  );
  p.layout(maxWidth: maxWidth ?? double.infinity);
  return p;
}

/// The PNG bytes of [card], [settlementImageWidth] pixels wide.
Future<Uint8List> renderSettlementPng(SettlementCard card) async {
  final width = settlementImageWidth.toDouble();
  final height = card.height.ceilToDouble();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, width, height));
  final paint = ui.Paint();

  canvas.drawRect(ui.Rect.fromLTWH(0, 0, width, height), paint..color = _paper);
  canvas.drawRect(ui.Rect.fromLTWH(0, 0, width, _headerHeight), paint..color = _headerColor);
  _painter(card.title, 60, _white, weight: FontWeight.w800, maxWidth: width - 2 * _padding)
      .paint(canvas, const ui.Offset(_padding, 52));
  _painter(card.subtitle, 34, const ui.Color(0xFFBFDDE3), maxWidth: width - 2 * _padding)
      .paint(canvas, const ui.Offset(_padding, 140));

  var y = _headerHeight;
  for (final r in card.rows) {
    switch (r.kind) {
      case SettlementRowKind.heading:
        _painter(r.text.toUpperCase(), 28, _muted, weight: FontWeight.w700, maxWidth: width - 2 * _padding)
            .paint(canvas, ui.Offset(_padding, y + 42));
      case SettlementRowKind.note:
        _painter(
          r.text,
          28,
          r.sign < 0 ? _owes : _muted,
          maxWidth: width - 2 * _padding,
          maxLines: 2,
        ).paint(canvas, ui.Offset(_padding, y + 20));
      case SettlementRowKind.more:
        _painter(r.text, 32, _muted, weight: FontWeight.w700, maxWidth: width - 2 * _padding)
            .paint(canvas, ui.Offset(_padding, y + 22));
      case SettlementRowKind.balance || SettlementRowKind.transfer:
        canvas.drawRRect(
          ui.RRect.fromRectAndRadius(
            ui.Rect.fromLTWH(_padding / 2, y + 4, width - _padding, _rowHeight - 8),
            const ui.Radius.circular(18),
          ),
          paint..color = _white,
        );
        final amountColor = r.sign > 0 ? _owed : (r.sign < 0 ? _owes : _muted);
        var rightEdge = width - _padding;
        if (r.amount != null) {
          final a = _painter(r.amount!, 34, amountColor, weight: FontWeight.w800, maxWidth: 420);
          a.paint(canvas, ui.Offset(rightEdge - a.width, y + (_rowHeight - a.height) / 2));
          rightEdge -= a.width + 14;
        }
        if (r.word != null) {
          final w = _painter(r.word!, 28, _muted, maxWidth: 200);
          w.paint(canvas, ui.Offset(rightEdge - w.width, y + (_rowHeight - w.height) / 2));
          rightEdge -= w.width + 14;
        }
        final left = _painter(r.text, 34, _ink, weight: FontWeight.w600, maxWidth: (rightEdge - _padding).clamp(120, width));
        left.paint(canvas, ui.Offset(_padding, y + (_rowHeight - left.height) / 2));
    }
    y += r.height;
  }

  final footer = _painter(card.footer, 28, _muted, weight: FontWeight.w700);
  footer.paint(canvas, ui.Offset((width - footer.width) / 2, height - _footerHeight / 2 - footer.height / 2));

  final image = await recorder.endRecording().toImage(settlementImageWidth, height.toInt());
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
