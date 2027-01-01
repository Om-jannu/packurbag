import 'package:freezed_annotation/freezed_annotation.dart';

import '../utils/upi_id.dart';

part 'split_request.freezed.dart';
part 'split_request.g.dart';

/// Where a payment request stands. [unknown] is any status a newer server
/// might add; it is shown as plain "Updated" and offers no actions.
enum SplitRequestStatus {
  pending,
  @JsonValue('paid_claimed')
  paidClaimed,
  confirmed,
  cancelled,
  declined,
  expired,
  unknown,
}

enum SplitRequestRole { requester, payer, none }

/// An action on a request. [apiName] is what the server expects.
enum SplitRequestAction {
  paid('paid'),
  decline('decline'),
  cancel('cancel'),
  confirm('confirm');

  const SplitRequestAction(this.apiName);
  final String apiName;
}

@freezed
abstract class SplitRequestEvent with _$SplitRequestEvent {
  const factory SplitRequestEvent({
    @JsonKey(unknownEnumValue: SplitRequestStatus.unknown) required SplitRequestStatus status,
    // 'requester', 'payer' or 'system'.
    @Default('system') String by,
    required DateTime at,
  }) = _SplitRequestEvent;

  factory SplitRequestEvent.fromJson(Map<String, dynamic> json) =>
      _$SplitRequestEventFromJson(json);
}

/// A request for money between two Packurbag users. The requester (payee)
/// asked; the payer is asked. Only the requester can confirm that the money
/// arrived: "paid_claimed" is just the payer saying so.
@freezed
abstract class SplitRequest with _$SplitRequest {
  const SplitRequest._();

  const factory SplitRequest({
    required String id,
    required String requesterId,
    required String payerId,
    @Default('Traveler') String requesterName,
    @Default('Traveler') String payerName,
    required int amountMinor,
    required String currency,
    @Default('') String note,
    @Default('') String tripTitle,
    String? requesterUpiId,
    @JsonKey(unknownEnumValue: SplitRequestStatus.unknown) required SplitRequestStatus status,
    @Default(<SplitRequestEvent>[]) List<SplitRequestEvent> events,
    required DateTime createdAt,
    required DateTime updatedAt,
    required DateTime expiresAt,
  }) = _SplitRequest;

  factory SplitRequest.fromJson(Map<String, dynamic> json) => _$SplitRequestFromJson(json);

  double get amount => amountMinor / 100;

  bool get isOpen => status == SplitRequestStatus.pending || status == SplitRequestStatus.paidClaimed;

  bool get isInr => currency == 'INR';

  /// The Pay with UPI button needs an INR request and a valid id the
  /// requester chose to include.
  bool get canPayWithUpi =>
      isInr && requesterUpiId != null && normalizeUpiId(requesterUpiId!) != null;

  SplitRequestRole roleOf(String? userId) {
    if (userId == null) return SplitRequestRole.none;
    if (userId == requesterId) return SplitRequestRole.requester;
    if (userId == payerId) return SplitRequestRole.payer;
    return SplitRequestRole.none;
  }

  /// The other person in the request, from [userId]'s point of view.
  String otherName(String? userId) =>
      roleOf(userId) == SplitRequestRole.requester ? payerName : requesterName;
}
