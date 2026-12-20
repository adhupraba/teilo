// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'problem.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ErrorField {

 String get field; String get message;
/// Create a copy of ErrorField
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ErrorFieldCopyWith<ErrorField> get copyWith => _$ErrorFieldCopyWithImpl<ErrorField>(this as ErrorField, _$identity);

  /// Serializes this ErrorField to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ErrorField;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ErrorField&&(identical(other.field, _this.field) || other.field == _this.field)&&(identical(other.message, _this.message) || other.message == _this.message));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ErrorField;
  return Object.hash(runtimeType,_this.field,_this.message);
}

@override
String toString() {
  final _this = this as ErrorField;
  return 'ErrorField(field: ${_this.field}, message: ${_this.message})';
}


}

/// @nodoc
abstract mixin class $ErrorFieldCopyWith<$Res>  {
  factory $ErrorFieldCopyWith(ErrorField value, $Res Function(ErrorField) _then) = _$ErrorFieldCopyWithImpl;
@useResult
$Res call({
 String field, String message
});




}
/// @nodoc
class _$ErrorFieldCopyWithImpl<$Res>
    implements $ErrorFieldCopyWith<$Res> {
  _$ErrorFieldCopyWithImpl(this._self, this._then);

  final ErrorField _self;
  final $Res Function(ErrorField) _then;

/// Create a copy of ErrorField
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? field = null,Object? message = null,}) {
  return _then(ErrorField(
field: null == field ? _self.field : field // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [ErrorField].
extension ErrorFieldPatterns on ErrorField {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ErrorField value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ErrorField() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ErrorField value)  $default,){
final _that = this;
switch (_that) {
case _ErrorField():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ErrorField value)?  $default,){
final _that = this;
switch (_that) {
case _ErrorField() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String field,  String message)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ErrorField() when $default != null:
return $default(_that.field,_that.message);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String field,  String message)  $default,) {final _that = this;
switch (_that) {
case _ErrorField():
return $default(_that.field,_that.message);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String field,  String message)?  $default,) {final _that = this;
switch (_that) {
case _ErrorField() when $default != null:
return $default(_that.field,_that.message);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ErrorField implements ErrorField {
  const _ErrorField({required this.field, required this.message});
  factory _ErrorField.fromJson(Map<String, dynamic> json) => _$ErrorFieldFromJson(json);

@override final  String field;
@override final  String message;

/// Create a copy of ErrorField
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ErrorFieldCopyWith<_ErrorField> get copyWith => __$ErrorFieldCopyWithImpl<_ErrorField>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ErrorFieldToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ErrorField&&(identical(other.field, field) || other.field == field)&&(identical(other.message, message) || other.message == message));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,field,message);
}

@override
String toString() {
    return 'ErrorField(field: $field, message: $message)';
}


}

/// @nodoc
abstract mixin class _$ErrorFieldCopyWith<$Res> implements $ErrorFieldCopyWith<$Res> {
  factory _$ErrorFieldCopyWith(_ErrorField value, $Res Function(_ErrorField) _then) = __$ErrorFieldCopyWithImpl;
@override @useResult
$Res call({
 String field, String message
});




}
/// @nodoc
class __$ErrorFieldCopyWithImpl<$Res>
    implements _$ErrorFieldCopyWith<$Res> {
  __$ErrorFieldCopyWithImpl(this._self, this._then);

  final _ErrorField _self;
  final $Res Function(_ErrorField) _then;

/// Create a copy of ErrorField
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? field = null,Object? message = null,}) {
  return _then(_ErrorField(
field: null == field ? _self.field : field // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$Problem {

 String get type; String get title; int get status; String get code; String? get detail; List<ErrorField>? get errors;@JsonKey(name: 'actor_id') String? get actorId;@JsonKey(name: 'current_version') int? get currentVersion;@JsonKey(name: 'current_deleted') bool? get currentDeleted;
/// Create a copy of Problem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProblemCopyWith<Problem> get copyWith => _$ProblemCopyWithImpl<Problem>(this as Problem, _$identity);

  /// Serializes this Problem to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Problem;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Problem&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.code, _this.code) || other.code == _this.code)&&(identical(other.detail, _this.detail) || other.detail == _this.detail)&&const DeepCollectionEquality().equals(other.errors, _this.errors)&&(identical(other.actorId, _this.actorId) || other.actorId == _this.actorId)&&(identical(other.currentVersion, _this.currentVersion) || other.currentVersion == _this.currentVersion)&&(identical(other.currentDeleted, _this.currentDeleted) || other.currentDeleted == _this.currentDeleted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Problem;
  return Object.hash(runtimeType,_this.type,_this.title,_this.status,_this.code,_this.detail,const DeepCollectionEquality().hash(_this.errors),_this.actorId,_this.currentVersion,_this.currentDeleted);
}

@override
String toString() {
  final _this = this as Problem;
  return 'Problem(type: ${_this.type}, title: ${_this.title}, status: ${_this.status}, code: ${_this.code}, detail: ${_this.detail}, errors: ${_this.errors}, actorId: ${_this.actorId}, currentVersion: ${_this.currentVersion}, currentDeleted: ${_this.currentDeleted})';
}


}

/// @nodoc
abstract mixin class $ProblemCopyWith<$Res>  {
  factory $ProblemCopyWith(Problem value, $Res Function(Problem) _then) = _$ProblemCopyWithImpl;
@useResult
$Res call({
 String type, String title, int status, String code, String? detail, List<ErrorField>? errors,@JsonKey(name: 'actor_id') String? actorId,@JsonKey(name: 'current_version') int? currentVersion,@JsonKey(name: 'current_deleted') bool? currentDeleted
});




}
/// @nodoc
class _$ProblemCopyWithImpl<$Res>
    implements $ProblemCopyWith<$Res> {
  _$ProblemCopyWithImpl(this._self, this._then);

  final Problem _self;
  final $Res Function(Problem) _then;

/// Create a copy of Problem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? type = null,Object? title = null,Object? status = null,Object? code = null,Object? detail = freezed,Object? errors = freezed,Object? actorId = freezed,Object? currentVersion = freezed,Object? currentDeleted = freezed,}) {
  return _then(Problem(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as int,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,detail: freezed == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String?,errors: freezed == errors ? _self.errors : errors // ignore: cast_nullable_to_non_nullable
as List<ErrorField>?,actorId: freezed == actorId ? _self.actorId : actorId // ignore: cast_nullable_to_non_nullable
as String?,currentVersion: freezed == currentVersion ? _self.currentVersion : currentVersion // ignore: cast_nullable_to_non_nullable
as int?,currentDeleted: freezed == currentDeleted ? _self.currentDeleted : currentDeleted // ignore: cast_nullable_to_non_nullable
as bool?,
  ));
}

}


/// Adds pattern-matching-related methods to [Problem].
extension ProblemPatterns on Problem {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Problem value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Problem() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Problem value)  $default,){
final _that = this;
switch (_that) {
case _Problem():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Problem value)?  $default,){
final _that = this;
switch (_that) {
case _Problem() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String type,  String title,  int status,  String code,  String? detail,  List<ErrorField>? errors, @JsonKey(name: 'actor_id')  String? actorId, @JsonKey(name: 'current_version')  int? currentVersion, @JsonKey(name: 'current_deleted')  bool? currentDeleted)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Problem() when $default != null:
return $default(_that.type,_that.title,_that.status,_that.code,_that.detail,_that.errors,_that.actorId,_that.currentVersion,_that.currentDeleted);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String type,  String title,  int status,  String code,  String? detail,  List<ErrorField>? errors, @JsonKey(name: 'actor_id')  String? actorId, @JsonKey(name: 'current_version')  int? currentVersion, @JsonKey(name: 'current_deleted')  bool? currentDeleted)  $default,) {final _that = this;
switch (_that) {
case _Problem():
return $default(_that.type,_that.title,_that.status,_that.code,_that.detail,_that.errors,_that.actorId,_that.currentVersion,_that.currentDeleted);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String type,  String title,  int status,  String code,  String? detail,  List<ErrorField>? errors, @JsonKey(name: 'actor_id')  String? actorId, @JsonKey(name: 'current_version')  int? currentVersion, @JsonKey(name: 'current_deleted')  bool? currentDeleted)?  $default,) {final _that = this;
switch (_that) {
case _Problem() when $default != null:
return $default(_that.type,_that.title,_that.status,_that.code,_that.detail,_that.errors,_that.actorId,_that.currentVersion,_that.currentDeleted);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Problem implements Problem {
  const _Problem({required this.type, required this.title, required this.status, required this.code, this.detail,  List<ErrorField>? errors, @JsonKey(name: 'actor_id') this.actorId, @JsonKey(name: 'current_version') this.currentVersion, @JsonKey(name: 'current_deleted') this.currentDeleted}): _errors = errors;
  factory _Problem.fromJson(Map<String, dynamic> json) => _$ProblemFromJson(json);

@override final  String type;
@override final  String title;
@override final  int status;
@override final  String code;
@override final  String? detail;
 final  List<ErrorField>? _errors;
@override List<ErrorField>? get errors {
  final value = _errors;
  if (value == null) return null;
  if (_errors is EqualUnmodifiableListView) return _errors;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override@JsonKey(name: 'actor_id') final  String? actorId;
@override@JsonKey(name: 'current_version') final  int? currentVersion;
@override@JsonKey(name: 'current_deleted') final  bool? currentDeleted;

/// Create a copy of Problem
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProblemCopyWith<_Problem> get copyWith => __$ProblemCopyWithImpl<_Problem>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProblemToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Problem&&(identical(other.type, type) || other.type == type)&&(identical(other.title, title) || other.title == title)&&(identical(other.status, status) || other.status == status)&&(identical(other.code, code) || other.code == code)&&(identical(other.detail, detail) || other.detail == detail)&&const DeepCollectionEquality().equals(other.errors, _errors)&&(identical(other.actorId, actorId) || other.actorId == actorId)&&(identical(other.currentVersion, currentVersion) || other.currentVersion == currentVersion)&&(identical(other.currentDeleted, currentDeleted) || other.currentDeleted == currentDeleted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,type,title,status,code,detail,const DeepCollectionEquality().hash(_errors),actorId,currentVersion,currentDeleted);
}

@override
String toString() {
    return 'Problem(type: $type, title: $title, status: $status, code: $code, detail: $detail, errors: $errors, actorId: $actorId, currentVersion: $currentVersion, currentDeleted: $currentDeleted)';
}


}

/// @nodoc
abstract mixin class _$ProblemCopyWith<$Res> implements $ProblemCopyWith<$Res> {
  factory _$ProblemCopyWith(_Problem value, $Res Function(_Problem) _then) = __$ProblemCopyWithImpl;
@override @useResult
$Res call({
 String type, String title, int status, String code, String? detail, List<ErrorField>? errors,@JsonKey(name: 'actor_id') String? actorId,@JsonKey(name: 'current_version') int? currentVersion,@JsonKey(name: 'current_deleted') bool? currentDeleted
});




}
/// @nodoc
class __$ProblemCopyWithImpl<$Res>
    implements _$ProblemCopyWith<$Res> {
  __$ProblemCopyWithImpl(this._self, this._then);

  final _Problem _self;
  final $Res Function(_Problem) _then;

/// Create a copy of Problem
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? type = null,Object? title = null,Object? status = null,Object? code = null,Object? detail = freezed,Object? errors = freezed,Object? actorId = freezed,Object? currentVersion = freezed,Object? currentDeleted = freezed,}) {
  return _then(_Problem(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as int,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,detail: freezed == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String?,errors: freezed == errors ? _self._errors : errors // ignore: cast_nullable_to_non_nullable
as List<ErrorField>?,actorId: freezed == actorId ? _self.actorId : actorId // ignore: cast_nullable_to_non_nullable
as String?,currentVersion: freezed == currentVersion ? _self.currentVersion : currentVersion // ignore: cast_nullable_to_non_nullable
as int?,currentDeleted: freezed == currentDeleted ? _self.currentDeleted : currentDeleted // ignore: cast_nullable_to_non_nullable
as bool?,
  ));
}


}

// dart format on
