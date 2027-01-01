import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/split_request.dart';
import 'package:packurbag/models/split_request_card.dart';

import '../helpers/split_request_fixtures.dart';

void main() {
  group('SplitRequest', () {
    test('parses the server JSON', () {
      final r = makeRequest(requesterUpiId: 'asha@okbank', status: 'paid_claimed');
      expect(r.status, SplitRequestStatus.paidClaimed);
      expect(r.amount, 1250.0);
      expect(r.isOpen, isTrue);
      expect(r.isInr, isTrue);
      expect(r.canPayWithUpi, isTrue);
      expect(r.events.single.by, 'requester');
      expect(r.requesterName, 'asha');
    });

    test('an unknown status becomes unknown and is not open', () {
      final r = makeRequest(status: 'on_hold');
      expect(r.status, SplitRequestStatus.unknown);
      expect(r.isOpen, isFalse);
    });

    test('settled statuses are not open', () {
      for (final s in ['confirmed', 'cancelled', 'declined', 'expired']) {
        expect(makeRequest(status: s).isOpen, isFalse, reason: s);
      }
      expect(makeRequest(status: 'pending').isOpen, isTrue);
    });

    test('Pay with UPI needs INR and a valid id', () {
      expect(makeRequest().canPayWithUpi, isFalse);
      expect(makeRequest(requesterUpiId: 'asha@okbank').canPayWithUpi, isTrue);
      expect(makeRequest(requesterUpiId: 'not an id').canPayWithUpi, isFalse);
      expect(makeRequest(currency: 'USD', requesterUpiId: 'asha@okbank').canPayWithUpi, isFalse);
    });

    test('roleOf tells requester, payer and outsiders apart', () {
      final r = makeRequest();
      expect(r.roleOf('u1'), SplitRequestRole.requester);
      expect(r.roleOf('u2'), SplitRequestRole.payer);
      expect(r.roleOf('u3'), SplitRequestRole.none);
      expect(r.roleOf(null), SplitRequestRole.none);
      expect(r.otherName('u1'), 'bob');
      expect(r.otherName('u2'), 'asha');
    });
  });

  group('SplitRequestCard.tryParse', () {
    Map<String, Object?> payload([Map<String, Object?> extra = const {}]) => {
          'v': 1,
          'requestId': '0123456789abcdef01234567',
          'amountMinor': 125000,
          'currency': 'INR',
          'note': 'Dinner',
          'tripTitle': 'Goa',
          ...extra,
        };

    test('accepts a valid payload', () {
      final card = SplitRequestCard.tryParse(payload())!;
      expect(card.requestId, '0123456789abcdef01234567');
      expect(card.amount, 1250.0);
      expect(card.currency, 'INR');
      expect(card.note, 'Dinner');
      expect(card.tripTitle, 'Goa');
    });

    test('note and trip title are optional', () {
      final card = SplitRequestCard.tryParse({
        'v': 1,
        'requestId': '0123456789abcdef01234567',
        'amountMinor': 100,
        'currency': 'USD',
      })!;
      expect(card.note, '');
      expect(card.tripTitle, '');
    });

    test('rejects anything unexpected', () {
      expect(SplitRequestCard.tryParse(null), isNull);
      expect(SplitRequestCard.tryParse('text'), isNull);
      expect(SplitRequestCard.tryParse(payload({'v': 2})), isNull);
      expect(SplitRequestCard.tryParse(payload({'v': null})), isNull);
      expect(SplitRequestCard.tryParse(payload({'requestId': 'nope'})), isNull);
      expect(SplitRequestCard.tryParse(payload({'requestId': 5})), isNull);
      expect(SplitRequestCard.tryParse(payload({'amountMinor': 0})), isNull);
      expect(SplitRequestCard.tryParse(payload({'amountMinor': 100000001})), isNull);
      expect(SplitRequestCard.tryParse(payload({'amountMinor': 1.5})), isNull);
      expect(SplitRequestCard.tryParse(payload({'amountMinor': '100'})), isNull);
      expect(SplitRequestCard.tryParse(payload({'currency': 'rupee'})), isNull);
      expect(SplitRequestCard.tryParse(payload({'currency': 'inr'})), isNull);
      expect(SplitRequestCard.tryParse(payload({'note': 'x' * 101})), isNull);
      expect(SplitRequestCard.tryParse(payload({'tripTitle': 'x' * 81})), isNull);
      expect(SplitRequestCard.tryParse(payload({'note': 5})), isNull);
    });
  });
}
