// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'websocket_event_updated.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$WebsocketEventUpdated {

 String get type;@JsonKey(name: 'notification_id') int get notificationId; int get id; String get name; String? get description; DateTime get start; String? get image;@JsonKey(name: 'owner_id') int get ownerId;@JsonKey(name: 'owner_name') String get ownerName;
/// Create a copy of WebsocketEventUpdated
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WebsocketEventUpdatedCopyWith<WebsocketEventUpdated> get copyWith => _$WebsocketEventUpdatedCopyWithImpl<WebsocketEventUpdated>(this as WebsocketEventUpdated, _$identity);

  /// Serializes this WebsocketEventUpdated to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as WebsocketEventUpdated;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WebsocketEventUpdated&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.notificationId, _this.notificationId) || other.notificationId == _this.notificationId)&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.start, _this.start) || other.start == _this.start)&&(identical(other.image, _this.image) || other.image == _this.image)&&(identical(other.ownerId, _this.ownerId) || other.ownerId == _this.ownerId)&&(identical(other.ownerName, _this.ownerName) || other.ownerName == _this.ownerName));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as WebsocketEventUpdated;
  return Object.hash(runtimeType,_this.type,_this.notificationId,_this.id,_this.name,_this.description,_this.start,_this.image,_this.ownerId,_this.ownerName);
}

@override
String toString() {
  final _this = this as WebsocketEventUpdated;
  return 'WebsocketEventUpdated(type: ${_this.type}, notificationId: ${_this.notificationId}, id: ${_this.id}, name: ${_this.name}, description: ${_this.description}, start: ${_this.start}, image: ${_this.image}, ownerId: ${_this.ownerId}, ownerName: ${_this.ownerName})';
}


}

/// @nodoc
abstract mixin class $WebsocketEventUpdatedCopyWith<$Res>  {
  factory $WebsocketEventUpdatedCopyWith(WebsocketEventUpdated value, $Res Function(WebsocketEventUpdated) _then) = _$WebsocketEventUpdatedCopyWithImpl;
@useResult
$Res call({
 String type,@JsonKey(name: 'notification_id') int notificationId, int id, String name, String? description, DateTime start, String? image,@JsonKey(name: 'owner_id') int ownerId,@JsonKey(name: 'owner_name') String ownerName
});




}
/// @nodoc
class _$WebsocketEventUpdatedCopyWithImpl<$Res>
    implements $WebsocketEventUpdatedCopyWith<$Res> {
  _$WebsocketEventUpdatedCopyWithImpl(this._self, this._then);

  final WebsocketEventUpdated _self;
  final $Res Function(WebsocketEventUpdated) _then;

/// Create a copy of WebsocketEventUpdated
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? type = null,Object? notificationId = null,Object? id = null,Object? name = null,Object? description = freezed,Object? start = null,Object? image = freezed,Object? ownerId = null,Object? ownerName = null,}) {
  return _then(WebsocketEventUpdated(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,notificationId: null == notificationId ? _self.notificationId : notificationId // ignore: cast_nullable_to_non_nullable
as int,id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,start: null == start ? _self.start : start // ignore: cast_nullable_to_non_nullable
as DateTime,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as String?,ownerId: null == ownerId ? _self.ownerId : ownerId // ignore: cast_nullable_to_non_nullable
as int,ownerName: null == ownerName ? _self.ownerName : ownerName // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [WebsocketEventUpdated].
extension WebsocketEventUpdatedPatterns on WebsocketEventUpdated {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WebsocketEventUpdated value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WebsocketEventUpdated() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WebsocketEventUpdated value)  $default,){
final _that = this;
switch (_that) {
case _WebsocketEventUpdated():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WebsocketEventUpdated value)?  $default,){
final _that = this;
switch (_that) {
case _WebsocketEventUpdated() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String type, @JsonKey(name: 'notification_id')  int notificationId,  int id,  String name,  String? description,  DateTime start,  String? image, @JsonKey(name: 'owner_id')  int ownerId, @JsonKey(name: 'owner_name')  String ownerName)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WebsocketEventUpdated() when $default != null:
return $default(_that.type,_that.notificationId,_that.id,_that.name,_that.description,_that.start,_that.image,_that.ownerId,_that.ownerName);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String type, @JsonKey(name: 'notification_id')  int notificationId,  int id,  String name,  String? description,  DateTime start,  String? image, @JsonKey(name: 'owner_id')  int ownerId, @JsonKey(name: 'owner_name')  String ownerName)  $default,) {final _that = this;
switch (_that) {
case _WebsocketEventUpdated():
return $default(_that.type,_that.notificationId,_that.id,_that.name,_that.description,_that.start,_that.image,_that.ownerId,_that.ownerName);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String type, @JsonKey(name: 'notification_id')  int notificationId,  int id,  String name,  String? description,  DateTime start,  String? image, @JsonKey(name: 'owner_id')  int ownerId, @JsonKey(name: 'owner_name')  String ownerName)?  $default,) {final _that = this;
switch (_that) {
case _WebsocketEventUpdated() when $default != null:
return $default(_that.type,_that.notificationId,_that.id,_that.name,_that.description,_that.start,_that.image,_that.ownerId,_that.ownerName);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _WebsocketEventUpdated implements WebsocketEventUpdated {
  const _WebsocketEventUpdated({this.type = "UpdateEventNotification", @JsonKey(name: 'notification_id') required this.notificationId, required this.id, required this.name, this.description, required this.start, this.image, @JsonKey(name: 'owner_id') required this.ownerId, @JsonKey(name: 'owner_name') required this.ownerName});
  factory _WebsocketEventUpdated.fromJson(Map<String, dynamic> json) => _$WebsocketEventUpdatedFromJson(json);

@override@JsonKey() final  String type;
@override@JsonKey(name: 'notification_id') final  int notificationId;
@override final  int id;
@override final  String name;
@override final  String? description;
@override final  DateTime start;
@override final  String? image;
@override@JsonKey(name: 'owner_id') final  int ownerId;
@override@JsonKey(name: 'owner_name') final  String ownerName;

/// Create a copy of WebsocketEventUpdated
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WebsocketEventUpdatedCopyWith<_WebsocketEventUpdated> get copyWith => __$WebsocketEventUpdatedCopyWithImpl<_WebsocketEventUpdated>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$WebsocketEventUpdatedToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _WebsocketEventUpdated&&(identical(other.type, type) || other.type == type)&&(identical(other.notificationId, notificationId) || other.notificationId == notificationId)&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&(identical(other.start, start) || other.start == start)&&(identical(other.image, image) || other.image == image)&&(identical(other.ownerId, ownerId) || other.ownerId == ownerId)&&(identical(other.ownerName, ownerName) || other.ownerName == ownerName));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,type,notificationId,id,name,description,start,image,ownerId,ownerName);
}

@override
String toString() {
    return 'WebsocketEventUpdated(type: $type, notificationId: $notificationId, id: $id, name: $name, description: $description, start: $start, image: $image, ownerId: $ownerId, ownerName: $ownerName)';
}


}

/// @nodoc
abstract mixin class _$WebsocketEventUpdatedCopyWith<$Res> implements $WebsocketEventUpdatedCopyWith<$Res> {
  factory _$WebsocketEventUpdatedCopyWith(_WebsocketEventUpdated value, $Res Function(_WebsocketEventUpdated) _then) = __$WebsocketEventUpdatedCopyWithImpl;
@override @useResult
$Res call({
 String type,@JsonKey(name: 'notification_id') int notificationId, int id, String name, String? description, DateTime start, String? image,@JsonKey(name: 'owner_id') int ownerId,@JsonKey(name: 'owner_name') String ownerName
});




}
/// @nodoc
class __$WebsocketEventUpdatedCopyWithImpl<$Res>
    implements _$WebsocketEventUpdatedCopyWith<$Res> {
  __$WebsocketEventUpdatedCopyWithImpl(this._self, this._then);

  final _WebsocketEventUpdated _self;
  final $Res Function(_WebsocketEventUpdated) _then;

/// Create a copy of WebsocketEventUpdated
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? type = null,Object? notificationId = null,Object? id = null,Object? name = null,Object? description = freezed,Object? start = null,Object? image = freezed,Object? ownerId = null,Object? ownerName = null,}) {
  return _then(_WebsocketEventUpdated(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,notificationId: null == notificationId ? _self.notificationId : notificationId // ignore: cast_nullable_to_non_nullable
as int,id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,start: null == start ? _self.start : start // ignore: cast_nullable_to_non_nullable
as DateTime,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as String?,ownerId: null == ownerId ? _self.ownerId : ownerId // ignore: cast_nullable_to_non_nullable
as int,ownerName: null == ownerName ? _self.ownerName : ownerName // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
