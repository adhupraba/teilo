// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'expenses.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ExpensePayer {

@JsonKey(name: 'user_id') String get userId;@JsonKey(name: 'amount_minor') int get amountMinor;
/// Create a copy of ExpensePayer
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ExpensePayerCopyWith<ExpensePayer> get copyWith => _$ExpensePayerCopyWithImpl<ExpensePayer>(this as ExpensePayer, _$identity);

  /// Serializes this ExpensePayer to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ExpensePayer;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ExpensePayer&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ExpensePayer;
  return Object.hash(runtimeType,_this.userId,_this.amountMinor);
}

@override
String toString() {
  final _this = this as ExpensePayer;
  return 'ExpensePayer(userId: ${_this.userId}, amountMinor: ${_this.amountMinor})';
}


}

/// @nodoc
abstract mixin class $ExpensePayerCopyWith<$Res>  {
  factory $ExpensePayerCopyWith(ExpensePayer value, $Res Function(ExpensePayer) _then) = _$ExpensePayerCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'user_id') String userId,@JsonKey(name: 'amount_minor') int amountMinor
});




}
/// @nodoc
class _$ExpensePayerCopyWithImpl<$Res>
    implements $ExpensePayerCopyWith<$Res> {
  _$ExpensePayerCopyWithImpl(this._self, this._then);

  final ExpensePayer _self;
  final $Res Function(ExpensePayer) _then;

/// Create a copy of ExpensePayer
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? userId = null,Object? amountMinor = null,}) {
  return _then(ExpensePayer(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ExpensePayer].
extension ExpensePayerPatterns on ExpensePayer {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ExpensePayer value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ExpensePayer() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ExpensePayer value)  $default,){
final _that = this;
switch (_that) {
case _ExpensePayer():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ExpensePayer value)?  $default,){
final _that = this;
switch (_that) {
case _ExpensePayer() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ExpensePayer() when $default != null:
return $default(_that.userId,_that.amountMinor);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor)  $default,) {final _that = this;
switch (_that) {
case _ExpensePayer():
return $default(_that.userId,_that.amountMinor);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor)?  $default,) {final _that = this;
switch (_that) {
case _ExpensePayer() when $default != null:
return $default(_that.userId,_that.amountMinor);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ExpensePayer implements ExpensePayer {
  const _ExpensePayer({@JsonKey(name: 'user_id') required this.userId, @JsonKey(name: 'amount_minor') required this.amountMinor});
  factory _ExpensePayer.fromJson(Map<String, dynamic> json) => _$ExpensePayerFromJson(json);

@override@JsonKey(name: 'user_id') final  String userId;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;

/// Create a copy of ExpensePayer
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ExpensePayerCopyWith<_ExpensePayer> get copyWith => __$ExpensePayerCopyWithImpl<_ExpensePayer>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ExpensePayerToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ExpensePayer&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,userId,amountMinor);
}

@override
String toString() {
    return 'ExpensePayer(userId: $userId, amountMinor: $amountMinor)';
}


}

/// @nodoc
abstract mixin class _$ExpensePayerCopyWith<$Res> implements $ExpensePayerCopyWith<$Res> {
  factory _$ExpensePayerCopyWith(_ExpensePayer value, $Res Function(_ExpensePayer) _then) = __$ExpensePayerCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'user_id') String userId,@JsonKey(name: 'amount_minor') int amountMinor
});




}
/// @nodoc
class __$ExpensePayerCopyWithImpl<$Res>
    implements _$ExpensePayerCopyWith<$Res> {
  __$ExpensePayerCopyWithImpl(this._self, this._then);

  final _ExpensePayer _self;
  final $Res Function(_ExpensePayer) _then;

/// Create a copy of ExpensePayer
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? userId = null,Object? amountMinor = null,}) {
  return _then(_ExpensePayer(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$ExpensePayerInput {

@JsonKey(name: 'user_id') String get userId;@JsonKey(name: 'amount_minor') int get amountMinor;
/// Create a copy of ExpensePayerInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ExpensePayerInputCopyWith<ExpensePayerInput> get copyWith => _$ExpensePayerInputCopyWithImpl<ExpensePayerInput>(this as ExpensePayerInput, _$identity);

  /// Serializes this ExpensePayerInput to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ExpensePayerInput;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ExpensePayerInput&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ExpensePayerInput;
  return Object.hash(runtimeType,_this.userId,_this.amountMinor);
}

@override
String toString() {
  final _this = this as ExpensePayerInput;
  return 'ExpensePayerInput(userId: ${_this.userId}, amountMinor: ${_this.amountMinor})';
}


}

/// @nodoc
abstract mixin class $ExpensePayerInputCopyWith<$Res>  {
  factory $ExpensePayerInputCopyWith(ExpensePayerInput value, $Res Function(ExpensePayerInput) _then) = _$ExpensePayerInputCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'user_id') String userId,@JsonKey(name: 'amount_minor') int amountMinor
});




}
/// @nodoc
class _$ExpensePayerInputCopyWithImpl<$Res>
    implements $ExpensePayerInputCopyWith<$Res> {
  _$ExpensePayerInputCopyWithImpl(this._self, this._then);

  final ExpensePayerInput _self;
  final $Res Function(ExpensePayerInput) _then;

/// Create a copy of ExpensePayerInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? userId = null,Object? amountMinor = null,}) {
  return _then(ExpensePayerInput(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ExpensePayerInput].
extension ExpensePayerInputPatterns on ExpensePayerInput {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ExpensePayerInput value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ExpensePayerInput() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ExpensePayerInput value)  $default,){
final _that = this;
switch (_that) {
case _ExpensePayerInput():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ExpensePayerInput value)?  $default,){
final _that = this;
switch (_that) {
case _ExpensePayerInput() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ExpensePayerInput() when $default != null:
return $default(_that.userId,_that.amountMinor);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor)  $default,) {final _that = this;
switch (_that) {
case _ExpensePayerInput():
return $default(_that.userId,_that.amountMinor);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor)?  $default,) {final _that = this;
switch (_that) {
case _ExpensePayerInput() when $default != null:
return $default(_that.userId,_that.amountMinor);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ExpensePayerInput implements ExpensePayerInput {
  const _ExpensePayerInput({@JsonKey(name: 'user_id') required this.userId, @JsonKey(name: 'amount_minor') required this.amountMinor});
  factory _ExpensePayerInput.fromJson(Map<String, dynamic> json) => _$ExpensePayerInputFromJson(json);

@override@JsonKey(name: 'user_id') final  String userId;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;

/// Create a copy of ExpensePayerInput
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ExpensePayerInputCopyWith<_ExpensePayerInput> get copyWith => __$ExpensePayerInputCopyWithImpl<_ExpensePayerInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ExpensePayerInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ExpensePayerInput&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,userId,amountMinor);
}

@override
String toString() {
    return 'ExpensePayerInput(userId: $userId, amountMinor: $amountMinor)';
}


}

/// @nodoc
abstract mixin class _$ExpensePayerInputCopyWith<$Res> implements $ExpensePayerInputCopyWith<$Res> {
  factory _$ExpensePayerInputCopyWith(_ExpensePayerInput value, $Res Function(_ExpensePayerInput) _then) = __$ExpensePayerInputCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'user_id') String userId,@JsonKey(name: 'amount_minor') int amountMinor
});




}
/// @nodoc
class __$ExpensePayerInputCopyWithImpl<$Res>
    implements _$ExpensePayerInputCopyWith<$Res> {
  __$ExpensePayerInputCopyWithImpl(this._self, this._then);

  final _ExpensePayerInput _self;
  final $Res Function(_ExpensePayerInput) _then;

/// Create a copy of ExpensePayerInput
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? userId = null,Object? amountMinor = null,}) {
  return _then(_ExpensePayerInput(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$ExpenseSplit {

@JsonKey(name: 'user_id') String get userId;@JsonKey(name: 'amount_minor') int get amountMinor;@JsonKey(name: 'input_value') int? get inputValue;
/// Create a copy of ExpenseSplit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ExpenseSplitCopyWith<ExpenseSplit> get copyWith => _$ExpenseSplitCopyWithImpl<ExpenseSplit>(this as ExpenseSplit, _$identity);

  /// Serializes this ExpenseSplit to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ExpenseSplit;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ExpenseSplit&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.inputValue, _this.inputValue) || other.inputValue == _this.inputValue));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ExpenseSplit;
  return Object.hash(runtimeType,_this.userId,_this.amountMinor,_this.inputValue);
}

@override
String toString() {
  final _this = this as ExpenseSplit;
  return 'ExpenseSplit(userId: ${_this.userId}, amountMinor: ${_this.amountMinor}, inputValue: ${_this.inputValue})';
}


}

/// @nodoc
abstract mixin class $ExpenseSplitCopyWith<$Res>  {
  factory $ExpenseSplitCopyWith(ExpenseSplit value, $Res Function(ExpenseSplit) _then) = _$ExpenseSplitCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'user_id') String userId,@JsonKey(name: 'amount_minor') int amountMinor,@JsonKey(name: 'input_value') int? inputValue
});




}
/// @nodoc
class _$ExpenseSplitCopyWithImpl<$Res>
    implements $ExpenseSplitCopyWith<$Res> {
  _$ExpenseSplitCopyWithImpl(this._self, this._then);

  final ExpenseSplit _self;
  final $Res Function(ExpenseSplit) _then;

/// Create a copy of ExpenseSplit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? userId = null,Object? amountMinor = null,Object? inputValue = freezed,}) {
  return _then(ExpenseSplit(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,inputValue: freezed == inputValue ? _self.inputValue : inputValue // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [ExpenseSplit].
extension ExpenseSplitPatterns on ExpenseSplit {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ExpenseSplit value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ExpenseSplit() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ExpenseSplit value)  $default,){
final _that = this;
switch (_that) {
case _ExpenseSplit():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ExpenseSplit value)?  $default,){
final _that = this;
switch (_that) {
case _ExpenseSplit() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'input_value')  int? inputValue)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ExpenseSplit() when $default != null:
return $default(_that.userId,_that.amountMinor,_that.inputValue);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'input_value')  int? inputValue)  $default,) {final _that = this;
switch (_that) {
case _ExpenseSplit():
return $default(_that.userId,_that.amountMinor,_that.inputValue);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'input_value')  int? inputValue)?  $default,) {final _that = this;
switch (_that) {
case _ExpenseSplit() when $default != null:
return $default(_that.userId,_that.amountMinor,_that.inputValue);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ExpenseSplit implements ExpenseSplit {
  const _ExpenseSplit({@JsonKey(name: 'user_id') required this.userId, @JsonKey(name: 'amount_minor') required this.amountMinor, @JsonKey(name: 'input_value') required this.inputValue});
  factory _ExpenseSplit.fromJson(Map<String, dynamic> json) => _$ExpenseSplitFromJson(json);

@override@JsonKey(name: 'user_id') final  String userId;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;
@override@JsonKey(name: 'input_value') final  int? inputValue;

/// Create a copy of ExpenseSplit
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ExpenseSplitCopyWith<_ExpenseSplit> get copyWith => __$ExpenseSplitCopyWithImpl<_ExpenseSplit>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ExpenseSplitToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ExpenseSplit&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.inputValue, inputValue) || other.inputValue == inputValue));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,userId,amountMinor,inputValue);
}

@override
String toString() {
    return 'ExpenseSplit(userId: $userId, amountMinor: $amountMinor, inputValue: $inputValue)';
}


}

/// @nodoc
abstract mixin class _$ExpenseSplitCopyWith<$Res> implements $ExpenseSplitCopyWith<$Res> {
  factory _$ExpenseSplitCopyWith(_ExpenseSplit value, $Res Function(_ExpenseSplit) _then) = __$ExpenseSplitCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'user_id') String userId,@JsonKey(name: 'amount_minor') int amountMinor,@JsonKey(name: 'input_value') int? inputValue
});




}
/// @nodoc
class __$ExpenseSplitCopyWithImpl<$Res>
    implements _$ExpenseSplitCopyWith<$Res> {
  __$ExpenseSplitCopyWithImpl(this._self, this._then);

  final _ExpenseSplit _self;
  final $Res Function(_ExpenseSplit) _then;

/// Create a copy of ExpenseSplit
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? userId = null,Object? amountMinor = null,Object? inputValue = freezed,}) {
  return _then(_ExpenseSplit(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,inputValue: freezed == inputValue ? _self.inputValue : inputValue // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$ExpenseSplitInput {

@JsonKey(name: 'user_id') String get userId;@JsonKey(name: 'amount_minor') int get amountMinor;@JsonKey(name: 'input_value', includeIfNull: false) int? get inputValue;
/// Create a copy of ExpenseSplitInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ExpenseSplitInputCopyWith<ExpenseSplitInput> get copyWith => _$ExpenseSplitInputCopyWithImpl<ExpenseSplitInput>(this as ExpenseSplitInput, _$identity);

  /// Serializes this ExpenseSplitInput to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ExpenseSplitInput;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ExpenseSplitInput&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.inputValue, _this.inputValue) || other.inputValue == _this.inputValue));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ExpenseSplitInput;
  return Object.hash(runtimeType,_this.userId,_this.amountMinor,_this.inputValue);
}

@override
String toString() {
  final _this = this as ExpenseSplitInput;
  return 'ExpenseSplitInput(userId: ${_this.userId}, amountMinor: ${_this.amountMinor}, inputValue: ${_this.inputValue})';
}


}

/// @nodoc
abstract mixin class $ExpenseSplitInputCopyWith<$Res>  {
  factory $ExpenseSplitInputCopyWith(ExpenseSplitInput value, $Res Function(ExpenseSplitInput) _then) = _$ExpenseSplitInputCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'user_id') String userId,@JsonKey(name: 'amount_minor') int amountMinor,@JsonKey(name: 'input_value', includeIfNull: false) int? inputValue
});




}
/// @nodoc
class _$ExpenseSplitInputCopyWithImpl<$Res>
    implements $ExpenseSplitInputCopyWith<$Res> {
  _$ExpenseSplitInputCopyWithImpl(this._self, this._then);

  final ExpenseSplitInput _self;
  final $Res Function(ExpenseSplitInput) _then;

/// Create a copy of ExpenseSplitInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? userId = null,Object? amountMinor = null,Object? inputValue = freezed,}) {
  return _then(ExpenseSplitInput(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,inputValue: freezed == inputValue ? _self.inputValue : inputValue // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [ExpenseSplitInput].
extension ExpenseSplitInputPatterns on ExpenseSplitInput {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ExpenseSplitInput value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ExpenseSplitInput() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ExpenseSplitInput value)  $default,){
final _that = this;
switch (_that) {
case _ExpenseSplitInput():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ExpenseSplitInput value)?  $default,){
final _that = this;
switch (_that) {
case _ExpenseSplitInput() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'input_value', includeIfNull: false)  int? inputValue)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ExpenseSplitInput() when $default != null:
return $default(_that.userId,_that.amountMinor,_that.inputValue);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'input_value', includeIfNull: false)  int? inputValue)  $default,) {final _that = this;
switch (_that) {
case _ExpenseSplitInput():
return $default(_that.userId,_that.amountMinor,_that.inputValue);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'user_id')  String userId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'input_value', includeIfNull: false)  int? inputValue)?  $default,) {final _that = this;
switch (_that) {
case _ExpenseSplitInput() when $default != null:
return $default(_that.userId,_that.amountMinor,_that.inputValue);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ExpenseSplitInput implements ExpenseSplitInput {
  const _ExpenseSplitInput({@JsonKey(name: 'user_id') required this.userId, @JsonKey(name: 'amount_minor') required this.amountMinor, @JsonKey(name: 'input_value', includeIfNull: false) this.inputValue});
  factory _ExpenseSplitInput.fromJson(Map<String, dynamic> json) => _$ExpenseSplitInputFromJson(json);

@override@JsonKey(name: 'user_id') final  String userId;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;
@override@JsonKey(name: 'input_value', includeIfNull: false) final  int? inputValue;

/// Create a copy of ExpenseSplitInput
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ExpenseSplitInputCopyWith<_ExpenseSplitInput> get copyWith => __$ExpenseSplitInputCopyWithImpl<_ExpenseSplitInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ExpenseSplitInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ExpenseSplitInput&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.inputValue, inputValue) || other.inputValue == inputValue));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,userId,amountMinor,inputValue);
}

@override
String toString() {
    return 'ExpenseSplitInput(userId: $userId, amountMinor: $amountMinor, inputValue: $inputValue)';
}


}

/// @nodoc
abstract mixin class _$ExpenseSplitInputCopyWith<$Res> implements $ExpenseSplitInputCopyWith<$Res> {
  factory _$ExpenseSplitInputCopyWith(_ExpenseSplitInput value, $Res Function(_ExpenseSplitInput) _then) = __$ExpenseSplitInputCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'user_id') String userId,@JsonKey(name: 'amount_minor') int amountMinor,@JsonKey(name: 'input_value', includeIfNull: false) int? inputValue
});




}
/// @nodoc
class __$ExpenseSplitInputCopyWithImpl<$Res>
    implements _$ExpenseSplitInputCopyWith<$Res> {
  __$ExpenseSplitInputCopyWithImpl(this._self, this._then);

  final _ExpenseSplitInput _self;
  final $Res Function(_ExpenseSplitInput) _then;

/// Create a copy of ExpenseSplitInput
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? userId = null,Object? amountMinor = null,Object? inputValue = freezed,}) {
  return _then(_ExpenseSplitInput(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,inputValue: freezed == inputValue ? _self.inputValue : inputValue // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$Expense {

 String get id;@JsonKey(name: 'group_id') String get groupId; String get description;@JsonKey(name: 'amount_minor') int get amountMinor; String get currency; String get category;@JsonKey(name: 'expense_date') String get expenseDate; String? get notes;@JsonKey(name: 'split_mode') String get splitMode;@JsonKey(name: 'created_by') String get createdBy; int get version;@JsonKey(name: 'created_at') DateTime get createdAt;@JsonKey(name: 'updated_at') DateTime get updatedAt; List<ExpensePayer> get payers; List<ExpenseSplit> get splits;
/// Create a copy of Expense
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ExpenseCopyWith<Expense> get copyWith => _$ExpenseCopyWithImpl<Expense>(this as Expense, _$identity);

  /// Serializes this Expense to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Expense;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Expense&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.expenseDate, _this.expenseDate) || other.expenseDate == _this.expenseDate)&&(identical(other.notes, _this.notes) || other.notes == _this.notes)&&(identical(other.splitMode, _this.splitMode) || other.splitMode == _this.splitMode)&&(identical(other.createdBy, _this.createdBy) || other.createdBy == _this.createdBy)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&const DeepCollectionEquality().equals(other.payers, _this.payers)&&const DeepCollectionEquality().equals(other.splits, _this.splits));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Expense;
  return Object.hash(runtimeType,_this.id,_this.groupId,_this.description,_this.amountMinor,_this.currency,_this.category,_this.expenseDate,_this.notes,_this.splitMode,_this.createdBy,_this.version,_this.createdAt,_this.updatedAt,const DeepCollectionEquality().hash(_this.payers),const DeepCollectionEquality().hash(_this.splits));
}

@override
String toString() {
  final _this = this as Expense;
  return 'Expense(id: ${_this.id}, groupId: ${_this.groupId}, description: ${_this.description}, amountMinor: ${_this.amountMinor}, currency: ${_this.currency}, category: ${_this.category}, expenseDate: ${_this.expenseDate}, notes: ${_this.notes}, splitMode: ${_this.splitMode}, createdBy: ${_this.createdBy}, version: ${_this.version}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt}, payers: ${_this.payers}, splits: ${_this.splits})';
}


}

/// @nodoc
abstract mixin class $ExpenseCopyWith<$Res>  {
  factory $ExpenseCopyWith(Expense value, $Res Function(Expense) _then) = _$ExpenseCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId, String description,@JsonKey(name: 'amount_minor') int amountMinor, String currency, String category,@JsonKey(name: 'expense_date') String expenseDate, String? notes,@JsonKey(name: 'split_mode') String splitMode,@JsonKey(name: 'created_by') String createdBy, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt, List<ExpensePayer> payers, List<ExpenseSplit> splits
});




}
/// @nodoc
class _$ExpenseCopyWithImpl<$Res>
    implements $ExpenseCopyWith<$Res> {
  _$ExpenseCopyWithImpl(this._self, this._then);

  final Expense _self;
  final $Res Function(Expense) _then;

/// Create a copy of Expense
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? groupId = null,Object? description = null,Object? amountMinor = null,Object? currency = null,Object? category = null,Object? expenseDate = null,Object? notes = freezed,Object? splitMode = null,Object? createdBy = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,Object? payers = null,Object? splits = null,}) {
  return _then(Expense(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,expenseDate: null == expenseDate ? _self.expenseDate : expenseDate // ignore: cast_nullable_to_non_nullable
as String,notes: freezed == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String?,splitMode: null == splitMode ? _self.splitMode : splitMode // ignore: cast_nullable_to_non_nullable
as String,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,payers: null == payers ? _self.payers : payers // ignore: cast_nullable_to_non_nullable
as List<ExpensePayer>,splits: null == splits ? _self.splits : splits // ignore: cast_nullable_to_non_nullable
as List<ExpenseSplit>,
  ));
}

}


/// Adds pattern-matching-related methods to [Expense].
extension ExpensePatterns on Expense {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Expense value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Expense() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Expense value)  $default,){
final _that = this;
switch (_that) {
case _Expense():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Expense value)?  $default,){
final _that = this;
switch (_that) {
case _Expense() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String currency,  String category, @JsonKey(name: 'expense_date')  String expenseDate,  String? notes, @JsonKey(name: 'split_mode')  String splitMode, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt,  List<ExpensePayer> payers,  List<ExpenseSplit> splits)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Expense() when $default != null:
return $default(_that.id,_that.groupId,_that.description,_that.amountMinor,_that.currency,_that.category,_that.expenseDate,_that.notes,_that.splitMode,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt,_that.payers,_that.splits);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String currency,  String category, @JsonKey(name: 'expense_date')  String expenseDate,  String? notes, @JsonKey(name: 'split_mode')  String splitMode, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt,  List<ExpensePayer> payers,  List<ExpenseSplit> splits)  $default,) {final _that = this;
switch (_that) {
case _Expense():
return $default(_that.id,_that.groupId,_that.description,_that.amountMinor,_that.currency,_that.category,_that.expenseDate,_that.notes,_that.splitMode,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt,_that.payers,_that.splits);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String currency,  String category, @JsonKey(name: 'expense_date')  String expenseDate,  String? notes, @JsonKey(name: 'split_mode')  String splitMode, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt,  List<ExpensePayer> payers,  List<ExpenseSplit> splits)?  $default,) {final _that = this;
switch (_that) {
case _Expense() when $default != null:
return $default(_that.id,_that.groupId,_that.description,_that.amountMinor,_that.currency,_that.category,_that.expenseDate,_that.notes,_that.splitMode,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt,_that.payers,_that.splits);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Expense implements Expense {
  const _Expense({required this.id, @JsonKey(name: 'group_id') required this.groupId, required this.description, @JsonKey(name: 'amount_minor') required this.amountMinor, required this.currency, required this.category, @JsonKey(name: 'expense_date') required this.expenseDate, required this.notes, @JsonKey(name: 'split_mode') required this.splitMode, @JsonKey(name: 'created_by') required this.createdBy, required this.version, @JsonKey(name: 'created_at') required this.createdAt, @JsonKey(name: 'updated_at') required this.updatedAt, required  List<ExpensePayer> payers, required  List<ExpenseSplit> splits}): _payers = payers,_splits = splits;
  factory _Expense.fromJson(Map<String, dynamic> json) => _$ExpenseFromJson(json);

@override final  String id;
@override@JsonKey(name: 'group_id') final  String groupId;
@override final  String description;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;
@override final  String currency;
@override final  String category;
@override@JsonKey(name: 'expense_date') final  String expenseDate;
@override final  String? notes;
@override@JsonKey(name: 'split_mode') final  String splitMode;
@override@JsonKey(name: 'created_by') final  String createdBy;
@override final  int version;
@override@JsonKey(name: 'created_at') final  DateTime createdAt;
@override@JsonKey(name: 'updated_at') final  DateTime updatedAt;
 final  List<ExpensePayer> _payers;
@override List<ExpensePayer> get payers {
  if (_payers is EqualUnmodifiableListView) return _payers;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_payers);
}

 final  List<ExpenseSplit> _splits;
@override List<ExpenseSplit> get splits {
  if (_splits is EqualUnmodifiableListView) return _splits;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_splits);
}


/// Create a copy of Expense
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ExpenseCopyWith<_Expense> get copyWith => __$ExpenseCopyWithImpl<_Expense>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ExpenseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Expense&&(identical(other.id, id) || other.id == id)&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.description, description) || other.description == description)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.category, category) || other.category == category)&&(identical(other.expenseDate, expenseDate) || other.expenseDate == expenseDate)&&(identical(other.notes, notes) || other.notes == notes)&&(identical(other.splitMode, splitMode) || other.splitMode == splitMode)&&(identical(other.createdBy, createdBy) || other.createdBy == createdBy)&&(identical(other.version, version) || other.version == version)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&const DeepCollectionEquality().equals(other.payers, _payers)&&const DeepCollectionEquality().equals(other.splits, _splits));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,groupId,description,amountMinor,currency,category,expenseDate,notes,splitMode,createdBy,version,createdAt,updatedAt,const DeepCollectionEquality().hash(_payers),const DeepCollectionEquality().hash(_splits));
}

@override
String toString() {
    return 'Expense(id: $id, groupId: $groupId, description: $description, amountMinor: $amountMinor, currency: $currency, category: $category, expenseDate: $expenseDate, notes: $notes, splitMode: $splitMode, createdBy: $createdBy, version: $version, createdAt: $createdAt, updatedAt: $updatedAt, payers: $payers, splits: $splits)';
}


}

/// @nodoc
abstract mixin class _$ExpenseCopyWith<$Res> implements $ExpenseCopyWith<$Res> {
  factory _$ExpenseCopyWith(_Expense value, $Res Function(_Expense) _then) = __$ExpenseCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId, String description,@JsonKey(name: 'amount_minor') int amountMinor, String currency, String category,@JsonKey(name: 'expense_date') String expenseDate, String? notes,@JsonKey(name: 'split_mode') String splitMode,@JsonKey(name: 'created_by') String createdBy, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt, List<ExpensePayer> payers, List<ExpenseSplit> splits
});




}
/// @nodoc
class __$ExpenseCopyWithImpl<$Res>
    implements _$ExpenseCopyWith<$Res> {
  __$ExpenseCopyWithImpl(this._self, this._then);

  final _Expense _self;
  final $Res Function(_Expense) _then;

/// Create a copy of Expense
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? groupId = null,Object? description = null,Object? amountMinor = null,Object? currency = null,Object? category = null,Object? expenseDate = null,Object? notes = freezed,Object? splitMode = null,Object? createdBy = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,Object? payers = null,Object? splits = null,}) {
  return _then(_Expense(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,expenseDate: null == expenseDate ? _self.expenseDate : expenseDate // ignore: cast_nullable_to_non_nullable
as String,notes: freezed == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String?,splitMode: null == splitMode ? _self.splitMode : splitMode // ignore: cast_nullable_to_non_nullable
as String,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,payers: null == payers ? _self._payers : payers // ignore: cast_nullable_to_non_nullable
as List<ExpensePayer>,splits: null == splits ? _self._splits : splits // ignore: cast_nullable_to_non_nullable
as List<ExpenseSplit>,
  ));
}


}


/// @nodoc
mixin _$CreateExpenseRequest {

 String get id;@JsonKey(name: 'group_id') String get groupId; String get description;@JsonKey(name: 'amount_minor') int get amountMinor; String get category;@JsonKey(name: 'expense_date') String get expenseDate;@JsonKey(name: 'split_mode') String get splitMode; List<ExpensePayerInput> get payers; List<ExpenseSplitInput> get splits; String? get notes;
/// Create a copy of CreateExpenseRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CreateExpenseRequestCopyWith<CreateExpenseRequest> get copyWith => _$CreateExpenseRequestCopyWithImpl<CreateExpenseRequest>(this as CreateExpenseRequest, _$identity);

  /// Serializes this CreateExpenseRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CreateExpenseRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CreateExpenseRequest&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.expenseDate, _this.expenseDate) || other.expenseDate == _this.expenseDate)&&(identical(other.splitMode, _this.splitMode) || other.splitMode == _this.splitMode)&&const DeepCollectionEquality().equals(other.payers, _this.payers)&&const DeepCollectionEquality().equals(other.splits, _this.splits)&&(identical(other.notes, _this.notes) || other.notes == _this.notes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CreateExpenseRequest;
  return Object.hash(runtimeType,_this.id,_this.groupId,_this.description,_this.amountMinor,_this.category,_this.expenseDate,_this.splitMode,const DeepCollectionEquality().hash(_this.payers),const DeepCollectionEquality().hash(_this.splits),_this.notes);
}

@override
String toString() {
  final _this = this as CreateExpenseRequest;
  return 'CreateExpenseRequest(id: ${_this.id}, groupId: ${_this.groupId}, description: ${_this.description}, amountMinor: ${_this.amountMinor}, category: ${_this.category}, expenseDate: ${_this.expenseDate}, splitMode: ${_this.splitMode}, payers: ${_this.payers}, splits: ${_this.splits}, notes: ${_this.notes})';
}


}

/// @nodoc
abstract mixin class $CreateExpenseRequestCopyWith<$Res>  {
  factory $CreateExpenseRequestCopyWith(CreateExpenseRequest value, $Res Function(CreateExpenseRequest) _then) = _$CreateExpenseRequestCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId, String description,@JsonKey(name: 'amount_minor') int amountMinor, String category,@JsonKey(name: 'expense_date') String expenseDate,@JsonKey(name: 'split_mode') String splitMode, List<ExpensePayerInput> payers, List<ExpenseSplitInput> splits, String? notes
});




}
/// @nodoc
class _$CreateExpenseRequestCopyWithImpl<$Res>
    implements $CreateExpenseRequestCopyWith<$Res> {
  _$CreateExpenseRequestCopyWithImpl(this._self, this._then);

  final CreateExpenseRequest _self;
  final $Res Function(CreateExpenseRequest) _then;

/// Create a copy of CreateExpenseRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? groupId = null,Object? description = null,Object? amountMinor = null,Object? category = null,Object? expenseDate = null,Object? splitMode = null,Object? payers = null,Object? splits = null,Object? notes = freezed,}) {
  return _then(CreateExpenseRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,expenseDate: null == expenseDate ? _self.expenseDate : expenseDate // ignore: cast_nullable_to_non_nullable
as String,splitMode: null == splitMode ? _self.splitMode : splitMode // ignore: cast_nullable_to_non_nullable
as String,payers: null == payers ? _self.payers : payers // ignore: cast_nullable_to_non_nullable
as List<ExpensePayerInput>,splits: null == splits ? _self.splits : splits // ignore: cast_nullable_to_non_nullable
as List<ExpenseSplitInput>,notes: freezed == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [CreateExpenseRequest].
extension CreateExpenseRequestPatterns on CreateExpenseRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CreateExpenseRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CreateExpenseRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CreateExpenseRequest value)  $default,){
final _that = this;
switch (_that) {
case _CreateExpenseRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CreateExpenseRequest value)?  $default,){
final _that = this;
switch (_that) {
case _CreateExpenseRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String category, @JsonKey(name: 'expense_date')  String expenseDate, @JsonKey(name: 'split_mode')  String splitMode,  List<ExpensePayerInput> payers,  List<ExpenseSplitInput> splits,  String? notes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CreateExpenseRequest() when $default != null:
return $default(_that.id,_that.groupId,_that.description,_that.amountMinor,_that.category,_that.expenseDate,_that.splitMode,_that.payers,_that.splits,_that.notes);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String category, @JsonKey(name: 'expense_date')  String expenseDate, @JsonKey(name: 'split_mode')  String splitMode,  List<ExpensePayerInput> payers,  List<ExpenseSplitInput> splits,  String? notes)  $default,) {final _that = this;
switch (_that) {
case _CreateExpenseRequest():
return $default(_that.id,_that.groupId,_that.description,_that.amountMinor,_that.category,_that.expenseDate,_that.splitMode,_that.payers,_that.splits,_that.notes);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String category, @JsonKey(name: 'expense_date')  String expenseDate, @JsonKey(name: 'split_mode')  String splitMode,  List<ExpensePayerInput> payers,  List<ExpenseSplitInput> splits,  String? notes)?  $default,) {final _that = this;
switch (_that) {
case _CreateExpenseRequest() when $default != null:
return $default(_that.id,_that.groupId,_that.description,_that.amountMinor,_that.category,_that.expenseDate,_that.splitMode,_that.payers,_that.splits,_that.notes);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CreateExpenseRequest implements CreateExpenseRequest {
  const _CreateExpenseRequest({required this.id, @JsonKey(name: 'group_id') required this.groupId, required this.description, @JsonKey(name: 'amount_minor') required this.amountMinor, required this.category, @JsonKey(name: 'expense_date') required this.expenseDate, @JsonKey(name: 'split_mode') required this.splitMode, required  List<ExpensePayerInput> payers, required  List<ExpenseSplitInput> splits, this.notes}): _payers = payers,_splits = splits;
  factory _CreateExpenseRequest.fromJson(Map<String, dynamic> json) => _$CreateExpenseRequestFromJson(json);

@override final  String id;
@override@JsonKey(name: 'group_id') final  String groupId;
@override final  String description;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;
@override final  String category;
@override@JsonKey(name: 'expense_date') final  String expenseDate;
@override@JsonKey(name: 'split_mode') final  String splitMode;
 final  List<ExpensePayerInput> _payers;
@override List<ExpensePayerInput> get payers {
  if (_payers is EqualUnmodifiableListView) return _payers;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_payers);
}

 final  List<ExpenseSplitInput> _splits;
@override List<ExpenseSplitInput> get splits {
  if (_splits is EqualUnmodifiableListView) return _splits;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_splits);
}

@override final  String? notes;

/// Create a copy of CreateExpenseRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CreateExpenseRequestCopyWith<_CreateExpenseRequest> get copyWith => __$CreateExpenseRequestCopyWithImpl<_CreateExpenseRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CreateExpenseRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CreateExpenseRequest&&(identical(other.id, id) || other.id == id)&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.description, description) || other.description == description)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.category, category) || other.category == category)&&(identical(other.expenseDate, expenseDate) || other.expenseDate == expenseDate)&&(identical(other.splitMode, splitMode) || other.splitMode == splitMode)&&const DeepCollectionEquality().equals(other.payers, _payers)&&const DeepCollectionEquality().equals(other.splits, _splits)&&(identical(other.notes, notes) || other.notes == notes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,groupId,description,amountMinor,category,expenseDate,splitMode,const DeepCollectionEquality().hash(_payers),const DeepCollectionEquality().hash(_splits),notes);
}

@override
String toString() {
    return 'CreateExpenseRequest(id: $id, groupId: $groupId, description: $description, amountMinor: $amountMinor, category: $category, expenseDate: $expenseDate, splitMode: $splitMode, payers: $payers, splits: $splits, notes: $notes)';
}


}

/// @nodoc
abstract mixin class _$CreateExpenseRequestCopyWith<$Res> implements $CreateExpenseRequestCopyWith<$Res> {
  factory _$CreateExpenseRequestCopyWith(_CreateExpenseRequest value, $Res Function(_CreateExpenseRequest) _then) = __$CreateExpenseRequestCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId, String description,@JsonKey(name: 'amount_minor') int amountMinor, String category,@JsonKey(name: 'expense_date') String expenseDate,@JsonKey(name: 'split_mode') String splitMode, List<ExpensePayerInput> payers, List<ExpenseSplitInput> splits, String? notes
});




}
/// @nodoc
class __$CreateExpenseRequestCopyWithImpl<$Res>
    implements _$CreateExpenseRequestCopyWith<$Res> {
  __$CreateExpenseRequestCopyWithImpl(this._self, this._then);

  final _CreateExpenseRequest _self;
  final $Res Function(_CreateExpenseRequest) _then;

/// Create a copy of CreateExpenseRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? groupId = null,Object? description = null,Object? amountMinor = null,Object? category = null,Object? expenseDate = null,Object? splitMode = null,Object? payers = null,Object? splits = null,Object? notes = freezed,}) {
  return _then(_CreateExpenseRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,expenseDate: null == expenseDate ? _self.expenseDate : expenseDate // ignore: cast_nullable_to_non_nullable
as String,splitMode: null == splitMode ? _self.splitMode : splitMode // ignore: cast_nullable_to_non_nullable
as String,payers: null == payers ? _self._payers : payers // ignore: cast_nullable_to_non_nullable
as List<ExpensePayerInput>,splits: null == splits ? _self._splits : splits // ignore: cast_nullable_to_non_nullable
as List<ExpenseSplitInput>,notes: freezed == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$UpdateExpenseRequest {

@JsonKey(name: 'group_id') String get groupId; String get description;@JsonKey(name: 'amount_minor') int get amountMinor; String get category;@JsonKey(name: 'expense_date') String get expenseDate;@JsonKey(name: 'split_mode') String get splitMode; List<ExpensePayerInput> get payers; List<ExpenseSplitInput> get splits;@JsonKey(name: 'base_version') int get baseVersion; String? get notes;
/// Create a copy of UpdateExpenseRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UpdateExpenseRequestCopyWith<UpdateExpenseRequest> get copyWith => _$UpdateExpenseRequestCopyWithImpl<UpdateExpenseRequest>(this as UpdateExpenseRequest, _$identity);

  /// Serializes this UpdateExpenseRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UpdateExpenseRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UpdateExpenseRequest&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.expenseDate, _this.expenseDate) || other.expenseDate == _this.expenseDate)&&(identical(other.splitMode, _this.splitMode) || other.splitMode == _this.splitMode)&&const DeepCollectionEquality().equals(other.payers, _this.payers)&&const DeepCollectionEquality().equals(other.splits, _this.splits)&&(identical(other.baseVersion, _this.baseVersion) || other.baseVersion == _this.baseVersion)&&(identical(other.notes, _this.notes) || other.notes == _this.notes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UpdateExpenseRequest;
  return Object.hash(runtimeType,_this.groupId,_this.description,_this.amountMinor,_this.category,_this.expenseDate,_this.splitMode,const DeepCollectionEquality().hash(_this.payers),const DeepCollectionEquality().hash(_this.splits),_this.baseVersion,_this.notes);
}

@override
String toString() {
  final _this = this as UpdateExpenseRequest;
  return 'UpdateExpenseRequest(groupId: ${_this.groupId}, description: ${_this.description}, amountMinor: ${_this.amountMinor}, category: ${_this.category}, expenseDate: ${_this.expenseDate}, splitMode: ${_this.splitMode}, payers: ${_this.payers}, splits: ${_this.splits}, baseVersion: ${_this.baseVersion}, notes: ${_this.notes})';
}


}

/// @nodoc
abstract mixin class $UpdateExpenseRequestCopyWith<$Res>  {
  factory $UpdateExpenseRequestCopyWith(UpdateExpenseRequest value, $Res Function(UpdateExpenseRequest) _then) = _$UpdateExpenseRequestCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'group_id') String groupId, String description,@JsonKey(name: 'amount_minor') int amountMinor, String category,@JsonKey(name: 'expense_date') String expenseDate,@JsonKey(name: 'split_mode') String splitMode, List<ExpensePayerInput> payers, List<ExpenseSplitInput> splits,@JsonKey(name: 'base_version') int baseVersion, String? notes
});




}
/// @nodoc
class _$UpdateExpenseRequestCopyWithImpl<$Res>
    implements $UpdateExpenseRequestCopyWith<$Res> {
  _$UpdateExpenseRequestCopyWithImpl(this._self, this._then);

  final UpdateExpenseRequest _self;
  final $Res Function(UpdateExpenseRequest) _then;

/// Create a copy of UpdateExpenseRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? groupId = null,Object? description = null,Object? amountMinor = null,Object? category = null,Object? expenseDate = null,Object? splitMode = null,Object? payers = null,Object? splits = null,Object? baseVersion = null,Object? notes = freezed,}) {
  return _then(UpdateExpenseRequest(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,expenseDate: null == expenseDate ? _self.expenseDate : expenseDate // ignore: cast_nullable_to_non_nullable
as String,splitMode: null == splitMode ? _self.splitMode : splitMode // ignore: cast_nullable_to_non_nullable
as String,payers: null == payers ? _self.payers : payers // ignore: cast_nullable_to_non_nullable
as List<ExpensePayerInput>,splits: null == splits ? _self.splits : splits // ignore: cast_nullable_to_non_nullable
as List<ExpenseSplitInput>,baseVersion: null == baseVersion ? _self.baseVersion : baseVersion // ignore: cast_nullable_to_non_nullable
as int,notes: freezed == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [UpdateExpenseRequest].
extension UpdateExpenseRequestPatterns on UpdateExpenseRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UpdateExpenseRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UpdateExpenseRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UpdateExpenseRequest value)  $default,){
final _that = this;
switch (_that) {
case _UpdateExpenseRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UpdateExpenseRequest value)?  $default,){
final _that = this;
switch (_that) {
case _UpdateExpenseRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String category, @JsonKey(name: 'expense_date')  String expenseDate, @JsonKey(name: 'split_mode')  String splitMode,  List<ExpensePayerInput> payers,  List<ExpenseSplitInput> splits, @JsonKey(name: 'base_version')  int baseVersion,  String? notes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UpdateExpenseRequest() when $default != null:
return $default(_that.groupId,_that.description,_that.amountMinor,_that.category,_that.expenseDate,_that.splitMode,_that.payers,_that.splits,_that.baseVersion,_that.notes);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String category, @JsonKey(name: 'expense_date')  String expenseDate, @JsonKey(name: 'split_mode')  String splitMode,  List<ExpensePayerInput> payers,  List<ExpenseSplitInput> splits, @JsonKey(name: 'base_version')  int baseVersion,  String? notes)  $default,) {final _that = this;
switch (_that) {
case _UpdateExpenseRequest():
return $default(_that.groupId,_that.description,_that.amountMinor,_that.category,_that.expenseDate,_that.splitMode,_that.payers,_that.splits,_that.baseVersion,_that.notes);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'group_id')  String groupId,  String description, @JsonKey(name: 'amount_minor')  int amountMinor,  String category, @JsonKey(name: 'expense_date')  String expenseDate, @JsonKey(name: 'split_mode')  String splitMode,  List<ExpensePayerInput> payers,  List<ExpenseSplitInput> splits, @JsonKey(name: 'base_version')  int baseVersion,  String? notes)?  $default,) {final _that = this;
switch (_that) {
case _UpdateExpenseRequest() when $default != null:
return $default(_that.groupId,_that.description,_that.amountMinor,_that.category,_that.expenseDate,_that.splitMode,_that.payers,_that.splits,_that.baseVersion,_that.notes);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UpdateExpenseRequest implements UpdateExpenseRequest {
  const _UpdateExpenseRequest({@JsonKey(name: 'group_id') required this.groupId, required this.description, @JsonKey(name: 'amount_minor') required this.amountMinor, required this.category, @JsonKey(name: 'expense_date') required this.expenseDate, @JsonKey(name: 'split_mode') required this.splitMode, required  List<ExpensePayerInput> payers, required  List<ExpenseSplitInput> splits, @JsonKey(name: 'base_version') required this.baseVersion, this.notes}): _payers = payers,_splits = splits;
  factory _UpdateExpenseRequest.fromJson(Map<String, dynamic> json) => _$UpdateExpenseRequestFromJson(json);

@override@JsonKey(name: 'group_id') final  String groupId;
@override final  String description;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;
@override final  String category;
@override@JsonKey(name: 'expense_date') final  String expenseDate;
@override@JsonKey(name: 'split_mode') final  String splitMode;
 final  List<ExpensePayerInput> _payers;
@override List<ExpensePayerInput> get payers {
  if (_payers is EqualUnmodifiableListView) return _payers;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_payers);
}

 final  List<ExpenseSplitInput> _splits;
@override List<ExpenseSplitInput> get splits {
  if (_splits is EqualUnmodifiableListView) return _splits;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_splits);
}

@override@JsonKey(name: 'base_version') final  int baseVersion;
@override final  String? notes;

/// Create a copy of UpdateExpenseRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UpdateExpenseRequestCopyWith<_UpdateExpenseRequest> get copyWith => __$UpdateExpenseRequestCopyWithImpl<_UpdateExpenseRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UpdateExpenseRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UpdateExpenseRequest&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.description, description) || other.description == description)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.category, category) || other.category == category)&&(identical(other.expenseDate, expenseDate) || other.expenseDate == expenseDate)&&(identical(other.splitMode, splitMode) || other.splitMode == splitMode)&&const DeepCollectionEquality().equals(other.payers, _payers)&&const DeepCollectionEquality().equals(other.splits, _splits)&&(identical(other.baseVersion, baseVersion) || other.baseVersion == baseVersion)&&(identical(other.notes, notes) || other.notes == notes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,groupId,description,amountMinor,category,expenseDate,splitMode,const DeepCollectionEquality().hash(_payers),const DeepCollectionEquality().hash(_splits),baseVersion,notes);
}

@override
String toString() {
    return 'UpdateExpenseRequest(groupId: $groupId, description: $description, amountMinor: $amountMinor, category: $category, expenseDate: $expenseDate, splitMode: $splitMode, payers: $payers, splits: $splits, baseVersion: $baseVersion, notes: $notes)';
}


}

/// @nodoc
abstract mixin class _$UpdateExpenseRequestCopyWith<$Res> implements $UpdateExpenseRequestCopyWith<$Res> {
  factory _$UpdateExpenseRequestCopyWith(_UpdateExpenseRequest value, $Res Function(_UpdateExpenseRequest) _then) = __$UpdateExpenseRequestCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'group_id') String groupId, String description,@JsonKey(name: 'amount_minor') int amountMinor, String category,@JsonKey(name: 'expense_date') String expenseDate,@JsonKey(name: 'split_mode') String splitMode, List<ExpensePayerInput> payers, List<ExpenseSplitInput> splits,@JsonKey(name: 'base_version') int baseVersion, String? notes
});




}
/// @nodoc
class __$UpdateExpenseRequestCopyWithImpl<$Res>
    implements _$UpdateExpenseRequestCopyWith<$Res> {
  __$UpdateExpenseRequestCopyWithImpl(this._self, this._then);

  final _UpdateExpenseRequest _self;
  final $Res Function(_UpdateExpenseRequest) _then;

/// Create a copy of UpdateExpenseRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? groupId = null,Object? description = null,Object? amountMinor = null,Object? category = null,Object? expenseDate = null,Object? splitMode = null,Object? payers = null,Object? splits = null,Object? baseVersion = null,Object? notes = freezed,}) {
  return _then(_UpdateExpenseRequest(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,expenseDate: null == expenseDate ? _self.expenseDate : expenseDate // ignore: cast_nullable_to_non_nullable
as String,splitMode: null == splitMode ? _self.splitMode : splitMode // ignore: cast_nullable_to_non_nullable
as String,payers: null == payers ? _self._payers : payers // ignore: cast_nullable_to_non_nullable
as List<ExpensePayerInput>,splits: null == splits ? _self._splits : splits // ignore: cast_nullable_to_non_nullable
as List<ExpenseSplitInput>,baseVersion: null == baseVersion ? _self.baseVersion : baseVersion // ignore: cast_nullable_to_non_nullable
as int,notes: freezed == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$Settlement {

 String get id;@JsonKey(name: 'group_id') String get groupId;@JsonKey(name: 'from_user_id') String get fromUserId;@JsonKey(name: 'to_user_id') String get toUserId;@JsonKey(name: 'amount_minor') int get amountMinor; String get currency;@JsonKey(name: 'settlement_date') String get settlementDate; String? get note;@JsonKey(name: 'created_by') String get createdBy; int get version;@JsonKey(name: 'created_at') DateTime get createdAt;@JsonKey(name: 'updated_at') DateTime get updatedAt;
/// Create a copy of Settlement
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SettlementCopyWith<Settlement> get copyWith => _$SettlementCopyWithImpl<Settlement>(this as Settlement, _$identity);

  /// Serializes this Settlement to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Settlement;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Settlement&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.fromUserId, _this.fromUserId) || other.fromUserId == _this.fromUserId)&&(identical(other.toUserId, _this.toUserId) || other.toUserId == _this.toUserId)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.settlementDate, _this.settlementDate) || other.settlementDate == _this.settlementDate)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.createdBy, _this.createdBy) || other.createdBy == _this.createdBy)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Settlement;
  return Object.hash(runtimeType,_this.id,_this.groupId,_this.fromUserId,_this.toUserId,_this.amountMinor,_this.currency,_this.settlementDate,_this.note,_this.createdBy,_this.version,_this.createdAt,_this.updatedAt);
}

@override
String toString() {
  final _this = this as Settlement;
  return 'Settlement(id: ${_this.id}, groupId: ${_this.groupId}, fromUserId: ${_this.fromUserId}, toUserId: ${_this.toUserId}, amountMinor: ${_this.amountMinor}, currency: ${_this.currency}, settlementDate: ${_this.settlementDate}, note: ${_this.note}, createdBy: ${_this.createdBy}, version: ${_this.version}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $SettlementCopyWith<$Res>  {
  factory $SettlementCopyWith(Settlement value, $Res Function(Settlement) _then) = _$SettlementCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'from_user_id') String fromUserId,@JsonKey(name: 'to_user_id') String toUserId,@JsonKey(name: 'amount_minor') int amountMinor, String currency,@JsonKey(name: 'settlement_date') String settlementDate, String? note,@JsonKey(name: 'created_by') String createdBy, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt
});




}
/// @nodoc
class _$SettlementCopyWithImpl<$Res>
    implements $SettlementCopyWith<$Res> {
  _$SettlementCopyWithImpl(this._self, this._then);

  final Settlement _self;
  final $Res Function(Settlement) _then;

/// Create a copy of Settlement
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? groupId = null,Object? fromUserId = null,Object? toUserId = null,Object? amountMinor = null,Object? currency = null,Object? settlementDate = null,Object? note = freezed,Object? createdBy = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(Settlement(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,fromUserId: null == fromUserId ? _self.fromUserId : fromUserId // ignore: cast_nullable_to_non_nullable
as String,toUserId: null == toUserId ? _self.toUserId : toUserId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,settlementDate: null == settlementDate ? _self.settlementDate : settlementDate // ignore: cast_nullable_to_non_nullable
as String,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [Settlement].
extension SettlementPatterns on Settlement {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Settlement value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Settlement() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Settlement value)  $default,){
final _that = this;
switch (_that) {
case _Settlement():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Settlement value)?  $default,){
final _that = this;
switch (_that) {
case _Settlement() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor,  String currency, @JsonKey(name: 'settlement_date')  String settlementDate,  String? note, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Settlement() when $default != null:
return $default(_that.id,_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.currency,_that.settlementDate,_that.note,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor,  String currency, @JsonKey(name: 'settlement_date')  String settlementDate,  String? note, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)  $default,) {final _that = this;
switch (_that) {
case _Settlement():
return $default(_that.id,_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.currency,_that.settlementDate,_that.note,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor,  String currency, @JsonKey(name: 'settlement_date')  String settlementDate,  String? note, @JsonKey(name: 'created_by')  String createdBy,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _Settlement() when $default != null:
return $default(_that.id,_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.currency,_that.settlementDate,_that.note,_that.createdBy,_that.version,_that.createdAt,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Settlement implements Settlement {
  const _Settlement({required this.id, @JsonKey(name: 'group_id') required this.groupId, @JsonKey(name: 'from_user_id') required this.fromUserId, @JsonKey(name: 'to_user_id') required this.toUserId, @JsonKey(name: 'amount_minor') required this.amountMinor, required this.currency, @JsonKey(name: 'settlement_date') required this.settlementDate, required this.note, @JsonKey(name: 'created_by') required this.createdBy, required this.version, @JsonKey(name: 'created_at') required this.createdAt, @JsonKey(name: 'updated_at') required this.updatedAt});
  factory _Settlement.fromJson(Map<String, dynamic> json) => _$SettlementFromJson(json);

@override final  String id;
@override@JsonKey(name: 'group_id') final  String groupId;
@override@JsonKey(name: 'from_user_id') final  String fromUserId;
@override@JsonKey(name: 'to_user_id') final  String toUserId;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;
@override final  String currency;
@override@JsonKey(name: 'settlement_date') final  String settlementDate;
@override final  String? note;
@override@JsonKey(name: 'created_by') final  String createdBy;
@override final  int version;
@override@JsonKey(name: 'created_at') final  DateTime createdAt;
@override@JsonKey(name: 'updated_at') final  DateTime updatedAt;

/// Create a copy of Settlement
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SettlementCopyWith<_Settlement> get copyWith => __$SettlementCopyWithImpl<_Settlement>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SettlementToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Settlement&&(identical(other.id, id) || other.id == id)&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.fromUserId, fromUserId) || other.fromUserId == fromUserId)&&(identical(other.toUserId, toUserId) || other.toUserId == toUserId)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.settlementDate, settlementDate) || other.settlementDate == settlementDate)&&(identical(other.note, note) || other.note == note)&&(identical(other.createdBy, createdBy) || other.createdBy == createdBy)&&(identical(other.version, version) || other.version == version)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,groupId,fromUserId,toUserId,amountMinor,currency,settlementDate,note,createdBy,version,createdAt,updatedAt);
}

@override
String toString() {
    return 'Settlement(id: $id, groupId: $groupId, fromUserId: $fromUserId, toUserId: $toUserId, amountMinor: $amountMinor, currency: $currency, settlementDate: $settlementDate, note: $note, createdBy: $createdBy, version: $version, createdAt: $createdAt, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$SettlementCopyWith<$Res> implements $SettlementCopyWith<$Res> {
  factory _$SettlementCopyWith(_Settlement value, $Res Function(_Settlement) _then) = __$SettlementCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'from_user_id') String fromUserId,@JsonKey(name: 'to_user_id') String toUserId,@JsonKey(name: 'amount_minor') int amountMinor, String currency,@JsonKey(name: 'settlement_date') String settlementDate, String? note,@JsonKey(name: 'created_by') String createdBy, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt
});




}
/// @nodoc
class __$SettlementCopyWithImpl<$Res>
    implements _$SettlementCopyWith<$Res> {
  __$SettlementCopyWithImpl(this._self, this._then);

  final _Settlement _self;
  final $Res Function(_Settlement) _then;

/// Create a copy of Settlement
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? groupId = null,Object? fromUserId = null,Object? toUserId = null,Object? amountMinor = null,Object? currency = null,Object? settlementDate = null,Object? note = freezed,Object? createdBy = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(_Settlement(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,fromUserId: null == fromUserId ? _self.fromUserId : fromUserId // ignore: cast_nullable_to_non_nullable
as String,toUserId: null == toUserId ? _self.toUserId : toUserId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,settlementDate: null == settlementDate ? _self.settlementDate : settlementDate // ignore: cast_nullable_to_non_nullable
as String,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$CreateSettlementRequest {

 String get id;@JsonKey(name: 'group_id') String get groupId;@JsonKey(name: 'from_user_id') String get fromUserId;@JsonKey(name: 'to_user_id') String get toUserId;@JsonKey(name: 'amount_minor') int get amountMinor;@JsonKey(name: 'settlement_date') String get settlementDate; String? get note;
/// Create a copy of CreateSettlementRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CreateSettlementRequestCopyWith<CreateSettlementRequest> get copyWith => _$CreateSettlementRequestCopyWithImpl<CreateSettlementRequest>(this as CreateSettlementRequest, _$identity);

  /// Serializes this CreateSettlementRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CreateSettlementRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CreateSettlementRequest&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.fromUserId, _this.fromUserId) || other.fromUserId == _this.fromUserId)&&(identical(other.toUserId, _this.toUserId) || other.toUserId == _this.toUserId)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.settlementDate, _this.settlementDate) || other.settlementDate == _this.settlementDate)&&(identical(other.note, _this.note) || other.note == _this.note));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CreateSettlementRequest;
  return Object.hash(runtimeType,_this.id,_this.groupId,_this.fromUserId,_this.toUserId,_this.amountMinor,_this.settlementDate,_this.note);
}

@override
String toString() {
  final _this = this as CreateSettlementRequest;
  return 'CreateSettlementRequest(id: ${_this.id}, groupId: ${_this.groupId}, fromUserId: ${_this.fromUserId}, toUserId: ${_this.toUserId}, amountMinor: ${_this.amountMinor}, settlementDate: ${_this.settlementDate}, note: ${_this.note})';
}


}

/// @nodoc
abstract mixin class $CreateSettlementRequestCopyWith<$Res>  {
  factory $CreateSettlementRequestCopyWith(CreateSettlementRequest value, $Res Function(CreateSettlementRequest) _then) = _$CreateSettlementRequestCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'from_user_id') String fromUserId,@JsonKey(name: 'to_user_id') String toUserId,@JsonKey(name: 'amount_minor') int amountMinor,@JsonKey(name: 'settlement_date') String settlementDate, String? note
});




}
/// @nodoc
class _$CreateSettlementRequestCopyWithImpl<$Res>
    implements $CreateSettlementRequestCopyWith<$Res> {
  _$CreateSettlementRequestCopyWithImpl(this._self, this._then);

  final CreateSettlementRequest _self;
  final $Res Function(CreateSettlementRequest) _then;

/// Create a copy of CreateSettlementRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? groupId = null,Object? fromUserId = null,Object? toUserId = null,Object? amountMinor = null,Object? settlementDate = null,Object? note = freezed,}) {
  return _then(CreateSettlementRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,fromUserId: null == fromUserId ? _self.fromUserId : fromUserId // ignore: cast_nullable_to_non_nullable
as String,toUserId: null == toUserId ? _self.toUserId : toUserId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,settlementDate: null == settlementDate ? _self.settlementDate : settlementDate // ignore: cast_nullable_to_non_nullable
as String,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [CreateSettlementRequest].
extension CreateSettlementRequestPatterns on CreateSettlementRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CreateSettlementRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CreateSettlementRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CreateSettlementRequest value)  $default,){
final _that = this;
switch (_that) {
case _CreateSettlementRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CreateSettlementRequest value)?  $default,){
final _that = this;
switch (_that) {
case _CreateSettlementRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'settlement_date')  String settlementDate,  String? note)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CreateSettlementRequest() when $default != null:
return $default(_that.id,_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.settlementDate,_that.note);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'settlement_date')  String settlementDate,  String? note)  $default,) {final _that = this;
switch (_that) {
case _CreateSettlementRequest():
return $default(_that.id,_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.settlementDate,_that.note);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'settlement_date')  String settlementDate,  String? note)?  $default,) {final _that = this;
switch (_that) {
case _CreateSettlementRequest() when $default != null:
return $default(_that.id,_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.settlementDate,_that.note);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CreateSettlementRequest implements CreateSettlementRequest {
  const _CreateSettlementRequest({required this.id, @JsonKey(name: 'group_id') required this.groupId, @JsonKey(name: 'from_user_id') required this.fromUserId, @JsonKey(name: 'to_user_id') required this.toUserId, @JsonKey(name: 'amount_minor') required this.amountMinor, @JsonKey(name: 'settlement_date') required this.settlementDate, this.note});
  factory _CreateSettlementRequest.fromJson(Map<String, dynamic> json) => _$CreateSettlementRequestFromJson(json);

@override final  String id;
@override@JsonKey(name: 'group_id') final  String groupId;
@override@JsonKey(name: 'from_user_id') final  String fromUserId;
@override@JsonKey(name: 'to_user_id') final  String toUserId;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;
@override@JsonKey(name: 'settlement_date') final  String settlementDate;
@override final  String? note;

/// Create a copy of CreateSettlementRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CreateSettlementRequestCopyWith<_CreateSettlementRequest> get copyWith => __$CreateSettlementRequestCopyWithImpl<_CreateSettlementRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CreateSettlementRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CreateSettlementRequest&&(identical(other.id, id) || other.id == id)&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.fromUserId, fromUserId) || other.fromUserId == fromUserId)&&(identical(other.toUserId, toUserId) || other.toUserId == toUserId)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.settlementDate, settlementDate) || other.settlementDate == settlementDate)&&(identical(other.note, note) || other.note == note));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,groupId,fromUserId,toUserId,amountMinor,settlementDate,note);
}

@override
String toString() {
    return 'CreateSettlementRequest(id: $id, groupId: $groupId, fromUserId: $fromUserId, toUserId: $toUserId, amountMinor: $amountMinor, settlementDate: $settlementDate, note: $note)';
}


}

/// @nodoc
abstract mixin class _$CreateSettlementRequestCopyWith<$Res> implements $CreateSettlementRequestCopyWith<$Res> {
  factory _$CreateSettlementRequestCopyWith(_CreateSettlementRequest value, $Res Function(_CreateSettlementRequest) _then) = __$CreateSettlementRequestCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'from_user_id') String fromUserId,@JsonKey(name: 'to_user_id') String toUserId,@JsonKey(name: 'amount_minor') int amountMinor,@JsonKey(name: 'settlement_date') String settlementDate, String? note
});




}
/// @nodoc
class __$CreateSettlementRequestCopyWithImpl<$Res>
    implements _$CreateSettlementRequestCopyWith<$Res> {
  __$CreateSettlementRequestCopyWithImpl(this._self, this._then);

  final _CreateSettlementRequest _self;
  final $Res Function(_CreateSettlementRequest) _then;

/// Create a copy of CreateSettlementRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? groupId = null,Object? fromUserId = null,Object? toUserId = null,Object? amountMinor = null,Object? settlementDate = null,Object? note = freezed,}) {
  return _then(_CreateSettlementRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,fromUserId: null == fromUserId ? _self.fromUserId : fromUserId // ignore: cast_nullable_to_non_nullable
as String,toUserId: null == toUserId ? _self.toUserId : toUserId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,settlementDate: null == settlementDate ? _self.settlementDate : settlementDate // ignore: cast_nullable_to_non_nullable
as String,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$UpdateSettlementRequest {

@JsonKey(name: 'group_id') String get groupId;@JsonKey(name: 'from_user_id') String get fromUserId;@JsonKey(name: 'to_user_id') String get toUserId;@JsonKey(name: 'amount_minor') int get amountMinor;@JsonKey(name: 'settlement_date') String get settlementDate;@JsonKey(name: 'base_version') int get baseVersion; String? get note;
/// Create a copy of UpdateSettlementRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UpdateSettlementRequestCopyWith<UpdateSettlementRequest> get copyWith => _$UpdateSettlementRequestCopyWithImpl<UpdateSettlementRequest>(this as UpdateSettlementRequest, _$identity);

  /// Serializes this UpdateSettlementRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UpdateSettlementRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UpdateSettlementRequest&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.fromUserId, _this.fromUserId) || other.fromUserId == _this.fromUserId)&&(identical(other.toUserId, _this.toUserId) || other.toUserId == _this.toUserId)&&(identical(other.amountMinor, _this.amountMinor) || other.amountMinor == _this.amountMinor)&&(identical(other.settlementDate, _this.settlementDate) || other.settlementDate == _this.settlementDate)&&(identical(other.baseVersion, _this.baseVersion) || other.baseVersion == _this.baseVersion)&&(identical(other.note, _this.note) || other.note == _this.note));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UpdateSettlementRequest;
  return Object.hash(runtimeType,_this.groupId,_this.fromUserId,_this.toUserId,_this.amountMinor,_this.settlementDate,_this.baseVersion,_this.note);
}

@override
String toString() {
  final _this = this as UpdateSettlementRequest;
  return 'UpdateSettlementRequest(groupId: ${_this.groupId}, fromUserId: ${_this.fromUserId}, toUserId: ${_this.toUserId}, amountMinor: ${_this.amountMinor}, settlementDate: ${_this.settlementDate}, baseVersion: ${_this.baseVersion}, note: ${_this.note})';
}


}

/// @nodoc
abstract mixin class $UpdateSettlementRequestCopyWith<$Res>  {
  factory $UpdateSettlementRequestCopyWith(UpdateSettlementRequest value, $Res Function(UpdateSettlementRequest) _then) = _$UpdateSettlementRequestCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'from_user_id') String fromUserId,@JsonKey(name: 'to_user_id') String toUserId,@JsonKey(name: 'amount_minor') int amountMinor,@JsonKey(name: 'settlement_date') String settlementDate,@JsonKey(name: 'base_version') int baseVersion, String? note
});




}
/// @nodoc
class _$UpdateSettlementRequestCopyWithImpl<$Res>
    implements $UpdateSettlementRequestCopyWith<$Res> {
  _$UpdateSettlementRequestCopyWithImpl(this._self, this._then);

  final UpdateSettlementRequest _self;
  final $Res Function(UpdateSettlementRequest) _then;

/// Create a copy of UpdateSettlementRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? groupId = null,Object? fromUserId = null,Object? toUserId = null,Object? amountMinor = null,Object? settlementDate = null,Object? baseVersion = null,Object? note = freezed,}) {
  return _then(UpdateSettlementRequest(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,fromUserId: null == fromUserId ? _self.fromUserId : fromUserId // ignore: cast_nullable_to_non_nullable
as String,toUserId: null == toUserId ? _self.toUserId : toUserId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,settlementDate: null == settlementDate ? _self.settlementDate : settlementDate // ignore: cast_nullable_to_non_nullable
as String,baseVersion: null == baseVersion ? _self.baseVersion : baseVersion // ignore: cast_nullable_to_non_nullable
as int,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [UpdateSettlementRequest].
extension UpdateSettlementRequestPatterns on UpdateSettlementRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UpdateSettlementRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UpdateSettlementRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UpdateSettlementRequest value)  $default,){
final _that = this;
switch (_that) {
case _UpdateSettlementRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UpdateSettlementRequest value)?  $default,){
final _that = this;
switch (_that) {
case _UpdateSettlementRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'settlement_date')  String settlementDate, @JsonKey(name: 'base_version')  int baseVersion,  String? note)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UpdateSettlementRequest() when $default != null:
return $default(_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.settlementDate,_that.baseVersion,_that.note);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'settlement_date')  String settlementDate, @JsonKey(name: 'base_version')  int baseVersion,  String? note)  $default,) {final _that = this;
switch (_that) {
case _UpdateSettlementRequest():
return $default(_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.settlementDate,_that.baseVersion,_that.note);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'from_user_id')  String fromUserId, @JsonKey(name: 'to_user_id')  String toUserId, @JsonKey(name: 'amount_minor')  int amountMinor, @JsonKey(name: 'settlement_date')  String settlementDate, @JsonKey(name: 'base_version')  int baseVersion,  String? note)?  $default,) {final _that = this;
switch (_that) {
case _UpdateSettlementRequest() when $default != null:
return $default(_that.groupId,_that.fromUserId,_that.toUserId,_that.amountMinor,_that.settlementDate,_that.baseVersion,_that.note);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UpdateSettlementRequest implements UpdateSettlementRequest {
  const _UpdateSettlementRequest({@JsonKey(name: 'group_id') required this.groupId, @JsonKey(name: 'from_user_id') required this.fromUserId, @JsonKey(name: 'to_user_id') required this.toUserId, @JsonKey(name: 'amount_minor') required this.amountMinor, @JsonKey(name: 'settlement_date') required this.settlementDate, @JsonKey(name: 'base_version') required this.baseVersion, this.note});
  factory _UpdateSettlementRequest.fromJson(Map<String, dynamic> json) => _$UpdateSettlementRequestFromJson(json);

@override@JsonKey(name: 'group_id') final  String groupId;
@override@JsonKey(name: 'from_user_id') final  String fromUserId;
@override@JsonKey(name: 'to_user_id') final  String toUserId;
@override@JsonKey(name: 'amount_minor') final  int amountMinor;
@override@JsonKey(name: 'settlement_date') final  String settlementDate;
@override@JsonKey(name: 'base_version') final  int baseVersion;
@override final  String? note;

/// Create a copy of UpdateSettlementRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UpdateSettlementRequestCopyWith<_UpdateSettlementRequest> get copyWith => __$UpdateSettlementRequestCopyWithImpl<_UpdateSettlementRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UpdateSettlementRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UpdateSettlementRequest&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.fromUserId, fromUserId) || other.fromUserId == fromUserId)&&(identical(other.toUserId, toUserId) || other.toUserId == toUserId)&&(identical(other.amountMinor, amountMinor) || other.amountMinor == amountMinor)&&(identical(other.settlementDate, settlementDate) || other.settlementDate == settlementDate)&&(identical(other.baseVersion, baseVersion) || other.baseVersion == baseVersion)&&(identical(other.note, note) || other.note == note));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,groupId,fromUserId,toUserId,amountMinor,settlementDate,baseVersion,note);
}

@override
String toString() {
    return 'UpdateSettlementRequest(groupId: $groupId, fromUserId: $fromUserId, toUserId: $toUserId, amountMinor: $amountMinor, settlementDate: $settlementDate, baseVersion: $baseVersion, note: $note)';
}


}

/// @nodoc
abstract mixin class _$UpdateSettlementRequestCopyWith<$Res> implements $UpdateSettlementRequestCopyWith<$Res> {
  factory _$UpdateSettlementRequestCopyWith(_UpdateSettlementRequest value, $Res Function(_UpdateSettlementRequest) _then) = __$UpdateSettlementRequestCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'from_user_id') String fromUserId,@JsonKey(name: 'to_user_id') String toUserId,@JsonKey(name: 'amount_minor') int amountMinor,@JsonKey(name: 'settlement_date') String settlementDate,@JsonKey(name: 'base_version') int baseVersion, String? note
});




}
/// @nodoc
class __$UpdateSettlementRequestCopyWithImpl<$Res>
    implements _$UpdateSettlementRequestCopyWith<$Res> {
  __$UpdateSettlementRequestCopyWithImpl(this._self, this._then);

  final _UpdateSettlementRequest _self;
  final $Res Function(_UpdateSettlementRequest) _then;

/// Create a copy of UpdateSettlementRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? groupId = null,Object? fromUserId = null,Object? toUserId = null,Object? amountMinor = null,Object? settlementDate = null,Object? baseVersion = null,Object? note = freezed,}) {
  return _then(_UpdateSettlementRequest(
groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,fromUserId: null == fromUserId ? _self.fromUserId : fromUserId // ignore: cast_nullable_to_non_nullable
as String,toUserId: null == toUserId ? _self.toUserId : toUserId // ignore: cast_nullable_to_non_nullable
as String,amountMinor: null == amountMinor ? _self.amountMinor : amountMinor // ignore: cast_nullable_to_non_nullable
as int,settlementDate: null == settlementDate ? _self.settlementDate : settlementDate // ignore: cast_nullable_to_non_nullable
as String,baseVersion: null == baseVersion ? _self.baseVersion : baseVersion // ignore: cast_nullable_to_non_nullable
as int,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$Comment {

 String get id;@JsonKey(name: 'group_id') String get groupId;@JsonKey(name: 'expense_id') String get expenseId;@JsonKey(name: 'author_id') String get authorId; String get body; int get version;@JsonKey(name: 'created_at') DateTime get createdAt;@JsonKey(name: 'updated_at') DateTime get updatedAt;
/// Create a copy of Comment
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CommentCopyWith<Comment> get copyWith => _$CommentCopyWithImpl<Comment>(this as Comment, _$identity);

  /// Serializes this Comment to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Comment;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Comment&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.groupId, _this.groupId) || other.groupId == _this.groupId)&&(identical(other.expenseId, _this.expenseId) || other.expenseId == _this.expenseId)&&(identical(other.authorId, _this.authorId) || other.authorId == _this.authorId)&&(identical(other.body, _this.body) || other.body == _this.body)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Comment;
  return Object.hash(runtimeType,_this.id,_this.groupId,_this.expenseId,_this.authorId,_this.body,_this.version,_this.createdAt,_this.updatedAt);
}

@override
String toString() {
  final _this = this as Comment;
  return 'Comment(id: ${_this.id}, groupId: ${_this.groupId}, expenseId: ${_this.expenseId}, authorId: ${_this.authorId}, body: ${_this.body}, version: ${_this.version}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $CommentCopyWith<$Res>  {
  factory $CommentCopyWith(Comment value, $Res Function(Comment) _then) = _$CommentCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'expense_id') String expenseId,@JsonKey(name: 'author_id') String authorId, String body, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt
});




}
/// @nodoc
class _$CommentCopyWithImpl<$Res>
    implements $CommentCopyWith<$Res> {
  _$CommentCopyWithImpl(this._self, this._then);

  final Comment _self;
  final $Res Function(Comment) _then;

/// Create a copy of Comment
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? groupId = null,Object? expenseId = null,Object? authorId = null,Object? body = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(Comment(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,expenseId: null == expenseId ? _self.expenseId : expenseId // ignore: cast_nullable_to_non_nullable
as String,authorId: null == authorId ? _self.authorId : authorId // ignore: cast_nullable_to_non_nullable
as String,body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [Comment].
extension CommentPatterns on Comment {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Comment value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Comment() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Comment value)  $default,){
final _that = this;
switch (_that) {
case _Comment():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Comment value)?  $default,){
final _that = this;
switch (_that) {
case _Comment() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'expense_id')  String expenseId, @JsonKey(name: 'author_id')  String authorId,  String body,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Comment() when $default != null:
return $default(_that.id,_that.groupId,_that.expenseId,_that.authorId,_that.body,_that.version,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'expense_id')  String expenseId, @JsonKey(name: 'author_id')  String authorId,  String body,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)  $default,) {final _that = this;
switch (_that) {
case _Comment():
return $default(_that.id,_that.groupId,_that.expenseId,_that.authorId,_that.body,_that.version,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'group_id')  String groupId, @JsonKey(name: 'expense_id')  String expenseId, @JsonKey(name: 'author_id')  String authorId,  String body,  int version, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'updated_at')  DateTime updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _Comment() when $default != null:
return $default(_that.id,_that.groupId,_that.expenseId,_that.authorId,_that.body,_that.version,_that.createdAt,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Comment implements Comment {
  const _Comment({required this.id, @JsonKey(name: 'group_id') required this.groupId, @JsonKey(name: 'expense_id') required this.expenseId, @JsonKey(name: 'author_id') required this.authorId, required this.body, required this.version, @JsonKey(name: 'created_at') required this.createdAt, @JsonKey(name: 'updated_at') required this.updatedAt});
  factory _Comment.fromJson(Map<String, dynamic> json) => _$CommentFromJson(json);

@override final  String id;
@override@JsonKey(name: 'group_id') final  String groupId;
@override@JsonKey(name: 'expense_id') final  String expenseId;
@override@JsonKey(name: 'author_id') final  String authorId;
@override final  String body;
@override final  int version;
@override@JsonKey(name: 'created_at') final  DateTime createdAt;
@override@JsonKey(name: 'updated_at') final  DateTime updatedAt;

/// Create a copy of Comment
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CommentCopyWith<_Comment> get copyWith => __$CommentCopyWithImpl<_Comment>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CommentToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Comment&&(identical(other.id, id) || other.id == id)&&(identical(other.groupId, groupId) || other.groupId == groupId)&&(identical(other.expenseId, expenseId) || other.expenseId == expenseId)&&(identical(other.authorId, authorId) || other.authorId == authorId)&&(identical(other.body, body) || other.body == body)&&(identical(other.version, version) || other.version == version)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,groupId,expenseId,authorId,body,version,createdAt,updatedAt);
}

@override
String toString() {
    return 'Comment(id: $id, groupId: $groupId, expenseId: $expenseId, authorId: $authorId, body: $body, version: $version, createdAt: $createdAt, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$CommentCopyWith<$Res> implements $CommentCopyWith<$Res> {
  factory _$CommentCopyWith(_Comment value, $Res Function(_Comment) _then) = __$CommentCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'group_id') String groupId,@JsonKey(name: 'expense_id') String expenseId,@JsonKey(name: 'author_id') String authorId, String body, int version,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'updated_at') DateTime updatedAt
});




}
/// @nodoc
class __$CommentCopyWithImpl<$Res>
    implements _$CommentCopyWith<$Res> {
  __$CommentCopyWithImpl(this._self, this._then);

  final _Comment _self;
  final $Res Function(_Comment) _then;

/// Create a copy of Comment
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? groupId = null,Object? expenseId = null,Object? authorId = null,Object? body = null,Object? version = null,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(_Comment(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,groupId: null == groupId ? _self.groupId : groupId // ignore: cast_nullable_to_non_nullable
as String,expenseId: null == expenseId ? _self.expenseId : expenseId // ignore: cast_nullable_to_non_nullable
as String,authorId: null == authorId ? _self.authorId : authorId // ignore: cast_nullable_to_non_nullable
as String,body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$CreateCommentRequest {

 String get id; String get body;
/// Create a copy of CreateCommentRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CreateCommentRequestCopyWith<CreateCommentRequest> get copyWith => _$CreateCommentRequestCopyWithImpl<CreateCommentRequest>(this as CreateCommentRequest, _$identity);

  /// Serializes this CreateCommentRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CreateCommentRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CreateCommentRequest&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.body, _this.body) || other.body == _this.body));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CreateCommentRequest;
  return Object.hash(runtimeType,_this.id,_this.body);
}

@override
String toString() {
  final _this = this as CreateCommentRequest;
  return 'CreateCommentRequest(id: ${_this.id}, body: ${_this.body})';
}


}

/// @nodoc
abstract mixin class $CreateCommentRequestCopyWith<$Res>  {
  factory $CreateCommentRequestCopyWith(CreateCommentRequest value, $Res Function(CreateCommentRequest) _then) = _$CreateCommentRequestCopyWithImpl;
@useResult
$Res call({
 String id, String body
});




}
/// @nodoc
class _$CreateCommentRequestCopyWithImpl<$Res>
    implements $CreateCommentRequestCopyWith<$Res> {
  _$CreateCommentRequestCopyWithImpl(this._self, this._then);

  final CreateCommentRequest _self;
  final $Res Function(CreateCommentRequest) _then;

/// Create a copy of CreateCommentRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? body = null,}) {
  return _then(CreateCommentRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [CreateCommentRequest].
extension CreateCommentRequestPatterns on CreateCommentRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CreateCommentRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CreateCommentRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CreateCommentRequest value)  $default,){
final _that = this;
switch (_that) {
case _CreateCommentRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CreateCommentRequest value)?  $default,){
final _that = this;
switch (_that) {
case _CreateCommentRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String body)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CreateCommentRequest() when $default != null:
return $default(_that.id,_that.body);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String body)  $default,) {final _that = this;
switch (_that) {
case _CreateCommentRequest():
return $default(_that.id,_that.body);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String body)?  $default,) {final _that = this;
switch (_that) {
case _CreateCommentRequest() when $default != null:
return $default(_that.id,_that.body);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CreateCommentRequest implements CreateCommentRequest {
  const _CreateCommentRequest({required this.id, required this.body});
  factory _CreateCommentRequest.fromJson(Map<String, dynamic> json) => _$CreateCommentRequestFromJson(json);

@override final  String id;
@override final  String body;

/// Create a copy of CreateCommentRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CreateCommentRequestCopyWith<_CreateCommentRequest> get copyWith => __$CreateCommentRequestCopyWithImpl<_CreateCommentRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CreateCommentRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CreateCommentRequest&&(identical(other.id, id) || other.id == id)&&(identical(other.body, body) || other.body == body));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,body);
}

@override
String toString() {
    return 'CreateCommentRequest(id: $id, body: $body)';
}


}

/// @nodoc
abstract mixin class _$CreateCommentRequestCopyWith<$Res> implements $CreateCommentRequestCopyWith<$Res> {
  factory _$CreateCommentRequestCopyWith(_CreateCommentRequest value, $Res Function(_CreateCommentRequest) _then) = __$CreateCommentRequestCopyWithImpl;
@override @useResult
$Res call({
 String id, String body
});




}
/// @nodoc
class __$CreateCommentRequestCopyWithImpl<$Res>
    implements _$CreateCommentRequestCopyWith<$Res> {
  __$CreateCommentRequestCopyWithImpl(this._self, this._then);

  final _CreateCommentRequest _self;
  final $Res Function(_CreateCommentRequest) _then;

/// Create a copy of CreateCommentRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? body = null,}) {
  return _then(_CreateCommentRequest(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$UpdateCommentRequest {

 String get body;@JsonKey(name: 'base_version') int get baseVersion;
/// Create a copy of UpdateCommentRequest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UpdateCommentRequestCopyWith<UpdateCommentRequest> get copyWith => _$UpdateCommentRequestCopyWithImpl<UpdateCommentRequest>(this as UpdateCommentRequest, _$identity);

  /// Serializes this UpdateCommentRequest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UpdateCommentRequest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UpdateCommentRequest&&(identical(other.body, _this.body) || other.body == _this.body)&&(identical(other.baseVersion, _this.baseVersion) || other.baseVersion == _this.baseVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UpdateCommentRequest;
  return Object.hash(runtimeType,_this.body,_this.baseVersion);
}

@override
String toString() {
  final _this = this as UpdateCommentRequest;
  return 'UpdateCommentRequest(body: ${_this.body}, baseVersion: ${_this.baseVersion})';
}


}

/// @nodoc
abstract mixin class $UpdateCommentRequestCopyWith<$Res>  {
  factory $UpdateCommentRequestCopyWith(UpdateCommentRequest value, $Res Function(UpdateCommentRequest) _then) = _$UpdateCommentRequestCopyWithImpl;
@useResult
$Res call({
 String body,@JsonKey(name: 'base_version') int baseVersion
});




}
/// @nodoc
class _$UpdateCommentRequestCopyWithImpl<$Res>
    implements $UpdateCommentRequestCopyWith<$Res> {
  _$UpdateCommentRequestCopyWithImpl(this._self, this._then);

  final UpdateCommentRequest _self;
  final $Res Function(UpdateCommentRequest) _then;

/// Create a copy of UpdateCommentRequest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? body = null,Object? baseVersion = null,}) {
  return _then(UpdateCommentRequest(
body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,baseVersion: null == baseVersion ? _self.baseVersion : baseVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [UpdateCommentRequest].
extension UpdateCommentRequestPatterns on UpdateCommentRequest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UpdateCommentRequest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UpdateCommentRequest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UpdateCommentRequest value)  $default,){
final _that = this;
switch (_that) {
case _UpdateCommentRequest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UpdateCommentRequest value)?  $default,){
final _that = this;
switch (_that) {
case _UpdateCommentRequest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String body, @JsonKey(name: 'base_version')  int baseVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UpdateCommentRequest() when $default != null:
return $default(_that.body,_that.baseVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String body, @JsonKey(name: 'base_version')  int baseVersion)  $default,) {final _that = this;
switch (_that) {
case _UpdateCommentRequest():
return $default(_that.body,_that.baseVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String body, @JsonKey(name: 'base_version')  int baseVersion)?  $default,) {final _that = this;
switch (_that) {
case _UpdateCommentRequest() when $default != null:
return $default(_that.body,_that.baseVersion);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UpdateCommentRequest implements UpdateCommentRequest {
  const _UpdateCommentRequest({required this.body, @JsonKey(name: 'base_version') required this.baseVersion});
  factory _UpdateCommentRequest.fromJson(Map<String, dynamic> json) => _$UpdateCommentRequestFromJson(json);

@override final  String body;
@override@JsonKey(name: 'base_version') final  int baseVersion;

/// Create a copy of UpdateCommentRequest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UpdateCommentRequestCopyWith<_UpdateCommentRequest> get copyWith => __$UpdateCommentRequestCopyWithImpl<_UpdateCommentRequest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UpdateCommentRequestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UpdateCommentRequest&&(identical(other.body, body) || other.body == body)&&(identical(other.baseVersion, baseVersion) || other.baseVersion == baseVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,body,baseVersion);
}

@override
String toString() {
    return 'UpdateCommentRequest(body: $body, baseVersion: $baseVersion)';
}


}

/// @nodoc
abstract mixin class _$UpdateCommentRequestCopyWith<$Res> implements $UpdateCommentRequestCopyWith<$Res> {
  factory _$UpdateCommentRequestCopyWith(_UpdateCommentRequest value, $Res Function(_UpdateCommentRequest) _then) = __$UpdateCommentRequestCopyWithImpl;
@override @useResult
$Res call({
 String body,@JsonKey(name: 'base_version') int baseVersion
});




}
/// @nodoc
class __$UpdateCommentRequestCopyWithImpl<$Res>
    implements _$UpdateCommentRequestCopyWith<$Res> {
  __$UpdateCommentRequestCopyWithImpl(this._self, this._then);

  final _UpdateCommentRequest _self;
  final $Res Function(_UpdateCommentRequest) _then;

/// Create a copy of UpdateCommentRequest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? body = null,Object? baseVersion = null,}) {
  return _then(_UpdateCommentRequest(
body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,baseVersion: null == baseVersion ? _self.baseVersion : baseVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
