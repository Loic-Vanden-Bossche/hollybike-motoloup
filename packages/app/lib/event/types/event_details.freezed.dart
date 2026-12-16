// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'event_details.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EventDetails {

 Event get event;@JsonKey(name: 'journey_steps') List<EventJourneyStep> get journeySteps;@JsonKey(name: 'current_step_id') int? get currentStepId;@JsonKey(name: 'current_journey') MinimalJourney? get currentJourney; EventCallerParticipation? get callerParticipation; List<EventParticipation> get previewParticipants; int get previewParticipantsCount; List<EventExpense>? get expenses; int? get totalExpense;
/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EventDetailsCopyWith<EventDetails> get copyWith => _$EventDetailsCopyWithImpl<EventDetails>(this as EventDetails, _$identity);

  /// Serializes this EventDetails to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as EventDetails;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EventDetails&&(identical(other.event, _this.event) || other.event == _this.event)&&const DeepCollectionEquality().equals(other.journeySteps, _this.journeySteps)&&(identical(other.currentStepId, _this.currentStepId) || other.currentStepId == _this.currentStepId)&&(identical(other.currentJourney, _this.currentJourney) || other.currentJourney == _this.currentJourney)&&(identical(other.callerParticipation, _this.callerParticipation) || other.callerParticipation == _this.callerParticipation)&&const DeepCollectionEquality().equals(other.previewParticipants, _this.previewParticipants)&&(identical(other.previewParticipantsCount, _this.previewParticipantsCount) || other.previewParticipantsCount == _this.previewParticipantsCount)&&const DeepCollectionEquality().equals(other.expenses, _this.expenses)&&(identical(other.totalExpense, _this.totalExpense) || other.totalExpense == _this.totalExpense));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EventDetails;
  return Object.hash(runtimeType,_this.event,const DeepCollectionEquality().hash(_this.journeySteps),_this.currentStepId,_this.currentJourney,_this.callerParticipation,const DeepCollectionEquality().hash(_this.previewParticipants),_this.previewParticipantsCount,const DeepCollectionEquality().hash(_this.expenses),_this.totalExpense);
}

@override
String toString() {
  final _this = this as EventDetails;
  return 'EventDetails(event: ${_this.event}, journeySteps: ${_this.journeySteps}, currentStepId: ${_this.currentStepId}, currentJourney: ${_this.currentJourney}, callerParticipation: ${_this.callerParticipation}, previewParticipants: ${_this.previewParticipants}, previewParticipantsCount: ${_this.previewParticipantsCount}, expenses: ${_this.expenses}, totalExpense: ${_this.totalExpense})';
}


}

/// @nodoc
abstract mixin class $EventDetailsCopyWith<$Res>  {
  factory $EventDetailsCopyWith(EventDetails value, $Res Function(EventDetails) _then) = _$EventDetailsCopyWithImpl;
@useResult
$Res call({
 Event event,@JsonKey(name: 'journey_steps') List<EventJourneyStep> journeySteps,@JsonKey(name: 'current_step_id') int? currentStepId,@JsonKey(name: 'current_journey') MinimalJourney? currentJourney, EventCallerParticipation? callerParticipation, List<EventParticipation> previewParticipants, int previewParticipantsCount, List<EventExpense>? expenses, int? totalExpense
});


$EventCopyWith<$Res> get event;$MinimalJourneyCopyWith<$Res>? get currentJourney;$EventCallerParticipationCopyWith<$Res>? get callerParticipation;

}
/// @nodoc
class _$EventDetailsCopyWithImpl<$Res>
    implements $EventDetailsCopyWith<$Res> {
  _$EventDetailsCopyWithImpl(this._self, this._then);

  final EventDetails _self;
  final $Res Function(EventDetails) _then;

/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? event = null,Object? journeySteps = null,Object? currentStepId = freezed,Object? currentJourney = freezed,Object? callerParticipation = freezed,Object? previewParticipants = null,Object? previewParticipantsCount = null,Object? expenses = freezed,Object? totalExpense = freezed,}) {
  return _then(EventDetails(
event: null == event ? _self.event : event // ignore: cast_nullable_to_non_nullable
as Event,journeySteps: null == journeySteps ? _self.journeySteps : journeySteps // ignore: cast_nullable_to_non_nullable
as List<EventJourneyStep>,currentStepId: freezed == currentStepId ? _self.currentStepId : currentStepId // ignore: cast_nullable_to_non_nullable
as int?,currentJourney: freezed == currentJourney ? _self.currentJourney : currentJourney // ignore: cast_nullable_to_non_nullable
as MinimalJourney?,callerParticipation: freezed == callerParticipation ? _self.callerParticipation : callerParticipation // ignore: cast_nullable_to_non_nullable
as EventCallerParticipation?,previewParticipants: null == previewParticipants ? _self.previewParticipants : previewParticipants // ignore: cast_nullable_to_non_nullable
as List<EventParticipation>,previewParticipantsCount: null == previewParticipantsCount ? _self.previewParticipantsCount : previewParticipantsCount // ignore: cast_nullable_to_non_nullable
as int,expenses: freezed == expenses ? _self.expenses : expenses // ignore: cast_nullable_to_non_nullable
as List<EventExpense>?,totalExpense: freezed == totalExpense ? _self.totalExpense : totalExpense // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}
/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EventCopyWith<$Res> get event {
  
  return $EventCopyWith<$Res>(_self.event, (value) {
    return _then(_self.copyWith(event: value));
  });
}/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$MinimalJourneyCopyWith<$Res>? get currentJourney {
    if (_self.currentJourney == null) {
    return null;
  }

  return $MinimalJourneyCopyWith<$Res>(_self.currentJourney!, (value) {
    return _then(_self.copyWith(currentJourney: value));
  });
}/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EventCallerParticipationCopyWith<$Res>? get callerParticipation {
    if (_self.callerParticipation == null) {
    return null;
  }

  return $EventCallerParticipationCopyWith<$Res>(_self.callerParticipation!, (value) {
    return _then(_self.copyWith(callerParticipation: value));
  });
}
}


/// Adds pattern-matching-related methods to [EventDetails].
extension EventDetailsPatterns on EventDetails {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _EventDetails value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _EventDetails() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _EventDetails value)  $default,){
final _that = this;
switch (_that) {
case _EventDetails():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _EventDetails value)?  $default,){
final _that = this;
switch (_that) {
case _EventDetails() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Event event, @JsonKey(name: 'journey_steps')  List<EventJourneyStep> journeySteps, @JsonKey(name: 'current_step_id')  int? currentStepId, @JsonKey(name: 'current_journey')  MinimalJourney? currentJourney,  EventCallerParticipation? callerParticipation,  List<EventParticipation> previewParticipants,  int previewParticipantsCount,  List<EventExpense>? expenses,  int? totalExpense)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _EventDetails() when $default != null:
return $default(_that.event,_that.journeySteps,_that.currentStepId,_that.currentJourney,_that.callerParticipation,_that.previewParticipants,_that.previewParticipantsCount,_that.expenses,_that.totalExpense);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Event event, @JsonKey(name: 'journey_steps')  List<EventJourneyStep> journeySteps, @JsonKey(name: 'current_step_id')  int? currentStepId, @JsonKey(name: 'current_journey')  MinimalJourney? currentJourney,  EventCallerParticipation? callerParticipation,  List<EventParticipation> previewParticipants,  int previewParticipantsCount,  List<EventExpense>? expenses,  int? totalExpense)  $default,) {final _that = this;
switch (_that) {
case _EventDetails():
return $default(_that.event,_that.journeySteps,_that.currentStepId,_that.currentJourney,_that.callerParticipation,_that.previewParticipants,_that.previewParticipantsCount,_that.expenses,_that.totalExpense);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Event event, @JsonKey(name: 'journey_steps')  List<EventJourneyStep> journeySteps, @JsonKey(name: 'current_step_id')  int? currentStepId, @JsonKey(name: 'current_journey')  MinimalJourney? currentJourney,  EventCallerParticipation? callerParticipation,  List<EventParticipation> previewParticipants,  int previewParticipantsCount,  List<EventExpense>? expenses,  int? totalExpense)?  $default,) {final _that = this;
switch (_that) {
case _EventDetails() when $default != null:
return $default(_that.event,_that.journeySteps,_that.currentStepId,_that.currentJourney,_that.callerParticipation,_that.previewParticipants,_that.previewParticipantsCount,_that.expenses,_that.totalExpense);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _EventDetails extends EventDetails {
  const _EventDetails({required this.event, @JsonKey(name: 'journey_steps')  List<EventJourneyStep> journeySteps = const [], @JsonKey(name: 'current_step_id') this.currentStepId, @JsonKey(name: 'current_journey') this.currentJourney, required this.callerParticipation, required  List<EventParticipation> previewParticipants, required this.previewParticipantsCount, required  List<EventExpense>? expenses, required this.totalExpense}): _journeySteps = journeySteps,_previewParticipants = previewParticipants,_expenses = expenses,super._();
  factory _EventDetails.fromJson(Map<String, dynamic> json) => _$EventDetailsFromJson(json);

@override final  Event event;
 final  List<EventJourneyStep> _journeySteps;
@override@JsonKey(name: 'journey_steps') List<EventJourneyStep> get journeySteps {
  if (_journeySteps is EqualUnmodifiableListView) return _journeySteps;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_journeySteps);
}

@override@JsonKey(name: 'current_step_id') final  int? currentStepId;
@override@JsonKey(name: 'current_journey') final  MinimalJourney? currentJourney;
@override final  EventCallerParticipation? callerParticipation;
 final  List<EventParticipation> _previewParticipants;
@override List<EventParticipation> get previewParticipants {
  if (_previewParticipants is EqualUnmodifiableListView) return _previewParticipants;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_previewParticipants);
}

@override final  int previewParticipantsCount;
 final  List<EventExpense>? _expenses;
@override List<EventExpense>? get expenses {
  final value = _expenses;
  if (value == null) return null;
  if (_expenses is EqualUnmodifiableListView) return _expenses;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override final  int? totalExpense;

/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EventDetailsCopyWith<_EventDetails> get copyWith => __$EventDetailsCopyWithImpl<_EventDetails>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EventDetailsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _EventDetails&&(identical(other.event, event) || other.event == event)&&const DeepCollectionEquality().equals(other.journeySteps, _journeySteps)&&(identical(other.currentStepId, currentStepId) || other.currentStepId == currentStepId)&&(identical(other.currentJourney, currentJourney) || other.currentJourney == currentJourney)&&(identical(other.callerParticipation, callerParticipation) || other.callerParticipation == callerParticipation)&&const DeepCollectionEquality().equals(other.previewParticipants, _previewParticipants)&&(identical(other.previewParticipantsCount, previewParticipantsCount) || other.previewParticipantsCount == previewParticipantsCount)&&const DeepCollectionEquality().equals(other.expenses, _expenses)&&(identical(other.totalExpense, totalExpense) || other.totalExpense == totalExpense));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,event,const DeepCollectionEquality().hash(_journeySteps),currentStepId,currentJourney,callerParticipation,const DeepCollectionEquality().hash(_previewParticipants),previewParticipantsCount,const DeepCollectionEquality().hash(_expenses),totalExpense);
}

@override
String toString() {
    return 'EventDetails(event: $event, journeySteps: $journeySteps, currentStepId: $currentStepId, currentJourney: $currentJourney, callerParticipation: $callerParticipation, previewParticipants: $previewParticipants, previewParticipantsCount: $previewParticipantsCount, expenses: $expenses, totalExpense: $totalExpense)';
}


}

/// @nodoc
abstract mixin class _$EventDetailsCopyWith<$Res> implements $EventDetailsCopyWith<$Res> {
  factory _$EventDetailsCopyWith(_EventDetails value, $Res Function(_EventDetails) _then) = __$EventDetailsCopyWithImpl;
@override @useResult
$Res call({
 Event event,@JsonKey(name: 'journey_steps') List<EventJourneyStep> journeySteps,@JsonKey(name: 'current_step_id') int? currentStepId,@JsonKey(name: 'current_journey') MinimalJourney? currentJourney, EventCallerParticipation? callerParticipation, List<EventParticipation> previewParticipants, int previewParticipantsCount, List<EventExpense>? expenses, int? totalExpense
});


@override $EventCopyWith<$Res> get event;@override $MinimalJourneyCopyWith<$Res>? get currentJourney;@override $EventCallerParticipationCopyWith<$Res>? get callerParticipation;

}
/// @nodoc
class __$EventDetailsCopyWithImpl<$Res>
    implements _$EventDetailsCopyWith<$Res> {
  __$EventDetailsCopyWithImpl(this._self, this._then);

  final _EventDetails _self;
  final $Res Function(_EventDetails) _then;

/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? event = null,Object? journeySteps = null,Object? currentStepId = freezed,Object? currentJourney = freezed,Object? callerParticipation = freezed,Object? previewParticipants = null,Object? previewParticipantsCount = null,Object? expenses = freezed,Object? totalExpense = freezed,}) {
  return _then(_EventDetails(
event: null == event ? _self.event : event // ignore: cast_nullable_to_non_nullable
as Event,journeySteps: null == journeySteps ? _self._journeySteps : journeySteps // ignore: cast_nullable_to_non_nullable
as List<EventJourneyStep>,currentStepId: freezed == currentStepId ? _self.currentStepId : currentStepId // ignore: cast_nullable_to_non_nullable
as int?,currentJourney: freezed == currentJourney ? _self.currentJourney : currentJourney // ignore: cast_nullable_to_non_nullable
as MinimalJourney?,callerParticipation: freezed == callerParticipation ? _self.callerParticipation : callerParticipation // ignore: cast_nullable_to_non_nullable
as EventCallerParticipation?,previewParticipants: null == previewParticipants ? _self._previewParticipants : previewParticipants // ignore: cast_nullable_to_non_nullable
as List<EventParticipation>,previewParticipantsCount: null == previewParticipantsCount ? _self.previewParticipantsCount : previewParticipantsCount // ignore: cast_nullable_to_non_nullable
as int,expenses: freezed == expenses ? _self._expenses : expenses // ignore: cast_nullable_to_non_nullable
as List<EventExpense>?,totalExpense: freezed == totalExpense ? _self.totalExpense : totalExpense // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EventCopyWith<$Res> get event {
  
  return $EventCopyWith<$Res>(_self.event, (value) {
    return _then(_self.copyWith(event: value));
  });
}/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$MinimalJourneyCopyWith<$Res>? get currentJourney {
    if (_self.currentJourney == null) {
    return null;
  }

  return $MinimalJourneyCopyWith<$Res>(_self.currentJourney!, (value) {
    return _then(_self.copyWith(currentJourney: value));
  });
}/// Create a copy of EventDetails
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EventCallerParticipationCopyWith<$Res>? get callerParticipation {
    if (_self.callerParticipation == null) {
    return null;
  }

  return $EventCallerParticipationCopyWith<$Res>(_self.callerParticipation!, (value) {
    return _then(_self.copyWith(callerParticipation: value));
  });
}
}

// dart format on
