import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils.dart';

// These must pass in any timezone: the suite is also run with
// TZ=Asia/Kolkata and TZ=America/Los_Angeles.
void main() {
  group('stored dates', () {
    test('toStoredDate keeps the picked calendar day at midnight UTC', () {
      expect(toStoredDate(DateTime(2026, 12, 1, 20, 0)).toIso8601String(),
          '2026-12-01T00:00:00.000Z');
    });

    test('toStoredDateTime keeps the wall-clock time in UTC fields', () {
      expect(toStoredDateTime(DateTime(2026, 12, 1, 20, 15)).toIso8601String(),
          '2026-12-01T20:15:00.000Z');
    });

    test('calendarDayOf reads the UTC fields, never the local day', () {
      expect(calendarDayOf(DateTime.parse('2026-12-01T20:00:00.000Z')), DateTime.utc(2026, 12, 1));
      expect(calendarDayOf(DateTime.parse('2026-12-01T23:59:00.000Z')), DateTime.utc(2026, 12, 1));
    });

    test('toStoredDate of a calendar day is that same day', () {
      final day = calendarDayOf(DateTime.parse('2026-12-01T20:00:00.000Z'));
      expect(toStoredDate(day), day);
    });

    test('todayDate differences are whole days across a DST change', () {
      // 29 March 2026 is when much of Europe moves its clocks forward.
      final before = todayDate(DateTime(2026, 3, 28, 23));
      final after = todayDate(DateTime(2026, 3, 29, 1));
      expect(after.difference(before), const Duration(days: 1));
    });
  });

  group('formatAmountForInput', () {
    test('keeps decimals and drops a trailing .0', () {
      expect(formatAmountForInput(12.5), '12.5');
      expect(formatAmountForInput(13), '13');
      expect(formatAmountForInput(12.345), '12.345');
      expect(formatAmountForInput(1e12), '1000000000000');
    });
  });

  group('timeAgo', () {
    final now = DateTime(2026, 3, 20, 12);
    test('uses minutes, hours and days, then the date', () {
      expect(timeAgo(now.subtract(const Duration(seconds: 59)), now), 'just now');
      expect(timeAgo(now.subtract(const Duration(minutes: 1)), now), '1 min ago');
      expect(timeAgo(now.subtract(const Duration(minutes: 59)), now), '59 min ago');
      expect(timeAgo(now.subtract(const Duration(hours: 1)), now), '1 h ago');
      expect(timeAgo(now.subtract(const Duration(hours: 23)), now), '23 h ago');
      expect(timeAgo(now.subtract(const Duration(days: 1)), now), '1 day ago');
      expect(timeAgo(now.subtract(const Duration(days: 6)), now), '6 days ago');
      expect(timeAgo(DateTime(2026, 3, 4, 12), now), '4 Mar');
    });
  });
  group('parseAmount', () {
    test('accepts a decimal comma and surrounding spaces', () {
      expect(parseAmount('12,50'), 12.5);
      expect(parseAmount(' 12.5 '), 12.5);
    });

    test('rejects a thousands separator and text', () {
      expect(parseAmount('1,000'), isNull);
      expect(parseAmount('abc'), isNull);
    });
  });
}
