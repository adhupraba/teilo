// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'activity.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Activity {

 String get id;@JsonKey(name: 'group_id') String get groupId; String get type;@JsonKey(name: 'actor_id') String get actorId;@JsonKey(name: 'expense_id') String? get expenseId;@JsonKey(name: 'settlement_id') String? get settlementId;@JsonKey(name: 'comment_id') String? get commentId; Map<String, dynamic> get payload;@JsonKey(name: 'created_at') DateTime get createdAt;
/// Create a copy of Activity
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ActivityCopyWith<Activity> get copyWith => _$ActivityCopyWithImpl<Activity>(this as Activity, _$identity);

  /// Serializes this Activity to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Activity;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Activity&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.actorId, _this.actorId) || other.actorId == _this.actorId)&&(identical(other.expenseId, _this.expenseId) || other.expenseId == _this.expenseId)&&(identical(other.settlementId, _this.settlementId) || other.settlementId == _this.settlementId)&&(identical(other.commentId, _this.commentId) || other.commentId == _this.commentId)&&const DeepCollectionEquality().equals(other.payload, _this.payload)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Activity;
  return Object.hash(runtimeType,_this.id,_this.groupId,_this.type,_this.actorId,_this.expenseId,_this.settlementId,_this.commentId,const DeepCollectionEquality().hash(_this.payload),_this.createdAt);
}

@override
String toString() {
  final _this = this as Activity;
  return 'Activity(id: ${_this.id}, groupId: ${_this.groupId}, type: ${_this.type}, actorId: ${_this.actorId}, expenseId: ${_this.expenseId}, settlementId: ${_this.settlementId}, commentId: ${_this.commentId}, payload: ${_this.payload}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $ActivityCopyWith<$Res>  {
  factory $ActivityCopyWith(Activity value, $Res Function(Activity) _then) = _$ActivityCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId, String type,@JsonKey(name: 'actor_id') String actorId,@JsonKey(name: 'expense_id') String? expenseId,@JsonKey(name: 'settlement_id') String? settlementId,@JsonKey(name: 'comment_id') String? commentId, Map<String, dynamic> payload,@JsonKey(name: 'created_at') DateTime createdAt
});




}
/// @nodoc
class _$ActivityCopyWithImpl<$Res>
    implements $ActivityCopyWith<$Res> {
  _$ActivityCopyWithImpl(this._self, this._then);

  final Activity _self;
  final $Res Function(Activity) _then;

/// Create a copy of Activity
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? groupId = null,Object? type = null,Object? actorId = null,Object? expenseId = freezed,Object? settlementId = freezed,Object? commentId = freezed,Object? payload = null,Object? createdAt = null,}) {
  return _then(Activity(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,actorId: null == actorId ? _self.actorId : actorId // ignore: cast_nullable_to_non_nullable
as String,expenseId: freezed == expenseId ? _self.expenseId : expenseId // ignore: cast_nullable_to_non_nullable
as String?,settlementId: freezed == settlementId ? _self.settlementId : settlementId // ignore: cast_nullable_to_non_nullable
as String?,commentId: freezed == commentId ? _self.commentId : commentId // ignore: cast_nullable_to_non_nullable
as String?,payload: null == payload ? _self.payload : payload // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [Activity].
extension ActivityPatterns on Activity {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Activity value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Activity() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Activity value)  $default,){
final _that = this;
switch (_that) {
case _Activity():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Activity value)?  $default,){
final _that = this;
switch (_that) {
case _Activity() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId,  String type, @JsonKey(name: 'actor_id')  String actorId, @JsonKey(name: 'expense_id')  String? expenseId, @JsonKey(name: 'settlement_id')  String? settlementId, @JsonKey(name: 'comment_id')  String? commentId,  Map<String, dynamic> payload, @JsonKey(name: 'created_at')  DateTime createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Activity() when $default != null:
return $default(_that.id,_that.groupId,_that.type,_that.actorId,_that.expenseId,_that.settlementId,_that.commentId,_that.payload,_that.createdAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId,  String type, @JsonKey(name: 'actor_id')  String actorId, @JsonKey(name: 'expense_id')  String? expenseId, @JsonKey(name: 'settlement_id')  String? settlementId, @JsonKey(name: 'comment_id')  String? commentId,  Map<String, dynamic> payload, @JsonKey(name: 'created_at')  DateTime createdAt)  $default,) {final _that = this;
switch (_that) {
case _Activity():
return $default(_that.id,_that.groupId,_that.type,_that.actorId,_that.expenseId,_that.settlementId,_that.commentId,_that.payload,_that.createdAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'group_id')  String groupId,  String type, @JsonKey(name: 'actor_id')  String actorId, @JsonKey(name: 'expense_id')  String? expenseId, @JsonKey(name: 'settlement_id')  String? settlementId, @JsonKey(name: 'comment_id')  String? commentId,  Map<String, dynamic> payload, @JsonKey(name: 'created_at')  DateTime createdAt)?  $default,) {final _that = this;
switch (_that) {
case _Activity() when $default != null:
return $default(_that.id,_that.groupId,_that.type,_that.actorId,_that.expenseId,_that.settlementId,_that.commentId,_that.payload,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Activity implements Activity {
  const _Activity({required this.id, @JsonKey(name: 'group_id') required this.groupId, required this.type, @JsonKey(name: 'actor_id') required this.actorId, @JsonKey(name: 'expense_id') required this.expenseId, @JsonKey(name: 'settlement_id') required this.settlementId, @JsonKey(name: 'comment_id') required this.commentId, required  Map<String, dynamic> payload, @JsonKey(name: 'created_at') required this.createdAt}): _payload = payload;
  factory _Activity.fromJson(Map<String, dynamic> json) => _$ActivityFromJson(json);

@override final  String id;
@override@JsonKey(name: 'group_id') final  String groupId;
@override final  String type;
@override@JsonKey(name: 'actor_id') final  String actorId;
@override@JsonKey(name: 'expense_id') final  String? expenseId;
@override@JsonKey(name: 'settlement_id') final  String? settlementId;
@override@JsonKey(name: 'comment_id') final  String? commentId;
 final  Map<String, dynamic> _payload;
@override Map<String, dynamic> get payload {
  if (_payload is EqualUnmodifiableMapView) return _payload;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_payload);
}

@override@JsonKey(name: 'created_at') final  DateTime createdAt;

/// Create a copy of Activity
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ActivityCopyWith<_Activity> get copyWith => __$ActivityCopyWithImpl<_Activity>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ActivityToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Activity&&(identical(other.id, id) || other.id == id)&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.type, type) || other.type == type)&&(identical(other.actorId, actorId) || other.actorId == actorId)&&(identical(other.expenseId, expenseId) || other.expenseId == expenseId)&&(identical(other.settlementId, settlementId) || other.settlementId == settlementId)&&(identical(other.commentId, commentId) || other.commentId == commentId)&&const DeepCollectionEquality().equals(other.payload, _payload)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,groupId,type,actorId,expenseId,settlementId,commentId,const DeepCollectionEquality().hash(_payload),createdAt);
}

@override
String toString() {
    return 'Activity(id: $id, groupId: $groupId, type: $type, actorId: $actorId, expenseId: $expenseId, settlementId: $settlementId, commentId: $commentId, payload: $payload, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$ActivityCopyWith<$Res> implements $ActivityCopyWith<$Res> {
  factory _$ActivityCopyWith(_Activity value, $Res Function(_Activity) _then) = __$ActivityCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId, String type,@JsonKey(name: 'actor_id') String actorId,@JsonKey(name: 'expense_id') String? expenseId,@JsonKey(name: 'settlement_id') String? settlementId,@JsonKey(name: 'comment_id') String? commentId, Map<String, dynamic> payload,@JsonKey(name: 'created_at') DateTime createdAt
});




}
/// @nodoc
class __$ActivityCopyWithImpl<$Res>
    implements _$ActivityCopyWith<$Res> {
  __$ActivityCopyWithImpl(this._self, this._then);

  final _Activity _self;
  final $Res Function(_Activity) _then;

/// Create a copy of Activity
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? groupId = null,Object? type = null,Object? actorId = null,Object? expenseId = freezed,Object? settlementId = freezed,Object? commentId = freezed,Object? payload = null,Object? createdAt = null,}) {
  return _then(_Activity(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,actorId: null == actorId ? _self.actorId : actorId // ignore: cast_nullable_to_non_nullable
as String,expenseId: freezed == expenseId ? _self.expenseId : expenseId // ignore: cast_nullable_to_non_nullable
as String?,settlementId: freezed == settlementId ? _self.settlementId : settlementId // ignore: cast_nullable_to_non_nullable
as String?,commentId: freezed == commentId ? _self.commentId : commentId // ignore: cast_nullable_to_non_nullable
as String?,payload: null == payload ? _self._payload : payload // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$ActivityListResponse {

 List<Activity> get items;@JsonKey(name: 'next_before') String? get nextBefore;
/// Create a copy of ActivityListResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ActivityListResponseCopyWith<ActivityListResponse> get copyWith => _$ActivityListResponseCopyWithImpl<ActivityListResponse>(this as ActivityListResponse, _$identity);

  /// Serializes this ActivityListResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ActivityListResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ActivityListResponse&&const DeepCollectionEquality().equals(other.items, _this.items)&&(identical(other.nextBefore, _this.nextBefore) || other.nextBefore == _this.nextBefore));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ActivityListResponse;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.items),_this.nextBefore);
}

@override
String toString() {
  final _this = this as ActivityListResponse;
  return 'ActivityListResponse(items: ${_this.items}, nextBefore: ${_this.nextBefore})';
}


}

/// @nodoc
abstract mixin class $ActivityListResponseCopyWith<$Res>  {
  factory $ActivityListResponseCopyWith(ActivityListResponse value, $Res Function(ActivityListResponse) _then) = _$ActivityListResponseCopyWithImpl;
@useResult
$Res call({
 List<Activity> items,@JsonKey(name: 'next_before') String? nextBefore
});




}
/// @nodoc
class _$ActivityListResponseCopyWithImpl<$Res>
    implements $ActivityListResponseCopyWith<$Res> {
  _$ActivityListResponseCopyWithImpl(this._self, this._then);

  final ActivityListResponse _self;
  final $Res Function(ActivityListResponse) _then;

/// Create a copy of ActivityListResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? items = null,Object? nextBefore = freezed,}) {
  return _then(ActivityListResponse(
items: null == items ? _self.items : items // ignore: cast_nullable_to_non_nullable
as List<Activity>,nextBefore: freezed == nextBefore ? _self.nextBefore : nextBefore // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ActivityListResponse].
extension ActivityListResponsePatterns on ActivityListResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ActivityListResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ActivityListResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ActivityListResponse value)  $default,){
final _that = this;
switch (_that) {
case _ActivityListResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ActivityListResponse value)?  $default,){
final _that = this;
switch (_that) {
case _ActivityListResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<Activity> items, @JsonKey(name: 'next_before')  String? nextBefore)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ActivityListResponse() when $default != null:
return $default(_that.items,_that.nextBefore);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<Activity> items, @JsonKey(name: 'next_before')  String? nextBefore)  $default,) {final _that = this;
switch (_that) {
case _ActivityListResponse():
return $default(_that.items,_that.nextBefore);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<Activity> items, @JsonKey(name: 'next_before')  String? nextBefore)?  $default,) {final _that = this;
switch (_that) {
case _ActivityListResponse() when $default != null:
return $default(_that.items,_that.nextBefore);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ActivityListResponse implements ActivityListResponse {
  const _ActivityListResponse({required  List<Activity> items, @JsonKey(name: 'next_before') required this.nextBefore}): _items = items;
  factory _ActivityListResponse.fromJson(Map<String, dynamic> json) => _$ActivityListResponseFromJson(json);

 final  List<Activity> _items;
@override List<Activity> get items {
  if (_items is EqualUnmodifiableListView) return _items;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_items);
}

@override@JsonKey(name: 'next_before') final  String? nextBefore;

/// Create a copy of ActivityListResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ActivityListResponseCopyWith<_ActivityListResponse> get copyWith => __$ActivityListResponseCopyWithImpl<_ActivityListResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ActivityListResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ActivityListResponse&&const DeepCollectionEquality().equals(other.items, _items)&&(identical(other.nextBefore, nextBefore) || other.nextBefore == nextBefore));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_items),nextBefore);
}

@override
String toString() {
    return 'ActivityListResponse(items: $items, nextBefore: $nextBefore)';
}


}

/// @nodoc
abstract mixin class _$ActivityListResponseCopyWith<$Res> implements $ActivityListResponseCopyWith<$Res> {
  factory _$ActivityListResponseCopyWith(_ActivityListResponse value, $Res Function(_ActivityListResponse) _then) = __$ActivityListResponseCopyWithImpl;
@override @useResult
$Res call({
 List<Activity> items,@JsonKey(name: 'next_before') String? nextBefore
});




}
/// @nodoc
class __$ActivityListResponseCopyWithImpl<$Res>
    implements _$ActivityListResponseCopyWith<$Res> {
  __$ActivityListResponseCopyWithImpl(this._self, this._then);

  final _ActivityListResponse _self;
  final $Res Function(_ActivityListResponse) _then;

/// Create a copy of ActivityListResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? items = null,Object? nextBefore = freezed,}) {
  return _then(_ActivityListResponse(
items: null == items ? _self._items : items // ignore: cast_nullable_to_non_nullable
as List<Activity>,nextBefore: freezed == nextBefore ? _self.nextBefore : nextBefore // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
