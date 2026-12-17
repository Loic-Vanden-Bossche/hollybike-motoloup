import 'package:intl/intl.dart';

String formatEventMoney(int cents) =>
    NumberFormat.simpleCurrency(locale: 'fr_FR').format(cents / 100);

class EventSummary {
  final int participants;
  final int completedRiders;
  final int openRecordings;
  final int steps;
  final int photos;
  final int? plannedMeters;
  final num? elevationGainMeters;
  final num? recordedMeters;
  final int? recordedSeconds;
  final int? spent;
  final int? budget;

  EventSummary.fromJson(Map<String, dynamic> json)
    : participants = json['participants'] as int,
      completedRiders = json['completedRiders'] as int,
      openRecordings = json['openRecordings'] as int,
      steps = json['steps'] as int,
      photos = json['photos'] as int,
      plannedMeters = json['plannedMeters'] as int?,
      elevationGainMeters = json['elevationGainMeters'] as num?,
      recordedMeters = json['recordedMeters'] as num?,
      recordedSeconds = json['recordedSeconds'] as int?,
      spent = json['finances']?['spent'] as int?,
      budget = json['finances']?['budget'] as int?;

  String get registrations =>
      '$participants inscrit${participants > 1 ? "s" : ""}';
  String get route => '$steps étape${steps > 1 ? "s" : ""}';
  String get gallery => '$photos photo${photos > 1 ? "s" : ""}';

  String _distance(num meters) =>
      '${NumberFormat('#,##0.0', 'fr_FR').format(meters / 1000)} km';

  String? get plannedDistance =>
      plannedMeters == null ? null : _distance(plannedMeters!);
  String? get recordedDistance =>
      recordedMeters == null ? null : _distance(recordedMeters!);
  String? get recordedDuration {
    if (recordedSeconds == null) return null;
    final duration = Duration(seconds: recordedSeconds!);
    final seconds = duration.inSeconds % 60;
    return [
      if (duration.inHours > 0) '${duration.inHours} h',
      if (duration.inMinutes > 0) '${duration.inMinutes % 60} min',
      if (seconds != 0 || duration.inSeconds == 0) '$seconds s',
    ].join(' ');
  }

  int? get balance => spent == null || budget == null ? null : budget! - spent!;
}
