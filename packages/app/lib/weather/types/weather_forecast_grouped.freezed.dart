// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'weather_forecast_grouped.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$WeatherForecastGrouped {

 List<DailyWeatherGrouped> get dailyWeather;
/// Create a copy of WeatherForecastGrouped
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WeatherForecastGroupedCopyWith<WeatherForecastGrouped> get copyWith => _$WeatherForecastGroupedCopyWithImpl<WeatherForecastGrouped>(this as WeatherForecastGrouped, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as WeatherForecastGrouped;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WeatherForecastGrouped&&const DeepCollectionEquality().equals(other.dailyWeather, _this.dailyWeather));
}


@override
int get hashCode {
  final _this = this as WeatherForecastGrouped;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.dailyWeather));
}

@override
String toString() {
  final _this = this as WeatherForecastGrouped;
  return 'WeatherForecastGrouped(dailyWeather: ${_this.dailyWeather})';
}


}

/// @nodoc
abstract mixin class $WeatherForecastGroupedCopyWith<$Res>  {
  factory $WeatherForecastGroupedCopyWith(WeatherForecastGrouped value, $Res Function(WeatherForecastGrouped) _then) = _$WeatherForecastGroupedCopyWithImpl;
@useResult
$Res call({
 List<DailyWeatherGrouped> dailyWeather
});




}
/// @nodoc
class _$WeatherForecastGroupedCopyWithImpl<$Res>
    implements $WeatherForecastGroupedCopyWith<$Res> {
  _$WeatherForecastGroupedCopyWithImpl(this._self, this._then);

  final WeatherForecastGrouped _self;
  final $Res Function(WeatherForecastGrouped) _then;

/// Create a copy of WeatherForecastGrouped
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? dailyWeather = null,}) {
  return _then(WeatherForecastGrouped(
dailyWeather: null == dailyWeather ? _self.dailyWeather : dailyWeather // ignore: cast_nullable_to_non_nullable
as List<DailyWeatherGrouped>,
  ));
}

}


/// Adds pattern-matching-related methods to [WeatherForecastGrouped].
extension WeatherForecastGroupedPatterns on WeatherForecastGrouped {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WeatherForecastGrouped value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WeatherForecastGrouped() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WeatherForecastGrouped value)  $default,){
final _that = this;
switch (_that) {
case _WeatherForecastGrouped():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WeatherForecastGrouped value)?  $default,){
final _that = this;
switch (_that) {
case _WeatherForecastGrouped() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<DailyWeatherGrouped> dailyWeather)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WeatherForecastGrouped() when $default != null:
return $default(_that.dailyWeather);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<DailyWeatherGrouped> dailyWeather)  $default,) {final _that = this;
switch (_that) {
case _WeatherForecastGrouped():
return $default(_that.dailyWeather);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<DailyWeatherGrouped> dailyWeather)?  $default,) {final _that = this;
switch (_that) {
case _WeatherForecastGrouped() when $default != null:
return $default(_that.dailyWeather);case _:
  return null;

}
}

}

/// @nodoc


class _WeatherForecastGrouped implements WeatherForecastGrouped {
  const _WeatherForecastGrouped({required  List<DailyWeatherGrouped> dailyWeather}): _dailyWeather = dailyWeather;
  

 final  List<DailyWeatherGrouped> _dailyWeather;
@override List<DailyWeatherGrouped> get dailyWeather {
  if (_dailyWeather is EqualUnmodifiableListView) return _dailyWeather;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_dailyWeather);
}


/// Create a copy of WeatherForecastGrouped
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WeatherForecastGroupedCopyWith<_WeatherForecastGrouped> get copyWith => __$WeatherForecastGroupedCopyWithImpl<_WeatherForecastGrouped>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _WeatherForecastGrouped&&const DeepCollectionEquality().equals(other.dailyWeather, _dailyWeather));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_dailyWeather));
}

@override
String toString() {
    return 'WeatherForecastGrouped(dailyWeather: $dailyWeather)';
}


}

/// @nodoc
abstract mixin class _$WeatherForecastGroupedCopyWith<$Res> implements $WeatherForecastGroupedCopyWith<$Res> {
  factory _$WeatherForecastGroupedCopyWith(_WeatherForecastGrouped value, $Res Function(_WeatherForecastGrouped) _then) = __$WeatherForecastGroupedCopyWithImpl;
@override @useResult
$Res call({
 List<DailyWeatherGrouped> dailyWeather
});




}
/// @nodoc
class __$WeatherForecastGroupedCopyWithImpl<$Res>
    implements _$WeatherForecastGroupedCopyWith<$Res> {
  __$WeatherForecastGroupedCopyWithImpl(this._self, this._then);

  final _WeatherForecastGrouped _self;
  final $Res Function(_WeatherForecastGrouped) _then;

/// Create a copy of WeatherForecastGrouped
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? dailyWeather = null,}) {
  return _then(_WeatherForecastGrouped(
dailyWeather: null == dailyWeather ? _self._dailyWeather : dailyWeather // ignore: cast_nullable_to_non_nullable
as List<DailyWeatherGrouped>,
  ));
}


}

/// @nodoc
mixin _$DailyWeatherGrouped {

 String get date; String get maxTemperature; String get minTemperature; WeatherCondition get weatherCondition; List<HourlyWeather> get hourlyWeather;
/// Create a copy of DailyWeatherGrouped
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DailyWeatherGroupedCopyWith<DailyWeatherGrouped> get copyWith => _$DailyWeatherGroupedCopyWithImpl<DailyWeatherGrouped>(this as DailyWeatherGrouped, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as DailyWeatherGrouped;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DailyWeatherGrouped&&(identical(other.date, _this.date) || other.date == _this.date)&&(identical(other.maxTemperature, _this.maxTemperature) || other.maxTemperature == _this.maxTemperature)&&(identical(other.minTemperature, _this.minTemperature) || other.minTemperature == _this.minTemperature)&&(identical(other.weatherCondition, _this.weatherCondition) || other.weatherCondition == _this.weatherCondition)&&const DeepCollectionEquality().equals(other.hourlyWeather, _this.hourlyWeather));
}


@override
int get hashCode {
  final _this = this as DailyWeatherGrouped;
  return Object.hash(runtimeType,_this.date,_this.maxTemperature,_this.minTemperature,_this.weatherCondition,const DeepCollectionEquality().hash(_this.hourlyWeather));
}

@override
String toString() {
  final _this = this as DailyWeatherGrouped;
  return 'DailyWeatherGrouped(date: ${_this.date}, maxTemperature: ${_this.maxTemperature}, minTemperature: ${_this.minTemperature}, weatherCondition: ${_this.weatherCondition}, hourlyWeather: ${_this.hourlyWeather})';
}


}

/// @nodoc
abstract mixin class $DailyWeatherGroupedCopyWith<$Res>  {
  factory $DailyWeatherGroupedCopyWith(DailyWeatherGrouped value, $Res Function(DailyWeatherGrouped) _then) = _$DailyWeatherGroupedCopyWithImpl;
@useResult
$Res call({
 String date, String maxTemperature, String minTemperature, WeatherCondition weatherCondition, List<HourlyWeather> hourlyWeather
});




}
/// @nodoc
class _$DailyWeatherGroupedCopyWithImpl<$Res>
    implements $DailyWeatherGroupedCopyWith<$Res> {
  _$DailyWeatherGroupedCopyWithImpl(this._self, this._then);

  final DailyWeatherGrouped _self;
  final $Res Function(DailyWeatherGrouped) _then;

/// Create a copy of DailyWeatherGrouped
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? date = null,Object? maxTemperature = null,Object? minTemperature = null,Object? weatherCondition = null,Object? hourlyWeather = null,}) {
  return _then(DailyWeatherGrouped(
date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String,maxTemperature: null == maxTemperature ? _self.maxTemperature : maxTemperature // ignore: cast_nullable_to_non_nullable
as String,minTemperature: null == minTemperature ? _self.minTemperature : minTemperature // ignore: cast_nullable_to_non_nullable
as String,weatherCondition: null == weatherCondition ? _self.weatherCondition : weatherCondition // ignore: cast_nullable_to_non_nullable
as WeatherCondition,hourlyWeather: null == hourlyWeather ? _self.hourlyWeather : hourlyWeather // ignore: cast_nullable_to_non_nullable
as List<HourlyWeather>,
  ));
}

}


/// Adds pattern-matching-related methods to [DailyWeatherGrouped].
extension DailyWeatherGroupedPatterns on DailyWeatherGrouped {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DailyWeatherGrouped value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DailyWeatherGrouped() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DailyWeatherGrouped value)  $default,){
final _that = this;
switch (_that) {
case _DailyWeatherGrouped():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DailyWeatherGrouped value)?  $default,){
final _that = this;
switch (_that) {
case _DailyWeatherGrouped() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String date,  String maxTemperature,  String minTemperature,  WeatherCondition weatherCondition,  List<HourlyWeather> hourlyWeather)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DailyWeatherGrouped() when $default != null:
return $default(_that.date,_that.maxTemperature,_that.minTemperature,_that.weatherCondition,_that.hourlyWeather);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String date,  String maxTemperature,  String minTemperature,  WeatherCondition weatherCondition,  List<HourlyWeather> hourlyWeather)  $default,) {final _that = this;
switch (_that) {
case _DailyWeatherGrouped():
return $default(_that.date,_that.maxTemperature,_that.minTemperature,_that.weatherCondition,_that.hourlyWeather);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String date,  String maxTemperature,  String minTemperature,  WeatherCondition weatherCondition,  List<HourlyWeather> hourlyWeather)?  $default,) {final _that = this;
switch (_that) {
case _DailyWeatherGrouped() when $default != null:
return $default(_that.date,_that.maxTemperature,_that.minTemperature,_that.weatherCondition,_that.hourlyWeather);case _:
  return null;

}
}

}

/// @nodoc


class _DailyWeatherGrouped implements DailyWeatherGrouped {
  const _DailyWeatherGrouped({required this.date, required this.maxTemperature, required this.minTemperature, required this.weatherCondition, required  List<HourlyWeather> hourlyWeather}): _hourlyWeather = hourlyWeather;
  

@override final  String date;
@override final  String maxTemperature;
@override final  String minTemperature;
@override final  WeatherCondition weatherCondition;
 final  List<HourlyWeather> _hourlyWeather;
@override List<HourlyWeather> get hourlyWeather {
  if (_hourlyWeather is EqualUnmodifiableListView) return _hourlyWeather;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_hourlyWeather);
}


/// Create a copy of DailyWeatherGrouped
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DailyWeatherGroupedCopyWith<_DailyWeatherGrouped> get copyWith => __$DailyWeatherGroupedCopyWithImpl<_DailyWeatherGrouped>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _DailyWeatherGrouped&&(identical(other.date, date) || other.date == date)&&(identical(other.maxTemperature, maxTemperature) || other.maxTemperature == maxTemperature)&&(identical(other.minTemperature, minTemperature) || other.minTemperature == minTemperature)&&(identical(other.weatherCondition, weatherCondition) || other.weatherCondition == weatherCondition)&&const DeepCollectionEquality().equals(other.hourlyWeather, _hourlyWeather));
}


@override
int get hashCode {
    return Object.hash(runtimeType,date,maxTemperature,minTemperature,weatherCondition,const DeepCollectionEquality().hash(_hourlyWeather));
}

@override
String toString() {
    return 'DailyWeatherGrouped(date: $date, maxTemperature: $maxTemperature, minTemperature: $minTemperature, weatherCondition: $weatherCondition, hourlyWeather: $hourlyWeather)';
}


}

/// @nodoc
abstract mixin class _$DailyWeatherGroupedCopyWith<$Res> implements $DailyWeatherGroupedCopyWith<$Res> {
  factory _$DailyWeatherGroupedCopyWith(_DailyWeatherGrouped value, $Res Function(_DailyWeatherGrouped) _then) = __$DailyWeatherGroupedCopyWithImpl;
@override @useResult
$Res call({
 String date, String maxTemperature, String minTemperature, WeatherCondition weatherCondition, List<HourlyWeather> hourlyWeather
});




}
/// @nodoc
class __$DailyWeatherGroupedCopyWithImpl<$Res>
    implements _$DailyWeatherGroupedCopyWith<$Res> {
  __$DailyWeatherGroupedCopyWithImpl(this._self, this._then);

  final _DailyWeatherGrouped _self;
  final $Res Function(_DailyWeatherGrouped) _then;

/// Create a copy of DailyWeatherGrouped
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? date = null,Object? maxTemperature = null,Object? minTemperature = null,Object? weatherCondition = null,Object? hourlyWeather = null,}) {
  return _then(_DailyWeatherGrouped(
date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String,maxTemperature: null == maxTemperature ? _self.maxTemperature : maxTemperature // ignore: cast_nullable_to_non_nullable
as String,minTemperature: null == minTemperature ? _self.minTemperature : minTemperature // ignore: cast_nullable_to_non_nullable
as String,weatherCondition: null == weatherCondition ? _self.weatherCondition : weatherCondition // ignore: cast_nullable_to_non_nullable
as WeatherCondition,hourlyWeather: null == hourlyWeather ? _self._hourlyWeather : hourlyWeather // ignore: cast_nullable_to_non_nullable
as List<HourlyWeather>,
  ));
}


}

/// @nodoc
mixin _$HourlyWeather {

 String get time; DateTime get rawTime; String get temperature; WeatherCondition get weatherCondition; bool get isDay;
/// Create a copy of HourlyWeather
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HourlyWeatherCopyWith<HourlyWeather> get copyWith => _$HourlyWeatherCopyWithImpl<HourlyWeather>(this as HourlyWeather, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as HourlyWeather;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is HourlyWeather&&(identical(other.time, _this.time) || other.time == _this.time)&&(identical(other.rawTime, _this.rawTime) || other.rawTime == _this.rawTime)&&(identical(other.temperature, _this.temperature) || other.temperature == _this.temperature)&&(identical(other.weatherCondition, _this.weatherCondition) || other.weatherCondition == _this.weatherCondition)&&(identical(other.isDay, _this.isDay) || other.isDay == _this.isDay));
}


@override
int get hashCode {
  final _this = this as HourlyWeather;
  return Object.hash(runtimeType,_this.time,_this.rawTime,_this.temperature,_this.weatherCondition,_this.isDay);
}

@override
String toString() {
  final _this = this as HourlyWeather;
  return 'HourlyWeather(time: ${_this.time}, rawTime: ${_this.rawTime}, temperature: ${_this.temperature}, weatherCondition: ${_this.weatherCondition}, isDay: ${_this.isDay})';
}


}

/// @nodoc
abstract mixin class $HourlyWeatherCopyWith<$Res>  {
  factory $HourlyWeatherCopyWith(HourlyWeather value, $Res Function(HourlyWeather) _then) = _$HourlyWeatherCopyWithImpl;
@useResult
$Res call({
 String time, DateTime rawTime, String temperature, WeatherCondition weatherCondition, bool isDay
});




}
/// @nodoc
class _$HourlyWeatherCopyWithImpl<$Res>
    implements $HourlyWeatherCopyWith<$Res> {
  _$HourlyWeatherCopyWithImpl(this._self, this._then);

  final HourlyWeather _self;
  final $Res Function(HourlyWeather) _then;

/// Create a copy of HourlyWeather
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? time = null,Object? rawTime = null,Object? temperature = null,Object? weatherCondition = null,Object? isDay = null,}) {
  return _then(HourlyWeather(
time: null == time ? _self.time : time // ignore: cast_nullable_to_non_nullable
as String,rawTime: null == rawTime ? _self.rawTime : rawTime // ignore: cast_nullable_to_non_nullable
as DateTime,temperature: null == temperature ? _self.temperature : temperature // ignore: cast_nullable_to_non_nullable
as String,weatherCondition: null == weatherCondition ? _self.weatherCondition : weatherCondition // ignore: cast_nullable_to_non_nullable
as WeatherCondition,isDay: null == isDay ? _self.isDay : isDay // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [HourlyWeather].
extension HourlyWeatherPatterns on HourlyWeather {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _HourlyWeather value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _HourlyWeather() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _HourlyWeather value)  $default,){
final _that = this;
switch (_that) {
case _HourlyWeather():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _HourlyWeather value)?  $default,){
final _that = this;
switch (_that) {
case _HourlyWeather() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String time,  DateTime rawTime,  String temperature,  WeatherCondition weatherCondition,  bool isDay)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _HourlyWeather() when $default != null:
return $default(_that.time,_that.rawTime,_that.temperature,_that.weatherCondition,_that.isDay);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String time,  DateTime rawTime,  String temperature,  WeatherCondition weatherCondition,  bool isDay)  $default,) {final _that = this;
switch (_that) {
case _HourlyWeather():
return $default(_that.time,_that.rawTime,_that.temperature,_that.weatherCondition,_that.isDay);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String time,  DateTime rawTime,  String temperature,  WeatherCondition weatherCondition,  bool isDay)?  $default,) {final _that = this;
switch (_that) {
case _HourlyWeather() when $default != null:
return $default(_that.time,_that.rawTime,_that.temperature,_that.weatherCondition,_that.isDay);case _:
  return null;

}
}

}

/// @nodoc


class _HourlyWeather implements HourlyWeather {
  const _HourlyWeather({required this.time, required this.rawTime, required this.temperature, required this.weatherCondition, required this.isDay});
  

@override final  String time;
@override final  DateTime rawTime;
@override final  String temperature;
@override final  WeatherCondition weatherCondition;
@override final  bool isDay;

/// Create a copy of HourlyWeather
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$HourlyWeatherCopyWith<_HourlyWeather> get copyWith => __$HourlyWeatherCopyWithImpl<_HourlyWeather>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _HourlyWeather&&(identical(other.time, time) || other.time == time)&&(identical(other.rawTime, rawTime) || other.rawTime == rawTime)&&(identical(other.temperature, temperature) || other.temperature == temperature)&&(identical(other.weatherCondition, weatherCondition) || other.weatherCondition == weatherCondition)&&(identical(other.isDay, isDay) || other.isDay == isDay));
}


@override
int get hashCode {
    return Object.hash(runtimeType,time,rawTime,temperature,weatherCondition,isDay);
}

@override
String toString() {
    return 'HourlyWeather(time: $time, rawTime: $rawTime, temperature: $temperature, weatherCondition: $weatherCondition, isDay: $isDay)';
}


}

/// @nodoc
abstract mixin class _$HourlyWeatherCopyWith<$Res> implements $HourlyWeatherCopyWith<$Res> {
  factory _$HourlyWeatherCopyWith(_HourlyWeather value, $Res Function(_HourlyWeather) _then) = __$HourlyWeatherCopyWithImpl;
@override @useResult
$Res call({
 String time, DateTime rawTime, String temperature, WeatherCondition weatherCondition, bool isDay
});




}
/// @nodoc
class __$HourlyWeatherCopyWithImpl<$Res>
    implements _$HourlyWeatherCopyWith<$Res> {
  __$HourlyWeatherCopyWithImpl(this._self, this._then);

  final _HourlyWeather _self;
  final $Res Function(_HourlyWeather) _then;

/// Create a copy of HourlyWeather
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? time = null,Object? rawTime = null,Object? temperature = null,Object? weatherCondition = null,Object? isDay = null,}) {
  return _then(_HourlyWeather(
time: null == time ? _self.time : time // ignore: cast_nullable_to_non_nullable
as String,rawTime: null == rawTime ? _self.rawTime : rawTime // ignore: cast_nullable_to_non_nullable
as DateTime,temperature: null == temperature ? _self.temperature : temperature // ignore: cast_nullable_to_non_nullable
as String,weatherCondition: null == weatherCondition ? _self.weatherCondition : weatherCondition // ignore: cast_nullable_to_non_nullable
as WeatherCondition,isDay: null == isDay ? _self.isDay : isDay // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
