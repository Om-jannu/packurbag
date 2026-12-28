import 'package:freezed_annotation/freezed_annotation.dart';

part 'traveler_message.freezed.dart';
part 'traveler_message.g.dart';

@freezed
abstract class TravelerMessage with _$TravelerMessage {
  const factory TravelerMessage({
    @JsonKey(name: '_id') required String id,
    required String conversationId,
    required String senderId,
    required String receiverId,
    required String text,
    required DateTime createdAt,
    // 'text' (also for messages from before 1.4.0, which have no type) or
    // 'itinerary'. Unknown types are shown as their plain text.
    @Default('text') String type,
    Map<String, dynamic>? payload,
  }) = _TravelerMessage;

  factory TravelerMessage.fromJson(Map<String, dynamic> json) =>
      _$TravelerMessageFromJson(json);
}
