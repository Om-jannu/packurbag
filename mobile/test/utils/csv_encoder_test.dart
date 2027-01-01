import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/csv_encoder.dart';

void main() {
  String enc(List<List<Object?>> rows) => encodeCsv(rows, bom: false);

  test('plain cells are joined with commas and CRLF row ends', () {
    expect(enc([['a', 'b'], ['c', 'd']]), 'a,b\r\nc,d\r\n');
  });

  test('commas, quotes and line breaks are quoted, quotes doubled', () {
    expect(enc([['a,b']]), '"a,b"\r\n');
    expect(enc([['say "hi"']]), '"say ""hi"""\r\n');
    expect(enc([['line1\nline2']]), '"line1\nline2"\r\n');
    expect(enc([['x\r\ny']]), '"x\r\ny"\r\n');
  });

  test('leading and trailing spaces are kept by quoting', () {
    expect(enc([[' a', 'b ', 'c d']]), '" a","b ",c d\r\n');
  });

  test('null is empty, numbers use toString, money has two decimals', () {
    expect(enc([[null, 5, 2.5, -3, csvMoney(5), csvMoney(-1.5)]]), ',5,2.5,-3,5.00,-1.50\r\n');
  });

  test('empty rows and an empty list', () {
    expect(enc([]), '');
    expect(enc([[]]), '\r\n');
  });

  test('text starting with a formula character gets a leading apostrophe', () {
    expect(enc([['=SUM(A1)', '+1', '-1', '@x', '\tx']]), "'=SUM(A1),'+1,'-1,'@x,'\tx\r\n");
    expect(enc([['\rx']]), "\"'\rx\"\r\n");
    expect(enc([['a=b']]), 'a=b\r\n');
  });

  test('the BOM is on by default and is UTF-8', () {
    final bytes = utf8.encode(encodeCsv([['a']]));
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
  });

  test('non-Latin names survive a UTF-8 round trip', () {
    const names = ['Ana José', 'राज', '李雷'];
    final bytes = utf8.encode(encodeCsv([names]));
    // The decoder drops the byte order mark.
    expect(utf8.decode(bytes), '${names.join(',')}\r\n');
  });
}
