import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/roadbook/cycle_places.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/shared/types/position.dart';

import '../event/trip/trip.dart';
import 'tiles.dart';

String accountFolder(SessionKey session) => sha256
    .convert(
      utf8.encode(jsonEncode([session.host, session.email, session.deviceId])),
    )
    .toString();

String place(Position? p) => {
  p?.placeName,
  p?.cityName,
  p?.countyName,
}.whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');

class Pack {
  final Directory dir;
  final Json data;
  Pack(this.dir, this.data);

  int get id => data['event'];
  String? get day => data['day'];
  late final TripPlan? trip = data['trip'] == null
      ? null
      : TripPlan.fromJson(data['trip']);
  bool get rest => day != null && steps.isEmpty;
  int get owner => data['owner'];
  String get title => data['name'];
  DateTime get date => DateTime.fromMillisecondsSinceEpoch(data['date']);
  DateTime get saved => DateTime.fromMillisecondsSinceEpoch(data['saved']);
  List<Json> get steps => (data['steps'] as List).cast<Json>();
  List<Json> get people => (data['people'] as List).cast<Json>();
  List<Json> get stations => (data['stations'] as List).cast<Json>();
  List<Json> get cyclePlaces =>
      (data['cyclePlaces'] as List? ?? const []).cast<Json>();
  List<Json> get rescuePlaces => cyclePlaces
      .where(
        (place) => const {
          'water',
          'workshop',
          'stay',
          'shelter',
          'pump',
          'charging',
        }.contains(place['category']),
      )
      .toList();
  Json get map => data['map'];
  // The host renderer can only request vector tiles in this account's
  // completed download. Never hand it arbitrary paths or the event manifest.
  Map<String, Object> get projectedTiles => {
    'download': dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
    'vectorTiles': {
      for (final entry in (map['files'] as Map).entries)
        if ((entry.key as String).startsWith('v-')) entry.key: entry.value,
    },
  };

  bool stale(EventDetails d) {
    final event = d.event;
    if ((data['activity'] ?? 'moto') != event.activity ||
        event.updatedAt.millisecondsSinceEpoch != data['revision'] ||
        (day == null &&
            event.startDate.millisecondsSinceEpoch != data['date'])) {
      return true;
    }
    if (day != null) {
      final savedDay = trip?.on(day);
      if (savedDay == null || !savedDay.within(event)) return true;
      d = savedDay.forDay(d);
    }
    if (d.journeySteps.isEmpty) {
      return steps.firstOrNull?['route'] != d.currentJourney?.id;
    }
    return steps.length != d.journeySteps.length ||
        steps.indexed.any((pair) {
          final (index, step) = pair;
          final current = d.journeySteps[index];
          return step['id'] != current.id ||
              (step['activity'] ?? 'moto') != current.activity ||
              (step['edition'] ?? 1) != current.workshopVersion ||
              step['route'] != current.journey.id;
        });
  }

  bool get complete => rest
      ? data['group']
      : data['group'] &&
            data['fuel'] &&
            steps.isNotEmpty &&
            steps.every((s) => s['lines'] > 0) &&
            map['vector'] >= 10 &&
            map['terrain'] >= 9 &&
            map['labels'];
  List<String> get missing => [
    if (steps.isEmpty && !rest) 'Itinéraire non renseigné',
    if (steps.any((s) => s['lines'] == 0)) 'Tracé manquant',
    if (steps.isNotEmpty && map['vector'] < 10) 'Fond de carte incomplet',
    if (steps.isNotEmpty && map['terrain'] < 9) 'Relief incomplet',
    if (map['vector'] > 0 && !map['labels']) 'Noms de lieux incomplets',
    if (!data['group']) 'Groupe incomplet',
    if (!data['fuel'] && !rest) 'Ravitaillement indisponible ou incomplet',
  ];
  int get size => data['bytes'];

  Future<List> lines(int index) async {
    if (index < 0 || index >= steps.length || steps[index]['lines'] == 0) {
      return [];
    }
    return jsonDecode(await File('${dir.path}/step-$index').readAsString())
        as List;
  }

  Future<String?> tile(String name) async {
    if (!fileKey.hasMatch(name) || map['files'][name] == null) return null;
    try {
      final bytes = await File('${dir.path}/$name').readAsBytes();
      if (bytes.length == map['files'][name]) return base64Encode(bytes);
    } on IOException {
      return null;
    }
    return null;
  }

  /// Route pickers need the same manifest and track checks, without scanning
  /// thousands of tiles. No tile coverage is advertised in this mode.
  static Future<Pack?> open(Directory dir, {bool routesOnly = false}) async {
    try {
      final file = File('${dir.path}/pack.json');
      final data = jsonDecode(await file.readAsString()) as Json;
      if (data['version'] != 1) return null;
      final pack = Pack(dir, data);
      if (pack.day != null && pack.trip?.on(pack.day) == null ||
          pack.trip != null && pack.trip!.self != pack.owner) {
        return null;
      }
      final sizes = <String, int>{};
      if (routesOnly) {
        pack.data['map'] = <String, dynamic>{
          'vector': 0,
          'terrain': 0,
          'labels': false,
          'files': <String, dynamic>{},
        };
        for (final (i, step) in pack.steps.indexed) {
          if (step['lines'] == 0) continue;
          final path = '${dir.path}/step-$i';
          if (await FileSystemEntity.type(path, followLinks: false) ==
              FileSystemEntityType.file) {
            sizes['step-$i'] = await File(path).length();
          }
        }
      } else {
        await for (final f in dir.list(followLinks: false)) {
          if (f is File) sizes[f.uri.pathSegments.last] = await f.length();
        }
      }
      for (final (i, step) in pack.steps.indexed) {
        if (step['lines'] > 0 &&
            (sizes['step-$i'] == null || sizes['step-$i'] != step['bytes'])) {
          step['lines'] = 0;
        }
      }
      // Keep intact lower zoom levels, but never advertise a missing
      // street or elevation tile as covered after a restart.
      (pack.map['files'] as Json).removeWhere((key, bytes) {
        if (sizes[key] == bytes) return false;
        if (key.startsWith('f-')) {
          pack.map['labels'] = false;
        } else if (fileKey.hasMatch(key)) {
          final layer = key.startsWith('v-') ? 'vector' : 'terrain';
          final zoom = int.parse(key.split('-')[1]);
          pack.map[layer] = math.min(
            pack.map[layer] as int,
            zoom > 7 ? zoom - 1 : 0,
          );
        }
        return true;
      });
      return pack;
    } catch (_) {
      return null;
    }
  }
}

/// Multiple geometries are independent legs. A gap must not acquire either a
/// connecting road or a line of fuel stations across the mountains.
List<List<List<num>>> readTrack(Uint8List bytes) => _offlineTrack(bytes).lines;

({List<List<List<num>>> lines, List? schedule, int seconds, List navigation})
_offlineTrack(Uint8List bytes) {
  var seconds = 0;
  final navigation = <Map?>[];
  List? schedule;
  final lines = <List<List<num>>>[];
  var count = 0;
  void visit(Map shape, [Map? feature]) {
    switch (shape['type']) {
      case 'FeatureCollection':
        for (final f in shape['features']) {
          visit(f);
        }
      case 'Feature':
        if (shape['geometry'] != null) visit(shape['geometry'], shape);
      case 'GeometryCollection':
        for (final g in shape['geometries']) {
          visit(g);
        }
      case 'MultiLineString':
        for (final l in shape['coordinates']) {
          visit({'type': 'LineString', 'coordinates': l});
        }
      case 'LineString':
        final coords = shape['coordinates'] as List;
        if (coords.length < 2) return;
        count += coords.length;
        if (count > 150000 || lines.length >= 300) {
          throw const FormatException();
        }
        final track = jsonDecode(prepareReplay(jsonEncode(feature ?? shape)));
        seconds += stageSeconds(track);
        schedule = track['schedule'];
        navigation.add(track['navigation']);
        final result = track['points'] as List;
        lines.add([for (final List point in result) point.cast<num>()]);
    }
  }

  visit(jsonDecode(utf8.decode(bytes)));
  if (lines.isEmpty) throw const FormatException('Aucun tracé lisible');
  return (
    lines: lines,
    navigation: navigation,
    schedule: lines.length == 1 ? schedule : null,
    seconds: seconds,
  );
}

typedef Endpoint = Future<Json> Function(String path, [Object? payload]);

class PackDownload {
  final Endpoint api;
  final Fetch fetch;
  final Progress report;
  PackDownload(this.api, this.fetch, this.report);

  Future<Pack> build(
    Directory stage,
    EventDetails details, {
    String? day,
  }) async {
    final event = details.event, caller = details.callerParticipation;
    if (caller == null ||
        ![
          EventStatusState.now,
          EventStatusState.scheduled,
        ].contains(event.status)) {
      throw const FormatException('Sortie indisponible');
    }
    TripPlan? trip;
    if (day != null || multiDay(event)) {
      trip = TripPlan.fromJson(await api('/events/${event.id}/trip'));
      if (trip.self != caller.userId ||
          trip.days
              .where((d) => day == null || d.date == day)
              .any(
                (d) =>
                    !d.within(event) ||
                    d.routes(details).length != d.steps.length,
              )) {
        throw const FormatException('Vérifiez les dates du programme.');
      }
    }
    final selected = trip?.on(day);
    if (day != null && selected == null) {
      throw const FormatException('Journée introuvable.');
    }
    final base = selected?.start ?? event.startDate;
    await stage.create(recursive: true);
    // Each day starts its own roadbook clock, including in the full trip copy.
    final elapsed = <String?, int>{};
    final unknown = <String?>{};
    final steps = <Json>[], all = <List<List<num>>>[];
    final motorLines = <List<List<num>>>[];
    final ordered = selected?.routes(details) ?? [...details.journeySteps]
      ..sort((a, b) => a.position.compareTo(b.position));
    final routes = ordered
        .map<({int? id, MinimalJourney journey, String? name})>(
          (s) => (id: s.id, journey: s.journey, name: s.name),
        )
        .toList();
    if (selected == null && routes.isEmpty && details.currentJourney != null) {
      routes.add((
        id: details.currentStepId,
        journey: details.currentJourney!,
        name: event.name,
      ));
    }
    var bytes = 0;
    for (final (i, route) in routes.indexed) {
      report(
        'Étape ${i + 1} sur ${routes.length}',
        .04 + .17 * i / routes.length,
      );
      final j = route.journey;
      final scheduled = route.id == null ? null : trip?.forStep(route.id!);
      final key = scheduled?.date;
      final before =
          elapsed[key] ??
          (scheduled?.start ?? event.startDate).difference(base).inSeconds;
      final participation = caller.stepJourneys
          .where((s) => s.stepId == route.id)
          .firstOrNull;
      final step = <String, dynamic>{
        'id': route.id,
        'activity': ordered.elementAtOrNull(i)?.activity ?? event.activity,
        'day': ?key,
        'route': j.id,
        'edition': ordered.elementAtOrNull(i)?.workshopVersion ?? 1,
        'name': route.name?.trim().isNotEmpty == true
            ? route.name
            : 'Étape ${i + 1}',
        'from': place(j.start),
        'to': place(j.end),
        'meters': j.totalDistance,
        'lines': 0,
        'locked': route.id == null
            ? caller.journey != null || caller.hasRecordedPositions
            : participation?.journey != null ||
                  participation?.hasRecordedPositions == true,
      };
      steps.add(step);
      if (j.file == null) {
        unknown.add(key);
        continue;
      }
      try {
        final raw = await fetch(Uri.parse(j.file!), 16000000);
        final track = await compute(_offlineTrack, raw);
        final lines = track.lines;
        if (!unknown.contains(key) && track.schedule != null) {
          step['schedule'] = stageSchedule(
            track.schedule,
            ordered.elementAtOrNull(i)?.pauses,
          );
          step['offset'] = before;
        }
        elapsed[key] =
            before +
            (step['schedule'] == null
                ? track.seconds
                : (step['schedule'].last['departure'] as int));
        if (track.navigation.any((m) => m != null)) {
          step['navigation'] = track.navigation;
        }
        final compact = jsonEncode(lines);
        if (bytes + compact.length > 24000000) throw const FormatException();
        await File('${stage.path}/step-$i').writeAsString(compact);
        step['bytes'] = compact.length;
        bytes += compact.length;
        step['lines'] = lines.length;
        step['meters'] ??= lines
            .fold<double>(0, (n, line) => n + line.last[2])
            .round();
        all.addAll(lines);
        if (step['activity'] == 'moto') motorLines.addAll(lines);
      } catch (_) {
        unknown.add(key);
        report('Tracé indisponible', .21);
      }
    }
    report('Participants', .23);
    final people = <Json>[];
    bool group = false;
    try {
      final result = RideGroup.fromJson(await api('/events/${event.id}/group'));
      if (result.self != caller.userId) throw const FormatException();
      for (final m in result.members) {
        people.add({
          'name': m.name,
          'role': m.role,
          'pace': ridePaces[m.pace],
          'organizer': m.organizer,
        });
      }
      group = people.isNotEmpty;
    } catch (_) {
      for (final p in details.previewParticipants) {
        people.add({
          'name': p.user.username,
          'role': 'Participant',
          'organizer': p.user.id == event.owner.id,
        });
      }
    }
    final cycle =
        steps.any((s) => s['activity'] != 'moto') ||
        (steps.isEmpty && event.activity != 'moto');
    final motor =
        steps.any((s) => s['activity'] == 'moto') ||
        (steps.isEmpty && event.activity == 'moto');
    List<Json>? places;
    if (cycle || motor) {
      report('Points de ravitaillement et de repli', .25);
      try {
        places = await fetchCyclePlaces(api);
      } catch (_) {
        places = null;
      }
    }
    if (motor) report('Stations et derniers prix', .26);
    final stations = <int, Json>{};
    int? fetched;
    final centers = <List<double>>[];
    for (final line in motorLines) {
      // Split long tracks to retain even coverage through the last kilometre.
      for (int start = 0; start < line.length - 1;) {
        int end = start + 1;
        while (end + 1 < line.length &&
            line[end][2] - line[start][2] < 600000) {
          end++;
        }
        final part = [
          for (final p in line.sublist(start, end + 1))
            [p[0], p[1], p[2] - line[start][2]],
        ];
        centers.addAll(FuelRepository.samples(part));
        start = end;
      }
    }
    final start = routes.firstOrNull?.journey.start;
    if (motor && centers.isEmpty && start != null) {
      centers.add([start.longitude, start.latitude]);
    }
    bool fuel =
        (!motor || centers.isNotEmpty && centers.length <= 640) &&
        (!cycle || places != null);
    for (int i = 0; i < math.min(centers.length, 640); i += 64) {
      try {
        final result = await api('/fuel/stations', {
          'centers': centers.skip(i).take(64).toList(),
        });
        fetched = math.min(
          fetched ?? result['fetchedAt'] as int,
          result['fetchedAt'] as int,
        );
        for (final Json station in result['stations']) {
          stations[station['id']] = station;
        }
      } catch (_) {
        fuel = false;
      }
      report('Stations et derniers prix', .29);
    }
    Json map = {
      'vector': 0,
      'terrain': 0,
      'labels': false,
      'files': <String, int>{},
    };
    if (all.isNotEmpty) {
      try {
        map = await TilePack(fetch, stage, report).save(all);
      } catch (_) {
        report('Fond indisponible', .98);
      }
    }
    report('Vérification', .99);
    for (final int n in map['files'].values) {
      bytes += n;
    }
    final data = <String, dynamic>{
      'version': 1,
      'event': event.id,
      'activity': event.activity,
      'cyclePlaces': ?places,
      'owner': caller.userId,
      'name': selected == null
          ? event.name
          : '${event.name} · ${selected.title}',
      'date': base.millisecondsSinceEpoch,
      'day': ?day,
      'trip': ?trip?.snapshot(day),
      'revision': event.updatedAt.millisecondsSinceEpoch,
      'end': (selected?.finish ?? event.endDate)?.millisecondsSinceEpoch,
      'description': event.description,
      'organizer': event.owner.username,
      'steps': steps,
      'group': group,
      'people': people,
      'stations': stations.values.toList(),
      'fuel': fuel,
      'prices': fetched,
      'saved': DateTime.now().millisecondsSinceEpoch,
      'map': map,
      'bytes': bytes,
    };
    data['bytes'] = bytes + utf8.encode(jsonEncode(data)).length;
    await File('${stage.path}/pack.json')
        .writeAsString(jsonEncode(data), flush: true);
    return (await Pack.open(stage))!;
  }
}
