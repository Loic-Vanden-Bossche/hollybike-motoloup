import 'dart:math' as math;

import 'package:json_annotation/json_annotation.dart';
import 'package:material_ui/material_ui.dart';

import 'logbook.dart';
import 'rider_atlas.dart';

part 'rider_progress.g.dart';

// The back office imports this same catalogue. Embed it at build time so the
// offline journal and ride recap can still calculate progress synchronously.
@JsonLiteral('../../../assets/ride_map/rider_badges.json', asConst: true)
Map<String, dynamic> get riderCatalogue => _$riderCatalogueJsonLiteral;

enum MedalCategory {
  rides('Balades', Icons.route_rounded),
  atlas('Exploration', Icons.explore_rounded),
  crew('En groupe', Icons.groups_rounded),
  calendar('Calendrier', Icons.calendar_month_rounded),
  garage('Garage', Icons.two_wheeler_rounded);

  const MedalCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum MedalUnit {
  ride('balade'),
  km('km'),
  mode('mode de balade', 'modes de balade'),
  pass('col'),
  department('département'),
  country('pays'),
  rider('compagnon'),
  outing('sortie'),
  trip('sortie à étapes', 'sorties à étapes'),
  month('mois'),
  weekday('jour'),
  year('an'),
  season('saison'),
  bike('moto'),
  photo('photo'),
  maintenance('entrée');

  const MedalUnit(this.name, [this.plural]);
  final String name;
  final String? plural;
  String label(int n) =>
      n <= 1 || name.endsWith('s') || this == km ? name : plural ?? '${name}s';
}

class RiderMedal {
  final MedalCategory category;
  final String series, title, goal;
  final IconData icon;
  final int tier, target;
  final int? count;
  final MedalUnit unit;
  final PlaceKind? place;

  const RiderMedal(
    this.category,
    this.series,
    this.icon,
    this.tier,
    this.title,
    this.goal,
    this.count,
    this.target,
    this.unit, {
    this.place,
  });

  int? get remaining => count == null ? null : math.max(0, target - count!);
  int get xp => riderCatalogue['xpByTier'][tier - 1];
  bool get earned => count != null && count! >= target;
  double get fraction => ((count ?? 0) / target).clamp(0, 1);
}

/// Derived entirely from the current rider's journal. No second XP ledger
/// to synchronise, double-credit on refresh or expose private outings.
class RiderProgress {
  static final levels = List<(int, String)>.unmodifiable([
    for (final level in riderCatalogue['levels'])
      (level['xp'] as int, level['title'] as String),
  ]);

  final List<RiderMedal> medals;
  final Bike? serviceBike;
  final bool pending, partial, localOnly, missingDistance, missingServices;
  RiderProgress._(
    this.medals,
    this.pending,
    this.partial,
    this.localOnly,
    this.missingDistance,
    this.missingServices,
    this.serviceBike,
  );

  RiderMedal? nextFor(RiderMedal medal) {
    if (!medal.earned) return medal;
    return medals
        .where((other) => other.series == medal.series && !other.earned)
        .firstOrNull;
  }

  String? provisional([RiderMedal? medal]) {
    final reasons = [
      if (localOnly)
        'Seules les balades privées de ce téléphone sont disponibles.',
      if (medal == null || medal.place != null) ...[
        if (pending)
          'Les tracés GPS sont en cours d’analyse.'
        else if (partial)
          'Certains tracés GPS sont indisponibles.',
      ],
      if (missingDistance && (medal == null || medal.unit == MedalUnit.km))
        'Seules les distances renseignées sont comptées.',
      if (!localOnly &&
          missingServices &&
          (medal == null || medal.unit == MedalUnit.maintenance))
        'Certaines données d’entretien sont indisponibles.',
    ];
    return reasons.isEmpty ? null : 'Calcul provisoire. ${reasons.join(' ')}';
  }

  late final int unlocked = medals.where((m) => m.earned).length;
  late final int xp = medals
      .where((m) => m.earned)
      .fold<int>(0, (v, m) => v + m.xp);
  late final int level = levels.lastIndexWhere((e) => xp >= e.$1) + 1;
  String get title => levels[level - 1].$2;
  int? get nextXp => level == levels.length ? null : levels[level].$1;
  double get fraction {
    final floor = levels[level - 1].$1;
    return nextXp == null ? 1 : (xp - floor) / (nextXp! - floor);
  }

  RiderMedal? get closest {
    RiderMedal? best;
    for (final medal in medals) {
      if (!medal.earned && medal.fraction > (best?.fraction ?? 0)) best = medal;
    }
    return best;
  }

  /// Compare consecutive groups of selected legs, never the whole interval
  /// between the first and last leg. Another ride can take place in between.
  static List<RiderMedal> earnedOn(
    Logbook book,
    RiderAtlas? atlas,
    Iterable<int> selected,
  ) {
    final ids = selected.toSet();
    final records = book.records;
    final earned = <RiderMedal>[];
    var end = records.length;
    while (end > 0) {
      if (!ids.contains(records[end - 1].id)) {
        end--;
        continue;
      }
      var start = end - 1;
      while (start > 0 && ids.contains(records[start - 1].id)) {
        start--;
      }
      final date = records[start].date;
      final before = RiderProgress.calculate(
        Logbook.history(book, end),
        atlas,
        date,
      );
      final after = RiderProgress.calculate(
        Logbook.history(book, start),
        atlas,
        date,
      );
      final previous = {
        for (final m in before.medals)
          if (m.earned) m.title,
      };
      earned.addAll(
        after.medals.where(
          (m) =>
              m.earned &&
              !previous.contains(m.title) &&
              m.unit != MedalUnit.year &&
              after.provisional(m) == null,
        ),
      );
      end = start;
    }
    return earned;
  }

  factory RiderProgress.calculate(
    Logbook book,
    RiderAtlas? atlas,
    DateTime now, {
    bool localOnly = false,
  }) {
    final records = book.records;
    final byId = {for (final r in records) r.id: r.outing};
    final outings = byId.values.toSet();
    final private = records.where((r) => r.id < 0).map((r) => r.outing).toSet();
    final club = records.where((r) => r.id > 0).map((r) => r.outing).toSet();
    final steps = <int, int>{};
    final bikeIds = book.bikes.map((b) => b.id).toSet();
    final bikeRides = <int, Set<(int?, int?)>>{};
    final bikeDistance = <int, int>{};
    final months = <(int, int)>{}, seasons = <int>{}, weekdays = <int>{};
    for (final r in records) {
      if (r.event case final event?) steps[event] = (steps[event] ?? 0) + 1;
      months.add((r.date.year, r.date.month));
      seasons.add(r.date.month % 12 ~/ 3);
      weekdays.add(r.date.weekday);
      final bike = r.bike;
      if (bike == null || !bikeIds.contains(bike)) continue;
      (bikeRides[bike] ??= {}).add(r.outing);
      bikeDistance[bike] = (bikeDistance[bike] ?? 0) + (r.meters ?? 0);
    }
    int most(Iterable<int> values) => values.fold(0, math.max);

    // Reuse the atlas index, never rescan individual GPS points. Combining
    // legs by event applies to both multi-country trips and return visits.
    final pending = records.isNotEmpty && atlas == null;
    final partial = (atlas?.uncharted ?? 0) > 0;
    final totals = <PlaceKind, int>{};
    final perRide = <PlaceKind, Map<(int?, int?), int>>{};
    int returns = 0;
    if (atlas != null) {
      for (final e in atlas.visits.entries) {
        final rides = {for (final id in e.value) ?byId[id]};
        if (rides.isEmpty) continue;
        final kind = e.key.kind;
        totals[kind] = (totals[kind] ?? 0) + 1;
        if (kind == PlaceKind.pass) returns = math.max(returns, rides.length);
        final counts = perRide[kind] ??= {};
        for (final ride in rides) {
          counts[ride] = (counts[ride] ?? 0) + 1;
        }
      }
    }
    int? geo(int? count) =>
        pending || (partial && atlas!.traces.isEmpty && totals.isEmpty)
        ? null
        : count ?? 0;
    int? best(PlaceKind kind) => geo(most(perRide[kind]?.values ?? const []));

    final medals = <RiderMedal>[];
    int? known(MedalCategory category, int? count) =>
        localOnly &&
            (category == MedalCategory.crew || category == MedalCategory.garage)
        ? null
        : count;
    // Keep an archived bike's history. On a tie prefer the active bike.
    var serviceBike = book.active ?? book.available.firstOrNull;
    for (final bike in book.bikes) {
      if ((bike.services ?? 0) > (serviceBike?.services ?? 0)) {
        serviceBike = bike;
      }
    }
    final missingServices = book.bikes.any((b) => b.services == null);
    final services = serviceBike?.services ?? 0;

    final metrics = <String, (IconData, int?)>{
      'rides': (Icons.flag_rounded, outings.length),
      'distance': (Icons.route_rounded, book.distance() ~/ 1000),
      'privateRides': (Icons.lock_outline_rounded, private.length),
      'modes': (
        Icons.swap_horiz_rounded,
        (private.isEmpty ? 0 : 1) + (club.isEmpty ? 0 : 1),
      ),
      'passes': (Icons.terrain_rounded, geo(totals[PlaceKind.pass])),
      'departments': (Icons.explore_rounded, geo(totals[PlaceKind.department])),
      'countries': (Icons.public_rounded, geo(totals[PlaceKind.country])),
      'passReturns': (Icons.favorite_rounded, geo(returns)),
      'rideDepartments': (Icons.map_rounded, best(PlaceKind.department)),
      'ridePasses': (Icons.landscape_rounded, best(PlaceKind.pass)),
      'rideCountries': (Icons.language_rounded, best(PlaceKind.country)),
      'companions': (Icons.groups_rounded, book.companions),
      'clubRides': (Icons.handshake_rounded, club.length),
      'trips': (
        Icons.alt_route_rounded,
        steps.values.where((n) => n > 1).length,
      ),
      'months': (Icons.calendar_month_rounded, months.length),
      'weekdays': (Icons.today_rounded, weekdays.length),
      'years': (Icons.cake_outlined, book.years(now)),
      'seasons': (Icons.wb_sunny_outlined, seasons.length),
      'bikeRides': (
        Icons.two_wheeler_rounded,
        most(bikeRides.values.map((s) => s.length)),
      ),
      'bikeDistance': (Icons.speed_outlined, most(bikeDistance.values) ~/ 1000),
      'bikes': (Icons.garage_rounded, book.bikes.length),
      'bikePhotos': (
        Icons.photo_camera_outlined,
        book.bikes.where((b) => b.photo?.isNotEmpty == true).length,
      ),
      'maintenance': (
        Icons.build_outlined,
        missingServices && services == 0 ? null : services,
      ),
    };
    for (final series in riderCatalogue['series']) {
      final (icon, count) = metrics[series['metric']]!;
      final category = MedalCategory.values.byName(series['category']);
      final unit = MedalUnit.values.byName(series['unit']);
      final place = series['place'] == null
          ? null
          : PlaceKind.values.byName(series['place']);
      for (final milestone in series['milestones']) {
        medals.add(
          RiderMedal(
            category,
            series['label'],
            icon,
            milestone['tier'],
            milestone['title'],
            milestone['goal'],
            known(category, count),
            milestone['target'],
            unit,
            place: place,
          ),
        );
      }
    }
    return RiderProgress._(
      List.unmodifiable(medals),
      pending,
      partial,
      localOnly,
      records.any((r) => r.meters == null),
      missingServices,
      serviceBike,
    );
  }
}
