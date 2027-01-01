// A small CSV writer (RFC 4180), so the app needs no csv package.

/// A cell written exactly as given (an already formatted number such as
/// "12.50"). Text cells never are: see [encodeCsv].
class CsvRaw {
  const CsvRaw(this.text);
  final String text;
}

/// A money cell with two decimals, e.g. `csvMoney(5)` is `5.00`.
CsvRaw csvMoney(num value) => CsvRaw(value.toStringAsFixed(2));

/// Rows as CSV text with `\r\n` row ends.
///
/// A field containing a comma, a double quote, a line break, or starting or
/// ending with a space is wrapped in double quotes, and quotes inside it are
/// doubled. A `null` is an empty cell, a `num` is written with `toString`, a
/// [CsvRaw] as it is. A text cell that starts with `=`, `+`, `-`, `@`, a tab
/// or a carriage return gets a leading `'` so a spreadsheet does not run it
/// as a formula. With [bom] the text starts with a UTF-8 byte order mark,
/// which lets Excel read non-Latin names.
String encodeCsv(List<List<Object?>> rows, {bool bom = true}) {
  final out = StringBuffer();
  if (bom) out.write('\uFEFF');
  for (final row in rows) {
    out.write(row.map(_cell).join(','));
    out.write('\r\n');
  }
  return out.toString();
}

String _cell(Object? value) {
  if (value == null) return '';
  if (value is CsvRaw) return value.text;
  if (value is num) return value.toString();
  var text = value.toString();
  if (text.isNotEmpty && '=+-@\t\r'.contains(text[0])) text = "'$text";
  final needsQuotes = text.contains(RegExp('[,"\r\n]')) || text.startsWith(' ') || text.endsWith(' ');
  return needsQuotes ? '"${text.replaceAll('"', '""')}"' : text;
}
