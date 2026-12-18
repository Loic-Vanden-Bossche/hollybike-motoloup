// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'user_journey.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$UserJourney {

 int get id; String get file; String? get name;@JsonKey(name: 'avg_speed') double? get avgSpeed;@JsonKey(name: 'total_distance') int? get totalDistance;@JsonKey(name: 'min_elevation') double? get minElevation;@JsonKey(name: 'max_elevation') double? get maxElevation;@JsonKey(name: 'total_elevation_gain') double? get totalElevationGain;@JsonKey(name: 'total_elevation_loss') double? get totalElevationLoss;@JsonKey(name: 'total_time') int? get totalTime;@JsonKey(name: 'max_speed') double? get maxSpeed;@JsonKey(name: 'avg_g_force') double? get avgGForce;@JsonKey(name: 'max_g_force') double? get maxGForce;@JsonKey(name: 'created_at') DateTime get createdAt;@JsonKey(name: 'event_id') int? get eventId;@JsonKey(name: 'step_id') int? get stepId;@JsonKey(name: 'event_name') String? get eventName;@JsonKey(name: 'step_name') String? get stepName;@JsonKey(name: 'is_better_than') Map<String, double>? get isBetterThan;
/// Create a copy of UserJourney
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UserJourneyCopyWith<UserJourney> get copyWith => _$UserJourneyCopyWithImpl<UserJourney>(this as UserJourney, _$identity);

  /// Serializes this UserJourney to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UserJourney;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UserJourney&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.file, _this.file) || other.file == _this.file)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.avgSpeed, _this.avgSpeed) || other.avgSpeed == _this.avgSpeed)&&(identical(other.totalDistance, _this.totalDistance) || other.totalDistance == _this.totalDistance)&&(identical(other.minElevation, _this.minElevation) || other.minElevation == _this.minElevation)&&(identical(other.maxElevation, _this.maxElevation) || other.maxElevation == _this.maxElevation)&&(identical(other.totalElevationGain, _this.totalElevationGain) || other.totalElevationGain == _this.totalElevationGain)&&(identical(other.totalElevationLoss, _this.totalElevationLoss) || other.totalElevationLoss == _this.totalElevationLoss)&&(identical(other.totalTime, _this.totalTime) || other.totalTime == _this.totalTime)&&(identical(other.maxSpeed, _this.maxSpeed) || other.maxSpeed == _this.maxSpeed)&&(identical(other.avgGForce, _this.avgGForce) || other.avgGForce == _this.avgGForce)&&(identical(other.maxGForce, _this.maxGForce) || other.maxGForce == _this.maxGForce)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.eventId, _this.eventId) || other.eventId == _this.eventId)&&(identical(other.stepId, _this.stepId) || other.stepId == _this.stepId)&&(identical(other.eventName, _this.eventName) || other.eventName == _this.eventName)&&(identical(other.stepName, _this.stepName) || other.stepName == _this.stepName)&&const DeepCollectionEquality().equals(other.isBetterThan, _this.isBetterThan));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UserJourney;
  return Object.hashAll([runtimeType,_this.id,_this.file,_this.name,_this.avgSpeed,_this.totalDistance,_this.minElevation,_this.maxElevation,_this.totalElevationGain,_this.totalElevationLoss,_this.totalTime,_this.maxSpeed,_this.avgGForce,_this.maxGForce,_this.createdAt,_this.eventId,_this.stepId,_this.eventName,_this.stepName,const DeepCollectionEquality().hash(_this.isBetterThan)]);
}

@override
String toString() {
  final _this = this as UserJourney;
  return 'UserJourney(id: ${_this.id}, file: ${_this.file}, name: ${_this.name}, avgSpeed: ${_this.avgSpeed}, totalDistance: ${_this.totalDistance}, minElevation: ${_this.minElevation}, maxElevation: ${_this.maxElevation}, totalElevationGain: ${_this.totalElevationGain}, totalElevationLoss: ${_this.totalElevationLoss}, totalTime: ${_this.totalTime}, maxSpeed: ${_this.maxSpeed}, avgGForce: ${_this.avgGForce}, maxGForce: ${_this.maxGForce}, createdAt: ${_this.createdAt}, eventId: ${_this.eventId}, stepId: ${_this.stepId}, eventName: ${_this.eventName}, stepName: ${_this.stepName}, isBetterThan: ${_this.isBetterThan})';
}


}

/// @nodoc
abstract mixin class $UserJourneyCopyWith<$Res>  {
  factory $UserJourneyCopyWith(UserJourney value, $Res Function(UserJourney) _then) = _$UserJourneyCopyWithImpl;
@useResult
$Res call({
 int id, String file, String? name,@JsonKey(name: 'avg_speed') double? avgSpeed,@JsonKey(name: 'total_distance') int? totalDistance,@JsonKey(name: 'min_elevation') double? minElevation,@JsonKey(name: 'max_elevation') double? maxElevation,@JsonKey(name: 'total_elevation_gain') double? totalElevationGain,@JsonKey(name: 'total_elevation_loss') double? totalElevationLoss,@JsonKey(name: 'total_time') int? totalTime,@JsonKey(name: 'max_speed') double? maxSpeed,@JsonKey(name: 'avg_g_force') double? avgGForce,@JsonKey(name: 'max_g_force') double? maxGForce,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'event_id') int? eventId,@JsonKey(name: 'step_id') int? stepId,@JsonKey(name: 'event_name') String? eventName,@JsonKey(name: 'step_name') String? stepName,@JsonKey(name: 'is_better_than') Map<String, double>? isBetterThan
});




}
/// @nodoc
class _$UserJourneyCopyWithImpl<$Res>
    implements $UserJourneyCopyWith<$Res> {
  _$UserJourneyCopyWithImpl(this._self, this._then);

  final UserJourney _self;
  final $Res Function(UserJourney) _then;

/// Create a copy of UserJourney
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? file = null,Object? name = freezed,Object? avgSpeed = freezed,Object? totalDistance = freezed,Object? minElevation = freezed,Object? maxElevation = freezed,Object? totalElevationGain = freezed,Object? totalElevationLoss = freezed,Object? totalTime = freezed,Object? maxSpeed = freezed,Object? avgGForce = freezed,Object? maxGForce = freezed,Object? createdAt = null,Object? eventId = freezed,Object? stepId = freezed,Object? eventName = freezed,Object? stepName = freezed,Object? isBetterThan = freezed,}) {
  return _then(UserJourney(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,file: null == file ? _self.file : file // ignore: cast_nullable_to_non_nullable
as String,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,avgSpeed: freezed == avgSpeed ? _self.avgSpeed : avgSpeed // ignore: cast_nullable_to_non_nullable
as double?,totalDistance: freezed == totalDistance ? _self.totalDistance : totalDistance // ignore: cast_nullable_to_non_nullable
as int?,minElevation: freezed == minElevation ? _self.minElevation : minElevation // ignore: cast_nullable_to_non_nullable
as double?,maxElevation: freezed == maxElevation ? _self.maxElevation : maxElevation // ignore: cast_nullable_to_non_nullable
as double?,totalElevationGain: freezed == totalElevationGain ? _self.totalElevationGain : totalElevationGain // ignore: cast_nullable_to_non_nullable
as double?,totalElevationLoss: freezed == totalElevationLoss ? _self.totalElevationLoss : totalElevationLoss // ignore: cast_nullable_to_non_nullable
as double?,totalTime: freezed == totalTime ? _self.totalTime : totalTime // ignore: cast_nullable_to_non_nullable
as int?,maxSpeed: freezed == maxSpeed ? _self.maxSpeed : maxSpeed // ignore: cast_nullable_to_non_nullable
as double?,avgGForce: freezed == avgGForce ? _self.avgGForce : avgGForce // ignore: cast_nullable_to_non_nullable
as double?,maxGForce: freezed == maxGForce ? _self.maxGForce : maxGForce // ignore: cast_nullable_to_non_nullable
as double?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,eventId: freezed == eventId ? _self.eventId : eventId // ignore: cast_nullable_to_non_nullable
as int?,stepId: freezed == stepId ? _self.stepId : stepId // ignore: cast_nullable_to_non_nullable
as int?,eventName: freezed == eventName ? _self.eventName : eventName // ignore: cast_nullable_to_non_nullable
as String?,stepName: freezed == stepName ? _self.stepName : stepName // ignore: cast_nullable_to_non_nullable
as String?,isBetterThan: freezed == isBetterThan ? _self.isBetterThan : isBetterThan // ignore: cast_nullable_to_non_nullable
as Map<String, double>?,
  ));
}

}


/// Adds pattern-matching-related methods to [UserJourney].
extension UserJourneyPatterns on UserJourney {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UserJourney value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UserJourney() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UserJourney value)  $default,){
final _that = this;
switch (_that) {
case _UserJourney():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UserJourney value)?  $default,){
final _that = this;
switch (_that) {
case _UserJourney() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String file,  String? name, @JsonKey(name: 'avg_speed')  double? avgSpeed, @JsonKey(name: 'total_distance')  int? totalDistance, @JsonKey(name: 'min_elevation')  double? minElevation, @JsonKey(name: 'max_elevation')  double? maxElevation, @JsonKey(name: 'total_elevation_gain')  double? totalElevationGain, @JsonKey(name: 'total_elevation_loss')  double? totalElevationLoss, @JsonKey(name: 'total_time')  int? totalTime, @JsonKey(name: 'max_speed')  double? maxSpeed, @JsonKey(name: 'avg_g_force')  double? avgGForce, @JsonKey(name: 'max_g_force')  double? maxGForce, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'event_id')  int? eventId, @JsonKey(name: 'step_id')  int? stepId, @JsonKey(name: 'event_name')  String? eventName, @JsonKey(name: 'step_name')  String? stepName, @JsonKey(name: 'is_better_than')  Map<String, double>? isBetterThan)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UserJourney() when $default != null:
return $default(_that.id,_that.file,_that.name,_that.avgSpeed,_that.totalDistance,_that.minElevation,_that.maxElevation,_that.totalElevationGain,_that.totalElevationLoss,_that.totalTime,_that.maxSpeed,_that.avgGForce,_that.maxGForce,_that.createdAt,_that.eventId,_that.stepId,_that.eventName,_that.stepName,_that.isBetterThan);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String file,  String? name, @JsonKey(name: 'avg_speed')  double? avgSpeed, @JsonKey(name: 'total_distance')  int? totalDistance, @JsonKey(name: 'min_elevation')  double? minElevation, @JsonKey(name: 'max_elevation')  double? maxElevation, @JsonKey(name: 'total_elevation_gain')  double? totalElevationGain, @JsonKey(name: 'total_elevation_loss')  double? totalElevationLoss, @JsonKey(name: 'total_time')  int? totalTime, @JsonKey(name: 'max_speed')  double? maxSpeed, @JsonKey(name: 'avg_g_force')  double? avgGForce, @JsonKey(name: 'max_g_force')  double? maxGForce, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'event_id')  int? eventId, @JsonKey(name: 'step_id')  int? stepId, @JsonKey(name: 'event_name')  String? eventName, @JsonKey(name: 'step_name')  String? stepName, @JsonKey(name: 'is_better_than')  Map<String, double>? isBetterThan)  $default,) {final _that = this;
switch (_that) {
case _UserJourney():
return $default(_that.id,_that.file,_that.name,_that.avgSpeed,_that.totalDistance,_that.minElevation,_that.maxElevation,_that.totalElevationGain,_that.totalElevationLoss,_that.totalTime,_that.maxSpeed,_that.avgGForce,_that.maxGForce,_that.createdAt,_that.eventId,_that.stepId,_that.eventName,_that.stepName,_that.isBetterThan);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String file,  String? name, @JsonKey(name: 'avg_speed')  double? avgSpeed, @JsonKey(name: 'total_distance')  int? totalDistance, @JsonKey(name: 'min_elevation')  double? minElevation, @JsonKey(name: 'max_elevation')  double? maxElevation, @JsonKey(name: 'total_elevation_gain')  double? totalElevationGain, @JsonKey(name: 'total_elevation_loss')  double? totalElevationLoss, @JsonKey(name: 'total_time')  int? totalTime, @JsonKey(name: 'max_speed')  double? maxSpeed, @JsonKey(name: 'avg_g_force')  double? avgGForce, @JsonKey(name: 'max_g_force')  double? maxGForce, @JsonKey(name: 'created_at')  DateTime createdAt, @JsonKey(name: 'event_id')  int? eventId, @JsonKey(name: 'step_id')  int? stepId, @JsonKey(name: 'event_name')  String? eventName, @JsonKey(name: 'step_name')  String? stepName, @JsonKey(name: 'is_better_than')  Map<String, double>? isBetterThan)?  $default,) {final _that = this;
switch (_that) {
case _UserJourney() when $default != null:
return $default(_that.id,_that.file,_that.name,_that.avgSpeed,_that.totalDistance,_that.minElevation,_that.maxElevation,_that.totalElevationGain,_that.totalElevationLoss,_that.totalTime,_that.maxSpeed,_that.avgGForce,_that.maxGForce,_that.createdAt,_that.eventId,_that.stepId,_that.eventName,_that.stepName,_that.isBetterThan);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UserJourney extends UserJourney {
  const _UserJourney({required this.id, required this.file, this.name, @JsonKey(name: 'avg_speed') required this.avgSpeed, @JsonKey(name: 'total_distance') required this.totalDistance, @JsonKey(name: 'min_elevation') required this.minElevation, @JsonKey(name: 'max_elevation') required this.maxElevation, @JsonKey(name: 'total_elevation_gain') required this.totalElevationGain, @JsonKey(name: 'total_elevation_loss') required this.totalElevationLoss, @JsonKey(name: 'total_time') required this.totalTime, @JsonKey(name: 'max_speed') required this.maxSpeed, @JsonKey(name: 'avg_g_force') required this.avgGForce, @JsonKey(name: 'max_g_force') required this.maxGForce, @JsonKey(name: 'created_at') required this.createdAt, @JsonKey(name: 'event_id') this.eventId, @JsonKey(name: 'step_id') this.stepId, @JsonKey(name: 'event_name') this.eventName, @JsonKey(name: 'step_name') this.stepName, @JsonKey(name: 'is_better_than') required  Map<String, double>? isBetterThan}): _isBetterThan = isBetterThan,super._();
  factory _UserJourney.fromJson(Map<String, dynamic> json) => _$UserJourneyFromJson(json);

@override final  int id;
@override final  String file;
@override final  String? name;
@override@JsonKey(name: 'avg_speed') final  double? avgSpeed;
@override@JsonKey(name: 'total_distance') final  int? totalDistance;
@override@JsonKey(name: 'min_elevation') final  double? minElevation;
@override@JsonKey(name: 'max_elevation') final  double? maxElevation;
@override@JsonKey(name: 'total_elevation_gain') final  double? totalElevationGain;
@override@JsonKey(name: 'total_elevation_loss') final  double? totalElevationLoss;
@override@JsonKey(name: 'total_time') final  int? totalTime;
@override@JsonKey(name: 'max_speed') final  double? maxSpeed;
@override@JsonKey(name: 'avg_g_force') final  double? avgGForce;
@override@JsonKey(name: 'max_g_force') final  double? maxGForce;
@override@JsonKey(name: 'created_at') final  DateTime createdAt;
@override@JsonKey(name: 'event_id') final  int? eventId;
@override@JsonKey(name: 'step_id') final  int? stepId;
@override@JsonKey(name: 'event_name') final  String? eventName;
@override@JsonKey(name: 'step_name') final  String? stepName;
 final  Map<String, double>? _isBetterThan;
@override@JsonKey(name: 'is_better_than') Map<String, double>? get isBetterThan {
  final value = _isBetterThan;
  if (value == null) return null;
  if (_isBetterThan is EqualUnmodifiableMapView) return _isBetterThan;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}


/// Create a copy of UserJourney
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UserJourneyCopyWith<_UserJourney> get copyWith => __$UserJourneyCopyWithImpl<_UserJourney>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UserJourneyToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UserJourney&&(identical(other.id, id) || other.id == id)&&(identical(other.file, file) || other.file == file)&&(identical(other.name, name) || other.name == name)&&(identical(other.avgSpeed, avgSpeed) || other.avgSpeed == avgSpeed)&&(identical(other.totalDistance, totalDistance) || other.totalDistance == totalDistance)&&(identical(other.minElevation, minElevation) || other.minElevation == minElevation)&&(identical(other.maxElevation, maxElevation) || other.maxElevation == maxElevation)&&(identical(other.totalElevationGain, totalElevationGain) || other.totalElevationGain == totalElevationGain)&&(identical(other.totalElevationLoss, totalElevationLoss) || other.totalElevationLoss == totalElevationLoss)&&(identical(other.totalTime, totalTime) || other.totalTime == totalTime)&&(identical(other.maxSpeed, maxSpeed) || other.maxSpeed == maxSpeed)&&(identical(other.avgGForce, avgGForce) || other.avgGForce == avgGForce)&&(identical(other.maxGForce, maxGForce) || other.maxGForce == maxGForce)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.eventId, eventId) || other.eventId == eventId)&&(identical(other.stepId, stepId) || other.stepId == stepId)&&(identical(other.eventName, eventName) || other.eventName == eventName)&&(identical(other.stepName, stepName) || other.stepName == stepName)&&const DeepCollectionEquality().equals(other.isBetterThan, _isBetterThan));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,file,name,avgSpeed,totalDistance,minElevation,maxElevation,totalElevationGain,totalElevationLoss,totalTime,maxSpeed,avgGForce,maxGForce,createdAt,eventId,stepId,eventName,stepName,const DeepCollectionEquality().hash(_isBetterThan)]);
}

@override
String toString() {
    return 'UserJourney(id: $id, file: $file, name: $name, avgSpeed: $avgSpeed, totalDistance: $totalDistance, minElevation: $minElevation, maxElevation: $maxElevation, totalElevationGain: $totalElevationGain, totalElevationLoss: $totalElevationLoss, totalTime: $totalTime, maxSpeed: $maxSpeed, avgGForce: $avgGForce, maxGForce: $maxGForce, createdAt: $createdAt, eventId: $eventId, stepId: $stepId, eventName: $eventName, stepName: $stepName, isBetterThan: $isBetterThan)';
}


}

/// @nodoc
abstract mixin class _$UserJourneyCopyWith<$Res> implements $UserJourneyCopyWith<$Res> {
  factory _$UserJourneyCopyWith(_UserJourney value, $Res Function(_UserJourney) _then) = __$UserJourneyCopyWithImpl;
@override @useResult
$Res call({
 int id, String file, String? name,@JsonKey(name: 'avg_speed') double? avgSpeed,@JsonKey(name: 'total_distance') int? totalDistance,@JsonKey(name: 'min_elevation') double? minElevation,@JsonKey(name: 'max_elevation') double? maxElevation,@JsonKey(name: 'total_elevation_gain') double? totalElevationGain,@JsonKey(name: 'total_elevation_loss') double? totalElevationLoss,@JsonKey(name: 'total_time') int? totalTime,@JsonKey(name: 'max_speed') double? maxSpeed,@JsonKey(name: 'avg_g_force') double? avgGForce,@JsonKey(name: 'max_g_force') double? maxGForce,@JsonKey(name: 'created_at') DateTime createdAt,@JsonKey(name: 'event_id') int? eventId,@JsonKey(name: 'step_id') int? stepId,@JsonKey(name: 'event_name') String? eventName,@JsonKey(name: 'step_name') String? stepName,@JsonKey(name: 'is_better_than') Map<String, double>? isBetterThan
});




}
/// @nodoc
class __$UserJourneyCopyWithImpl<$Res>
    implements _$UserJourneyCopyWith<$Res> {
  __$UserJourneyCopyWithImpl(this._self, this._then);

  final _UserJourney _self;
  final $Res Function(_UserJourney) _then;

/// Create a copy of UserJourney
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? file = null,Object? name = freezed,Object? avgSpeed = freezed,Object? totalDistance = freezed,Object? minElevation = freezed,Object? maxElevation = freezed,Object? totalElevationGain = freezed,Object? totalElevationLoss = freezed,Object? totalTime = freezed,Object? maxSpeed = freezed,Object? avgGForce = freezed,Object? maxGForce = freezed,Object? createdAt = null,Object? eventId = freezed,Object? stepId = freezed,Object? eventName = freezed,Object? stepName = freezed,Object? isBetterThan = freezed,}) {
  return _then(_UserJourney(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,file: null == file ? _self.file : file // ignore: cast_nullable_to_non_nullable
as String,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,avgSpeed: freezed == avgSpeed ? _self.avgSpeed : avgSpeed // ignore: cast_nullable_to_non_nullable
as double?,totalDistance: freezed == totalDistance ? _self.totalDistance : totalDistance // ignore: cast_nullable_to_non_nullable
as int?,minElevation: freezed == minElevation ? _self.minElevation : minElevation // ignore: cast_nullable_to_non_nullable
as double?,maxElevation: freezed == maxElevation ? _self.maxElevation : maxElevation // ignore: cast_nullable_to_non_nullable
as double?,totalElevationGain: freezed == totalElevationGain ? _self.totalElevationGain : totalElevationGain // ignore: cast_nullable_to_non_nullable
as double?,totalElevationLoss: freezed == totalElevationLoss ? _self.totalElevationLoss : totalElevationLoss // ignore: cast_nullable_to_non_nullable
as double?,totalTime: freezed == totalTime ? _self.totalTime : totalTime // ignore: cast_nullable_to_non_nullable
as int?,maxSpeed: freezed == maxSpeed ? _self.maxSpeed : maxSpeed // ignore: cast_nullable_to_non_nullable
as double?,avgGForce: freezed == avgGForce ? _self.avgGForce : avgGForce // ignore: cast_nullable_to_non_nullable
as double?,maxGForce: freezed == maxGForce ? _self.maxGForce : maxGForce // ignore: cast_nullable_to_non_nullable
as double?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,eventId: freezed == eventId ? _self.eventId : eventId // ignore: cast_nullable_to_non_nullable
as int?,stepId: freezed == stepId ? _self.stepId : stepId // ignore: cast_nullable_to_non_nullable
as int?,eventName: freezed == eventName ? _self.eventName : eventName // ignore: cast_nullable_to_non_nullable
as String?,stepName: freezed == stepName ? _self.stepName : stepName // ignore: cast_nullable_to_non_nullable
as String?,isBetterThan: freezed == isBetterThan ? _self._isBetterThan : isBetterThan // ignore: cast_nullable_to_non_nullable
as Map<String, double>?,
  ));
}


}

// dart format on
