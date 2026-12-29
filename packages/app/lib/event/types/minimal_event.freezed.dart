// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'minimal_event.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$MinimalEvent {

 int get id; String get name; MinimalUser get owner; EventStatusState get status;@JsonKey(name: "start_date_time") DateTime get startDate;@JsonKey(name: "end_date_time") DateTime? get endDate;@JsonKey(name: "create_date_time") DateTime get createdAt;@JsonKey(name: "update_date_time") DateTime get updatedAt; String? get description; String? get image;@JsonKey(name: "image_key") String? get imageKey; int? get budget;@JsonKey(name: "participants_count") int get participantsCount; int? get distance; String get activity; int? get sectionId;@JsonKey(name: 'caller_registration', unknownEnumValue: JsonKey.nullForUndefinedEnumValue) EventRegistration? get registration;@JsonKey(name: 'offer_deadline') int? get offerDeadline;
/// Create a copy of MinimalEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MinimalEventCopyWith<MinimalEvent> get copyWith => _$MinimalEventCopyWithImpl<MinimalEvent>(this as MinimalEvent, _$identity);

  /// Serializes this MinimalEvent to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as MinimalEvent;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MinimalEvent&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.owner, _this.owner) || other.owner == _this.owner)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.startDate, _this.startDate) || other.startDate == _this.startDate)&&(identical(other.endDate, _this.endDate) || other.endDate == _this.endDate)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.image, _this.image) || other.image == _this.image)&&(identical(other.imageKey, _this.imageKey) || other.imageKey == _this.imageKey)&&(identical(other.budget, _this.budget) || other.budget == _this.budget)&&(identical(other.participantsCount, _this.participantsCount) || other.participantsCount == _this.participantsCount)&&(identical(other.distance, _this.distance) || other.distance == _this.distance)&&(identical(other.activity, _this.activity) || other.activity == _this.activity)&&(identical(other.sectionId, _this.sectionId) || other.sectionId == _this.sectionId)&&(identical(other.registration, _this.registration) || other.registration == _this.registration)&&(identical(other.offerDeadline, _this.offerDeadline) || other.offerDeadline == _this.offerDeadline));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as MinimalEvent;
  return Object.hash(runtimeType,_this.id,_this.name,_this.owner,_this.status,_this.startDate,_this.endDate,_this.createdAt,_this.updatedAt,_this.description,_this.image,_this.imageKey,_this.budget,_this.participantsCount,_this.distance,_this.activity,_this.sectionId,_this.registration,_this.offerDeadline);
}

@override
String toString() {
  final _this = this as MinimalEvent;
  return 'MinimalEvent(id: ${_this.id}, name: ${_this.name}, owner: ${_this.owner}, status: ${_this.status}, startDate: ${_this.startDate}, endDate: ${_this.endDate}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt}, description: ${_this.description}, image: ${_this.image}, imageKey: ${_this.imageKey}, budget: ${_this.budget}, participantsCount: ${_this.participantsCount}, distance: ${_this.distance}, activity: ${_this.activity}, sectionId: ${_this.sectionId}, registration: ${_this.registration}, offerDeadline: ${_this.offerDeadline})';
}


}

/// @nodoc
abstract mixin class $MinimalEventCopyWith<$Res>  {
  factory $MinimalEventCopyWith(MinimalEvent value, $Res Function(MinimalEvent) _then) = _$MinimalEventCopyWithImpl;
@useResult
$Res call({
 int id, String name, MinimalUser owner, EventStatusState status,@JsonKey(name: "start_date_time") DateTime startDate,@JsonKey(name: "end_date_time") DateTime? endDate,@JsonKey(name: "create_date_time") DateTime createdAt,@JsonKey(name: "update_date_time") DateTime updatedAt, String? description, String? image,@JsonKey(name: "image_key") String? imageKey, int? budget,@JsonKey(name: "participants_count") int participantsCount, int? distance, String activity, int? sectionId,@JsonKey(name: 'caller_registration', unknownEnumValue: JsonKey.nullForUndefinedEnumValue) EventRegistration? registration,@JsonKey(name: 'offer_deadline') int? offerDeadline
});


$MinimalUserCopyWith<$Res> get owner;

}
/// @nodoc
class _$MinimalEventCopyWithImpl<$Res>
    implements $MinimalEventCopyWith<$Res> {
  _$MinimalEventCopyWithImpl(this._self, this._then);

  final MinimalEvent _self;
  final $Res Function(MinimalEvent) _then;

/// Create a copy of MinimalEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? owner = null,Object? status = null,Object? startDate = null,Object? endDate = freezed,Object? createdAt = null,Object? updatedAt = null,Object? description = freezed,Object? image = freezed,Object? imageKey = freezed,Object? budget = freezed,Object? participantsCount = null,Object? distance = freezed,Object? activity = null,Object? sectionId = freezed,Object? registration = freezed,Object? offerDeadline = freezed,}) {
  return _then(MinimalEvent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,owner: null == owner ? _self.owner : owner // ignore: cast_nullable_to_non_nullable
as MinimalUser,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as EventStatusState,startDate: null == startDate ? _self.startDate : startDate // ignore: cast_nullable_to_non_nullable
as DateTime,endDate: freezed == endDate ? _self.endDate : endDate // ignore: cast_nullable_to_non_nullable
as DateTime?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as String?,imageKey: freezed == imageKey ? _self.imageKey : imageKey // ignore: cast_nullable_to_non_nullable
as String?,budget: freezed == budget ? _self.budget : budget // ignore: cast_nullable_to_non_nullable
as int?,participantsCount: null == participantsCount ? _self.participantsCount : participantsCount // ignore: cast_nullable_to_non_nullable
as int,distance: freezed == distance ? _self.distance : distance // ignore: cast_nullable_to_non_nullable
as int?,activity: null == activity ? _self.activity : activity // ignore: cast_nullable_to_non_nullable
as String,sectionId: freezed == sectionId ? _self.sectionId : sectionId // ignore: cast_nullable_to_non_nullable
as int?,registration: freezed == registration ? _self.registration : registration // ignore: cast_nullable_to_non_nullable
as EventRegistration?,offerDeadline: freezed == offerDeadline ? _self.offerDeadline : offerDeadline // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}
/// Create a copy of MinimalEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$MinimalUserCopyWith<$Res> get owner {
  
  return $MinimalUserCopyWith<$Res>(_self.owner, (value) {
    return _then(_self.copyWith(owner: value));
  });
}
}


/// Adds pattern-matching-related methods to [MinimalEvent].
extension MinimalEventPatterns on MinimalEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MinimalEvent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MinimalEvent() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MinimalEvent value)  $default,){
final _that = this;
switch (_that) {
case _MinimalEvent():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MinimalEvent value)?  $default,){
final _that = this;
switch (_that) {
case _MinimalEvent() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String name,  MinimalUser owner,  EventStatusState status, @JsonKey(name: "start_date_time")  DateTime startDate, @JsonKey(name: "end_date_time")  DateTime? endDate, @JsonKey(name: "create_date_time")  DateTime createdAt, @JsonKey(name: "update_date_time")  DateTime updatedAt,  String? description,  String? image, @JsonKey(name: "image_key")  String? imageKey,  int? budget, @JsonKey(name: "participants_count")  int participantsCount,  int? distance,  String activity,  int? sectionId, @JsonKey(name: 'caller_registration', unknownEnumValue: JsonKey.nullForUndefinedEnumValue)  EventRegistration? registration, @JsonKey(name: 'offer_deadline')  int? offerDeadline)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MinimalEvent() when $default != null:
return $default(_that.id,_that.name,_that.owner,_that.status,_that.startDate,_that.endDate,_that.createdAt,_that.updatedAt,_that.description,_that.image,_that.imageKey,_that.budget,_that.participantsCount,_that.distance,_that.activity,_that.sectionId,_that.registration,_that.offerDeadline);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String name,  MinimalUser owner,  EventStatusState status, @JsonKey(name: "start_date_time")  DateTime startDate, @JsonKey(name: "end_date_time")  DateTime? endDate, @JsonKey(name: "create_date_time")  DateTime createdAt, @JsonKey(name: "update_date_time")  DateTime updatedAt,  String? description,  String? image, @JsonKey(name: "image_key")  String? imageKey,  int? budget, @JsonKey(name: "participants_count")  int participantsCount,  int? distance,  String activity,  int? sectionId, @JsonKey(name: 'caller_registration', unknownEnumValue: JsonKey.nullForUndefinedEnumValue)  EventRegistration? registration, @JsonKey(name: 'offer_deadline')  int? offerDeadline)  $default,) {final _that = this;
switch (_that) {
case _MinimalEvent():
return $default(_that.id,_that.name,_that.owner,_that.status,_that.startDate,_that.endDate,_that.createdAt,_that.updatedAt,_that.description,_that.image,_that.imageKey,_that.budget,_that.participantsCount,_that.distance,_that.activity,_that.sectionId,_that.registration,_that.offerDeadline);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String name,  MinimalUser owner,  EventStatusState status, @JsonKey(name: "start_date_time")  DateTime startDate, @JsonKey(name: "end_date_time")  DateTime? endDate, @JsonKey(name: "create_date_time")  DateTime createdAt, @JsonKey(name: "update_date_time")  DateTime updatedAt,  String? description,  String? image, @JsonKey(name: "image_key")  String? imageKey,  int? budget, @JsonKey(name: "participants_count")  int participantsCount,  int? distance,  String activity,  int? sectionId, @JsonKey(name: 'caller_registration', unknownEnumValue: JsonKey.nullForUndefinedEnumValue)  EventRegistration? registration, @JsonKey(name: 'offer_deadline')  int? offerDeadline)?  $default,) {final _that = this;
switch (_that) {
case _MinimalEvent() when $default != null:
return $default(_that.id,_that.name,_that.owner,_that.status,_that.startDate,_that.endDate,_that.createdAt,_that.updatedAt,_that.description,_that.image,_that.imageKey,_that.budget,_that.participantsCount,_that.distance,_that.activity,_that.sectionId,_that.registration,_that.offerDeadline);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _MinimalEvent extends MinimalEvent {
  const _MinimalEvent({required this.id, required this.name, required this.owner, required this.status, @JsonKey(name: "start_date_time") required this.startDate, @JsonKey(name: "end_date_time") this.endDate, @JsonKey(name: "create_date_time") required this.createdAt, @JsonKey(name: "update_date_time") required this.updatedAt, this.description, this.image, @JsonKey(name: "image_key") this.imageKey, this.budget, @JsonKey(name: "participants_count") this.participantsCount = 0, this.distance, this.activity = 'moto', this.sectionId, @JsonKey(name: 'caller_registration', unknownEnumValue: JsonKey.nullForUndefinedEnumValue) this.registration, @JsonKey(name: 'offer_deadline') this.offerDeadline}): super._();
  factory _MinimalEvent.fromJson(Map<String, dynamic> json) => _$MinimalEventFromJson(json);

@override final  int id;
@override final  String name;
@override final  MinimalUser owner;
@override final  EventStatusState status;
@override@JsonKey(name: "start_date_time") final  DateTime startDate;
@override@JsonKey(name: "end_date_time") final  DateTime? endDate;
@override@JsonKey(name: "create_date_time") final  DateTime createdAt;
@override@JsonKey(name: "update_date_time") final  DateTime updatedAt;
@override final  String? description;
@override final  String? image;
@override@JsonKey(name: "image_key") final  String? imageKey;
@override final  int? budget;
@override@JsonKey(name: "participants_count") final  int participantsCount;
@override final  int? distance;
@override@JsonKey() final  String activity;
@override final  int? sectionId;
@override@JsonKey(name: 'caller_registration', unknownEnumValue: JsonKey.nullForUndefinedEnumValue) final  EventRegistration? registration;
@override@JsonKey(name: 'offer_deadline') final  int? offerDeadline;

/// Create a copy of MinimalEvent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MinimalEventCopyWith<_MinimalEvent> get copyWith => __$MinimalEventCopyWithImpl<_MinimalEvent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$MinimalEventToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _MinimalEvent&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.owner, owner) || other.owner == owner)&&(identical(other.status, status) || other.status == status)&&(identical(other.startDate, startDate) || other.startDate == startDate)&&(identical(other.endDate, endDate) || other.endDate == endDate)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.description, description) || other.description == description)&&(identical(other.image, image) || other.image == image)&&(identical(other.imageKey, imageKey) || other.imageKey == imageKey)&&(identical(other.budget, budget) || other.budget == budget)&&(identical(other.participantsCount, participantsCount) || other.participantsCount == participantsCount)&&(identical(other.distance, distance) || other.distance == distance)&&(identical(other.activity, activity) || other.activity == activity)&&(identical(other.sectionId, sectionId) || other.sectionId == sectionId)&&(identical(other.registration, registration) || other.registration == registration)&&(identical(other.offerDeadline, offerDeadline) || other.offerDeadline == offerDeadline));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,owner,status,startDate,endDate,createdAt,updatedAt,description,image,imageKey,budget,participantsCount,distance,activity,sectionId,registration,offerDeadline);
}

@override
String toString() {
    return 'MinimalEvent(id: $id, name: $name, owner: $owner, status: $status, startDate: $startDate, endDate: $endDate, createdAt: $createdAt, updatedAt: $updatedAt, description: $description, image: $image, imageKey: $imageKey, budget: $budget, participantsCount: $participantsCount, distance: $distance, activity: $activity, sectionId: $sectionId, registration: $registration, offerDeadline: $offerDeadline)';
}


}

/// @nodoc
abstract mixin class _$MinimalEventCopyWith<$Res> implements $MinimalEventCopyWith<$Res> {
  factory _$MinimalEventCopyWith(_MinimalEvent value, $Res Function(_MinimalEvent) _then) = __$MinimalEventCopyWithImpl;
@override @useResult
$Res call({
 int id, String name, MinimalUser owner, EventStatusState status,@JsonKey(name: "start_date_time") DateTime startDate,@JsonKey(name: "end_date_time") DateTime? endDate,@JsonKey(name: "create_date_time") DateTime createdAt,@JsonKey(name: "update_date_time") DateTime updatedAt, String? description, String? image,@JsonKey(name: "image_key") String? imageKey, int? budget,@JsonKey(name: "participants_count") int participantsCount, int? distance, String activity, int? sectionId,@JsonKey(name: 'caller_registration', unknownEnumValue: JsonKey.nullForUndefinedEnumValue) EventRegistration? registration,@JsonKey(name: 'offer_deadline') int? offerDeadline
});


@override $MinimalUserCopyWith<$Res> get owner;

}
/// @nodoc
class __$MinimalEventCopyWithImpl<$Res>
    implements _$MinimalEventCopyWith<$Res> {
  __$MinimalEventCopyWithImpl(this._self, this._then);

  final _MinimalEvent _self;
  final $Res Function(_MinimalEvent) _then;

/// Create a copy of MinimalEvent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? owner = null,Object? status = null,Object? startDate = null,Object? endDate = freezed,Object? createdAt = null,Object? updatedAt = null,Object? description = freezed,Object? image = freezed,Object? imageKey = freezed,Object? budget = freezed,Object? participantsCount = null,Object? distance = freezed,Object? activity = null,Object? sectionId = freezed,Object? registration = freezed,Object? offerDeadline = freezed,}) {
  return _then(_MinimalEvent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,owner: null == owner ? _self.owner : owner // ignore: cast_nullable_to_non_nullable
as MinimalUser,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as EventStatusState,startDate: null == startDate ? _self.startDate : startDate // ignore: cast_nullable_to_non_nullable
as DateTime,endDate: freezed == endDate ? _self.endDate : endDate // ignore: cast_nullable_to_non_nullable
as DateTime?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as String?,imageKey: freezed == imageKey ? _self.imageKey : imageKey // ignore: cast_nullable_to_non_nullable
as String?,budget: freezed == budget ? _self.budget : budget // ignore: cast_nullable_to_non_nullable
as int?,participantsCount: null == participantsCount ? _self.participantsCount : participantsCount // ignore: cast_nullable_to_non_nullable
as int,distance: freezed == distance ? _self.distance : distance // ignore: cast_nullable_to_non_nullable
as int?,activity: null == activity ? _self.activity : activity // ignore: cast_nullable_to_non_nullable
as String,sectionId: freezed == sectionId ? _self.sectionId : sectionId // ignore: cast_nullable_to_non_nullable
as int?,registration: freezed == registration ? _self.registration : registration // ignore: cast_nullable_to_non_nullable
as EventRegistration?,offerDeadline: freezed == offerDeadline ? _self.offerDeadline : offerDeadline // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

/// Create a copy of MinimalEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$MinimalUserCopyWith<$Res> get owner {
  
  return $MinimalUserCopyWith<$Res>(_self.owner, (value) {
    return _then(_self.copyWith(owner: value));
  });
}
}

// dart format on
