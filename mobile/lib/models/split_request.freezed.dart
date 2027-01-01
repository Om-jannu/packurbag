// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'split_request.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$SplitRequestEvent {

@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) SplitRequestStatus get status; String get by; DateTime get at;
/// Create a copy of SplitRequestEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SplitRequestEventCopyWith<SplitRequestEvent> get copyWith => _$SplitRequestEventCopyWithImpl<SplitRequestEvent>(this as SplitRequestEvent, _$identity);

  /// Serializes this SplitRequestEvent to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SplitRequestEvent;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SplitRequestEvent&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.by, _this.by) || other.by == _this.by)&&(identical(other.at, _this.at) || other.at == _this.at));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SplitRequestEvent;
  return Object.hash(runtimeType,_this.status,_this.by,_this.at);
}

@override
String toString() {
  final _this = this as SplitRequestEvent;
  return 'SplitRequestEvent(status: ${_this.status}, by: ${_this.by}, at: ${_this.at})';
}


}

/// @nodoc
abstract mixin class $SplitRequestEventCopyWith<$Res>  {
  factory $SplitRequestEventCopyWith(SplitRequestEvent value, $Res Function(SplitRequestEvent) _then) = _$SplitRequestEventCopyWithImpl;
@useResult
$Res call({
@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) SplitRequestStatus status, String by, DateTime at
});




}
/// @nodoc
class _$SplitRequestEventCopyWithImpl<$Res>
    implements $SplitRequestEventCopyWith<$Res> {
  _$SplitRequestEventCopyWithImpl(this._self, this._then);

  final SplitRequestEvent _self;
  final $Res Function(SplitRequestEvent) _then;

/// Create a copy of SplitRequestEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? by = null,Object? at = null,}) {
  return _then(SplitRequestEvent(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as SplitRequestStatus,by: null == by ? _self.by : by // ignore: cast_nullable_to_non_nullable
as String,at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [SplitRequestEvent].
extension SplitRequestEventPatterns on SplitRequestEvent {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SplitRequestEvent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SplitRequestEvent() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SplitRequestEvent value)  $default,){
final _that = this;
switch (_that) {
case _SplitRequestEvent():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SplitRequestEvent value)?  $default,){
final _that = this;
switch (_that) {
case _SplitRequestEvent() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(unknownEnumValue: SplitRequestStatus.unknown)  SplitRequestStatus status,  String by,  DateTime at)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SplitRequestEvent() when $default != null:
return $default(_that.status,_that.by,_that.at);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(unknownEnumValue: SplitRequestStatus.unknown)  SplitRequestStatus status,  String by,  DateTime at)  $default,) {final _that = this;
switch (_that) {
case _SplitRequestEvent():
return $default(_that.status,_that.by,_that.at);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(unknownEnumValue: SplitRequestStatus.unknown)  SplitRequestStatus status,  String by,  DateTime at)?  $default,) {final _that = this;
switch (_that) {
case _SplitRequestEvent() when $default != null:
return $default(_that.status,_that.by,_that.at);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SplitRequestEvent implements SplitRequestEvent {
  const _SplitRequestEvent({@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) required this.status, this.by = 'system', required this.at});
  factory _SplitRequestEvent.fromJson(Map<String, dynamic> json) => _$SplitRequestEventFromJson(json);

@override@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) final  SplitRequestStatus status;
@override@JsonKey() final  String by;
@override final  DateTime at;

/// Create a copy of SplitRequestEvent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SplitRequestEventCopyWith<_SplitRequestEvent> get copyWith => __$SplitRequestEventCopyWithImpl<_SplitRequestEvent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SplitRequestEventToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SplitRequestEvent&&(identical(other.status, status) || other.status == status)&&(identical(other.by, by) || other.by == by)&&(identical(other.at, at) || other.at == at));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,status,by,at);
}

@override
String toString() {
    return 'SplitRequestEvent(status: $status, by: $by, at: $at)';
}


}

/// @nodoc
abstract mixin class _$SplitRequestEventCopyWith<$Res> implements $SplitRequestEventCopyWith<$Res> {
  factory _$SplitRequestEventCopyWith(_SplitRequestEvent value, $Res Function(_SplitRequestEvent) _then) = __$SplitRequestEventCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) SplitRequestStatus status, String by, DateTime at
});




}
/// @nodoc
class __$SplitRequestEventCopyWithImpl<$Res>
    implements _$SplitRequestEventCopyWith<$Res> {
  __$SplitRequestEventCopyWithImpl(this._self, this._then);

  final _SplitRequestEvent _self;
  final $Res Function(_SplitRequestEvent) _then;

/// Create a copy of SplitRequestEvent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? by = null,Object? at = null,}) {
  return _then(_SplitRequestEvent(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as SplitRequestStatus,by: null == by ? _self.by : by // ignore: cast_nullable_to_non_nullable
as String,at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$SplitRequest {

 String get id; String get requesterId; String get payerId; String get requesterName; String get payerName; int get amountMinor; String get currency; String get note; String get tripTitle; String? get requesterUpiId;@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) SplitRequestStatus get status; List<SplitRequestEvent> get events; DateTime get createdAt; DateTime get updatedAt; DateTime get expiresAt;
/// Create a copy of SplitRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SplitRequestCopyWith<SplitRequest> get copyWith => _$SplitRequestCopyWithImpl<SplitRequest>(this as SplitRequest, _$identity);

  /// Serializes this SplitRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SplitRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SplitRequest&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.requesterId, _this.requesterId) || other.requesterId == _this.requesterId)&&(identical(other.payerId, _this.payerId) || other.payerId == _this.payerId)&&(identical(other.requesterName, _this.requesterName) || other.requesterName == _this.requesterName)&&(identical(other.payerName, _this.payerName) || other.payerName == _this.payerName)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.tripTitle, _this.tripTitle) || other.tripTitle == _this.tripTitle)&&(identical(other.requesterUpiId, _this.requesterUpiId) || other.requesterUpiId == _this.requesterUpiId)&&(identical(other.status, _this.status) || other.status == _this.status)&&const DeepCollectionEquality().equals(other.events, _this.events)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.expiresAt, _this.expiresAt) || other.expiresAt == _this.expiresAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SplitRequest;
  return Object.hash(runtimeType,_this.id,_this.requesterId,_this.payerId,_this.requesterName,_this.payerName,_this.amountMinor,_this.currency,_this.note,_this.tripTitle,_this.requesterUpiId,_this.status,const DeepCollectionEquality().hash(_this.events),_this.createdAt,_this.updatedAt,_this.expiresAt);
}

@override
String toString() {
  final _this = this as SplitRequest;
  return 'SplitRequest(id: ${_this.id}, requesterId: ${_this.requesterId}, payerId: ${_this.payerId}, requesterName: ${_this.requesterName}, payerName: ${_this.payerName}, amountMinor: ${_this.amountMinor}, currency: ${_this.currency}, note: ${_this.note}, tripTitle: ${_this.tripTitle}, requesterUpiId: ${_this.requesterUpiId}, status: ${_this.status}, events: ${_this.events}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt}, expiresAt: ${_this.expiresAt})';
}


}

/// @nodoc
abstract mixin class $SplitRequestCopyWith<$Res>  {
  factory $SplitRequestCopyWith(SplitRequest value, $Res Function(SplitRequest) _then) = _$SplitRequestCopyWithImpl;
@useResult
$Res call({
 String id, String requesterId, String payerId, String requesterName, String payerName, int amountMinor, String currency, String note, String tripTitle, String? requesterUpiId,@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) SplitRequestStatus status, List<SplitRequestEvent> events, DateTime createdAt, DateTime updatedAt, DateTime expiresAt
});




}
/// @nodoc
class _$SplitRequestCopyWithImpl<$Res>
    implements $SplitRequestCopyWith<$Res> {
  _$SplitRequestCopyWithImpl(this._self, this._then);

  final SplitRequest _self;
  final $Res Function(SplitRequest) _then;

/// Create a copy of SplitRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? requesterId = null,Object? payerId = null,Object? requesterName = null,Object? payerName = null,Object? amountMinor = null,Object? currency = null,Object? note = null,Object? tripTitle = null,Object? requesterUpiId = freezed,Object? status = null,Object? events = null,Object? createdAt = null,Object? updatedAt = null,Object? expiresAt = null,}) {
  return _then(SplitRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,requesterId: null == requesterId ? _self.requesterId : requesterId // ignore: cast_nullable_to_non_nullable
as String,payerId: null == payerId ? _self.payerId : payerId // ignore: cast_nullable_to_non_nullable
as String,requesterName: null == requesterName ? _self.requesterName : requesterName // ignore: cast_nullable_to_non_nullable
as String,payerName: null == payerName ? _self.payerName : payerName // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,note: null == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String,tripTitle: null == tripTitle ? _self.tripTitle : tripTitle // ignore: cast_nullable_to_non_nullable
as String,requesterUpiId: freezed == requesterUpiId ? _self.requesterUpiId : requesterUpiId // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as SplitRequestStatus,events: null == events ? _self.events : events // ignore: cast_nullable_to_non_nullable
as List<SplitRequestEvent>,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,expiresAt: null == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [SplitRequest].
extension SplitRequestPatterns on SplitRequest {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SplitRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SplitRequest() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SplitRequest value)  $default,){
final _that = this;
switch (_that) {
case _SplitRequest():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SplitRequest value)?  $default,){
final _that = this;
switch (_that) {
case _SplitRequest() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String requesterId,  String payerId,  String requesterName,  String payerName,  int amountMinor,  String currency,  String note,  String tripTitle,  String? requesterUpiId, @JsonKey(unknownEnumValue: SplitRequestStatus.unknown)  SplitRequestStatus status,  List<SplitRequestEvent> events,  DateTime createdAt,  DateTime updatedAt,  DateTime expiresAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SplitRequest() when $default != null:
return $default(_that.id,_that.requesterId,_that.payerId,_that.requesterName,_that.payerName,_that.amountMinor,_that.currency,_that.note,_that.tripTitle,_that.requesterUpiId,_that.status,_that.events,_that.createdAt,_that.updatedAt,_that.expiresAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String requesterId,  String payerId,  String requesterName,  String payerName,  int amountMinor,  String currency,  String note,  String tripTitle,  String? requesterUpiId, @JsonKey(unknownEnumValue: SplitRequestStatus.unknown)  SplitRequestStatus status,  List<SplitRequestEvent> events,  DateTime createdAt,  DateTime updatedAt,  DateTime expiresAt)  $default,) {final _that = this;
switch (_that) {
case _SplitRequest():
return $default(_that.id,_that.requesterId,_that.payerId,_that.requesterName,_that.payerName,_that.amountMinor,_that.currency,_that.note,_that.tripTitle,_that.requesterUpiId,_that.status,_that.events,_that.createdAt,_that.updatedAt,_that.expiresAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String requesterId,  String payerId,  String requesterName,  String payerName,  int amountMinor,  String currency,  String note,  String tripTitle,  String? requesterUpiId, @JsonKey(unknownEnumValue: SplitRequestStatus.unknown)  SplitRequestStatus status,  List<SplitRequestEvent> events,  DateTime createdAt,  DateTime updatedAt,  DateTime expiresAt)?  $default,) {final _that = this;
switch (_that) {
case _SplitRequest() when $default != null:
return $default(_that.id,_that.requesterId,_that.payerId,_that.requesterName,_that.payerName,_that.amountMinor,_that.currency,_that.note,_that.tripTitle,_that.requesterUpiId,_that.status,_that.events,_that.createdAt,_that.updatedAt,_that.expiresAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SplitRequest extends SplitRequest {
  const _SplitRequest({required this.id, required this.requesterId, required this.payerId, this.requesterName = 'Traveler', this.payerName = 'Traveler', required this.amountMinor, required this.currency, this.note = '', this.tripTitle = '', this.requesterUpiId, @JsonKey(unknownEnumValue: SplitRequestStatus.unknown) required this.status,  List<SplitRequestEvent> events = const <SplitRequestEvent>[], required this.createdAt, required this.updatedAt, required this.expiresAt}): _events = events,super._();
  factory _SplitRequest.fromJson(Map<String, dynamic> json) => _$SplitRequestFromJson(json);

@override final  String id;
@override final  String requesterId;
@override final  String payerId;
@override@JsonKey() final  String requesterName;
@override@JsonKey() final  String payerName;
@override final  int amountMinor;
@override final  String currency;
@override@JsonKey() final  String note;
@override@JsonKey() final  String tripTitle;
@override final  String? requesterUpiId;
@override@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) final  SplitRequestStatus status;
 final  List<SplitRequestEvent> _events;
@override@JsonKey() List<SplitRequestEvent> get events {
  if (_events is EqualUnmodifiableListView) return _events;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_events);
}

@override final  DateTime createdAt;
@override final  DateTime updatedAt;
@override final  DateTime expiresAt;

/// Create a copy of SplitRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SplitRequestCopyWith<_SplitRequest> get copyWith => __$SplitRequestCopyWithImpl<_SplitRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SplitRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SplitRequest&&(identical(other.id, id) || other.id == id)&&(identical(other.requesterId, requesterId) || other.requesterId == requesterId)&&(identical(other.payerId, payerId) || other.payerId == payerId)&&(identical(other.requesterName, requesterName) || other.requesterName == requesterName)&&(identical(other.payerName, payerName) || other.payerName == payerName)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.note, note) || other.note == note)&&(identical(other.tripTitle, tripTitle) || other.tripTitle == tripTitle)&&(identical(other.requesterUpiId, requesterUpiId) || other.requesterUpiId == requesterUpiId)&&(identical(other.status, status) || other.status == status)&&const DeepCollectionEquality().equals(other.events, _events)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.expiresAt, expiresAt) || other.expiresAt == expiresAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,requesterId,payerId,requesterName,payerName,amountMinor,currency,note,tripTitle,requesterUpiId,status,const DeepCollectionEquality().hash(_events),createdAt,updatedAt,expiresAt);
}

@override
String toString() {
    return 'SplitRequest(id: $id, requesterId: $requesterId, payerId: $payerId, requesterName: $requesterName, payerName: $payerName, amountMinor: $amountMinor, currency: $currency, note: $note, tripTitle: $tripTitle, requesterUpiId: $requesterUpiId, status: $status, events: $events, createdAt: $createdAt, updatedAt: $updatedAt, expiresAt: $expiresAt)';
}


}

/// @nodoc
abstract mixin class _$SplitRequestCopyWith<$Res> implements $SplitRequestCopyWith<$Res> {
  factory _$SplitRequestCopyWith(_SplitRequest value, $Res Function(_SplitRequest) _then) = __$SplitRequestCopyWithImpl;
@override @useResult
$Res call({
 String id, String requesterId, String payerId, String requesterName, String payerName, int amountMinor, String currency, String note, String tripTitle, String? requesterUpiId,@JsonKey(unknownEnumValue: SplitRequestStatus.unknown) SplitRequestStatus status, List<SplitRequestEvent> events, DateTime createdAt, DateTime updatedAt, DateTime expiresAt
});




}
/// @nodoc
class __$SplitRequestCopyWithImpl<$Res>
    implements _$SplitRequestCopyWith<$Res> {
  __$SplitRequestCopyWithImpl(this._self, this._then);

  final _SplitRequest _self;
  final $Res Function(_SplitRequest) _then;

/// Create a copy of SplitRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? requesterId = null,Object? payerId = null,Object? requesterName = null,Object? payerName = null,Object? amountMinor = null,Object? currency = null,Object? note = null,Object? tripTitle = null,Object? requesterUpiId = freezed,Object? status = null,Object? events = null,Object? createdAt = null,Object? updatedAt = null,Object? expiresAt = null,}) {
  return _then(_SplitRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,requesterId: null == requesterId ? _self.requesterId : requesterId // ignore: cast_nullable_to_non_nullable
as String,payerId: null == payerId ? _self.payerId : payerId // ignore: cast_nullable_to_non_nullable
as String,requesterName: null == requesterName ? _self.requesterName : requesterName // ignore: cast_nullable_to_non_nullable
as String,payerName: null == payerName ? _self.payerName : payerName // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,note: null == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String,tripTitle: null == tripTitle ? _self.tripTitle : tripTitle // ignore: cast_nullable_to_non_nullable
as String,requesterUpiId: freezed == requesterUpiId ? _self.requesterUpiId : requesterUpiId // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as SplitRequestStatus,events: null == events ? _self._events : events // ignore: cast_nullable_to_non_nullable
as List<SplitRequestEvent>,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,expiresAt: null == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}

// dart format on
