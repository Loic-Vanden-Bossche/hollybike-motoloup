import 'dart:math' as math;
import 'dart:ui';

import 'film_path.dart';
import 'film_terrain.dart';

typedef FilmMoment = ({double progress, int? shot, double phase});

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
  final FilmTerrain? terrain;
  final List<FilmShot> shots;
  final bool incomplete;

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
    required this.terrain,
    required this.shots,
    this.incomplete = false,
  });

  static const opening = 5;
  static const figures = 5;
  static const fps = 24;
  static const maxPhotos = 10;
  late final int roll = (6 + credits.length ~/ 4).clamp(6, 14);
  late final int flight = path.empty ? 0 : 16;
  late final int seconds =
      (opening + flight + shots.length * (path.empty ? 5 : 3) + figures + roll)
          .clamp(30, 60);
  late final int recap = seconds - roll - figures;
  late final double exposure = shots.isEmpty
      ? 0
      : (recap - opening - flight) / shots.length;

  /// Insert photo pauses at their actual distance along the route. Shots
  /// without a nearby segment form a closing gallery, with no invented pin.
  FilmMoment moment(double time) {
    var elapsed = math.max(0.0, time - opening);
    for (var i = 0; i < shots.length; i++) {
      final progress = shots[i].stop ?? 1.0;
      final since = elapsed - progress * flight;
      if (since < 0) break;
      if (since < exposure) {
        return (progress: progress, shot: i, phase: since / exposure);
      }
      elapsed -= exposure;
    }
    return (
      progress: flight == 0 ? 1.0 : (elapsed / flight).clamp(0.0, 1.0),
      shot: null,
      phase: 0.0,
    );
  }

  void dispose() {
    cover?.dispose();
    for (final avatar in avatars) {
      avatar?.dispose();
    }
    for (final shot in shots) {
      shot.image.dispose();
    }
  }
}
