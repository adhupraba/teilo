// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'groups.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Group {

 String get id; String get name; String get currency; String get icon; int get color;@JsonKey(name: 'simplify_debts') bool get simplifyDebts;@JsonKey(name: 'created_by') String get createdBy; int get version;@JsonKey(name: 'created_at') DateTime get createdAt;@JsonKey(name: 'updated_at') DateTime get updatedAt;
/// Create a copy of Group
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$GroupCopyWith<Group> get copyWith => _$GroupCopyWithImpl<Group>(this as Group, _$identity);

  /// Serializes this Group to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Group;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Group&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.icon, _this.icon) || other.icon == _this.icon)&&(identical(other.color, _this.color) || other.color == _this.color)&&(identical(other.simplifyDebts, _this.simplifyDebts) || other.simplifyDebts == _this.simplifyDebts)&&(identical(other.createdBy, _this.createdBy) || other.createdBy == _this.createdBy)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Group;
  return Object.hash(runtimeType,_this.id,_this.name,_this.currency,_this.icon,_this.color,_this.simplifyDebts,_this.createdBy,_this.version,_this.createdAt,_this.updatedAt);
}

@override
String toString() {
  final _this = this as Group;
  return 'Group(id: ${_this.id}, name: ${_this.name}, currency: ${_this.currency}, icon: ${_this.icon}, color: ${_this.color}, simplifyDebts: ${_this.simplifyDebts}, createdBy: ${_this.createdBy}, version: ${_this.version}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $GroupCopyWith<$Res>  {
  factory $GroupCopyWith(Group value, $Res Function(Group) _then) = _$GroupCopyWithImpl;
@useResult
$Res call({
 String id, String name, String currency, String icon, int color,@JsonKey(name: 'simplify_debts') bool simplifyDebts,@JsonKey(name: 'created_by') String createdBy, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt
});




}
/// @nodoc
class _$GroupCopyWithImpl<$Res>
    implements $GroupCopyWith<$Res> {
  _$GroupCopyWithImpl(this._self, this._then);

  final Group _self;
  final $Res Function(Group) _then;

/// Create a copy of Group
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? currency = null,Object? icon = null,Object? color = null,Object? simplifyDebts = null,Object? createdBy = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(Group(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,simplifyDebts: null == simplifyDebts ? _self.simplifyDebts : simplifyDebts // ignore: cast_nullable_to_non_nullable
as bool,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [Group].
extension GroupPatterns on Group {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Group value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Group() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Group value)  $default,){
final _that = this;
switch (_that) {
case _Group():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Group value)?  $default,){
final _that = this;
switch (_that) {
case _Group() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Group() when $default != null:
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)  $default,) {final _that = this;
switch (_that) {
case _Group():
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _Group() when $default != null:
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Group implements Group {
  const _Group({required this.id, required this.name, required this.currency, required this.icon, required this.color, @JsonKey(name: 'simplify_debts') required this.simplifyDebts, @JsonKey(name: 'created_by') required this.createdBy, required this.version, @JsonKey(name: 'created_at') required this.createdAt, @JsonKey(name: 'updated_at') required this.updatedAt});
  factory _Group.fromJson(Map<String, dynamic> json) => _$GroupFromJson(json);

@override final  String id;
@override final  String name;
@override final  String currency;
@override final  String icon;
@override final  int color;
@override@JsonKey(name: 'simplify_debts') final  bool simplifyDebts;
@override@JsonKey(name: 'created_by') final  String createdBy;
@override final  int version;
@override@JsonKey(name: 'created_at') final  DateTime createdAt;
@override@JsonKey(name: 'updated_at') final  DateTime updatedAt;

/// Create a copy of Group
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$GroupCopyWith<_Group> get copyWith => __$GroupCopyWithImpl<_Group>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$GroupToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Group&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.icon, icon) || other.icon == icon)&&(identical(other.color, color) || other.color == color)&&(identical(other.simplifyDebts, simplifyDebts) || other.simplifyDebts == simplifyDebts)&&(identical(other.createdBy, createdBy) || other.createdBy == createdBy)&&(identical(other.version, version) || other.version == version)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,currency,icon,color,simplifyDebts,createdBy,version,createdAt,updatedAt);
}

@override
String toString() {
    return 'Group(id: $id, name: $name, currency: $currency, icon: $icon, color: $color, simplifyDebts: $simplifyDebts, createdBy: $createdBy, version: $version, createdAt: $createdAt, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$GroupCopyWith<$Res> implements $GroupCopyWith<$Res> {
  factory _$GroupCopyWith(_Group value, $Res Function(_Group) _then) = __$GroupCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String currency, String icon, int color,@JsonKey(name: 'simplify_debts') bool simplifyDebts,@JsonKey(name: 'created_by') String createdBy, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt
});




}
/// @nodoc
class __$GroupCopyWithImpl<$Res>
    implements _$GroupCopyWith<$Res> {
  __$GroupCopyWithImpl(this._self, this._then);

  final _Group _self;
  final $Res Function(_Group) _then;

/// Create a copy of Group
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? currency = null,Object? icon = null,Object? color = null,Object? simplifyDebts = null,Object? createdBy = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(_Group(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,simplifyDebts: null == simplifyDebts ? _self.simplifyDebts : simplifyDebts // ignore: cast_nullable_to_non_nullable
as bool,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$GroupMember {

@JsonKey(name: 'group_id') String get groupId;@JsonKey(name: 'user_id') String get userId; String get role; bool get muted;@JsonKey(name: 'joined_at') DateTime get joinedAt;@JsonKey(name: 'left_at') DateTime? get leftAt; int get version;@JsonKey(name: 'updated_at') DateTime get updatedAt;
/// Create a copy of GroupMember
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$GroupMemberCopyWith<GroupMember> get copyWith => _$GroupMemberCopyWithImpl<GroupMember>(this as GroupMember, _$identity);

  /// Serializes this GroupMember to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as GroupMember;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is GroupMember&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.role, _this.role) || other.role == _this.role)&&(identical(other.muted, _this.muted) || other.muted == _this.muted)&&(identical(other.joinedAt, _this.joinedAt) || other.joinedAt == _this.joinedAt)&&(identical(other.leftAt, _this.leftAt) || other.leftAt == _this.leftAt)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as GroupMember;
  return Object.hash(runtimeType,_this.groupId,_this.userId,_this.role,_this.muted,_this.joinedAt,_this.leftAt,_this.version,_this.updatedAt);
}

@override
String toString() {
  final _this = this as GroupMember;
  return 'GroupMember(groupId: ${_this.groupId}, userId: ${_this.userId}, role: ${_this.role}, muted: ${_this.muted}, joinedAt: ${_this.joinedAt}, leftAt: ${_this.leftAt}, version: ${_this.version}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $GroupMemberCopyWith<$Res>  {
  factory $GroupMemberCopyWith(GroupMember value, $Res Function(GroupMember) _then) = _$GroupMemberCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'user_id') String userId, String role, bool muted,@JsonKey(name: 'joined_at') DateTime joinedAt,@JsonKey(name: 'left_at') DateTime? leftAt, int version,@JsonKey(name: 'updated_at') DateTime updatedAt
});




}
/// @nodoc
class _$GroupMemberCopyWithImpl<$Res>
    implements $GroupMemberCopyWith<$Res> {
  _$GroupMemberCopyWithImpl(this._self, this._then);

  final GroupMember _self;
  final $Res Function(GroupMember) _then;

/// Create a copy of GroupMember
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? groupId = null,Object? userId = null,Object? role = null,Object? muted = null,Object? joinedAt = null,Object? leftAt = freezed,Object? version = null,Object? updatedAt = null,}) {
  return _then(GroupMember(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,muted: null == muted ? _self.muted : muted // ignore: cast_nullable_to_non_nullable
as bool,joinedAt: null == joinedAt ? _self.joinedAt : joinedAt // ignore: cast_nullable_to_non_nullable
as DateTime,leftAt: freezed == leftAt ? _self.leftAt : leftAt // ignore: cast_nullable_to_non_nullable
as DateTime?,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [GroupMember].
extension GroupMemberPatterns on GroupMember {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _GroupMember value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _GroupMember() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _GroupMember value)  $default,){
final _that = this;
switch (_that) {
case _GroupMember():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _GroupMember value)?  $default,){
final _that = this;
switch (_that) {
case _GroupMember() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'user_id')  String userId,  String role,  bool muted, @JsonKey(name: 'joined_at')  DateTime joinedAt, @JsonKey(name: 'left_at')  DateTime? leftAt,  int version, @JsonKey(name: 'updated_at')  DateTime updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _GroupMember() when $default != null:
return $default(_that.groupId,_that.userId,_that.role,_that.muted,_that.joinedAt,_that.leftAt,_that.version,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'user_id')  String userId,  String role,  bool muted, @JsonKey(name: 'joined_at')  DateTime joinedAt, @JsonKey(name: 'left_at')  DateTime? leftAt,  int version, @JsonKey(name: 'updated_at')  DateTime updatedAt)  $default,) {final _that = this;
switch (_that) {
case _GroupMember():
return $default(_that.groupId,_that.userId,_that.role,_that.muted,_that.joinedAt,_that.leftAt,_that.version,_that.updatedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'user_id')  String userId,  String role,  bool muted, @JsonKey(name: 'joined_at')  DateTime joinedAt, @JsonKey(name: 'left_at')  DateTime? leftAt,  int version, @JsonKey(name: 'updated_at')  DateTime updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _GroupMember() when $default != null:
return $default(_that.groupId,_that.userId,_that.role,_that.muted,_that.joinedAt,_that.leftAt,_that.version,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _GroupMember implements GroupMember {
  const _GroupMember({@JsonKey(name: 'group_id') required this.groupId, @JsonKey(name: 'user_id') required this.userId, required this.role, required this.muted, @JsonKey(name: 'joined_at') required this.joinedAt, @JsonKey(name: 'left_at') required this.leftAt, required this.version, @JsonKey(name: 'updated_at') required this.updatedAt});
  factory _GroupMember.fromJson(Map<String, dynamic> json) => _$GroupMemberFromJson(json);

@override@JsonKey(name: 'group_id') final  String groupId;
@override@JsonKey(name: 'user_id') final  String userId;
@override final  String role;
@override final  bool muted;
@override@JsonKey(name: 'joined_at') final  DateTime joinedAt;
@override@JsonKey(name: 'left_at') final  DateTime? leftAt;
@override final  int version;
@override@JsonKey(name: 'updated_at') final  DateTime updatedAt;

/// Create a copy of GroupMember
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$GroupMemberCopyWith<_GroupMember> get copyWith => __$GroupMemberCopyWithImpl<_GroupMember>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$GroupMemberToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _GroupMember&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.role, role) || other.role == role)&&(identical(other.muted, muted) || other.muted == muted)&&(identical(other.joinedAt, joinedAt) || other.joinedAt == joinedAt)&&(identical(other.leftAt, leftAt) || other.leftAt == leftAt)&&(identical(other.version, version) || other.version == version)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,groupId,userId,role,muted,joinedAt,leftAt,version,updatedAt);
}

@override
String toString() {
    return 'GroupMember(groupId: $groupId, userId: $userId, role: $role, muted: $muted, joinedAt: $joinedAt, leftAt: $leftAt, version: $version, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$GroupMemberCopyWith<$Res> implements $GroupMemberCopyWith<$Res> {
  factory _$GroupMemberCopyWith(_GroupMember value, $Res Function(_GroupMember) _then) = __$GroupMemberCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'user_id') String userId, String role, bool muted,@JsonKey(name: 'joined_at') DateTime joinedAt,@JsonKey(name: 'left_at') DateTime? leftAt, int version,@JsonKey(name: 'updated_at') DateTime updatedAt
});




}
/// @nodoc
class __$GroupMemberCopyWithImpl<$Res>
    implements _$GroupMemberCopyWith<$Res> {
  __$GroupMemberCopyWithImpl(this._self, this._then);

  final _GroupMember _self;
  final $Res Function(_GroupMember) _then;

/// Create a copy of GroupMember
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? groupId = null,Object? userId = null,Object? role = null,Object? muted = null,Object? joinedAt = null,Object? leftAt = freezed,Object? version = null,Object? updatedAt = null,}) {
  return _then(_GroupMember(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,muted: null == muted ? _self.muted : muted // ignore: cast_nullable_to_non_nullable
as bool,joinedAt: null == joinedAt ? _self.joinedAt : joinedAt // ignore: cast_nullable_to_non_nullable
as DateTime,leftAt: freezed == leftAt ? _self.leftAt : leftAt // ignore: cast_nullable_to_non_nullable
as DateTime?,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$GroupWithMemberships {

 String get id; String get name; String get currency; String get icon; int get color;@JsonKey(name: 'simplify_debts') bool get simplifyDebts;@JsonKey(name: 'created_by') String get createdBy; int get version;@JsonKey(name: 'created_at') DateTime get createdAt;@JsonKey(name: 'updated_at') DateTime get updatedAt; List<GroupMember> get memberships;
/// Create a copy of GroupWithMemberships
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$GroupWithMembershipsCopyWith<GroupWithMemberships> get copyWith => _$GroupWithMembershipsCopyWithImpl<GroupWithMemberships>(this as GroupWithMemberships, _$identity);

  /// Serializes this GroupWithMemberships to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as GroupWithMemberships;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is GroupWithMemberships&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.icon, _this.icon) || other.icon == _this.icon)&&(identical(other.color, _this.color) || other.color == _this.color)&&(identical(other.simplifyDebts, _this.simplifyDebts) || other.simplifyDebts == _this.simplifyDebts)&&(identical(other.createdBy, _this.createdBy) || other.createdBy == _this.createdBy)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&const DeepCollectionEquality().equals(other.memberships, _this.memberships));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as GroupWithMemberships;
  return Object.hash(runtimeType,_this.id,_this.name,_this.currency,_this.icon,_this.color,_this.simplifyDebts,_this.createdBy,_this.version,_this.createdAt,_this.updatedAt,const DeepCollectionEquality().hash(_this.memberships));
}

@override
String toString() {
  final _this = this as GroupWithMemberships;
  return 'GroupWithMemberships(id: ${_this.id}, name: ${_this.name}, currency: ${_this.currency}, icon: ${_this.icon}, color: ${_this.color}, simplifyDebts: ${_this.simplifyDebts}, createdBy: ${_this.createdBy}, version: ${_this.version}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt}, memberships: ${_this.memberships})';
}


}

/// @nodoc
abstract mixin class $GroupWithMembershipsCopyWith<$Res>  {
  factory $GroupWithMembershipsCopyWith(GroupWithMemberships value, $Res Function(GroupWithMemberships) _then) = _$GroupWithMembershipsCopyWithImpl;
@useResult
$Res call({
 String id, String name, String currency, String icon, int color,@JsonKey(name: 'simplify_debts') bool simplifyDebts,@JsonKey(name: 'created_by') String createdBy, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt, List<GroupMember> memberships
});




}
/// @nodoc
class _$GroupWithMembershipsCopyWithImpl<$Res>
    implements $GroupWithMembershipsCopyWith<$Res> {
  _$GroupWithMembershipsCopyWithImpl(this._self, this._then);

  final GroupWithMemberships _self;
  final $Res Function(GroupWithMemberships) _then;

/// Create a copy of GroupWithMemberships
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? currency = null,Object? icon = null,Object? color = null,Object? simplifyDebts = null,Object? createdBy = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,Object? memberships = null,}) {
  return _then(GroupWithMemberships(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,simplifyDebts: null == simplifyDebts ? _self.simplifyDebts : simplifyDebts // ignore: cast_nullable_to_non_nullable
as bool,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,memberships: null == memberships ? _self.memberships : memberships // ignore: cast_nullable_to_non_nullable
as List<GroupMember>,
  ));
}

}


/// Adds pattern-matching-related methods to [GroupWithMemberships].
extension GroupWithMembershipsPatterns on GroupWithMemberships {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _GroupWithMemberships value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _GroupWithMemberships() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _GroupWithMemberships value)  $default,){
final _that = this;
switch (_that) {
case _GroupWithMemberships():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _GroupWithMemberships value)?  $default,){
final _that = this;
switch (_that) {
case _GroupWithMemberships() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt,  List<GroupMember> memberships)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _GroupWithMemberships() when $default != null:
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt,_that.memberships);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt,  List<GroupMember> memberships)  $default,) {final _that = this;
switch (_that) {
case _GroupWithMemberships():
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt,_that.memberships);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt,  List<GroupMember> memberships)?  $default,) {final _that = this;
switch (_that) {
case _GroupWithMemberships() when $default != null:
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt,_that.memberships);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _GroupWithMemberships implements GroupWithMemberships {
  const _GroupWithMemberships({required this.id, required this.name, required this.currency, required this.icon, required this.color, @JsonKey(name: 'simplify_debts') required this.simplifyDebts, @JsonKey(name: 'created_by') required this.createdBy, required this.version, @JsonKey(name: 'created_at') required this.createdAt, @JsonKey(name: 'updated_at') required this.updatedAt, required  List<GroupMember> memberships}): _memberships = memberships;
  factory _GroupWithMemberships.fromJson(Map<String, dynamic> json) => _$GroupWithMembershipsFromJson(json);

@override final  String id;
@override final  String name;
@override final  String currency;
@override final  String icon;
@override final  int color;
@override@JsonKey(name: 'simplify_debts') final  bool simplifyDebts;
@override@JsonKey(name: 'created_by') final  String createdBy;
@override final  int version;
@override@JsonKey(name: 'created_at') final  DateTime createdAt;
@override@JsonKey(name: 'updated_at') final  DateTime updatedAt;
 final  List<GroupMember> _memberships;
@override List<GroupMember> get memberships {
  if (_memberships is EqualUnmodifiableListView) return _memberships;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_memberships);
}


/// Create a copy of GroupWithMemberships
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$GroupWithMembershipsCopyWith<_GroupWithMemberships> get copyWith => __$GroupWithMembershipsCopyWithImpl<_GroupWithMemberships>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$GroupWithMembershipsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _GroupWithMemberships&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.icon, icon) || other.icon == icon)&&(identical(other.color, color) || other.color == color)&&(identical(other.simplifyDebts, simplifyDebts) || other.simplifyDebts == simplifyDebts)&&(identical(other.createdBy, createdBy) || other.createdBy == createdBy)&&(identical(other.version, version) || other.version == version)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&const DeepCollectionEquality().equals(other.memberships, _memberships));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,currency,icon,color,simplifyDebts,createdBy,version,createdAt,updatedAt,const DeepCollectionEquality().hash(_memberships));
}

@override
String toString() {
    return 'GroupWithMemberships(id: $id, name: $name, currency: $currency, icon: $icon, color: $color, simplifyDebts: $simplifyDebts, createdBy: $createdBy, version: $version, createdAt: $createdAt, updatedAt: $updatedAt, memberships: $memberships)';
}


}

/// @nodoc
abstract mixin class _$GroupWithMembershipsCopyWith<$Res> implements $GroupWithMembershipsCopyWith<$Res> {
  factory _$GroupWithMembershipsCopyWith(_GroupWithMemberships value, $Res Function(_GroupWithMemberships) _then) = __$GroupWithMembershipsCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String currency, String icon, int color,@JsonKey(name: 'simplify_debts') bool simplifyDebts,@JsonKey(name: 'created_by') String createdBy, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt, List<GroupMember> memberships
});




}
/// @nodoc
class __$GroupWithMembershipsCopyWithImpl<$Res>
    implements _$GroupWithMembershipsCopyWith<$Res> {
  __$GroupWithMembershipsCopyWithImpl(this._self, this._then);

  final _GroupWithMemberships _self;
  final $Res Function(_GroupWithMemberships) _then;

/// Create a copy of GroupWithMemberships
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? currency = null,Object? icon = null,Object? color = null,Object? simplifyDebts = null,Object? createdBy = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,Object? memberships = null,}) {
  return _then(_GroupWithMemberships(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,simplifyDebts: null == simplifyDebts ? _self.simplifyDebts : simplifyDebts // ignore: cast_nullable_to_non_nullable
as bool,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,memberships: null == memberships ? _self._memberships : memberships // ignore: cast_nullable_to_non_nullable
as List<GroupMember>,
  ));
}


}


/// @nodoc
mixin _$InvitePreview {

@JsonKey(name: 'group_id') String get groupId;@JsonKey(name: 'group_name') String get groupName; PublicProfile get inviter; List<PublicProfile> get members;@JsonKey(name: 'member_count') int get memberCount; String get currency;
/// Create a copy of InvitePreview
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InvitePreviewCopyWith<InvitePreview> get copyWith => _$InvitePreviewCopyWithImpl<InvitePreview>(this as InvitePreview, _$identity);

  /// Serializes this InvitePreview to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as InvitePreview;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InvitePreview&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.groupName, _this.groupName) || other.groupName == _this.groupName)&&(identical(other.inviter, _this.inviter) || other.inviter == _this.inviter)&&const DeepCollectionEquality().equals(other.members, _this.members)&&(identical(other.memberCount, _this.memberCount) || other.memberCount == _this.memberCount)&&(identical(other.currency, _this.currency) || other.currency == _this.currency));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as InvitePreview;
  return Object.hash(runtimeType,_this.groupId,_this.groupName,_this.inviter,const DeepCollectionEquality().hash(_this.members),_this.memberCount,_this.currency);
}

@override
String toString() {
  final _this = this as InvitePreview;
  return 'InvitePreview(groupId: ${_this.groupId}, groupName: ${_this.groupName}, inviter: ${_this.inviter}, members: ${_this.members}, memberCount: ${_this.memberCount}, currency: ${_this.currency})';
}


}

/// @nodoc
abstract mixin class $InvitePreviewCopyWith<$Res>  {
  factory $InvitePreviewCopyWith(InvitePreview value, $Res Function(InvitePreview) _then) = _$InvitePreviewCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'group_name') String groupName, PublicProfile inviter, List<PublicProfile> members,@JsonKey(name: 'member_count') int memberCount, String currency
});


$PublicProfileCopyWith<$Res> get inviter;

}
/// @nodoc
class _$InvitePreviewCopyWithImpl<$Res>
    implements $InvitePreviewCopyWith<$Res> {
  _$InvitePreviewCopyWithImpl(this._self, this._then);

  final InvitePreview _self;
  final $Res Function(InvitePreview) _then;

/// Create a copy of InvitePreview
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? groupId = null,Object? groupName = null,Object? inviter = null,Object? members = null,Object? memberCount = null,Object? currency = null,}) {
  return _then(InvitePreview(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,groupName: null == groupName ? _self.groupName : groupName // ignore: cast_nullable_to_non_nullable
as String,inviter: null == inviter ? _self.inviter : inviter // ignore: cast_nullable_to_non_nullable
as PublicProfile,members: null == members ? _self.members : members // ignore: cast_nullable_to_non_nullable
as List<PublicProfile>,memberCount: null == memberCount ? _self.memberCount : memberCount // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,
  ));
}
/// Create a copy of InvitePreview
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PublicProfileCopyWith<$Res> get inviter {
  
  return $PublicProfileCopyWith<$Res>(_self.inviter, (value) {
    return _then(_self.copyWith(inviter: value));
  });
}
}


/// Adds pattern-matching-related methods to [InvitePreview].
extension InvitePreviewPatterns on InvitePreview {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InvitePreview value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InvitePreview() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InvitePreview value)  $default,){
final _that = this;
switch (_that) {
case _InvitePreview():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InvitePreview value)?  $default,){
final _that = this;
switch (_that) {
case _InvitePreview() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'group_name')  String groupName,  PublicProfile inviter,  List<PublicProfile> members, @JsonKey(name: 'member_count')  int memberCount,  String currency)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InvitePreview() when $default != null:
return $default(_that.groupId,_that.groupName,_that.inviter,_that.members,_that.memberCount,_that.currency);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'group_name')  String groupName,  PublicProfile inviter,  List<PublicProfile> members, @JsonKey(name: 'member_count')  int memberCount,  String currency)  $default,) {final _that = this;
switch (_that) {
case _InvitePreview():
return $default(_that.groupId,_that.groupName,_that.inviter,_that.members,_that.memberCount,_that.currency);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'group_name')  String groupName,  PublicProfile inviter,  List<PublicProfile> members, @JsonKey(name: 'member_count')  int memberCount,  String currency)?  $default,) {final _that = this;
switch (_that) {
case _InvitePreview() when $default != null:
return $default(_that.groupId,_that.groupName,_that.inviter,_that.members,_that.memberCount,_that.currency);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _InvitePreview implements InvitePreview {
  const _InvitePreview({@JsonKey(name: 'group_id') required this.groupId, @JsonKey(name: 'group_name') required this.groupName, required this.inviter, required  List<PublicProfile> members, @JsonKey(name: 'member_count') required this.memberCount, required this.currency}): _members = members;
  factory _InvitePreview.fromJson(Map<String, dynamic> json) => _$InvitePreviewFromJson(json);

@override@JsonKey(name: 'group_id') final  String groupId;
@override@JsonKey(name: 'group_name') final  String groupName;
@override final  PublicProfile inviter;
 final  List<PublicProfile> _members;
@override List<PublicProfile> get members {
  if (_members is EqualUnmodifiableListView) return _members;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_members);
}

@override@JsonKey(name: 'member_count') final  int memberCount;
@override final  String currency;

/// Create a copy of InvitePreview
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InvitePreviewCopyWith<_InvitePreview> get copyWith => __$InvitePreviewCopyWithImpl<_InvitePreview>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InvitePreviewToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InvitePreview&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.groupName, groupName) || other.groupName == groupName)&&(identical(other.inviter, inviter) || other.inviter == inviter)&&const DeepCollectionEquality().equals(other.members, _members)&&(identical(other.memberCount, memberCount) || other.memberCount == memberCount)&&(identical(other.currency, currency) || other.currency == currency));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,groupId,groupName,inviter,const DeepCollectionEquality().hash(_members),memberCount,currency);
}

@override
String toString() {
    return 'InvitePreview(groupId: $groupId, groupName: $groupName, inviter: $inviter, members: $members, memberCount: $memberCount, currency: $currency)';
}


}

/// @nodoc
abstract mixin class _$InvitePreviewCopyWith<$Res> implements $InvitePreviewCopyWith<$Res> {
  factory _$InvitePreviewCopyWith(_InvitePreview value, $Res Function(_InvitePreview) _then) = __$InvitePreviewCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'group_name') String groupName, PublicProfile inviter, List<PublicProfile> members,@JsonKey(name: 'member_count') int memberCount, String currency
});


@override $PublicProfileCopyWith<$Res> get inviter;

}
/// @nodoc
class __$InvitePreviewCopyWithImpl<$Res>
    implements _$InvitePreviewCopyWith<$Res> {
  __$InvitePreviewCopyWithImpl(this._self, this._then);

  final _InvitePreview _self;
  final $Res Function(_InvitePreview) _then;

/// Create a copy of InvitePreview
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? groupId = null,Object? groupName = null,Object? inviter = null,Object? members = null,Object? memberCount = null,Object? currency = null,}) {
  return _then(_InvitePreview(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,groupName: null == groupName ? _self.groupName : groupName // ignore: cast_nullable_to_non_nullable
as String,inviter: null == inviter ? _self.inviter : inviter // ignore: cast_nullable_to_non_nullable
as PublicProfile,members: null == members ? _self._members : members // ignore: cast_nullable_to_non_nullable
as List<PublicProfile>,memberCount: null == memberCount ? _self.memberCount : memberCount // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

/// Create a copy of InvitePreview
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PublicProfileCopyWith<$Res> get inviter {
  
  return $PublicProfileCopyWith<$Res>(_self.inviter, (value) {
    return _then(_self.copyWith(inviter: value));
  });
}
}


/// @nodoc
mixin _$InviteCreateRequest {

@JsonKey(name: 'expires_in_days', includeIfNull: false) int? get expiresInDays;@JsonKey(name: 'max_uses', includeIfNull: false) int? get maxUses;
/// Create a copy of InviteCreateRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InviteCreateRequestCopyWith<InviteCreateRequest> get copyWith => _$InviteCreateRequestCopyWithImpl<InviteCreateRequest>(this as InviteCreateRequest, _$identity);

  /// Serializes this InviteCreateRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as InviteCreateRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InviteCreateRequest&&(identical(other.expiresInDays, _this.expiresInDays) || other.expiresInDays == _this.expiresInDays)&&(identical(other.maxUses, _this.maxUses) || other.maxUses == _this.maxUses));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as InviteCreateRequest;
  return Object.hash(runtimeType,_this.expiresInDays,_this.maxUses);
}

@override
String toString() {
  final _this = this as InviteCreateRequest;
  return 'InviteCreateRequest(expiresInDays: ${_this.expiresInDays}, maxUses: ${_this.maxUses})';
}


}

/// @nodoc
abstract mixin class $InviteCreateRequestCopyWith<$Res>  {
  factory $InviteCreateRequestCopyWith(InviteCreateRequest value, $Res Function(InviteCreateRequest) _then) = _$InviteCreateRequestCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'expires_in_days', includeIfNull: false) int? expiresInDays,@JsonKey(name: 'max_uses', includeIfNull: false) int? maxUses
});




}
/// @nodoc
class _$InviteCreateRequestCopyWithImpl<$Res>
    implements $InviteCreateRequestCopyWith<$Res> {
  _$InviteCreateRequestCopyWithImpl(this._self, this._then);

  final InviteCreateRequest _self;
  final $Res Function(InviteCreateRequest) _then;

/// Create a copy of InviteCreateRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? expiresInDays = freezed,Object? maxUses = freezed,}) {
  return _then(InviteCreateRequest(
expiresInDays: freezed == expiresInDays ? _self.expiresInDays : expiresInDays // ignore: cast_nullable_to_non_nullable
as int?,maxUses: freezed == maxUses ? _self.maxUses : maxUses // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [InviteCreateRequest].
extension InviteCreateRequestPatterns on InviteCreateRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InviteCreateRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InviteCreateRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InviteCreateRequest value)  $default,){
final _that = this;
switch (_that) {
case _InviteCreateRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InviteCreateRequest value)?  $default,){
final _that = this;
switch (_that) {
case _InviteCreateRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'expires_in_days', includeIfNull: false)  int? expiresInDays, @JsonKey(name: 'max_uses', includeIfNull: false)  int? maxUses)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InviteCreateRequest() when $default != null:
return $default(_that.expiresInDays,_that.maxUses);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'expires_in_days', includeIfNull: false)  int? expiresInDays, @JsonKey(name: 'max_uses', includeIfNull: false)  int? maxUses)  $default,) {final _that = this;
switch (_that) {
case _InviteCreateRequest():
return $default(_that.expiresInDays,_that.maxUses);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'expires_in_days', includeIfNull: false)  int? expiresInDays, @JsonKey(name: 'max_uses', includeIfNull: false)  int? maxUses)?  $default,) {final _that = this;
switch (_that) {
case _InviteCreateRequest() when $default != null:
return $default(_that.expiresInDays,_that.maxUses);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _InviteCreateRequest implements InviteCreateRequest {
  const _InviteCreateRequest({@JsonKey(name: 'expires_in_days', includeIfNull: false) this.expiresInDays, @JsonKey(name: 'max_uses', includeIfNull: false) this.maxUses});
  factory _InviteCreateRequest.fromJson(Map<String, dynamic> json) => _$InviteCreateRequestFromJson(json);

@override@JsonKey(name: 'expires_in_days', includeIfNull: false) final  int? expiresInDays;
@override@JsonKey(name: 'max_uses', includeIfNull: false) final  int? maxUses;

/// Create a copy of InviteCreateRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InviteCreateRequestCopyWith<_InviteCreateRequest> get copyWith => __$InviteCreateRequestCopyWithImpl<_InviteCreateRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InviteCreateRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InviteCreateRequest&&(identical(other.expiresInDays, expiresInDays) || other.expiresInDays == expiresInDays)&&(identical(other.maxUses, maxUses) || other.maxUses == maxUses));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,expiresInDays,maxUses);
}

@override
String toString() {
    return 'InviteCreateRequest(expiresInDays: $expiresInDays, maxUses: $maxUses)';
}


}

/// @nodoc
abstract mixin class _$InviteCreateRequestCopyWith<$Res> implements $InviteCreateRequestCopyWith<$Res> {
  factory _$InviteCreateRequestCopyWith(_InviteCreateRequest value, $Res Function(_InviteCreateRequest) _then) = __$InviteCreateRequestCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'expires_in_days', includeIfNull: false) int? expiresInDays,@JsonKey(name: 'max_uses', includeIfNull: false) int? maxUses
});




}
/// @nodoc
class __$InviteCreateRequestCopyWithImpl<$Res>
    implements _$InviteCreateRequestCopyWith<$Res> {
  __$InviteCreateRequestCopyWithImpl(this._self, this._then);

  final _InviteCreateRequest _self;
  final $Res Function(_InviteCreateRequest) _then;

/// Create a copy of InviteCreateRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? expiresInDays = freezed,Object? maxUses = freezed,}) {
  return _then(_InviteCreateRequest(
expiresInDays: freezed == expiresInDays ? _self.expiresInDays : expiresInDays // ignore: cast_nullable_to_non_nullable
as int?,maxUses: freezed == maxUses ? _self.maxUses : maxUses // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$InviteListItem {

 String get id;@JsonKey(name: 'expires_at') DateTime get expiresAt;@JsonKey(name: 'max_uses') int get maxUses; int get uses;@JsonKey(name: 'created_at') DateTime get createdAt;
/// Create a copy of InviteListItem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InviteListItemCopyWith<InviteListItem> get copyWith => _$InviteListItemCopyWithImpl<InviteListItem>(this as InviteListItem, _$identity);

  /// Serializes this InviteListItem to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as InviteListItem;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InviteListItem&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.expiresAt, _this.expiresAt) || other.expiresAt == _this.expiresAt)&&(identical(other.maxUses, _this.maxUses) || other.maxUses == _this.maxUses)&&(identical(other.uses, _this.uses) || other.uses == _this.uses)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as InviteListItem;
  return Object.hash(runtimeType,_this.id,_this.expiresAt,_this.maxUses,_this.uses,_this.createdAt);
}

@override
String toString() {
  final _this = this as InviteListItem;
  return 'InviteListItem(id: ${_this.id}, expiresAt: ${_this.expiresAt}, maxUses: ${_this.maxUses}, uses: ${_this.uses}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $InviteListItemCopyWith<$Res>  {
  factory $InviteListItemCopyWith(InviteListItem value, $Res Function(InviteListItem) _then) = _$InviteListItemCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'expires_at') DateTime expiresAt,@JsonKey(name: 'max_uses') int maxUses, int uses,@JsonKey(name: 'created_at') DateTime createdAt
});




}
/// @nodoc
class _$InviteListItemCopyWithImpl<$Res>
    implements $InviteListItemCopyWith<$Res> {
  _$InviteListItemCopyWithImpl(this._self, this._then);

  final InviteListItem _self;
  final $Res Function(InviteListItem) _then;

/// Create a copy of InviteListItem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? expiresAt = null,Object? maxUses = null,Object? uses = null,Object? createdAt = null,}) {
  return _then(InviteListItem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,expiresAt: null == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime,maxUses: null == maxUses ? _self.maxUses : maxUses // ignore: cast_nullable_to_non_nullable
as int,uses: null == uses ? _self.uses : uses // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [InviteListItem].
extension InviteListItemPatterns on InviteListItem {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InviteListItem value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InviteListItem() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InviteListItem value)  $default,){
final _that = this;
switch (_that) {
case _InviteListItem():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InviteListItem value)?  $default,){
final _that = this;
switch (_that) {
case _InviteListItem() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'expires_at')  DateTime expiresAt, @JsonKey(name: 'max_uses')  int maxUses,  int uses, @JsonKey(name: 'created_at')  DateTime createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InviteListItem() when $default != null:
return $default(_that.id,_that.expiresAt,_that.maxUses,_that.uses,_that.createdAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'expires_at')  DateTime expiresAt, @JsonKey(name: 'max_uses')  int maxUses,  int uses, @JsonKey(name: 'created_at')  DateTime createdAt)  $default,) {final _that = this;
switch (_that) {
case _InviteListItem():
return $default(_that.id,_that.expiresAt,_that.maxUses,_that.uses,_that.createdAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'expires_at')  DateTime expiresAt, @JsonKey(name: 'max_uses')  int maxUses,  int uses, @JsonKey(name: 'created_at')  DateTime createdAt)?  $default,) {final _that = this;
switch (_that) {
case _InviteListItem() when $default != null:
return $default(_that.id,_that.expiresAt,_that.maxUses,_that.uses,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _InviteListItem implements InviteListItem {
  const _InviteListItem({required this.id, @JsonKey(name: 'expires_at') required this.expiresAt, @JsonKey(name: 'max_uses') required this.maxUses, required this.uses, @JsonKey(name: 'created_at') required this.createdAt});
  factory _InviteListItem.fromJson(Map<String, dynamic> json) => _$InviteListItemFromJson(json);

@override final  String id;
@override@JsonKey(name: 'expires_at') final  DateTime expiresAt;
@override@JsonKey(name: 'max_uses') final  int maxUses;
@override final  int uses;
@override@JsonKey(name: 'created_at') final  DateTime createdAt;

/// Create a copy of InviteListItem
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InviteListItemCopyWith<_InviteListItem> get copyWith => __$InviteListItemCopyWithImpl<_InviteListItem>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InviteListItemToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InviteListItem&&(identical(other.id, id) || other.id == id)&&(identical(other.expiresAt, expiresAt) || other.expiresAt == expiresAt)&&(identical(other.maxUses, maxUses) || other.maxUses == maxUses)&&(identical(other.uses, uses) || other.uses == uses)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,expiresAt,maxUses,uses,createdAt);
}

@override
String toString() {
    return 'InviteListItem(id: $id, expiresAt: $expiresAt, maxUses: $maxUses, uses: $uses, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$InviteListItemCopyWith<$Res> implements $InviteListItemCopyWith<$Res> {
  factory _$InviteListItemCopyWith(_InviteListItem value, $Res Function(_InviteListItem) _then) = __$InviteListItemCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'expires_at') DateTime expiresAt,@JsonKey(name: 'max_uses') int maxUses, int uses,@JsonKey(name: 'created_at') DateTime createdAt
});




}
/// @nodoc
class __$InviteListItemCopyWithImpl<$Res>
    implements _$InviteListItemCopyWith<$Res> {
  __$InviteListItemCopyWithImpl(this._self, this._then);

  final _InviteListItem _self;
  final $Res Function(_InviteListItem) _then;

/// Create a copy of InviteListItem
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? expiresAt = null,Object? maxUses = null,Object? uses = null,Object? createdAt = null,}) {
  return _then(_InviteListItem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,expiresAt: null == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime,maxUses: null == maxUses ? _self.maxUses : maxUses // ignore: cast_nullable_to_non_nullable
as int,uses: null == uses ? _self.uses : uses // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$InviteListResponse {

 List<InviteListItem> get invites;
/// Create a copy of InviteListResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InviteListResponseCopyWith<InviteListResponse> get copyWith => _$InviteListResponseCopyWithImpl<InviteListResponse>(this as InviteListResponse, _$identity);

  /// Serializes this InviteListResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as InviteListResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InviteListResponse&&const DeepCollectionEquality().equals(other.invites, _this.invites));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as InviteListResponse;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.invites));
}

@override
String toString() {
  final _this = this as InviteListResponse;
  return 'InviteListResponse(invites: ${_this.invites})';
}


}

/// @nodoc
abstract mixin class $InviteListResponseCopyWith<$Res>  {
  factory $InviteListResponseCopyWith(InviteListResponse value, $Res Function(InviteListResponse) _then) = _$InviteListResponseCopyWithImpl;
@useResult
$Res call({
 List<InviteListItem> invites
});




}
/// @nodoc
class _$InviteListResponseCopyWithImpl<$Res>
    implements $InviteListResponseCopyWith<$Res> {
  _$InviteListResponseCopyWithImpl(this._self, this._then);

  final InviteListResponse _self;
  final $Res Function(InviteListResponse) _then;

/// Create a copy of InviteListResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? invites = null,}) {
  return _then(InviteListResponse(
invites: null == invites ? _self.invites : invites // ignore: cast_nullable_to_non_nullable
as List<InviteListItem>,
  ));
}

}


/// Adds pattern-matching-related methods to [InviteListResponse].
extension InviteListResponsePatterns on InviteListResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InviteListResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InviteListResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InviteListResponse value)  $default,){
final _that = this;
switch (_that) {
case _InviteListResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InviteListResponse value)?  $default,){
final _that = this;
switch (_that) {
case _InviteListResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<InviteListItem> invites)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InviteListResponse() when $default != null:
return $default(_that.invites);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<InviteListItem> invites)  $default,) {final _that = this;
switch (_that) {
case _InviteListResponse():
return $default(_that.invites);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<InviteListItem> invites)?  $default,) {final _that = this;
switch (_that) {
case _InviteListResponse() when $default != null:
return $default(_that.invites);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _InviteListResponse implements InviteListResponse {
  const _InviteListResponse({required  List<InviteListItem> invites}): _invites = invites;
  factory _InviteListResponse.fromJson(Map<String, dynamic> json) => _$InviteListResponseFromJson(json);

 final  List<InviteListItem> _invites;
@override List<InviteListItem> get invites {
  if (_invites is EqualUnmodifiableListView) return _invites;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_invites);
}


/// Create a copy of InviteListResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InviteListResponseCopyWith<_InviteListResponse> get copyWith => __$InviteListResponseCopyWithImpl<_InviteListResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InviteListResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InviteListResponse&&const DeepCollectionEquality().equals(other.invites, _invites));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_invites));
}

@override
String toString() {
    return 'InviteListResponse(invites: $invites)';
}


}

/// @nodoc
abstract mixin class _$InviteListResponseCopyWith<$Res> implements $InviteListResponseCopyWith<$Res> {
  factory _$InviteListResponseCopyWith(_InviteListResponse value, $Res Function(_InviteListResponse) _then) = __$InviteListResponseCopyWithImpl;
@override @useResult
$Res call({
 List<InviteListItem> invites
});




}
/// @nodoc
class __$InviteListResponseCopyWithImpl<$Res>
    implements _$InviteListResponseCopyWith<$Res> {
  __$InviteListResponseCopyWithImpl(this._self, this._then);

  final _InviteListResponse _self;
  final $Res Function(_InviteListResponse) _then;

/// Create a copy of InviteListResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? invites = null,}) {
  return _then(_InviteListResponse(
invites: null == invites ? _self._invites : invites // ignore: cast_nullable_to_non_nullable
as List<InviteListItem>,
  ));
}


}


/// @nodoc
mixin _$InviteCreateResponse {

 String get id; String get token; String get url;@JsonKey(name: 'expires_at') DateTime get expiresAt;@JsonKey(name: 'max_uses') int get maxUses; int get uses;
/// Create a copy of InviteCreateResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InviteCreateResponseCopyWith<InviteCreateResponse> get copyWith => _$InviteCreateResponseCopyWithImpl<InviteCreateResponse>(this as InviteCreateResponse, _$identity);

  /// Serializes this InviteCreateResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as InviteCreateResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InviteCreateResponse&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.token, _this.token) || other.token == _this.token)&&(identical(other.url, _this.url) || other.url == _this.url)&&(identical(other.expiresAt, _this.expiresAt) || other.expiresAt == _this.expiresAt)&&(identical(other.maxUses, _this.maxUses) || other.maxUses == _this.maxUses)&&(identical(other.uses, _this.uses) || other.uses == _this.uses));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as InviteCreateResponse;
  return Object.hash(runtimeType,_this.id,_this.token,_this.url,_this.expiresAt,_this.maxUses,_this.uses);
}

@override
String toString() {
  final _this = this as InviteCreateResponse;
  return 'InviteCreateResponse(id: ${_this.id}, token: ${_this.token}, url: ${_this.url}, expiresAt: ${_this.expiresAt}, maxUses: ${_this.maxUses}, uses: ${_this.uses})';
}


}

/// @nodoc
abstract mixin class $InviteCreateResponseCopyWith<$Res>  {
  factory $InviteCreateResponseCopyWith(InviteCreateResponse value, $Res Function(InviteCreateResponse) _then) = _$InviteCreateResponseCopyWithImpl;
@useResult
$Res call({
 String id, String token, String url,@JsonKey(name: 'expires_at') DateTime expiresAt,@JsonKey(name: 'max_uses') int maxUses, int uses
});




}
/// @nodoc
class _$InviteCreateResponseCopyWithImpl<$Res>
    implements $InviteCreateResponseCopyWith<$Res> {
  _$InviteCreateResponseCopyWithImpl(this._self, this._then);

  final InviteCreateResponse _self;
  final $Res Function(InviteCreateResponse) _then;

/// Create a copy of InviteCreateResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? token = null,Object? url = null,Object? expiresAt = null,Object? maxUses = null,Object? uses = null,}) {
  return _then(InviteCreateResponse(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,token: null == token ? _self.token : token // ignore: cast_nullable_to_non_nullable
as String,url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,expiresAt: null == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime,maxUses: null == maxUses ? _self.maxUses : maxUses // ignore: cast_nullable_to_non_nullable
as int,uses: null == uses ? _self.uses : uses // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [InviteCreateResponse].
extension InviteCreateResponsePatterns on InviteCreateResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InviteCreateResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InviteCreateResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InviteCreateResponse value)  $default,){
final _that = this;
switch (_that) {
case _InviteCreateResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InviteCreateResponse value)?  $default,){
final _that = this;
switch (_that) {
case _InviteCreateResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String token,  String url, @JsonKey(name: 'expires_at')  DateTime expiresAt, @JsonKey(name: 'max_uses')  int maxUses,  int uses)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InviteCreateResponse() when $default != null:
return $default(_that.id,_that.token,_that.url,_that.expiresAt,_that.maxUses,_that.uses);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String token,  String url, @JsonKey(name: 'expires_at')  DateTime expiresAt, @JsonKey(name: 'max_uses')  int maxUses,  int uses)  $default,) {final _that = this;
switch (_that) {
case _InviteCreateResponse():
return $default(_that.id,_that.token,_that.url,_that.expiresAt,_that.maxUses,_that.uses);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String token,  String url, @JsonKey(name: 'expires_at')  DateTime expiresAt, @JsonKey(name: 'max_uses')  int maxUses,  int uses)?  $default,) {final _that = this;
switch (_that) {
case _InviteCreateResponse() when $default != null:
return $default(_that.id,_that.token,_that.url,_that.expiresAt,_that.maxUses,_that.uses);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _InviteCreateResponse implements InviteCreateResponse {
  const _InviteCreateResponse({required this.id, required this.token, required this.url, @JsonKey(name: 'expires_at') required this.expiresAt, @JsonKey(name: 'max_uses') required this.maxUses, required this.uses});
  factory _InviteCreateResponse.fromJson(Map<String, dynamic> json) => _$InviteCreateResponseFromJson(json);

@override final  String id;
@override final  String token;
@override final  String url;
@override@JsonKey(name: 'expires_at') final  DateTime expiresAt;
@override@JsonKey(name: 'max_uses') final  int maxUses;
@override final  int uses;

/// Create a copy of InviteCreateResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InviteCreateResponseCopyWith<_InviteCreateResponse> get copyWith => __$InviteCreateResponseCopyWithImpl<_InviteCreateResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InviteCreateResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InviteCreateResponse&&(identical(other.id, id) || other.id == id)&&(identical(other.token, token) || other.token == token)&&(identical(other.url, url) || other.url == url)&&(identical(other.expiresAt, expiresAt) || other.expiresAt == expiresAt)&&(identical(other.maxUses, maxUses) || other.maxUses == maxUses)&&(identical(other.uses, uses) || other.uses == uses));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,token,url,expiresAt,maxUses,uses);
}

@override
String toString() {
    return 'InviteCreateResponse(id: $id, token: $token, url: $url, expiresAt: $expiresAt, maxUses: $maxUses, uses: $uses)';
}


}

/// @nodoc
abstract mixin class _$InviteCreateResponseCopyWith<$Res> implements $InviteCreateResponseCopyWith<$Res> {
  factory _$InviteCreateResponseCopyWith(_InviteCreateResponse value, $Res Function(_InviteCreateResponse) _then) = __$InviteCreateResponseCopyWithImpl;
@override @useResult
$Res call({
 String id, String token, String url,@JsonKey(name: 'expires_at') DateTime expiresAt,@JsonKey(name: 'max_uses') int maxUses, int uses
});




}
/// @nodoc
class __$InviteCreateResponseCopyWithImpl<$Res>
    implements _$InviteCreateResponseCopyWith<$Res> {
  __$InviteCreateResponseCopyWithImpl(this._self, this._then);

  final _InviteCreateResponse _self;
  final $Res Function(_InviteCreateResponse) _then;

/// Create a copy of InviteCreateResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? token = null,Object? url = null,Object? expiresAt = null,Object? maxUses = null,Object? uses = null,}) {
  return _then(_InviteCreateResponse(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,token: null == token ? _self.token : token // ignore: cast_nullable_to_non_nullable
as String,url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,expiresAt: null == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime,maxUses: null == maxUses ? _self.maxUses : maxUses // ignore: cast_nullable_to_non_nullable
as int,uses: null == uses ? _self.uses : uses // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$InviteAcceptResponse {

@JsonKey(name: 'group_id') String get groupId; GroupMember get membership;
/// Create a copy of InviteAcceptResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InviteAcceptResponseCopyWith<InviteAcceptResponse> get copyWith => _$InviteAcceptResponseCopyWithImpl<InviteAcceptResponse>(this as InviteAcceptResponse, _$identity);

  /// Serializes this InviteAcceptResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as InviteAcceptResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InviteAcceptResponse&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.membership, _this.membership) || other.membership == _this.membership));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as InviteAcceptResponse;
  return Object.hash(runtimeType,_this.groupId,_this.membership);
}

@override
String toString() {
  final _this = this as InviteAcceptResponse;
  return 'InviteAcceptResponse(groupId: ${_this.groupId}, membership: ${_this.membership})';
}


}

/// @nodoc
abstract mixin class $InviteAcceptResponseCopyWith<$Res>  {
  factory $InviteAcceptResponseCopyWith(InviteAcceptResponse value, $Res Function(InviteAcceptResponse) _then) = _$InviteAcceptResponseCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'group_id') String groupId, GroupMember membership
});


$GroupMemberCopyWith<$Res> get membership;

}
/// @nodoc
class _$InviteAcceptResponseCopyWithImpl<$Res>
    implements $InviteAcceptResponseCopyWith<$Res> {
  _$InviteAcceptResponseCopyWithImpl(this._self, this._then);

  final InviteAcceptResponse _self;
  final $Res Function(InviteAcceptResponse) _then;

/// Create a copy of InviteAcceptResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? groupId = null,Object? membership = null,}) {
  return _then(InviteAcceptResponse(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,membership: null == membership ? _self.membership : membership // ignore: cast_nullable_to_non_nullable
as GroupMember,
  ));
}
/// Create a copy of InviteAcceptResponse
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$GroupMemberCopyWith<$Res> get membership {
  
  return $GroupMemberCopyWith<$Res>(_self.membership, (value) {
    return _then(_self.copyWith(membership: value));
  });
}
}


/// Adds pattern-matching-related methods to [InviteAcceptResponse].
extension InviteAcceptResponsePatterns on InviteAcceptResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InviteAcceptResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InviteAcceptResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InviteAcceptResponse value)  $default,){
final _that = this;
switch (_that) {
case _InviteAcceptResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InviteAcceptResponse value)?  $default,){
final _that = this;
switch (_that) {
case _InviteAcceptResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId,  GroupMember membership)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InviteAcceptResponse() when $default != null:
return $default(_that.groupId,_that.membership);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId,  GroupMember membership)  $default,) {final _that = this;
switch (_that) {
case _InviteAcceptResponse():
return $default(_that.groupId,_that.membership);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'group_id')  String groupId,  GroupMember membership)?  $default,) {final _that = this;
switch (_that) {
case _InviteAcceptResponse() when $default != null:
return $default(_that.groupId,_that.membership);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _InviteAcceptResponse implements InviteAcceptResponse {
  const _InviteAcceptResponse({@JsonKey(name: 'group_id') required this.groupId, required this.membership});
  factory _InviteAcceptResponse.fromJson(Map<String, dynamic> json) => _$InviteAcceptResponseFromJson(json);

@override@JsonKey(name: 'group_id') final  String groupId;
@override final  GroupMember membership;

/// Create a copy of InviteAcceptResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InviteAcceptResponseCopyWith<_InviteAcceptResponse> get copyWith => __$InviteAcceptResponseCopyWithImpl<_InviteAcceptResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InviteAcceptResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InviteAcceptResponse&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.membership, membership) || other.membership == membership));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,groupId,membership);
}

@override
String toString() {
    return 'InviteAcceptResponse(groupId: $groupId, membership: $membership)';
}


}

/// @nodoc
abstract mixin class _$InviteAcceptResponseCopyWith<$Res> implements $InviteAcceptResponseCopyWith<$Res> {
  factory _$InviteAcceptResponseCopyWith(_InviteAcceptResponse value, $Res Function(_InviteAcceptResponse) _then) = __$InviteAcceptResponseCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'group_id') String groupId, GroupMember membership
});


@override $GroupMemberCopyWith<$Res> get membership;

}
/// @nodoc
class __$InviteAcceptResponseCopyWithImpl<$Res>
    implements _$InviteAcceptResponseCopyWith<$Res> {
  __$InviteAcceptResponseCopyWithImpl(this._self, this._then);

  final _InviteAcceptResponse _self;
  final $Res Function(_InviteAcceptResponse) _then;

/// Create a copy of InviteAcceptResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? groupId = null,Object? membership = null,}) {
  return _then(_InviteAcceptResponse(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,membership: null == membership ? _self.membership : membership // ignore: cast_nullable_to_non_nullable
as GroupMember,
  ));
}

/// Create a copy of InviteAcceptResponse
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$GroupMemberCopyWith<$Res> get membership {
  
  return $GroupMemberCopyWith<$Res>(_self.membership, (value) {
    return _then(_self.copyWith(membership: value));
  });
}
}


/// @nodoc
mixin _$CreateGroupRequest {

 String get id; String get name; String get currency; String get icon; int get color;@JsonKey(name: 'simplify_debts') bool get simplifyDebts;
/// Create a copy of CreateGroupRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CreateGroupRequestCopyWith<CreateGroupRequest> get copyWith => _$CreateGroupRequestCopyWithImpl<CreateGroupRequest>(this as CreateGroupRequest, _$identity);

  /// Serializes this CreateGroupRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CreateGroupRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CreateGroupRequest&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.icon, _this.icon) || other.icon == _this.icon)&&(identical(other.color, _this.color) || other.color == _this.color)&&(identical(other.simplifyDebts, _this.simplifyDebts) || other.simplifyDebts == _this.simplifyDebts));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CreateGroupRequest;
  return Object.hash(runtimeType,_this.id,_this.name,_this.currency,_this.icon,_this.color,_this.simplifyDebts);
}

@override
String toString() {
  final _this = this as CreateGroupRequest;
  return 'CreateGroupRequest(id: ${_this.id}, name: ${_this.name}, currency: ${_this.currency}, icon: ${_this.icon}, color: ${_this.color}, simplifyDebts: ${_this.simplifyDebts})';
}


}

/// @nodoc
abstract mixin class $CreateGroupRequestCopyWith<$Res>  {
  factory $CreateGroupRequestCopyWith(CreateGroupRequest value, $Res Function(CreateGroupRequest) _then) = _$CreateGroupRequestCopyWithImpl;
@useResult
$Res call({
 String id, String name, String currency, String icon, int color,@JsonKey(name: 'simplify_debts') bool simplifyDebts
});




}
/// @nodoc
class _$CreateGroupRequestCopyWithImpl<$Res>
    implements $CreateGroupRequestCopyWith<$Res> {
  _$CreateGroupRequestCopyWithImpl(this._self, this._then);

  final CreateGroupRequest _self;
  final $Res Function(CreateGroupRequest) _then;

/// Create a copy of CreateGroupRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? currency = null,Object? icon = null,Object? color = null,Object? simplifyDebts = null,}) {
  return _then(CreateGroupRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,simplifyDebts: null == simplifyDebts ? _self.simplifyDebts : simplifyDebts // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [CreateGroupRequest].
extension CreateGroupRequestPatterns on CreateGroupRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CreateGroupRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CreateGroupRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CreateGroupRequest value)  $default,){
final _that = this;
switch (_that) {
case _CreateGroupRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CreateGroupRequest value)?  $default,){
final _that = this;
switch (_that) {
case _CreateGroupRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CreateGroupRequest() when $default != null:
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts)  $default,) {final _that = this;
switch (_that) {
case _CreateGroupRequest():
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts)?  $default,) {final _that = this;
switch (_that) {
case _CreateGroupRequest() when $default != null:
return $default(_that.id,_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CreateGroupRequest implements CreateGroupRequest {
  const _CreateGroupRequest({required this.id, required this.name, required this.currency, required this.icon, required this.color, @JsonKey(name: 'simplify_debts') required this.simplifyDebts});
  factory _CreateGroupRequest.fromJson(Map<String, dynamic> json) => _$CreateGroupRequestFromJson(json);

@override final  String id;
@override final  String name;
@override final  String currency;
@override final  String icon;
@override final  int color;
@override@JsonKey(name: 'simplify_debts') final  bool simplifyDebts;

/// Create a copy of CreateGroupRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CreateGroupRequestCopyWith<_CreateGroupRequest> get copyWith => __$CreateGroupRequestCopyWithImpl<_CreateGroupRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CreateGroupRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CreateGroupRequest&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.icon, icon) || other.icon == icon)&&(identical(other.color, color) || other.color == color)&&(identical(other.simplifyDebts, simplifyDebts) || other.simplifyDebts == simplifyDebts));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,currency,icon,color,simplifyDebts);
}

@override
String toString() {
    return 'CreateGroupRequest(id: $id, name: $name, currency: $currency, icon: $icon, color: $color, simplifyDebts: $simplifyDebts)';
}


}

/// @nodoc
abstract mixin class _$CreateGroupRequestCopyWith<$Res> implements $CreateGroupRequestCopyWith<$Res> {
  factory _$CreateGroupRequestCopyWith(_CreateGroupRequest value, $Res Function(_CreateGroupRequest) _then) = __$CreateGroupRequestCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String currency, String icon, int color,@JsonKey(name: 'simplify_debts') bool simplifyDebts
});




}
/// @nodoc
class __$CreateGroupRequestCopyWithImpl<$Res>
    implements _$CreateGroupRequestCopyWith<$Res> {
  __$CreateGroupRequestCopyWithImpl(this._self, this._then);

  final _CreateGroupRequest _self;
  final $Res Function(_CreateGroupRequest) _then;

/// Create a copy of CreateGroupRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? currency = null,Object? icon = null,Object? color = null,Object? simplifyDebts = null,}) {
  return _then(_CreateGroupRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,simplifyDebts: null == simplifyDebts ? _self.simplifyDebts : simplifyDebts // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$UpdateGroupRequest {

 String get name; String get currency; String get icon; int get color;@JsonKey(name: 'simplify_debts') bool get simplifyDebts;@JsonKey(name: 'base_version') int get baseVersion;
/// Create a copy of UpdateGroupRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UpdateGroupRequestCopyWith<UpdateGroupRequest> get copyWith => _$UpdateGroupRequestCopyWithImpl<UpdateGroupRequest>(this as UpdateGroupRequest, _$identity);

  /// Serializes this UpdateGroupRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UpdateGroupRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UpdateGroupRequest&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.icon, _this.icon) || other.icon == _this.icon)&&(identical(other.color, _this.color) || other.color == _this.color)&&(identical(other.simplifyDebts, _this.simplifyDebts) || other.simplifyDebts == _this.simplifyDebts)&&(identical(other.baseVersion, _this.baseVersion) || other.baseVersion == _this.baseVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UpdateGroupRequest;
  return Object.hash(runtimeType,_this.name,_this.currency,_this.icon,_this.color,_this.simplifyDebts,_this.baseVersion);
}

@override
String toString() {
  final _this = this as UpdateGroupRequest;
  return 'UpdateGroupRequest(name: ${_this.name}, currency: ${_this.currency}, icon: ${_this.icon}, color: ${_this.color}, simplifyDebts: ${_this.simplifyDebts}, baseVersion: ${_this.baseVersion})';
}


}

/// @nodoc
abstract mixin class $UpdateGroupRequestCopyWith<$Res>  {
  factory $UpdateGroupRequestCopyWith(UpdateGroupRequest value, $Res Function(UpdateGroupRequest) _then) = _$UpdateGroupRequestCopyWithImpl;
@useResult
$Res call({
 String name, String currency, String icon, int color,@JsonKey(name: 'simplify_debts') bool simplifyDebts,@JsonKey(name: 'base_version') int baseVersion
});




}
/// @nodoc
class _$UpdateGroupRequestCopyWithImpl<$Res>
    implements $UpdateGroupRequestCopyWith<$Res> {
  _$UpdateGroupRequestCopyWithImpl(this._self, this._then);

  final UpdateGroupRequest _self;
  final $Res Function(UpdateGroupRequest) _then;

/// Create a copy of UpdateGroupRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? currency = null,Object? icon = null,Object? color = null,Object? simplifyDebts = null,Object? baseVersion = null,}) {
  return _then(UpdateGroupRequest(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,simplifyDebts: null == simplifyDebts ? _self.simplifyDebts : simplifyDebts // ignore: cast_nullable_to_non_nullable
as bool,baseVersion: null == baseVersion ? _self.baseVersion : baseVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [UpdateGroupRequest].
extension UpdateGroupRequestPatterns on UpdateGroupRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UpdateGroupRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UpdateGroupRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UpdateGroupRequest value)  $default,){
final _that = this;
switch (_that) {
case _UpdateGroupRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UpdateGroupRequest value)?  $default,){
final _that = this;
switch (_that) {
case _UpdateGroupRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'base_version')  int baseVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UpdateGroupRequest() when $default != null:
return $default(_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.baseVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'base_version')  int baseVersion)  $default,) {final _that = this;
switch (_that) {
case _UpdateGroupRequest():
return $default(_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.baseVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String name,  String currency,  String icon,  int color, @JsonKey(name: 'simplify_debts')  bool simplifyDebts, @JsonKey(name: 'base_version')  int baseVersion)?  $default,) {final _that = this;
switch (_that) {
case _UpdateGroupRequest() when $default != null:
return $default(_that.name,_that.currency,_that.icon,_that.color,_that.simplifyDebts,_that.baseVersion);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UpdateGroupRequest implements UpdateGroupRequest {
  const _UpdateGroupRequest({required this.name, required this.currency, required this.icon, required this.color, @JsonKey(name: 'simplify_debts') required this.simplifyDebts, @JsonKey(name: 'base_version') required this.baseVersion});
  factory _UpdateGroupRequest.fromJson(Map<String, dynamic> json) => _$UpdateGroupRequestFromJson(json);

@override final  String name;
@override final  String currency;
@override final  String icon;
@override final  int color;
@override@JsonKey(name: 'simplify_debts') final  bool simplifyDebts;
@override@JsonKey(name: 'base_version') final  int baseVersion;

/// Create a copy of UpdateGroupRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UpdateGroupRequestCopyWith<_UpdateGroupRequest> get copyWith => __$UpdateGroupRequestCopyWithImpl<_UpdateGroupRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UpdateGroupRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UpdateGroupRequest&&(identical(other.name, name) || other.name == name)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.icon, icon) || other.icon == icon)&&(identical(other.color, color) || other.color == color)&&(identical(other.simplifyDebts, simplifyDebts) || other.simplifyDebts == simplifyDebts)&&(identical(other.baseVersion, baseVersion) || other.baseVersion == baseVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,name,currency,icon,color,simplifyDebts,baseVersion);
}

@override
String toString() {
    return 'UpdateGroupRequest(name: $name, currency: $currency, icon: $icon, color: $color, simplifyDebts: $simplifyDebts, baseVersion: $baseVersion)';
}


}

/// @nodoc
abstract mixin class _$UpdateGroupRequestCopyWith<$Res> implements $UpdateGroupRequestCopyWith<$Res> {
  factory _$UpdateGroupRequestCopyWith(_UpdateGroupRequest value, $Res Function(_UpdateGroupRequest) _then) = __$UpdateGroupRequestCopyWithImpl;
@override @useResult
$Res call({
 String name, String currency, String icon, int color,@JsonKey(name: 'simplify_debts') bool simplifyDebts,@JsonKey(name: 'base_version') int baseVersion
});




}
/// @nodoc
class __$UpdateGroupRequestCopyWithImpl<$Res>
    implements _$UpdateGroupRequestCopyWith<$Res> {
  __$UpdateGroupRequestCopyWithImpl(this._self, this._then);

  final _UpdateGroupRequest _self;
  final $Res Function(_UpdateGroupRequest) _then;

/// Create a copy of UpdateGroupRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? name = null,Object? currency = null,Object? icon = null,Object? color = null,Object? simplifyDebts = null,Object? baseVersion = null,}) {
  return _then(_UpdateGroupRequest(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,simplifyDebts: null == simplifyDebts ? _self.simplifyDebts : simplifyDebts // ignore: cast_nullable_to_non_nullable
as bool,baseVersion: null == baseVersion ? _self.baseVersion : baseVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$AddGroupMemberRequest {

@JsonKey(name: 'user_id') String get userId;
/// Create a copy of AddGroupMemberRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AddGroupMemberRequestCopyWith<AddGroupMemberRequest> get copyWith => _$AddGroupMemberRequestCopyWithImpl<AddGroupMemberRequest>(this as AddGroupMemberRequest, _$identity);

  /// Serializes this AddGroupMemberRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AddGroupMemberRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AddGroupMemberRequest&&(identical(other.userId, _this.userId) || other.userId == _this.userId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AddGroupMemberRequest;
  return Object.hash(runtimeType,_this.userId);
}

@override
String toString() {
  final _this = this as AddGroupMemberRequest;
  return 'AddGroupMemberRequest(userId: ${_this.userId})';
}


}

/// @nodoc
abstract mixin class $AddGroupMemberRequestCopyWith<$Res>  {
  factory $AddGroupMemberRequestCopyWith(AddGroupMemberRequest value, $Res Function(AddGroupMemberRequest) _then) = _$AddGroupMemberRequestCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'user_id') String userId
});




}
/// @nodoc
class _$AddGroupMemberRequestCopyWithImpl<$Res>
    implements $AddGroupMemberRequestCopyWith<$Res> {
  _$AddGroupMemberRequestCopyWithImpl(this._self, this._then);

  final AddGroupMemberRequest _self;
  final $Res Function(AddGroupMemberRequest) _then;

/// Create a copy of AddGroupMemberRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? userId = null,}) {
  return _then(AddGroupMemberRequest(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [AddGroupMemberRequest].
extension AddGroupMemberRequestPatterns on AddGroupMemberRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AddGroupMemberRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AddGroupMemberRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AddGroupMemberRequest value)  $default,){
final _that = this;
switch (_that) {
case _AddGroupMemberRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AddGroupMemberRequest value)?  $default,){
final _that = this;
switch (_that) {
case _AddGroupMemberRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AddGroupMemberRequest() when $default != null:
return $default(_that.userId);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId)  $default,) {final _that = this;
switch (_that) {
case _AddGroupMemberRequest():
return $default(_that.userId);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'user_id')  String userId)?  $default,) {final _that = this;
switch (_that) {
case _AddGroupMemberRequest() when $default != null:
return $default(_that.userId);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AddGroupMemberRequest implements AddGroupMemberRequest {
  const _AddGroupMemberRequest({@JsonKey(name: 'user_id') required this.userId});
  factory _AddGroupMemberRequest.fromJson(Map<String, dynamic> json) => _$AddGroupMemberRequestFromJson(json);

@override@JsonKey(name: 'user_id') final  String userId;

/// Create a copy of AddGroupMemberRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AddGroupMemberRequestCopyWith<_AddGroupMemberRequest> get copyWith => __$AddGroupMemberRequestCopyWithImpl<_AddGroupMemberRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AddGroupMemberRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AddGroupMemberRequest&&(identical(other.userId, userId) || other.userId == userId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,userId);
}

@override
String toString() {
    return 'AddGroupMemberRequest(userId: $userId)';
}


}

/// @nodoc
abstract mixin class _$AddGroupMemberRequestCopyWith<$Res> implements $AddGroupMemberRequestCopyWith<$Res> {
  factory _$AddGroupMemberRequestCopyWith(_AddGroupMemberRequest value, $Res Function(_AddGroupMemberRequest) _then) = __$AddGroupMemberRequestCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'user_id') String userId
});




}
/// @nodoc
class __$AddGroupMemberRequestCopyWithImpl<$Res>
    implements _$AddGroupMemberRequestCopyWith<$Res> {
  __$AddGroupMemberRequestCopyWithImpl(this._self, this._then);

  final _AddGroupMemberRequest _self;
  final $Res Function(_AddGroupMemberRequest) _then;

/// Create a copy of AddGroupMemberRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? userId = null,}) {
  return _then(_AddGroupMemberRequest(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$UpdateMyMembershipRequest {

 bool get muted;
/// Create a copy of UpdateMyMembershipRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UpdateMyMembershipRequestCopyWith<UpdateMyMembershipRequest> get copyWith => _$UpdateMyMembershipRequestCopyWithImpl<UpdateMyMembershipRequest>(this as UpdateMyMembershipRequest, _$identity);

  /// Serializes this UpdateMyMembershipRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UpdateMyMembershipRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UpdateMyMembershipRequest&&(identical(other.muted, _this.muted) || other.muted == _this.muted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UpdateMyMembershipRequest;
  return Object.hash(runtimeType,_this.muted);
}

@override
String toString() {
  final _this = this as UpdateMyMembershipRequest;
  return 'UpdateMyMembershipRequest(muted: ${_this.muted})';
}


}

/// @nodoc
abstract mixin class $UpdateMyMembershipRequestCopyWith<$Res>  {
  factory $UpdateMyMembershipRequestCopyWith(UpdateMyMembershipRequest value, $Res Function(UpdateMyMembershipRequest) _then) = _$UpdateMyMembershipRequestCopyWithImpl;
@useResult
$Res call({
 bool muted
});




}
/// @nodoc
class _$UpdateMyMembershipRequestCopyWithImpl<$Res>
    implements $UpdateMyMembershipRequestCopyWith<$Res> {
  _$UpdateMyMembershipRequestCopyWithImpl(this._self, this._then);

  final UpdateMyMembershipRequest _self;
  final $Res Function(UpdateMyMembershipRequest) _then;

/// Create a copy of UpdateMyMembershipRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? muted = null,}) {
  return _then(UpdateMyMembershipRequest(
muted: null == muted ? _self.muted : muted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [UpdateMyMembershipRequest].
extension UpdateMyMembershipRequestPatterns on UpdateMyMembershipRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UpdateMyMembershipRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UpdateMyMembershipRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UpdateMyMembershipRequest value)  $default,){
final _that = this;
switch (_that) {
case _UpdateMyMembershipRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UpdateMyMembershipRequest value)?  $default,){
final _that = this;
switch (_that) {
case _UpdateMyMembershipRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool muted)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UpdateMyMembershipRequest() when $default != null:
return $default(_that.muted);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool muted)  $default,) {final _that = this;
switch (_that) {
case _UpdateMyMembershipRequest():
return $default(_that.muted);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool muted)?  $default,) {final _that = this;
switch (_that) {
case _UpdateMyMembershipRequest() when $default != null:
return $default(_that.muted);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UpdateMyMembershipRequest implements UpdateMyMembershipRequest {
  const _UpdateMyMembershipRequest({required this.muted});
  factory _UpdateMyMembershipRequest.fromJson(Map<String, dynamic> json) => _$UpdateMyMembershipRequestFromJson(json);

@override final  bool muted;

/// Create a copy of UpdateMyMembershipRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UpdateMyMembershipRequestCopyWith<_UpdateMyMembershipRequest> get copyWith => __$UpdateMyMembershipRequestCopyWithImpl<_UpdateMyMembershipRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UpdateMyMembershipRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UpdateMyMembershipRequest&&(identical(other.muted, muted) || other.muted == muted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,muted);
}

@override
String toString() {
    return 'UpdateMyMembershipRequest(muted: $muted)';
}


}

/// @nodoc
abstract mixin class _$UpdateMyMembershipRequestCopyWith<$Res> implements $UpdateMyMembershipRequestCopyWith<$Res> {
  factory _$UpdateMyMembershipRequestCopyWith(_UpdateMyMembershipRequest value, $Res Function(_UpdateMyMembershipRequest) _then) = __$UpdateMyMembershipRequestCopyWithImpl;
@override @useResult
$Res call({
 bool muted
});




}
/// @nodoc
class __$UpdateMyMembershipRequestCopyWithImpl<$Res>
    implements _$UpdateMyMembershipRequestCopyWith<$Res> {
  __$UpdateMyMembershipRequestCopyWithImpl(this._self, this._then);

  final _UpdateMyMembershipRequest _self;
  final $Res Function(_UpdateMyMembershipRequest) _then;

/// Create a copy of UpdateMyMembershipRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? muted = null,}) {
  return _then(_UpdateMyMembershipRequest(
muted: null == muted ? _self.muted : muted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
