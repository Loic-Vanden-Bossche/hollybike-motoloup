// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'websocket_send_position.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$WebsocketSendPosition {

 String get type; double get latitude; double get longitude; double get altitude; double get heading;@JsonKey(name: "acceleration_x") double get accelerationX;@JsonKey(name: "acceleration_y") double get accelerationY;@JsonKey(name: "acceleration_z") double get accelerationZ; DateTime get time; double get speed;@JsonKey(name: "speed_accuracy") double get speedAccuracy; double get accuracy;
/// Create a copy of WebsocketSendPosition
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WebsocketSendPositionCopyWith<WebsocketSendPosition> get copyWith => _$WebsocketSendPositionCopyWithImpl<WebsocketSendPosition>(this as WebsocketSendPosition, _$identity);

  /// Serializes this WebsocketSendPosition to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as WebsocketSendPosition;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WebsocketSendPosition&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.latitude, _this.latitude) || other.latitude == _this.latitude)&&(identical(other.longitude, _this.longitude) || other.longitude == _this.longitude)&&(identical(other.altitude, _this.altitude) || other.altitude == _this.altitude)&&(identical(other.heading, _this.heading) || other.heading == _this.heading)&&(identical(other.accelerationX, _this.accelerationX) || other.accelerationX == _this.accelerationX)&&(identical(other.accelerationY, _this.accelerationY) || other.accelerationY == _this.accelerationY)&&(identical(other.accelerationZ, _this.accelerationZ) || other.accelerationZ == _this.accelerationZ)&&(identical(other.time, _this.time) || other.time == _this.time)&&(identical(other.speed, _this.speed) || other.speed == _this.speed)&&(identical(other.speedAccuracy, _this.speedAccuracy) || other.speedAccuracy == _this.speedAccuracy)&&(identical(other.accuracy, _this.accuracy) || other.accuracy == _this.accuracy));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as WebsocketSendPosition;
  return Object.hash(runtimeType,_this.type,_this.latitude,_this.longitude,_this.altitude,_this.heading,_this.accelerationX,_this.accelerationY,_this.accelerationZ,_this.time,_this.speed,_this.speedAccuracy,_this.accuracy);
}

@override
String toString() {
  final _this = this as WebsocketSendPosition;
  return 'WebsocketSendPosition(type: ${_this.type}, latitude: ${_this.latitude}, longitude: ${_this.longitude}, altitude: ${_this.altitude}, heading: ${_this.heading}, accelerationX: ${_this.accelerationX}, accelerationY: ${_this.accelerationY}, accelerationZ: ${_this.accelerationZ}, time: ${_this.time}, speed: ${_this.speed}, speedAccuracy: ${_this.speedAccuracy}, accuracy: ${_this.accuracy})';
}


}

/// @nodoc
abstract mixin class $WebsocketSendPositionCopyWith<$Res>  {
  factory $WebsocketSendPositionCopyWith(WebsocketSendPosition value, $Res Function(WebsocketSendPosition) _then) = _$WebsocketSendPositionCopyWithImpl;
@useResult
$Res call({
 String type, double latitude, double longitude, double altitude, double heading,@JsonKey(name: "acceleration_x") double accelerationX,@JsonKey(name: "acceleration_y") double accelerationY,@JsonKey(name: "acceleration_z") double accelerationZ, DateTime time, double speed,@JsonKey(name: "speed_accuracy") double speedAccuracy, double accuracy
});




}
/// @nodoc
class _$WebsocketSendPositionCopyWithImpl<$Res>
    implements $WebsocketSendPositionCopyWith<$Res> {
  _$WebsocketSendPositionCopyWithImpl(this._self, this._then);

  final WebsocketSendPosition _self;
  final $Res Function(WebsocketSendPosition) _then;

/// Create a copy of WebsocketSendPosition
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? type = null,Object? latitude = null,Object? longitude = null,Object? altitude = null,Object? heading = null,Object? accelerationX = null,Object? accelerationY = null,Object? accelerationZ = null,Object? time = null,Object? speed = null,Object? speedAccuracy = null,Object? accuracy = null,}) {
  return _then(WebsocketSendPosition(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,latitude: null == latitude ? _self.latitude : latitude // ignore: cast_nullable_to_non_nullable
as double,longitude: null == longitude ? _self.longitude : longitude // ignore: cast_nullable_to_non_nullable
as double,altitude: null == altitude ? _self.altitude : altitude // ignore: cast_nullable_to_non_nullable
as double,heading: null == heading ? _self.heading : heading // ignore: cast_nullable_to_non_nullable
as double,accelerationX: null == accelerationX ? _self.accelerationX : accelerationX // ignore: cast_nullable_to_non_nullable
as double,accelerationY: null == accelerationY ? _self.accelerationY : accelerationY // ignore: cast_nullable_to_non_nullable
as double,accelerationZ: null == accelerationZ ? _self.accelerationZ : accelerationZ // ignore: cast_nullable_to_non_nullable
as double,time: null == time ? _self.time : time // ignore: cast_nullable_to_non_nullable
as DateTime,speed: null == speed ? _self.speed : speed // ignore: cast_nullable_to_non_nullable
as double,speedAccuracy: null == speedAccuracy ? _self.speedAccuracy : speedAccuracy // ignore: cast_nullable_to_non_nullable
as double,accuracy: null == accuracy ? _self.accuracy : accuracy // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [WebsocketSendPosition].
extension WebsocketSendPositionPatterns on WebsocketSendPosition {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WebsocketSendPosition value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WebsocketSendPosition() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WebsocketSendPosition value)  $default,){
final _that = this;
switch (_that) {
case _WebsocketSendPosition():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WebsocketSendPosition value)?  $default,){
final _that = this;
switch (_that) {
case _WebsocketSendPosition() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String type,  double latitude,  double longitude,  double altitude,  double heading, @JsonKey(name: "acceleration_x")  double accelerationX, @JsonKey(name: "acceleration_y")  double accelerationY, @JsonKey(name: "acceleration_z")  double accelerationZ,  DateTime time,  double speed, @JsonKey(name: "speed_accuracy")  double speedAccuracy,  double accuracy)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WebsocketSendPosition() when $default != null:
return $default(_that.type,_that.latitude,_that.longitude,_that.altitude,_that.heading,_that.accelerationX,_that.accelerationY,_that.accelerationZ,_that.time,_that.speed,_that.speedAccuracy,_that.accuracy);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String type,  double latitude,  double longitude,  double altitude,  double heading, @JsonKey(name: "acceleration_x")  double accelerationX, @JsonKey(name: "acceleration_y")  double accelerationY, @JsonKey(name: "acceleration_z")  double accelerationZ,  DateTime time,  double speed, @JsonKey(name: "speed_accuracy")  double speedAccuracy,  double accuracy)  $default,) {final _that = this;
switch (_that) {
case _WebsocketSendPosition():
return $default(_that.type,_that.latitude,_that.longitude,_that.altitude,_that.heading,_that.accelerationX,_that.accelerationY,_that.accelerationZ,_that.time,_that.speed,_that.speedAccuracy,_that.accuracy);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String type,  double latitude,  double longitude,  double altitude,  double heading, @JsonKey(name: "acceleration_x")  double accelerationX, @JsonKey(name: "acceleration_y")  double accelerationY, @JsonKey(name: "acceleration_z")  double accelerationZ,  DateTime time,  double speed, @JsonKey(name: "speed_accuracy")  double speedAccuracy,  double accuracy)?  $default,) {final _that = this;
switch (_that) {
case _WebsocketSendPosition() when $default != null:
return $default(_that.type,_that.latitude,_that.longitude,_that.altitude,_that.heading,_that.accelerationX,_that.accelerationY,_that.accelerationZ,_that.time,_that.speed,_that.speedAccuracy,_that.accuracy);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _WebsocketSendPosition implements WebsocketSendPosition {
  const _WebsocketSendPosition({this.type = "send-user-position", required this.latitude, required this.longitude, required this.altitude, required this.heading, @JsonKey(name: "acceleration_x") required this.accelerationX, @JsonKey(name: "acceleration_y") required this.accelerationY, @JsonKey(name: "acceleration_z") required this.accelerationZ, required this.time, required this.speed, @JsonKey(name: "speed_accuracy") required this.speedAccuracy, required this.accuracy});
  factory _WebsocketSendPosition.fromJson(Map<String, dynamic> json) => _$WebsocketSendPositionFromJson(json);

@override@JsonKey() final  String type;
@override final  double latitude;
@override final  double longitude;
@override final  double altitude;
@override final  double heading;
@override@JsonKey(name: "acceleration_x") final  double accelerationX;
@override@JsonKey(name: "acceleration_y") final  double accelerationY;
@override@JsonKey(name: "acceleration_z") final  double accelerationZ;
@override final  DateTime time;
@override final  double speed;
@override@JsonKey(name: "speed_accuracy") final  double speedAccuracy;
@override final  double accuracy;

/// Create a copy of WebsocketSendPosition
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WebsocketSendPositionCopyWith<_WebsocketSendPosition> get copyWith => __$WebsocketSendPositionCopyWithImpl<_WebsocketSendPosition>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$WebsocketSendPositionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _WebsocketSendPosition&&(identical(other.type, type) || other.type == type)&&(identical(other.latitude, latitude) || other.latitude == latitude)&&(identical(other.longitude, longitude) || other.longitude == longitude)&&(identical(other.altitude, altitude) || other.altitude == altitude)&&(identical(other.heading, heading) || other.heading == heading)&&(identical(other.accelerationX, accelerationX) || other.accelerationX == accelerationX)&&(identical(other.accelerationY, accelerationY) || other.accelerationY == accelerationY)&&(identical(other.accelerationZ, accelerationZ) || other.accelerationZ == accelerationZ)&&(identical(other.time, time) || other.time == time)&&(identical(other.speed, speed) || other.speed == speed)&&(identical(other.speedAccuracy, speedAccuracy) || other.speedAccuracy == speedAccuracy)&&(identical(other.accuracy, accuracy) || other.accuracy == accuracy));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,type,latitude,longitude,altitude,heading,accelerationX,accelerationY,accelerationZ,time,speed,speedAccuracy,accuracy);
}

@override
String toString() {
    return 'WebsocketSendPosition(type: $type, latitude: $latitude, longitude: $longitude, altitude: $altitude, heading: $heading, accelerationX: $accelerationX, accelerationY: $accelerationY, accelerationZ: $accelerationZ, time: $time, speed: $speed, speedAccuracy: $speedAccuracy, accuracy: $accuracy)';
}


}

/// @nodoc
abstract mixin class _$WebsocketSendPositionCopyWith<$Res> implements $WebsocketSendPositionCopyWith<$Res> {
  factory _$WebsocketSendPositionCopyWith(_WebsocketSendPosition value, $Res Function(_WebsocketSendPosition) _then) = __$WebsocketSendPositionCopyWithImpl;
@override @useResult
$Res call({
 String type, double latitude, double longitude, double altitude, double heading,@JsonKey(name: "acceleration_x") double accelerationX,@JsonKey(name: "acceleration_y") double accelerationY,@JsonKey(name: "acceleration_z") double accelerationZ, DateTime time, double speed,@JsonKey(name: "speed_accuracy") double speedAccuracy, double accuracy
});




}
/// @nodoc
class __$WebsocketSendPositionCopyWithImpl<$Res>
    implements _$WebsocketSendPositionCopyWith<$Res> {
  __$WebsocketSendPositionCopyWithImpl(this._self, this._then);

  final _WebsocketSendPosition _self;
  final $Res Function(_WebsocketSendPosition) _then;

/// Create a copy of WebsocketSendPosition
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? type = null,Object? latitude = null,Object? longitude = null,Object? altitude = null,Object? heading = null,Object? accelerationX = null,Object? accelerationY = null,Object? accelerationZ = null,Object? time = null,Object? speed = null,Object? speedAccuracy = null,Object? accuracy = null,}) {
  return _then(_WebsocketSendPosition(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,latitude: null == latitude ? _self.latitude : latitude // ignore: cast_nullable_to_non_nullable
as double,longitude: null == longitude ? _self.longitude : longitude // ignore: cast_nullable_to_non_nullable
as double,altitude: null == altitude ? _self.altitude : altitude // ignore: cast_nullable_to_non_nullable
as double,heading: null == heading ? _self.heading : heading // ignore: cast_nullable_to_non_nullable
as double,accelerationX: null == accelerationX ? _self.accelerationX : accelerationX // ignore: cast_nullable_to_non_nullable
as double,accelerationY: null == accelerationY ? _self.accelerationY : accelerationY // ignore: cast_nullable_to_non_nullable
as double,accelerationZ: null == accelerationZ ? _self.accelerationZ : accelerationZ // ignore: cast_nullable_to_non_nullable
as double,time: null == time ? _self.time : time // ignore: cast_nullable_to_non_nullable
as DateTime,speed: null == speed ? _self.speed : speed // ignore: cast_nullable_to_non_nullable
as double,speedAccuracy: null == speedAccuracy ? _self.speedAccuracy : speedAccuracy // ignore: cast_nullable_to_non_nullable
as double,accuracy: null == accuracy ? _self.accuracy : accuracy // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

// dart format on
