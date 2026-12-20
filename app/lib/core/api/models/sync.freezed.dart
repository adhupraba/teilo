// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'sync.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$SyncChange {

 int get seq; String get type; String get id;@JsonKey(name: 'group_id') String get groupId; String get op; int get version; Map<String, dynamic>? get data;
/// Create a copy of SyncChange
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SyncChangeCopyWith<SyncChange> get copyWith => _$SyncChangeCopyWithImpl<SyncChange>(this as SyncChange, _$identity);

  /// Serializes this SyncChange to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SyncChange;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SyncChange&&(identical(other.seq, _this.seq) || other.seq == _this.seq)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.op, _this.op) || other.op == _this.op)&&(identical(other.version, _this.version) || other.version == _this.version)&&const DeepCollectionEquality().equals(other.data, _this.data));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SyncChange;
  return Object.hash(runtimeType,_this.seq,_this.type,_this.id,_this.groupId,_this.op,_this.version,const DeepCollectionEquality().hash(_this.data));
}

@override
String toString() {
  final _this = this as SyncChange;
  return 'SyncChange(seq: ${_this.seq}, type: ${_this.type}, id: ${_this.id}, groupId: ${_this.groupId}, op: ${_this.op}, version: ${_this.version}, data: ${_this.data})';
}


}

/// @nodoc
abstract mixin class $SyncChangeCopyWith<$Res>  {
  factory $SyncChangeCopyWith(SyncChange value, $Res Function(SyncChange) _then) = _$SyncChangeCopyWithImpl;
@useResult
$Res call({
 int seq, String type, String id,@JsonKey(name: 'group_id') String groupId, String op, int version, Map<String, dynamic>? data
});




}
/// @nodoc
class _$SyncChangeCopyWithImpl<$Res>
    implements $SyncChangeCopyWith<$Res> {
  _$SyncChangeCopyWithImpl(this._self, this._then);

  final SyncChange _self;
  final $Res Function(SyncChange) _then;

/// Create a copy of SyncChange
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? seq = null,Object? type = null,Object? id = null,Object? groupId = null,Object? op = null,Object? version = null,Object? data = freezed,}) {
  return _then(SyncChange(
seq: null == seq ? _self.seq : seq // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,op: null == op ? _self.op : op // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,data: freezed == data ? _self.data : data // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,
  ));
}

}


/// Adds pattern-matching-related methods to [SyncChange].
extension SyncChangePatterns on SyncChange {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SyncChange value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SyncChange() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SyncChange value)  $default,){
final _that = this;
switch (_that) {
case _SyncChange():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SyncChange value)?  $default,){
final _that = this;
switch (_that) {
case _SyncChange() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int seq,  String type,  String id, @JsonKey(name: 'group_id')  String groupId,  String op,  int version,  Map<String, dynamic>? data)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SyncChange() when $default != null:
return $default(_that.seq,_that.type,_that.id,_that.groupId,_that.op,_that.version,_that.data);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int seq,  String type,  String id, @JsonKey(name: 'group_id')  String groupId,  String op,  int version,  Map<String, dynamic>? data)  $default,) {final _that = this;
switch (_that) {
case _SyncChange():
return $default(_that.seq,_that.type,_that.id,_that.groupId,_that.op,_that.version,_that.data);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int seq,  String type,  String id, @JsonKey(name: 'group_id')  String groupId,  String op,  int version,  Map<String, dynamic>? data)?  $default,) {final _that = this;
switch (_that) {
case _SyncChange() when $default != null:
return $default(_that.seq,_that.type,_that.id,_that.groupId,_that.op,_that.version,_that.data);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SyncChange implements SyncChange {
  const _SyncChange({required this.seq, required this.type, required this.id, @JsonKey(name: 'group_id') required this.groupId, required this.op, required this.version,  Map<String, dynamic>? data}): _data = data;
  factory _SyncChange.fromJson(Map<String, dynamic> json) => _$SyncChangeFromJson(json);

@override final  int seq;
@override final  String type;
@override final  String id;
@override@JsonKey(name: 'group_id') final  String groupId;
@override final  String op;
@override final  int version;
 final  Map<String, dynamic>? _data;
@override Map<String, dynamic>? get data {
  final value = _data;
  if (value == null) return null;
  if (_data is EqualUnmodifiableMapView) return _data;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}


/// Create a copy of SyncChange
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SyncChangeCopyWith<_SyncChange> get copyWith => __$SyncChangeCopyWithImpl<_SyncChange>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SyncChangeToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SyncChange&&(identical(other.seq, seq) || other.seq == seq)&&(identical(other.type, type) || other.type == type)&&(identical(other.id, id) || other.id == id)&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.op, op) || other.op == op)&&(identical(other.version, version) || other.version == version)&&const DeepCollectionEquality().equals(other.data, _data));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,seq,type,id,groupId,op,version,const DeepCollectionEquality().hash(_data));
}

@override
String toString() {
    return 'SyncChange(seq: $seq, type: $type, id: $id, groupId: $groupId, op: $op, version: $version, data: $data)';
}


}

/// @nodoc
abstract mixin class _$SyncChangeCopyWith<$Res> implements $SyncChangeCopyWith<$Res> {
  factory _$SyncChangeCopyWith(_SyncChange value, $Res Function(_SyncChange) _then) = __$SyncChangeCopyWithImpl;
@override @useResult
$Res call({
 int seq, String type, String id,@JsonKey(name: 'group_id') String groupId, String op, int version, Map<String, dynamic>? data
});




}
/// @nodoc
class __$SyncChangeCopyWithImpl<$Res>
    implements _$SyncChangeCopyWith<$Res> {
  __$SyncChangeCopyWithImpl(this._self, this._then);

  final _SyncChange _self;
  final $Res Function(_SyncChange) _then;

/// Create a copy of SyncChange
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? seq = null,Object? type = null,Object? id = null,Object? groupId = null,Object? op = null,Object? version = null,Object? data = freezed,}) {
  return _then(_SyncChange(
seq: null == seq ? _self.seq : seq // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,op: null == op ? _self.op : op // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,data: freezed == data ? _self._data : data // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,
  ));
}


}


/// @nodoc
mixin _$SyncPullResponse {

 int get cursor;@JsonKey(name: 'has_more') bool get hasMore; List<SyncChange> get changes;
/// Create a copy of SyncPullResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SyncPullResponseCopyWith<SyncPullResponse> get copyWith => _$SyncPullResponseCopyWithImpl<SyncPullResponse>(this as SyncPullResponse, _$identity);

  /// Serializes this SyncPullResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SyncPullResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SyncPullResponse&&(identical(other.cursor, _this.cursor) || other.cursor == _this.cursor)&&(identical(other.hasMore, _this.hasMore) || other.hasMore == _this.hasMore)&&const DeepCollectionEquality().equals(other.changes, _this.changes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SyncPullResponse;
  return Object.hash(runtimeType,_this.cursor,_this.hasMore,const DeepCollectionEquality().hash(_this.changes));
}

@override
String toString() {
  final _this = this as SyncPullResponse;
  return 'SyncPullResponse(cursor: ${_this.cursor}, hasMore: ${_this.hasMore}, changes: ${_this.changes})';
}


}

/// @nodoc
abstract mixin class $SyncPullResponseCopyWith<$Res>  {
  factory $SyncPullResponseCopyWith(SyncPullResponse value, $Res Function(SyncPullResponse) _then) = _$SyncPullResponseCopyWithImpl;
@useResult
$Res call({
 int cursor,@JsonKey(name: 'has_more') bool hasMore, List<SyncChange> changes
});




}
/// @nodoc
class _$SyncPullResponseCopyWithImpl<$Res>
    implements $SyncPullResponseCopyWith<$Res> {
  _$SyncPullResponseCopyWithImpl(this._self, this._then);

  final SyncPullResponse _self;
  final $Res Function(SyncPullResponse) _then;

/// Create a copy of SyncPullResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? cursor = null,Object? hasMore = null,Object? changes = null,}) {
  return _then(SyncPullResponse(
cursor: null == cursor ? _self.cursor : cursor // ignore: cast_nullable_to_non_nullable
as int,hasMore: null == hasMore ? _self.hasMore : hasMore // ignore: cast_nullable_to_non_nullable
as bool,changes: null == changes ? _self.changes : changes // ignore: cast_nullable_to_non_nullable
as List<SyncChange>,
  ));
}

}


/// Adds pattern-matching-related methods to [SyncPullResponse].
extension SyncPullResponsePatterns on SyncPullResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SyncPullResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SyncPullResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SyncPullResponse value)  $default,){
final _that = this;
switch (_that) {
case _SyncPullResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SyncPullResponse value)?  $default,){
final _that = this;
switch (_that) {
case _SyncPullResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int cursor, @JsonKey(name: 'has_more')  bool hasMore,  List<SyncChange> changes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SyncPullResponse() when $default != null:
return $default(_that.cursor,_that.hasMore,_that.changes);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int cursor, @JsonKey(name: 'has_more')  bool hasMore,  List<SyncChange> changes)  $default,) {final _that = this;
switch (_that) {
case _SyncPullResponse():
return $default(_that.cursor,_that.hasMore,_that.changes);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int cursor, @JsonKey(name: 'has_more')  bool hasMore,  List<SyncChange> changes)?  $default,) {final _that = this;
switch (_that) {
case _SyncPullResponse() when $default != null:
return $default(_that.cursor,_that.hasMore,_that.changes);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SyncPullResponse implements SyncPullResponse {
  const _SyncPullResponse({required this.cursor, @JsonKey(name: 'has_more') required this.hasMore, required  List<SyncChange> changes}): _changes = changes;
  factory _SyncPullResponse.fromJson(Map<String, dynamic> json) => _$SyncPullResponseFromJson(json);

@override final  int cursor;
@override@JsonKey(name: 'has_more') final  bool hasMore;
 final  List<SyncChange> _changes;
@override List<SyncChange> get changes {
  if (_changes is EqualUnmodifiableListView) return _changes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_changes);
}


/// Create a copy of SyncPullResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SyncPullResponseCopyWith<_SyncPullResponse> get copyWith => __$SyncPullResponseCopyWithImpl<_SyncPullResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SyncPullResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SyncPullResponse&&(identical(other.cursor, cursor) || other.cursor == cursor)&&(identical(other.hasMore, hasMore) || other.hasMore == hasMore)&&const DeepCollectionEquality().equals(other.changes, _changes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,cursor,hasMore,const DeepCollectionEquality().hash(_changes));
}

@override
String toString() {
    return 'SyncPullResponse(cursor: $cursor, hasMore: $hasMore, changes: $changes)';
}


}

/// @nodoc
abstract mixin class _$SyncPullResponseCopyWith<$Res> implements $SyncPullResponseCopyWith<$Res> {
  factory _$SyncPullResponseCopyWith(_SyncPullResponse value, $Res Function(_SyncPullResponse) _then) = __$SyncPullResponseCopyWithImpl;
@override @useResult
$Res call({
 int cursor,@JsonKey(name: 'has_more') bool hasMore, List<SyncChange> changes
});




}
/// @nodoc
class __$SyncPullResponseCopyWithImpl<$Res>
    implements _$SyncPullResponseCopyWith<$Res> {
  __$SyncPullResponseCopyWithImpl(this._self, this._then);

  final _SyncPullResponse _self;
  final $Res Function(_SyncPullResponse) _then;

/// Create a copy of SyncPullResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? cursor = null,Object? hasMore = null,Object? changes = null,}) {
  return _then(_SyncPullResponse(
cursor: null == cursor ? _self.cursor : cursor // ignore: cast_nullable_to_non_nullable
as int,hasMore: null == hasMore ? _self.hasMore : hasMore // ignore: cast_nullable_to_non_nullable
as bool,changes: null == changes ? _self._changes : changes // ignore: cast_nullable_to_non_nullable
as List<SyncChange>,
  ));
}


}


/// @nodoc
mixin _$BootstrapResponse {

 int get cursor; Profile get me; List<GroupWithMemberships> get groups; List<PublicProfile> get profiles; List<Expense> get expenses; List<Settlement> get settlements; List<Comment> get comments; List<Activity> get activity;
/// Create a copy of BootstrapResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BootstrapResponseCopyWith<BootstrapResponse> get copyWith => _$BootstrapResponseCopyWithImpl<BootstrapResponse>(this as BootstrapResponse, _$identity);

  /// Serializes this BootstrapResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as BootstrapResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BootstrapResponse&&(identical(other.cursor, _this.cursor) || other.cursor == _this.cursor)&&(identical(other.me, _this.me) || other.me == _this.me)&&const DeepCollectionEquality().equals(other.groups, _this.groups)&&const DeepCollectionEquality().equals(other.profiles, _this.profiles)&&const DeepCollectionEquality().equals(other.expenses, _this.expenses)&&const DeepCollectionEquality().equals(other.settlements, _this.settlements)&&const DeepCollectionEquality().equals(other.comments, _this.comments)&&const DeepCollectionEquality().equals(other.activity, _this.activity));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as BootstrapResponse;
  return Object.hash(runtimeType,_this.cursor,_this.me,const DeepCollectionEquality().hash(_this.groups),const DeepCollectionEquality().hash(_this.profiles),const DeepCollectionEquality().hash(_this.expenses),const DeepCollectionEquality().hash(_this.settlements),const DeepCollectionEquality().hash(_this.comments),const DeepCollectionEquality().hash(_this.activity));
}

@override
String toString() {
  final _this = this as BootstrapResponse;
  return 'BootstrapResponse(cursor: ${_this.cursor}, me: ${_this.me}, groups: ${_this.groups}, profiles: ${_this.profiles}, expenses: ${_this.expenses}, settlements: ${_this.settlements}, comments: ${_this.comments}, activity: ${_this.activity})';
}


}

/// @nodoc
abstract mixin class $BootstrapResponseCopyWith<$Res>  {
  factory $BootstrapResponseCopyWith(BootstrapResponse value, $Res Function(BootstrapResponse) _then) = _$BootstrapResponseCopyWithImpl;
@useResult
$Res call({
 int cursor, Profile me, List<GroupWithMemberships> groups, List<PublicProfile> profiles, List<Expense> expenses, List<Settlement> settlements, List<Comment> comments, List<Activity> activity
});


$ProfileCopyWith<$Res> get me;

}
/// @nodoc
class _$BootstrapResponseCopyWithImpl<$Res>
    implements $BootstrapResponseCopyWith<$Res> {
  _$BootstrapResponseCopyWithImpl(this._self, this._then);

  final BootstrapResponse _self;
  final $Res Function(BootstrapResponse) _then;

/// Create a copy of BootstrapResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? cursor = null,Object? me = null,Object? groups = null,Object? profiles = null,Object? expenses = null,Object? settlements = null,Object? comments = null,Object? activity = null,}) {
  return _then(BootstrapResponse(
cursor: null == cursor ? _self.cursor : cursor // ignore: cast_nullable_to_non_nullable
as int,me: null == me ? _self.me : me // ignore: cast_nullable_to_non_nullable
as Profile,groups: null == groups ? _self.groups : groups // ignore: cast_nullable_to_non_nullable
as List<GroupWithMemberships>,profiles: null == profiles ? _self.profiles : profiles // ignore: cast_nullable_to_non_nullable
as List<PublicProfile>,expenses: null == expenses ? _self.expenses : expenses // ignore: cast_nullable_to_non_nullable
as List<Expense>,settlements: null == settlements ? _self.settlements : settlements // ignore: cast_nullable_to_non_nullable
as List<Settlement>,comments: null == comments ? _self.comments : comments // ignore: cast_nullable_to_non_nullable
as List<Comment>,activity: null == activity ? _self.activity : activity // ignore: cast_nullable_to_non_nullable
as List<Activity>,
  ));
}
/// Create a copy of BootstrapResponse
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProfileCopyWith<$Res> get me {
  
  return $ProfileCopyWith<$Res>(_self.me, (value) {
    return _then(_self.copyWith(me: value));
  });
}
}


/// Adds pattern-matching-related methods to [BootstrapResponse].
extension BootstrapResponsePatterns on BootstrapResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BootstrapResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BootstrapResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BootstrapResponse value)  $default,){
final _that = this;
switch (_that) {
case _BootstrapResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BootstrapResponse value)?  $default,){
final _that = this;
switch (_that) {
case _BootstrapResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int cursor,  Profile me,  List<GroupWithMemberships> groups,  List<PublicProfile> profiles,  List<Expense> expenses,  List<Settlement> settlements,  List<Comment> comments,  List<Activity> activity)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BootstrapResponse() when $default != null:
return $default(_that.cursor,_that.me,_that.groups,_that.profiles,_that.expenses,_that.settlements,_that.comments,_that.activity);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int cursor,  Profile me,  List<GroupWithMemberships> groups,  List<PublicProfile> profiles,  List<Expense> expenses,  List<Settlement> settlements,  List<Comment> comments,  List<Activity> activity)  $default,) {final _that = this;
switch (_that) {
case _BootstrapResponse():
return $default(_that.cursor,_that.me,_that.groups,_that.profiles,_that.expenses,_that.settlements,_that.comments,_that.activity);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int cursor,  Profile me,  List<GroupWithMemberships> groups,  List<PublicProfile> profiles,  List<Expense> expenses,  List<Settlement> settlements,  List<Comment> comments,  List<Activity> activity)?  $default,) {final _that = this;
switch (_that) {
case _BootstrapResponse() when $default != null:
return $default(_that.cursor,_that.me,_that.groups,_that.profiles,_that.expenses,_that.settlements,_that.comments,_that.activity);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _BootstrapResponse implements BootstrapResponse {
  const _BootstrapResponse({required this.cursor, required this.me, required  List<GroupWithMemberships> groups, required  List<PublicProfile> profiles, required  List<Expense> expenses, required  List<Settlement> settlements, required  List<Comment> comments, required  List<Activity> activity}): _groups = groups,_profiles = profiles,_expenses = expenses,_settlements = settlements,_comments = comments,_activity = activity;
  factory _BootstrapResponse.fromJson(Map<String, dynamic> json) => _$BootstrapResponseFromJson(json);

@override final  int cursor;
@override final  Profile me;
 final  List<GroupWithMemberships> _groups;
@override List<GroupWithMemberships> get groups {
  if (_groups is EqualUnmodifiableListView) return _groups;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_groups);
}

 final  List<PublicProfile> _profiles;
@override List<PublicProfile> get profiles {
  if (_profiles is EqualUnmodifiableListView) return _profiles;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_profiles);
}

 final  List<Expense> _expenses;
@override List<Expense> get expenses {
  if (_expenses is EqualUnmodifiableListView) return _expenses;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_expenses);
}

 final  List<Settlement> _settlements;
@override List<Settlement> get settlements {
  if (_settlements is EqualUnmodifiableListView) return _settlements;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_settlements);
}

 final  List<Comment> _comments;
@override List<Comment> get comments {
  if (_comments is EqualUnmodifiableListView) return _comments;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_comments);
}

 final  List<Activity> _activity;
@override List<Activity> get activity {
  if (_activity is EqualUnmodifiableListView) return _activity;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_activity);
}


/// Create a copy of BootstrapResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BootstrapResponseCopyWith<_BootstrapResponse> get copyWith => __$BootstrapResponseCopyWithImpl<_BootstrapResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BootstrapResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _BootstrapResponse&&(identical(other.cursor, cursor) || other.cursor == cursor)&&(identical(other.me, me) || other.me == me)&&const DeepCollectionEquality().equals(other.groups, _groups)&&const DeepCollectionEquality().equals(other.profiles, _profiles)&&const DeepCollectionEquality().equals(other.expenses, _expenses)&&const DeepCollectionEquality().equals(other.settlements, _settlements)&&const DeepCollectionEquality().equals(other.comments, _comments)&&const DeepCollectionEquality().equals(other.activity, _activity));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,cursor,me,const DeepCollectionEquality().hash(_groups),const DeepCollectionEquality().hash(_profiles),const DeepCollectionEquality().hash(_expenses),const DeepCollectionEquality().hash(_settlements),const DeepCollectionEquality().hash(_comments),const DeepCollectionEquality().hash(_activity));
}

@override
String toString() {
    return 'BootstrapResponse(cursor: $cursor, me: $me, groups: $groups, profiles: $profiles, expenses: $expenses, settlements: $settlements, comments: $comments, activity: $activity)';
}


}

/// @nodoc
abstract mixin class _$BootstrapResponseCopyWith<$Res> implements $BootstrapResponseCopyWith<$Res> {
  factory _$BootstrapResponseCopyWith(_BootstrapResponse value, $Res Function(_BootstrapResponse) _then) = __$BootstrapResponseCopyWithImpl;
@override @useResult
$Res call({
 int cursor, Profile me, List<GroupWithMemberships> groups, List<PublicProfile> profiles, List<Expense> expenses, List<Settlement> settlements, List<Comment> comments, List<Activity> activity
});


@override $ProfileCopyWith<$Res> get me;

}
/// @nodoc
class __$BootstrapResponseCopyWithImpl<$Res>
    implements _$BootstrapResponseCopyWith<$Res> {
  __$BootstrapResponseCopyWithImpl(this._self, this._then);

  final _BootstrapResponse _self;
  final $Res Function(_BootstrapResponse) _then;

/// Create a copy of BootstrapResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? cursor = null,Object? me = null,Object? groups = null,Object? profiles = null,Object? expenses = null,Object? settlements = null,Object? comments = null,Object? activity = null,}) {
  return _then(_BootstrapResponse(
cursor: null == cursor ? _self.cursor : cursor // ignore: cast_nullable_to_non_nullable
as int,me: null == me ? _self.me : me // ignore: cast_nullable_to_non_nullable
as Profile,groups: null == groups ? _self._groups : groups // ignore: cast_nullable_to_non_nullable
as List<GroupWithMemberships>,profiles: null == profiles ? _self._profiles : profiles // ignore: cast_nullable_to_non_nullable
as List<PublicProfile>,expenses: null == expenses ? _self._expenses : expenses // ignore: cast_nullable_to_non_nullable
as List<Expense>,settlements: null == settlements ? _self._settlements : settlements // ignore: cast_nullable_to_non_nullable
as List<Settlement>,comments: null == comments ? _self._comments : comments // ignore: cast_nullable_to_non_nullable
as List<Comment>,activity: null == activity ? _self._activity : activity // ignore: cast_nullable_to_non_nullable
as List<Activity>,
  ));
}

/// Create a copy of BootstrapResponse
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProfileCopyWith<$Res> get me {
  
  return $ProfileCopyWith<$Res>(_self.me, (value) {
    return _then(_self.copyWith(me: value));
  });
}
}


/// @nodoc
mixin _$SnapshotResponse {

 int get cursor; GroupWithMemberships get group; List<PublicProfile> get profiles; List<Expense> get expenses; List<Settlement> get settlements; List<Comment> get comments; List<Activity> get activity;
/// Create a copy of SnapshotResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SnapshotResponseCopyWith<SnapshotResponse> get copyWith => _$SnapshotResponseCopyWithImpl<SnapshotResponse>(this as SnapshotResponse, _$identity);

  /// Serializes this SnapshotResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SnapshotResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SnapshotResponse&&(identical(other.cursor, _this.cursor) || other.cursor == _this.cursor)&&(identical(other.group, _this.group) || other.group == _this.group)&&const DeepCollectionEquality().equals(other.profiles, _this.profiles)&&const DeepCollectionEquality().equals(other.expenses, _this.expenses)&&const DeepCollectionEquality().equals(other.settlements, _this.settlements)&&const DeepCollectionEquality().equals(other.comments, _this.comments)&&const DeepCollectionEquality().equals(other.activity, _this.activity));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SnapshotResponse;
  return Object.hash(runtimeType,_this.cursor,_this.group,const DeepCollectionEquality().hash(_this.profiles),const DeepCollectionEquality().hash(_this.expenses),const DeepCollectionEquality().hash(_this.settlements),const DeepCollectionEquality().hash(_this.comments),const DeepCollectionEquality().hash(_this.activity));
}

@override
String toString() {
  final _this = this as SnapshotResponse;
  return 'SnapshotResponse(cursor: ${_this.cursor}, group: ${_this.group}, profiles: ${_this.profiles}, expenses: ${_this.expenses}, settlements: ${_this.settlements}, comments: ${_this.comments}, activity: ${_this.activity})';
}


}

/// @nodoc
abstract mixin class $SnapshotResponseCopyWith<$Res>  {
  factory $SnapshotResponseCopyWith(SnapshotResponse value, $Res Function(SnapshotResponse) _then) = _$SnapshotResponseCopyWithImpl;
@useResult
$Res call({
 int cursor, GroupWithMemberships group, List<PublicProfile> profiles, List<Expense> expenses, List<Settlement> settlements, List<Comment> comments, List<Activity> activity
});


$GroupWithMembershipsCopyWith<$Res> get group;

}
/// @nodoc
class _$SnapshotResponseCopyWithImpl<$Res>
    implements $SnapshotResponseCopyWith<$Res> {
  _$SnapshotResponseCopyWithImpl(this._self, this._then);

  final SnapshotResponse _self;
  final $Res Function(SnapshotResponse) _then;

/// Create a copy of SnapshotResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? cursor = null,Object? group = null,Object? profiles = null,Object? expenses = null,Object? settlements = null,Object? comments = null,Object? activity = null,}) {
  return _then(SnapshotResponse(
cursor: null == cursor ? _self.cursor : cursor // ignore: cast_nullable_to_non_nullable
as int,group: null == group ? _self.group : group // ignore: cast_nullable_to_non_nullable
as GroupWithMemberships,profiles: null == profiles ? _self.profiles : profiles // ignore: cast_nullable_to_non_nullable
as List<PublicProfile>,expenses: null == expenses ? _self.expenses : expenses // ignore: cast_nullable_to_non_nullable
as List<Expense>,settlements: null == settlements ? _self.settlements : settlements // ignore: cast_nullable_to_non_nullable
as List<Settlement>,comments: null == comments ? _self.comments : comments // ignore: cast_nullable_to_non_nullable
as List<Comment>,activity: null == activity ? _self.activity : activity // ignore: cast_nullable_to_non_nullable
as List<Activity>,
  ));
}
/// Create a copy of SnapshotResponse
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$GroupWithMembershipsCopyWith<$Res> get group {
  
  return $GroupWithMembershipsCopyWith<$Res>(_self.group, (value) {
    return _then(_self.copyWith(group: value));
  });
}
}


/// Adds pattern-matching-related methods to [SnapshotResponse].
extension SnapshotResponsePatterns on SnapshotResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SnapshotResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SnapshotResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SnapshotResponse value)  $default,){
final _that = this;
switch (_that) {
case _SnapshotResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SnapshotResponse value)?  $default,){
final _that = this;
switch (_that) {
case _SnapshotResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int cursor,  GroupWithMemberships group,  List<PublicProfile> profiles,  List<Expense> expenses,  List<Settlement> settlements,  List<Comment> comments,  List<Activity> activity)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SnapshotResponse() when $default != null:
return $default(_that.cursor,_that.group,_that.profiles,_that.expenses,_that.settlements,_that.comments,_that.activity);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int cursor,  GroupWithMemberships group,  List<PublicProfile> profiles,  List<Expense> expenses,  List<Settlement> settlements,  List<Comment> comments,  List<Activity> activity)  $default,) {final _that = this;
switch (_that) {
case _SnapshotResponse():
return $default(_that.cursor,_that.group,_that.profiles,_that.expenses,_that.settlements,_that.comments,_that.activity);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int cursor,  GroupWithMemberships group,  List<PublicProfile> profiles,  List<Expense> expenses,  List<Settlement> settlements,  List<Comment> comments,  List<Activity> activity)?  $default,) {final _that = this;
switch (_that) {
case _SnapshotResponse() when $default != null:
return $default(_that.cursor,_that.group,_that.profiles,_that.expenses,_that.settlements,_that.comments,_that.activity);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SnapshotResponse implements SnapshotResponse {
  const _SnapshotResponse({required this.cursor, required this.group, required  List<PublicProfile> profiles, required  List<Expense> expenses, required  List<Settlement> settlements, required  List<Comment> comments, required  List<Activity> activity}): _profiles = profiles,_expenses = expenses,_settlements = settlements,_comments = comments,_activity = activity;
  factory _SnapshotResponse.fromJson(Map<String, dynamic> json) => _$SnapshotResponseFromJson(json);

@override final  int cursor;
@override final  GroupWithMemberships group;
 final  List<PublicProfile> _profiles;
@override List<PublicProfile> get profiles {
  if (_profiles is EqualUnmodifiableListView) return _profiles;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_profiles);
}

 final  List<Expense> _expenses;
@override List<Expense> get expenses {
  if (_expenses is EqualUnmodifiableListView) return _expenses;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_expenses);
}

 final  List<Settlement> _settlements;
@override List<Settlement> get settlements {
  if (_settlements is EqualUnmodifiableListView) return _settlements;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_settlements);
}

 final  List<Comment> _comments;
@override List<Comment> get comments {
  if (_comments is EqualUnmodifiableListView) return _comments;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_comments);
}

 final  List<Activity> _activity;
@override List<Activity> get activity {
  if (_activity is EqualUnmodifiableListView) return _activity;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_activity);
}


/// Create a copy of SnapshotResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SnapshotResponseCopyWith<_SnapshotResponse> get copyWith => __$SnapshotResponseCopyWithImpl<_SnapshotResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SnapshotResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SnapshotResponse&&(identical(other.cursor, cursor) || other.cursor == cursor)&&(identical(other.group, group) || other.group == group)&&const DeepCollectionEquality().equals(other.profiles, _profiles)&&const DeepCollectionEquality().equals(other.expenses, _expenses)&&const DeepCollectionEquality().equals(other.settlements, _settlements)&&const DeepCollectionEquality().equals(other.comments, _comments)&&const DeepCollectionEquality().equals(other.activity, _activity));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,cursor,group,const DeepCollectionEquality().hash(_profiles),const DeepCollectionEquality().hash(_expenses),const DeepCollectionEquality().hash(_settlements),const DeepCollectionEquality().hash(_comments),const DeepCollectionEquality().hash(_activity));
}

@override
String toString() {
    return 'SnapshotResponse(cursor: $cursor, group: $group, profiles: $profiles, expenses: $expenses, settlements: $settlements, comments: $comments, activity: $activity)';
}


}

/// @nodoc
abstract mixin class _$SnapshotResponseCopyWith<$Res> implements $SnapshotResponseCopyWith<$Res> {
  factory _$SnapshotResponseCopyWith(_SnapshotResponse value, $Res Function(_SnapshotResponse) _then) = __$SnapshotResponseCopyWithImpl;
@override @useResult
$Res call({
 int cursor, GroupWithMemberships group, List<PublicProfile> profiles, List<Expense> expenses, List<Settlement> settlements, List<Comment> comments, List<Activity> activity
});


@override $GroupWithMembershipsCopyWith<$Res> get group;

}
/// @nodoc
class __$SnapshotResponseCopyWithImpl<$Res>
    implements _$SnapshotResponseCopyWith<$Res> {
  __$SnapshotResponseCopyWithImpl(this._self, this._then);

  final _SnapshotResponse _self;
  final $Res Function(_SnapshotResponse) _then;

/// Create a copy of SnapshotResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? cursor = null,Object? group = null,Object? profiles = null,Object? expenses = null,Object? settlements = null,Object? comments = null,Object? activity = null,}) {
  return _then(_SnapshotResponse(
cursor: null == cursor ? _self.cursor : cursor // ignore: cast_nullable_to_non_nullable
as int,group: null == group ? _self.group : group // ignore: cast_nullable_to_non_nullable
as GroupWithMemberships,profiles: null == profiles ? _self._profiles : profiles // ignore: cast_nullable_to_non_nullable
as List<PublicProfile>,expenses: null == expenses ? _self._expenses : expenses // ignore: cast_nullable_to_non_nullable
as List<Expense>,settlements: null == settlements ? _self._settlements : settlements // ignore: cast_nullable_to_non_nullable
as List<Settlement>,comments: null == comments ? _self._comments : comments // ignore: cast_nullable_to_non_nullable
as List<Comment>,activity: null == activity ? _self._activity : activity // ignore: cast_nullable_to_non_nullable
as List<Activity>,
  ));
}

/// Create a copy of SnapshotResponse
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$GroupWithMembershipsCopyWith<$Res> get group {
  
  return $GroupWithMembershipsCopyWith<$Res>(_self.group, (value) {
    return _then(_self.copyWith(group: value));
  });
}
}

// dart format on
