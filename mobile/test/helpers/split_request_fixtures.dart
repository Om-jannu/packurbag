import 'package:packurbag/models/split_request.dart';

/// Server JSON for one request (requester u1 "asha", payer u2 "bob").
Map<String, Object?> requestJson({
  String id = '0123456789abcdef01234567',
  String requesterId = 'u1',
  String payerId = 'u2',
  String requesterName = 'asha',
  String payerName = 'bob',
  int amountMinor = 125000,
  String currency = 'INR',
  String note = 'Goa trip',
  String tripTitle = 'Goa',
  String? requesterUpiId,
  String status = 'pending',
  List<Map<String, Object?>>? events,
  String updatedAt = '2030-01-01T10:00:00.000Z',
}) =>
    {
      'id': id,
      'requesterId': requesterId,
      'payerId': payerId,
      'requesterName': requesterName,
      'payerName': payerName,
      'amountMinor': amountMinor,
      'currency': currency,
      'note': note,
      'tripTitle': tripTitle,
      'requesterUpiId': ?requesterUpiId,
      'status': status,
      'events': events ??
          [
            {'status': 'pending', 'by': 'requester', 'at': '2030-01-01T09:00:00.000Z'},
          ],
      'createdAt': '2030-01-01T09:00:00.000Z',
      'updatedAt': updatedAt,
      'expiresAt': '2030-04-01T09:00:00.000Z',
    };

SplitRequest makeRequest({
  String id = '0123456789abcdef01234567',
  String requesterId = 'u1',
  String payerId = 'u2',
  int amountMinor = 125000,
  String currency = 'INR',
  String? requesterUpiId,
  String status = 'pending',
  String updatedAt = '2030-01-01T10:00:00.000Z',
  List<Map<String, Object?>>? events,
}) =>
    SplitRequest.fromJson(requestJson(
      id: id,
      requesterId: requesterId,
      payerId: payerId,
      amountMinor: amountMinor,
      currency: currency,
      requesterUpiId: requesterUpiId,
      status: status,
      updatedAt: updatedAt,
      events: events,
    ));
