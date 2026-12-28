import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/itinerary_item.dart';
import 'package:packurbag/models/packing_item.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/itinerary_share.dart';

ItineraryItem item(
  String id,
  String text,
  int day, {
  String location = '',
  int priority = 0,
  bool completed = false,
}) =>
    ItineraryItem(
      id: id,
      text: text,
      date: DateTime.utc(2026, 12, day),
      location: location,
      priority: priority,
      completed: completed,
    );

Trip trip(List<ItineraryItem> items) => Trip(
      id: 't1',
      title: 'Goa Escape',
      destination: 'Goa',
      startDate: DateTime.utc(2026, 12, 1),
      endDate: DateTime.utc(2026, 12, 5),
      budgetAmount: 98765,
      packingItems: const [PackingItem(id: 'p1', text: 'SECRET passport')],
      expenses: [
        Expense(
          id: 'e1',
          title: 'SECRET hotel deposit',
          amount: 4321,
          date: DateTime.utc(2026, 12, 1),
        ),
      ],
      itinerary: items,
    );

void main() {
  final sample = trip([
    item('i2', 'Fort', 3, location: 'Aguada Fort'),
    item('i1', 'Beach', 2, location: 'Baga'),
    item('i3', 'Dinner', 2, priority: 3),
  ]);

  group('selectItems', () {
    test('sorts by day, then higher priority, then added order', () {
      expect(selectItems(sample, null).map((i) => i.id), ['i3', 'i1', 'i2']);
    });

    test('one day returns only that day', () {
      expect(selectItems(sample, DateTime.utc(2026, 12, 3)).map((i) => i.id), ['i2']);
      expect(selectItems(sample, DateTime.utc(2026, 12, 4)), isEmpty);
    });

    test('daysWithItems lists days that have items, oldest first', () {
      expect(daysWithItems(sample), [DateTime.utc(2026, 12, 2), DateTime.utc(2026, 12, 3)]);
    });
  });

  group('buildItineraryText', () {
    test('lists the trip, days and places', () {
      expect(
        buildItineraryText(sample),
        'Goa Escape\nGoa · 1 Dec – 5 Dec 2026\n\n'
        'Day 2 · Wed 2 Dec\n- Dinner\n- Beach (Baga)\n\n'
        'Day 3 · Thu 3 Dec\n- Fort (Aguada Fort)\n\n'
        'Shared from Packurbag',
      );
    });

    test('one day only includes that day', () {
      final text = buildItineraryText(sample, day: DateTime.utc(2026, 12, 3));
      expect(text, contains('Fort (Aguada Fort)'));
      expect(text, isNot(contains('Beach')));
      expect(text, isNot(contains('Day 2')));
    });

    test('shows both years when the trip crosses a year', () {
      final crossing = sample.copyWith(endDate: DateTime.utc(2027, 1, 2));
      expect(buildItineraryText(crossing), contains('Goa · 1 Dec 2026 – 2 Jan 2027'));
    });

    test('says so when nothing is planned', () {
      expect(buildItineraryText(trip([])), contains('No activities planned.'));
    });

    test('never includes budget, expenses, packing, or completed state', () {
      final text = buildItineraryText(trip([item('i1', 'Beach', 2, completed: true, priority: 4)]));
      for (final secret in ['SECRET', '98765', '4321', 'INR', 'budget', 'Budget']) {
        expect(text, isNot(contains(secret)));
      }
      expect(buildIcs(sample), isNot(contains('SECRET')));
      expect(jsonEncode(buildSharePayload(sample).payload), isNot(contains('SECRET')));
    });
  });

  group('splitForChat', () {
    test('keeps short text in one message', () {
      expect(splitForChat('hello\n\nworld'), ['hello\n\nworld']);
    });

    test('breaks between blocks and keeps every part within the limit', () {
      final text = List.generate(30, (i) => 'Day $i\n- ${'x' * 60}').join('\n\n');
      final parts = splitForChat(text);
      expect(parts.length, greaterThan(1));
      expect(parts.every((p) => p.length <= 1000), isTrue);
      for (final part in parts) {
        // Whole blocks only: no block is cut in half.
        expect(part.split('\n\n').every((b) => RegExp(r'^Day \d+\n- x{60}$').hasMatch(b)), isTrue);
      }
    });

    test('breaks between lines when one block is too long', () {
      final text = List.generate(40, (i) => '- activity $i ${'y' * 40}').join('\n');
      final parts = splitForChat(text);
      expect(parts.length, greaterThan(1));
      expect(parts.every((p) => p.length <= 1000), isTrue);
      expect(parts.join('\n'), text);
    });

    test('trims a single line that is longer than the limit', () {
      final parts = splitForChat('z' * 2500);
      expect(parts.single.length, 1000);
      expect(parts.single.endsWith('…'), isTrue);
    });

    test('counts multi-byte text the way the server does and never splits an emoji', () {
      final parts = splitForChat('😀' * 800); // 1,600 UTF-16 units on one line
      expect(parts.single.length, lessThanOrEqualTo(1000));
      expect(parts.single.codeUnitAt(parts.single.length - 2) & 0xFC00, isNot(0xD800));
      final many = splitForChat(List.generate(60, (i) => '- 日本語の予定 $i ${'あ' * 30}').join('\n'));
      expect(many.every((p) => p.length <= 1000), isTrue);
    });
  });

  group('chatParts', () {
    test('fits a small trip in one message', () {
      final result = chatParts(sample);
      expect(result.parts, hasLength(1));
      expect(result.omittedItems, 0);
      expect(result.parts.single, buildItineraryText(sample));
    });

    test('trims to maxParts and says how many activities are left out', () {
      final big = trip([
        for (var i = 0; i < 150; i++) item('i$i', 'Activity number $i ${'a' * 60}', 1 + i % 5, location: 'Somewhere'),
      ]);
      final result = chatParts(big);
      expect(result.parts.length, lessThanOrEqualTo(4));
      expect(result.parts.every((p) => p.length <= 1000), isTrue);
      expect(result.omittedItems, greaterThan(0));
      expect(
        result.parts.join('\n'),
        contains('+${result.omittedItems} more activities. Open Packurbag to see all.'),
      );
      expect(result.parts.last, contains('Shared from Packurbag'));
    });

    test('trims to a smaller maxParts too', () {
      final almost = trip([
        for (var i = 0; i < 80; i++) item('i$i', 'Stop $i ${'b' * 150}', 2),
      ]);
      final result = chatParts(almost, maxParts: 2);
      expect(result.parts.length, lessThanOrEqualTo(2));
      expect(result.omittedItems, greaterThan(0));
    });
  });

  group('buildIcs', () {
    final now = DateTime.utc(2026, 11, 20, 8, 30, 5);

    test('writes one all-day event per activity with CRLF line endings', () {
      final ics = buildIcs(sample, now: now);
      expect(ics, startsWith('BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Packurbag//Itinerary//EN\r\nCALSCALE:GREGORIAN\r\n'));
      expect(ics, endsWith('END:VCALENDAR\r\n'));
      expect(RegExp(r'(?<!\r)\n').hasMatch(ics), isFalse);
      expect('BEGIN:VEVENT'.allMatches(ics), hasLength(3));
      expect(ics, contains('DTSTAMP:20261120T083005Z'));
      expect(ics, contains('UID:i1@packurbag'));
      expect(ics, contains('SUMMARY:Beach'));
      expect(ics, contains('LOCATION:Baga'));
      expect(ics, contains('DESCRIPTION:Goa Escape · Goa'));
    });

    test('DTEND is the next day, also across a month end', () {
      final ics = buildIcs(
        trip([
          ItineraryItem(id: 'a', text: 'New Year', date: DateTime.utc(2026, 12, 31)),
        ]),
        now: now,
      );
      expect(ics, contains('DTSTART;VALUE=DATE:20261231\r\n'));
      expect(ics, contains('DTEND;VALUE=DATE:20270101\r\n'));
    });

    test('uids are unique and a day filter limits events', () {
      final all = buildIcs(sample, now: now);
      final uids = RegExp(r'UID:(.*)\r\n').allMatches(all).map((m) => m.group(1)).toList();
      expect(uids.toSet(), hasLength(3));
      final day = buildIcs(sample, day: DateTime.utc(2026, 12, 3), now: now);
      expect('BEGIN:VEVENT'.allMatches(day), hasLength(1));
    });

    test('escapes backslash, semicolon, comma and newlines', () {
      final ics = buildIcs(
        trip([item('a', 'Lunch; tacos, beer\\wine\nsecond', 2, location: 'A, B')]),
        now: now,
      );
      expect(ics, contains(r'SUMMARY:Lunch\; tacos\, beer\\wine\nsecond'));
      expect(ics, contains(r'LOCATION:A\, B'));
    });

    test('folds long lines at 75 octets without splitting characters', () {
      final ics = buildIcs(trip([item('a', '日本語' * 40, 2)]), now: now);
      for (final line in ics.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: line);
      }
      // Unfolding gives the original text back.
      final unfolded = ics.replaceAll('\r\n ', '');
      expect(unfolded, contains('SUMMARY:${'日本語' * 40}'));
    });
  });

  test('shareFileName builds a safe file name', () {
    expect(shareFileName('Goa Escape!', 'ics'), 'itinerary-goa-escape.ics');
    expect(shareFileName('日本', 'pdf'), 'itinerary-itinerary.pdf');
    expect(shareFileName('a' * 100, 'ics').length, lessThan(60));
  });

  group('buildSharePayload', () {
    test('has only the shared fields, no ids or completed state', () {
      final result = buildSharePayload(trip([item('i1', 'Beach', 2, location: 'Baga', completed: true)]));
      expect(result.omittedItems, 0);
      expect(result.payload, {
        'v': 1,
        'title': 'Goa Escape',
        'destination': 'Goa',
        'startDate': '2026-12-01',
        'endDate': '2026-12-05',
        'items': [
          {'text': 'Beach', 'date': '2026-12-02', 'location': 'Baga', 'priority': 0},
        ],
      });
    });

    test('one day sets the day as the range and adds it to the title', () {
      final result = buildSharePayload(sample, day: DateTime.utc(2026, 12, 3));
      expect(result.payload['title'], 'Goa Escape · Thu 3 Dec');
      expect(result.payload['startDate'], '2026-12-03');
      expect(result.payload['endDate'], '2026-12-03');
      expect((result.payload['items'] as List), hasLength(1));
    });

    test('keeps at most 100 activities and stays under the size limit', () {
      final many = trip([
        for (var i = 0; i < 150; i++) item('i$i', 'Stop $i', 2),
      ]);
      final result = buildSharePayload(many);
      expect((result.payload['items'] as List), hasLength(100));
      expect(result.omittedItems, 50);

      final huge = trip([
        for (var i = 0; i < 100; i++) item('i$i', 'あ' * 500, 2, location: 'い' * 200),
      ]);
      final trimmed = buildSharePayload(huge);
      expect(utf8.encode(jsonEncode(trimmed.payload)).length, lessThanOrEqualTo(38 * 1024));
      expect(trimmed.omittedItems, greaterThan(0));
    });
  });

  group('buildCardShare', () {
    test('text equals the chat text when it fits in one message', () {
      final small = trip([item('i1', 'Beach', 2, location: 'Baga'), item('i2', 'Fort', 3)]);
      final card = buildCardShare(small);
      expect(card.text, buildItineraryText(small));
      expect(card.omittedItems, 0);
    });

    test('long text fits the limit, says how many are left out and matches the card', () {
      final long = trip([for (var i = 0; i < 60; i++) item('i$i', 'Activity number $i with a long title', 2, location: 'Somewhere')]);
      final card = buildCardShare(long);
      expect(card.text.length, lessThanOrEqualTo(chatMessageMaxLength));
      expect(card.text, contains('more activities. Open Packurbag to see all.'));
      expect(card.text, contains('Activity number 0 '));
      expect(card.omittedItems, 0);
      expect((card.payload['items'] as List), hasLength(60));
    });

    test('reports activities the card itself leaves out', () {
      final many = trip([for (var i = 0; i < 150; i++) item('i$i', 'S$i', 2)]);
      final card = buildCardShare(many);
      expect(card.omittedItems, 50);
      expect(card.text.length, lessThanOrEqualTo(chatMessageMaxLength));
      expect(card.text, contains('more activities'));
    });
  });
}
