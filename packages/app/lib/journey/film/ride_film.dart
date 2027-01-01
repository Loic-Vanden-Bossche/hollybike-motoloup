import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart' show ColorScheme;

import 'film_map.dart';
import 'film_path.dart';
import 'film_terrain.dart';

typedef FilmMoment = ({double progress, int? shot, double phase});

/// One snapshot for playback and every frame of the exported movie.
typedef FilmBrand = ({String name, String? tagline, Image? logo});
typedef FilmPalette = ({ColorScheme day, ColorScheme night});

class FilmShot {
  const FilmShot({required this.image, this.owner, this.pin});

  final Image image;
  final int? owner;
  // Keep the segment's location as well as time. Two stages can share a
  // progress value at their boundary, and several riders can share a clock.
  final ({double progress, Offset local})? pin;
  double? get stop => pin?.progress;
}

class RideFilm {
  final String revision;
  final String title;
  final String date;
  final List<String> credits;
  final Image? cover;
  final List<Image?> avatars;
  final List<String> stages;
  final List<int?> trackOwners;
  final int participants;
  final FilmPath path;
  final FilmMap? map;
  final FilmTerrain? terrain;
  final List<FilmShot> shots;
  final bool incomplete;
  final FilmBrand? brand;
  final FilmPalette? palette;

  RideFilm({
    required this.revision,
    required this.title,
    required this.date,
    required this.credits,
    this.cover,
    this.avatars = const [],
    this.stages = const [],
    this.trackOwners = const [],
    required this.participants,
    required this.path,
    this.map,
    required this.terrain,
    required this.shots,
    this.incomplete = false,
    this.brand,
    this.palette,
  });

  static const opening = 5;
  static const figures = 5;
  static const fps = 24;
  static const maxPhotos = 10;
  late final int roll = (6 + credits.length ~/ 4).clamp(6, 14);
  // Only cut to street scale where the planned route has actual buildings.
  // A missing district leaves all of its time to the panorama.
  double _span(int index) {
    if (path.legs.isEmpty ||
        path.length < 500 ||
        map == null ||
        map!.districts.length <= index) {
      return 0;
    }
    final district = map!.districts[index];
    if (district.roads.isEmpty || district.buildings.isEmpty) return 0;
    final leg = index == 0 ? path.legs.first : path.legs.last;
    final start = index == 0 ? leg.first.xy : leg.last.xy;
    if (!district.buildings.any(
      (b) =>
          b.ring.isNotEmpty &&
          (b.ring.first - path.local(start)).distance * path.meters < 300,
    )) {
      return 0;
    }
    return math.min(200, leg.last.at * .18) / path.length;
  }

  late final double departure = _span(0);
  late final double arrival = _span(1);
  // Give long rides more screen time without shortening photo stops below
  // two seconds or changing the duration of a short ride or a photo album.
  late final int flight = path.empty
      ? 0
      : math.min(
          16 +
              (path.length / 6000).floor().clamp(0, 10) +
              (departure > 0 ? 4 : 0) +
              (arrival > 0 ? 4 : 0),
          math.max(16, 60 - opening - figures - roll - 2 * shots.length),
        );
  late final int seconds =
      (opening + flight + shots.length * (path.empty ? 5 : 3) + figures + roll)
          .clamp(30, 60);
  late final int recap = seconds - roll - figures;
  late final double _startSeconds = departure > 0
      ? math.min(4, flight * .19)
      : 0;
  late final double _endSeconds = arrival > 0 ? math.min(4, flight * .19) : 0;
  late final double _pace =
      (flight - _startSeconds - _endSeconds) / (1 - departure - arrival);

  // The cut, the route progress and all the photo stops use reciprocal
  // time mappings. Street passes traverse hundreds of metres, not kilometres.
  double timeAt(double p) {
    if (p < departure) return p / departure * _startSeconds;
    if (p > 1 - arrival) return flight - (1 - p) / arrival * _endSeconds;
    return _startSeconds + (p - departure) * _pace;
  }

  // The order stays fixed through hairpins and missing fixes. Keep riders
  // who set off first ahead of the others in the portrait fan.
  late final List<int> portraitOrder = () {
    final order = List.generate(path.riders.length, (i) => i);
    order.sort((a, b) {
      final byTime = path.riders[a].first.at.compareTo(path.riders[b].first.at);
      return byTime == 0 ? a.compareTo(b) : byTime;
    });
    if (path.legs.isNotEmpty &&
        path.legs.first.first.xy.dx < path.legs.last.last.xy.dx) {
      return order.reversed.toList();
    }
    return order;
  }();
  late final double exposure = shots.isEmpty
      ? 0
      : (recap - opening - flight) / shots.length;

  // Slow down over the last half second, then leave each stop gently.
  // The cubic joins the constant-speed portion with the same derivative.
  double _progress(double at, double from, double to) {
    if (flight == 0) return 1;
    final ramp = math.min(.55, (to - from) / 2);
    final edge = math.min(at - from, to - at);
    if (ramp > 0 && edge >= 0 && edge < ramp) {
      final u = edge / ramp;
      final eased = ramp * u * u * (2 - u);
      at = at - from < to - at ? from + eased : to - eased;
    }
    if (at <= 0) return 0;
    if (at >= flight) return 1;
    if (at < _startSeconds) return at / _startSeconds * departure;
    if (at > flight - _endSeconds) {
      return 1 - (flight - at) / _endSeconds * arrival;
    }
    return _pace == 0 ? 1 : departure + (at - _startSeconds) / _pace;
  }

  /// Insert photo pauses at their actual distance along the route. Shots
  /// without a nearby segment form a closing gallery, with no invented pin.
  FilmMoment moment(double time) {
    var elapsed = math.max(0.0, time - opening);
    var previous = 0.0;
    var next = flight.toDouble();
    for (var i = 0; i < shots.length; i++) {
      final progress = shots[i].stop ?? 1.0;
      next = timeAt(progress);
      final since = elapsed - next;
      if (since < 0) break;
      if (since < exposure) {
        return (progress: progress, shot: i, phase: since / exposure);
      }
      elapsed -= exposure;
      previous = next;
      next = flight.toDouble();
    }
    return (
      progress: _progress(elapsed, previous, next),
      shot: null,
      phase: 0.0,
    );
  }

  void dispose() {
    brand?.logo?.dispose();
    cover?.dispose();
    for (final avatar in avatars) {
      avatar?.dispose();
    }
    for (final shot in shots) {
      shot.image.dispose();
    }
  }
}
