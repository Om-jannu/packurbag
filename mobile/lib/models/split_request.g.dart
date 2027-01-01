// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'split_request.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_SplitRequestEvent _$SplitRequestEventFromJson(Map<String, dynamic> json) =>
    _SplitRequestEvent(
      status: $enumDecode(
        _$SplitRequestStatusEnumMap,
        json['status'],
        unknownValue: SplitRequestStatus.unknown,
      ),
      by: json['by'] as String? ?? 'system',
      at: DateTime.parse(json['at'] as String),
    );

Map<String, dynamic> _$SplitRequestEventToJson(_SplitRequestEvent instance) =>
    <String, dynamic>{
      'status': _$SplitRequestStatusEnumMap[instance.status]!,
      'by': instance.by,
      'at': instance.at.toIso8601String(),
    };

const _$SplitRequestStatusEnumMap = {
  SplitRequestStatus.pending: 'pending',
  SplitRequestStatus.paidClaimed: 'paid_claimed',
  SplitRequestStatus.confirmed: 'confirmed',
  SplitRequestStatus.cancelled: 'cancelled',
  SplitRequestStatus.declined: 'declined',
  SplitRequestStatus.expired: 'expired',
  SplitRequestStatus.unknown: 'unknown',
};

_SplitRequest _$SplitRequestFromJson(Map<String, dynamic> json) =>
    _SplitRequest(
      id: json['id'] as String,
      requesterId: json['requesterId'] as String,
      payerId: json['payerId'] as String,
      requesterName: json['requesterName'] as String? ?? 'Traveler',
      payerName: json['payerName'] as String? ?? 'Traveler',
      amountMinor: (json['amountMinor'] as num).toInt(),
      currency: json['currency'] as String,
      note: json['note'] as String? ?? '',
      tripTitle: json['tripTitle'] as String? ?? '',
      requesterUpiId: json['requesterUpiId'] as String?,
      status: $enumDecode(
        _$SplitRequestStatusEnumMap,
        json['status'],
        unknownValue: SplitRequestStatus.unknown,
      ),
      events:
          (json['events'] as List<dynamic>?)
              ?.map(
                (e) => SplitRequestEvent.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const <SplitRequestEvent>[],
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      expiresAt: DateTime.parse(json['expiresAt'] as String),
    );

Map<String, dynamic> _$SplitRequestToJson(_SplitRequest instance) =>
    <String, dynamic>{
      'id': instance.id,
      'requesterId': instance.requesterId,
      'payerId': instance.payerId,
      'requesterName': instance.requesterName,
      'payerName': instance.payerName,
      'amountMinor': instance.amountMinor,
      'currency': instance.currency,
      'note': instance.note,
      'tripTitle': instance.tripTitle,
      'requesterUpiId': instance.requesterUpiId,
      'status': _$SplitRequestStatusEnumMap[instance.status]!,
      'events': instance.events,
      'createdAt': instance.createdAt.toIso8601String(),
      'updatedAt': instance.updatedAt.toIso8601String(),
      'expiresAt': instance.expiresAt.toIso8601String(),
    };
