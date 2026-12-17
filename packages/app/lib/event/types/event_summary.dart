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

  List<String> get details {
    final duration = Duration(seconds: recordedSeconds ?? 0);
    String km(num meters) =>
        NumberFormat('#,##0.0', 'fr_FR').format(meters / 1000);
    return [
      '$completedRiders avec trajet terminé',
      if (openRecordings > 0) 'Enregistrements ouverts · $openRecordings',
      if (plannedMeters != null) '${km(plannedMeters!)} km prévus',
      if (elevationGainMeters != null) 'D+ ${elevationGainMeters!.round()} m',
      if (recordedMeters != null) '${km(recordedMeters!)} km cumulés',
      if (recordedSeconds != null)
        'Durée cumulée · ${duration.inHours} h ${duration.inMinutes % 60} min ${duration.inSeconds % 60} s',
    ];
  }

  List<String> get finances => [
    if (spent != null) 'Dépenses · ${formatEventMoney(spent!)}',
    if (budget != null && spent != null)
      'Budget · ${formatEventMoney(budget!)} · Solde ${formatEventMoney(budget! - spent!)}',
  ];
}
