/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:hollybike/event/bloc/photo_upload.dart';
import 'package:material_ui/material_ui.dart';

import '../../types/event_form_data.dart';

@immutable
abstract class EventDetailsEvent {}

class SubscribeToEvent extends EventDetailsEvent {
  final bool waitForRefresh;
  SubscribeToEvent({this.waitForRefresh = false});
}

class LoadEventDetails extends EventDetailsEvent {
  LoadEventDetails();
}

class PublishEvent extends EventDetailsEvent {
  PublishEvent();
}

class GetEventParticipationsPreviewData extends EventDetailsEvent {
  GetEventParticipationsPreviewData();
}

class JoinEvent extends EventDetailsEvent {
  final int? pilot, offer;
  JoinEvent({this.pilot, this.offer});
}

class LeaveEvent extends EventDetailsEvent {
  final bool sharingStopped, recordingPaused;
  LeaveEvent({this.sharingStopped = false, this.recordingPaused = false});

  String get gpsStatus => sharingStopped
      ? 'Partage arrêté sur ce téléphone.\n'
      : recordingPaused
      ? 'Enregistrement en pause.\n'
      : '';
}

class CancelEvent extends EventDetailsEvent {
  CancelEvent();
}

class FinishEvent extends EventDetailsEvent {
  FinishEvent();
}

class DeleteEvent extends EventDetailsEvent {
  DeleteEvent();
}

class EditEvent extends EventDetailsEvent {
  final EventFormData formData;

  EditEvent({required this.formData});
}

class TerminateUserJourney extends EventDetailsEvent {
  final int? stepId;

  TerminateUserJourney({this.stepId});
}

class ResetUserJourney extends EventDetailsEvent {
  final int? stepId;

  ResetUserJourney({this.stepId});
}

class EventStarted extends EventDetailsEvent {
  EventStarted();
}

class UploadEventImage extends EventDetailsEvent with PhotoUpload {
  final File imageFile;

  UploadEventImage({required this.imageFile});
}
