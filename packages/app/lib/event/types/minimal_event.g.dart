// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'minimal_event.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_MinimalEvent _$MinimalEventFromJson(Map<String, dynamic> json) =>
    _MinimalEvent(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      owner: MinimalUser.fromJson(json['owner'] as Map<String, dynamic>),
      status: $enumDecode(_$EventStatusStateEnumMap, json['status']),
      startDate: DateTime.parse(json['start_date_time'] as String),
      endDate: json['end_date_time'] == null
          ? null
          : DateTime.parse(json['end_date_time'] as String),
      createdAt: DateTime.parse(json['create_date_time'] as String),
      updatedAt: DateTime.parse(json['update_date_time'] as String),
      description: json['description'] as String?,
      image: json['image'] as String?,
      imageKey: json['image_key'] as String?,
      budget: (json['budget'] as num?)?.toInt(),
      participantsCount: (json['participants_count'] as num?)?.toInt() ?? 0,
      distance: (json['distance'] as num?)?.toInt(),
      activity: json['activity'] as String? ?? 'moto',
      sectionId: (json['sectionId'] as num?)?.toInt(),
      registration: $enumDecodeNullable(
        _$EventRegistrationEnumMap,
        json['caller_registration'],
        unknownValue: JsonKey.nullForUndefinedEnumValue,
      ),
      offerDeadline: (json['offer_deadline'] as num?)?.toInt(),
    );

Map<String, dynamic> _$MinimalEventToJson(_MinimalEvent instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'owner': instance.owner,
      'status': _$EventStatusStateEnumMap[instance.status]!,
      'start_date_time': instance.startDate.toIso8601String(),
      'end_date_time': instance.endDate?.toIso8601String(),
      'create_date_time': instance.createdAt.toIso8601String(),
      'update_date_time': instance.updatedAt.toIso8601String(),
      'description': instance.description,
      'image': instance.image,
      'image_key': instance.imageKey,
      'budget': instance.budget,
      'participants_count': instance.participantsCount,
      'distance': instance.distance,
      'activity': instance.activity,
      'sectionId': instance.sectionId,
      'caller_registration': _$EventRegistrationEnumMap[instance.registration],
      'offer_deadline': instance.offerDeadline,
    };

const _$EventStatusStateEnumMap = {
  EventStatusState.pending: 'Pending',
  EventStatusState.scheduled: 'Scheduled',
  EventStatusState.canceled: 'Cancelled',
  EventStatusState.finished: 'Finished',
  EventStatusState.now: 'Now',
};

const _$EventRegistrationEnumMap = {
  EventRegistration.joined: 'joined',
  EventRegistration.waiting: 'waiting',
  EventRegistration.offered: 'offered',
};
