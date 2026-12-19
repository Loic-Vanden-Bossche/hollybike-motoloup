// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'event_expense.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EventExpense {

 int get id; String get name; String? get description; DateTime get date; int get amount; String? get proof; ExpenseSplit? get split;@JsonKey(name: 'proof_key') String? get proofKey;
/// Create a copy of EventExpense
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EventExpenseCopyWith<EventExpense> get copyWith => _$EventExpenseCopyWithImpl<EventExpense>(this as EventExpense, _$identity);

  /// Serializes this EventExpense to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as EventExpense;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EventExpense&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.date, _this.date) || other.date == _this.date)&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.proof, _this.proof) || other.proof == _this.proof)&&(identical(other.split, _this.split) || other.split == _this.split)&&(identical(other.proofKey, _this.proofKey) || other.proofKey == _this.proofKey));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EventExpense;
  return Object.hash(runtimeType,_this.id,_this.name,_this.description,_this.date,_this.amount,_this.proof,_this.split,_this.proofKey);
}

@override
String toString() {
  final _this = this as EventExpense;
  return 'EventExpense(id: ${_this.id}, name: ${_this.name}, description: ${_this.description}, date: ${_this.date}, amount: ${_this.amount}, proof: ${_this.proof}, split: ${_this.split}, proofKey: ${_this.proofKey})';
}


}

/// @nodoc
abstract mixin class $EventExpenseCopyWith<$Res>  {
  factory $EventExpenseCopyWith(EventExpense value, $Res Function(EventExpense) _then) = _$EventExpenseCopyWithImpl;
@useResult
$Res call({
 int id, String name, String? description, DateTime date, int amount, String? proof, ExpenseSplit? split,@JsonKey(name: 'proof_key') String? proofKey
});




}
/// @nodoc
class _$EventExpenseCopyWithImpl<$Res>
    implements $EventExpenseCopyWith<$Res> {
  _$EventExpenseCopyWithImpl(this._self, this._then);

  final EventExpense _self;
  final $Res Function(EventExpense) _then;

/// Create a copy of EventExpense
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? description = freezed,Object? date = null,Object? amount = null,Object? proof = freezed,Object? split = freezed,Object? proofKey = freezed,}) {
  return _then(EventExpense(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as DateTime,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,proof: freezed == proof ? _self.proof : proof // ignore: cast_nullable_to_non_nullable
as String?,split: freezed == split ? _self.split : split // ignore: cast_nullable_to_non_nullable
as ExpenseSplit?,proofKey: freezed == proofKey ? _self.proofKey : proofKey // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [EventExpense].
extension EventExpensePatterns on EventExpense {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _EventExpense value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _EventExpense() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _EventExpense value)  $default,){
final _that = this;
switch (_that) {
case _EventExpense():
return $default(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _EventExpense value)?  $default,){
final _that = this;
switch (_that) {
case _EventExpense() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String name,  String? description,  DateTime date,  int amount,  String? proof,  ExpenseSplit? split, @JsonKey(name: 'proof_key')  String? proofKey)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _EventExpense() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.date,_that.amount,_that.proof,_that.split,_that.proofKey);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String name,  String? description,  DateTime date,  int amount,  String? proof,  ExpenseSplit? split, @JsonKey(name: 'proof_key')  String? proofKey)  $default,) {final _that = this;
switch (_that) {
case _EventExpense():
return $default(_that.id,_that.name,_that.description,_that.date,_that.amount,_that.proof,_that.split,_that.proofKey);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String name,  String? description,  DateTime date,  int amount,  String? proof,  ExpenseSplit? split, @JsonKey(name: 'proof_key')  String? proofKey)?  $default,) {final _that = this;
switch (_that) {
case _EventExpense() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.date,_that.amount,_that.proof,_that.split,_that.proofKey);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _EventExpense implements EventExpense {
  const _EventExpense({required this.id, required this.name, this.description, required this.date, required this.amount, this.proof, this.split, @JsonKey(name: 'proof_key') this.proofKey});
  factory _EventExpense.fromJson(Map<String, dynamic> json) => _$EventExpenseFromJson(json);

@override final  int id;
@override final  String name;
@override final  String? description;
@override final  DateTime date;
@override final  int amount;
@override final  String? proof;
@override final  ExpenseSplit? split;
@override@JsonKey(name: 'proof_key') final  String? proofKey;

/// Create a copy of EventExpense
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EventExpenseCopyWith<_EventExpense> get copyWith => __$EventExpenseCopyWithImpl<_EventExpense>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EventExpenseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _EventExpense&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&(identical(other.date, date) || other.date == date)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.proof, proof) || other.proof == proof)&&(identical(other.split, split) || other.split == split)&&(identical(other.proofKey, proofKey) || other.proofKey == proofKey));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,description,date,amount,proof,split,proofKey);
}

@override
String toString() {
    return 'EventExpense(id: $id, name: $name, description: $description, date: $date, amount: $amount, proof: $proof, split: $split, proofKey: $proofKey)';
}


}

/// @nodoc
abstract mixin class _$EventExpenseCopyWith<$Res> implements $EventExpenseCopyWith<$Res> {
  factory _$EventExpenseCopyWith(_EventExpense value, $Res Function(_EventExpense) _then) = __$EventExpenseCopyWithImpl;
@override @useResult
$Res call({
 int id, String name, String? description, DateTime date, int amount, String? proof, ExpenseSplit? split,@JsonKey(name: 'proof_key') String? proofKey
});




}
/// @nodoc
class __$EventExpenseCopyWithImpl<$Res>
    implements _$EventExpenseCopyWith<$Res> {
  __$EventExpenseCopyWithImpl(this._self, this._then);

  final _EventExpense _self;
  final $Res Function(_EventExpense) _then;

/// Create a copy of EventExpense
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? description = freezed,Object? date = null,Object? amount = null,Object? proof = freezed,Object? split = freezed,Object? proofKey = freezed,}) {
  return _then(_EventExpense(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as DateTime,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,proof: freezed == proof ? _self.proof : proof // ignore: cast_nullable_to_non_nullable
as String?,split: freezed == split ? _self.split : split // ignore: cast_nullable_to_non_nullable
as ExpenseSplit?,proofKey: freezed == proofKey ? _self.proofKey : proofKey // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
