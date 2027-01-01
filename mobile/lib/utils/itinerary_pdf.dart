import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/itinerary_item.dart';
import '../models/trip.dart';
import '../utils.dart';
import 'itinerary_share.dart';

// A printable itinerary, built on the phone with the bundled Plus Jakarta Sans
// (assets/fonts). Like every share, it reads only the title, destination,
// dates and itinerary of the trip: no budget, expenses, packing or documents.
//
// Plus Jakarta Sans covers Latin scripts. A character it lacks (Devanagari,
// Chinese, emoji, ...) would print as a blank, so [unsupportedCharacters]
// tells the UI which ones to warn about before sharing.

const _fontAssets = {
  'regular': 'assets/fonts/PlusJakartaSans-Regular.ttf',
  'bold': 'assets/fonts/PlusJakartaSans-Bold.ttf',
  'italic': 'assets/fonts/PlusJakartaSans-MediumItalic.ttf',
  'boldItalic': 'assets/fonts/PlusJakartaSans-BoldItalic.ttf',
};

const _brand = PdfColor.fromInt(0xFF075E72);
const _muted = PdfColor.fromInt(0xFF5B6B72);

class _Fonts {
  _Fonts(this.regular, this.bold, this.italic, this.boldItalic);
  final ByteData regular;
  final ByteData bold;
  final ByteData italic;
  final ByteData boldItalic;
}

_Fonts? _fonts;
TtfParser? _regularParser;

Future<_Fonts> _loadFonts(AssetBundle bundle) async {
  final cached = _fonts;
  if (cached != null) return cached;
  final data = {
    for (final entry in _fontAssets.entries) entry.key: await bundle.load(entry.value),
  };
  return _fonts = _Fonts(data['regular']!, data['bold']!, data['italic']!, data['boldItalic']!);
}

/// The bundled Plus Jakarta Sans as a PDF theme, shared by every PDF the app
/// builds.
Future<pw.ThemeData> loadPdfTheme({AssetBundle? bundle}) async {
  final fonts = await _loadFonts(bundle ?? rootBundle);
  return pw.ThemeData.withFont(
    base: pw.Font.ttf(fonts.regular),
    bold: pw.Font.ttf(fonts.bold),
    italic: pw.Font.ttf(fonts.italic),
    boldItalic: pw.Font.ttf(fonts.boldItalic),
  );
}

/// Characters in [text] that the PDF font has no glyph for. Whitespace and
/// control characters never count.
Future<Set<String>> unsupportedCharacters(String text, {AssetBundle? bundle}) async {
  final fonts = await _loadFonts(bundle ?? rootBundle);
  final parser = _regularParser ??= TtfParser(fonts.regular);
  final missing = <String>{};
  for (final rune in text.runes) {
    if (rune <= 0x20 || (rune >= 0x7F && rune <= 0x9F) || rune == 0x200B) continue;
    if (!parser.charToGlyphIndexMap.containsKey(rune)) {
      missing.add(String.fromCharCode(rune));
    }
  }
  return missing;
}

/// Every piece of text that [buildItineraryPdf] prints for the same choice.
String itineraryPdfText(Trip trip, {DateTime? day}) {
  return [
    trip.title,
    trip.destination,
    for (final item in selectItems(trip, day)) ...[item.text, item.location],
  ].join('\n');
}

String _dayHeading(Trip trip, DateTime day) {
  final number = day.difference(calendarDayOf(trip.startDate)).inDays + 1;
  final date = DateFormat('EEEE, d MMMM').format(day);
  return number >= 1 ? 'Day $number · $date' : date;
}

String _dateRange(Trip trip) {
  final full = DateFormat('d MMM yyyy');
  final start = calendarDayOf(trip.startDate);
  final end = calendarDayOf(trip.endDate);
  return start == end ? full.format(start) : '${full.format(start)} – ${full.format(end)}';
}

/// The PDF bytes for the whole trip, or for [day] (a stored calendar day) only.
Future<Uint8List> buildItineraryPdf(Trip trip, {DateTime? day, AssetBundle? bundle}) async {
  final theme = await loadPdfTheme(bundle: bundle);
  final items = selectItems(trip, day);
  final byDay = <DateTime, List<ItineraryItem>>{};
  for (final item in items) {
    byDay.putIfAbsent(calendarDayOf(item.date), () => []).add(item);
  }
  final doc = pw.Document(title: trip.title, creator: 'Packurbag');
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(44, 48, 44, 48),
        theme: theme,
      ),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Packurbag · page ${context.pageNumber} of ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: _muted),
        ),
      ),
      build: (context) => [
        pw.Text(
          trip.title,
          style: const pw.TextStyle(fontSize: 26, fontWeight: pw.FontWeight.bold, color: _brand),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          '${trip.destination} · ${_dateRange(trip)}',
          style: const pw.TextStyle(fontSize: 12, color: _muted),
        ),
        pw.SizedBox(height: 6),
        pw.Divider(color: _brand, thickness: 1.5),
        pw.SizedBox(height: 8),
        if (byDay.isEmpty)
          pw.Text('No activities planned.', style: const pw.TextStyle(fontSize: 12))
        else
          for (final entry in (byDay.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) ...[
            pw.SizedBox(height: 10),
            pw.Text(
              _dayHeading(trip, entry.key),
              style: const pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: _brand),
            ),
            pw.SizedBox(height: 4),
            for (final item in entry.value) _itemRow(item),
          ],
      ],
    ),
  );
  return doc.save();
}

pw.Widget _itemRow(ItineraryItem item) {
  final place = item.location.trim();
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          width: 9,
          height: 9,
          margin: const pw.EdgeInsets.only(top: 3, right: 8),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _brand, width: 1),
            borderRadius: pw.BorderRadius.circular(2),
          ),
        ),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(item.text.trim(), style: const pw.TextStyle(fontSize: 12)),
              if (place.isNotEmpty)
                pw.Text(place, style: const pw.TextStyle(fontSize: 10, color: _muted)),
            ],
          ),
        ),
      ],
    ),
  );
}
