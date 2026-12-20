// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'common.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$DeletedEntity {

 String get id; bool get deleted; int get version;
/// Create a copy of DeletedEntity
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DeletedEntityCopyWith<DeletedEntity> get copyWith => _$DeletedEntityCopyWithImpl<DeletedEntity>(this as DeletedEntity, _$identity);

  /// Serializes this DeletedEntity to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as DeletedEntity;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DeletedEntity&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.deleted, _this.deleted) || other.deleted == _this.deleted)&&(identical(other.version, _this.version) || other.version == _this.version));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as DeletedEntity;
  return Object.hash(runtimeType,_this.id,_this.deleted,_this.version);
}

@override
String toString() {
  final _this = this as DeletedEntity;
  return 'DeletedEntity(id: ${_this.id}, deleted: ${_this.deleted}, version: ${_this.version})';
}


}

/// @nodoc
abstract mixin class $DeletedEntityCopyWith<$Res>  {
  factory $DeletedEntityCopyWith(DeletedEntity value, $Res Function(DeletedEntity) _then) = _$DeletedEntityCopyWithImpl;
@useResult
$Res call({
 String id, bool deleted, int version
});




}
/// @nodoc
class _$DeletedEntityCopyWithImpl<$Res>
    implements $DeletedEntityCopyWith<$Res> {
  _$DeletedEntityCopyWithImpl(this._self, this._then);

  final DeletedEntity _self;
  final $Res Function(DeletedEntity) _then;

/// Create a copy of DeletedEntity
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? deleted = null,Object? version = null,}) {
  return _then(DeletedEntity(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,deleted: null == deleted ? _self.deleted : deleted // ignore: cast_nullable_to_non_nullable
as bool,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [DeletedEntity].
extension DeletedEntityPatterns on DeletedEntity {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DeletedEntity value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DeletedEntity() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DeletedEntity value)  $default,){
final _that = this;
switch (_that) {
case _DeletedEntity():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DeletedEntity value)?  $default,){
final _that = this;
switch (_that) {
case _DeletedEntity() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  bool deleted,  int version)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DeletedEntity() when $default != null:
return $default(_that.id,_that.deleted,_that.version);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  bool deleted,  int version)  $default,) {final _that = this;
switch (_that) {
case _DeletedEntity():
return $default(_that.id,_that.deleted,_that.version);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  bool deleted,  int version)?  $default,) {final _that = this;
switch (_that) {
case _DeletedEntity() when $default != null:
return $default(_that.id,_that.deleted,_that.version);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _DeletedEntity implements DeletedEntity {
  const _DeletedEntity({required this.id, required this.deleted, required this.version});
  factory _DeletedEntity.fromJson(Map<String, dynamic> json) => _$DeletedEntityFromJson(json);

@override final  String id;
@override final  bool deleted;
@override final  int version;

/// Create a copy of DeletedEntity
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DeletedEntityCopyWith<_DeletedEntity> get copyWith => __$DeletedEntityCopyWithImpl<_DeletedEntity>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$DeletedEntityToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _DeletedEntity&&(identical(other.id, id) || other.id == id)&&(identical(other.deleted, deleted) || other.deleted == deleted)&&(identical(other.version, version) || other.version == version));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,deleted,version);
}

@override
String toString() {
    return 'DeletedEntity(id: $id, deleted: $deleted, version: $version)';
}


}

/// @nodoc
abstract mixin class _$DeletedEntityCopyWith<$Res> implements $DeletedEntityCopyWith<$Res> {
  factory _$DeletedEntityCopyWith(_DeletedEntity value, $Res Function(_DeletedEntity) _then) = __$DeletedEntityCopyWithImpl;
@override @useResult
$Res call({
 String id, bool deleted, int version
});




}
/// @nodoc
class __$DeletedEntityCopyWithImpl<$Res>
    implements _$DeletedEntityCopyWith<$Res> {
  __$DeletedEntityCopyWithImpl(this._self, this._then);

  final _DeletedEntity _self;
  final $Res Function(_DeletedEntity) _then;

/// Create a copy of DeletedEntity
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? deleted = null,Object? version = null,}) {
  return _then(_DeletedEntity(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,deleted: null == deleted ? _self.deleted : deleted // ignore: cast_nullable_to_non_nullable
as bool,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
