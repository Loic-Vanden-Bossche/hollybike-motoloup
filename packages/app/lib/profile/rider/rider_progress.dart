import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'logbook.dart';
import 'rider_atlas.dart';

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
  int get xp => const [25, 50, 100, 150][tier - 1];
  bool get earned => count != null && count! >= target;
  double get fraction => ((count ?? 0) / target).clamp(0, 1);
}

/// Derived entirely from the current rider's journal. No second XP ledger
/// to synchronise, double-credit on refresh or expose private outings.
class RiderProgress {
  static const levels = [
    (0, 'En selle'),
    (50, 'Premiers virages'),
    (125, 'En roue libre'),
    (225, 'Cap sur la route'),
    (350, 'Esprit balade'),
    (500, 'Horizon ouvert'),
    (650, 'Au fil des routes'),
    (800, 'Vent de liberté'),
    (950, 'Chemins de traverse'),
    (1100, 'Cap sur les cimes'),
    (1300, 'Au-delà des cols'),
    (1500, 'Grande traversée'),
    (1700, 'Soif de découverte'),
    (1900, 'Âme nomade'),
    (2100, 'Grand voyage'),
    (2350, 'Au bout du monde'),
    (2600, 'Maîtrise des routes'),
    (2850, 'Esprit pionnier'),
    (3100, 'Route mythique'),
    (3350, 'Légende HollyBike'),
  ];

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
    void series(
      MedalCategory category,
      String label,
      IconData icon,
      int? count,
      List<(int, String, String)> milestones, {
      required MedalUnit unit,
      PlaceKind? place,
    }) {
      for (final (i, (target, title, goal)) in milestones.indexed) {
        medals.add(
          RiderMedal(
            category,
            label,
            icon,
            i + 1,
            title,
            goal,
            known(category, count),
            target,
            unit,
            place: place,
          ),
        );
      }
    }

    void special(
      MedalCategory category,
      IconData icon,
      int tier,
      String title,
      String goal,
      int? count,
      int target, {
      required MedalUnit unit,
      PlaceKind? place,
    }) {
      medals.add(
        RiderMedal(
          category,
          title,
          icon,
          tier,
          title,
          goal,
          known(category, count),
          target,
          unit,
          place: place,
        ),
      );
    }

    const rides = MedalCategory.rides;
    series(
      rides,
      'Balades enregistrées',
      Icons.flag_rounded,
      outings.length,
      const [
        (1, 'Premiers tours', 'Enregistrer une balade'),
        (10, 'Habitué du club', 'Participer à 10 balades'),
        (50, 'Fidèle au poste', 'Enregistrer 50 balades'),
        (150, 'Carnet de légende', 'Enregistrer 150 balades'),
      ],
      unit: MedalUnit.ride,
    );
    series(
      rides,
      'Kilomètres cumulés',
      Icons.route_rounded,
      book.distance() ~/ 1000,
      const [
        (100, 'La centaine', 'Cumuler 100 km'),
        (1000, 'Grand tourisme', 'Cumuler 1 000 km'),
        (5000, 'Au long cours', 'Cumuler 5 000 km'),
        (20000, 'Un demi-tour du monde', 'Cumuler 20 000 km'),
      ],
      unit: MedalUnit.km,
    );
    series(
      rides,
      'Balades privées',
      Icons.lock_outline_rounded,
      private.length,
      const [
        (1, 'À mon rythme', 'Enregistrer une balade privée'),
        (5, 'À ma guise', 'Faire 5 balades privées'),
        (20, 'Électron libre', 'Faire 20 balades privées'),
        (50, 'Libre comme l’air', 'Faire 50 balades privées'),
      ],
      unit: MedalUnit.ride,
    );
    special(
      rides,
      Icons.swap_horiz_rounded,
      2,
      'Double jeu',
      'Rouler en privé et avec le club',
      (private.isEmpty ? 0 : 1) + (club.isEmpty ? 0 : 1),
      2,
      unit: MedalUnit.mode,
    );

    const travel = MedalCategory.atlas;
    series(
      travel,
      'Cols découverts',
      Icons.terrain_rounded,
      geo(totals[PlaceKind.pass]),
      const [
        (1, 'Au sommet', 'Découvrir un col'),
        (5, 'En lacets', 'Découvrir 5 cols'),
        (20, 'De crête en crête', 'Découvrir 20 cols'),
        (50, 'Collection de cimes', 'Découvrir 50 cols'),
      ],
      unit: MedalUnit.pass,
      place: PlaceKind.pass,
    );
    series(
      travel,
      'Départements visités',
      Icons.explore_rounded,
      geo(totals[PlaceKind.department]),
      const [
        (3, 'Curiosité locale', 'Visiter 3 départements'),
        (10, 'Hors du quartier', 'Visiter 10 départements'),
        (30, 'Tour des régions', 'Visiter 30 départements'),
        (60, 'Atlas vivant', 'Visiter 60 départements'),
      ],
      unit: MedalUnit.department,
      place: PlaceKind.department,
    );
    series(
      travel,
      'Pays visités',
      Icons.public_rounded,
      geo(totals[PlaceKind.country]),
      const [
        (2, 'Sans frontières', 'Rouler dans 2 pays'),
        (3, 'Trois drapeaux', 'Rouler dans 3 pays'),
        (5, 'En terres nouvelles', 'Rouler dans 5 pays'),
        (10, 'Globe-trotter', 'Rouler dans 10 pays'),
      ],
      unit: MedalUnit.country,
      place: PlaceKind.country,
    );
    special(
      travel,
      Icons.favorite_rounded,
      2,
      'Col favori',
      'Retrouver le même col sur 3 balades',
      geo(returns),
      3,
      unit: MedalUnit.ride,
      place: PlaceKind.pass,
    );
    special(
      travel,
      Icons.map_rounded,
      2,
      'À la croisée',
      'Traverser 3 départements en une balade',
      best(PlaceKind.department),
      3,
      unit: MedalUnit.department,
      place: PlaceKind.department,
    );
    special(
      travel,
      Icons.landscape_rounded,
      3,
      'Triple sommet',
      'Passer 3 cols en une balade',
      best(PlaceKind.pass),
      3,
      unit: MedalUnit.pass,
      place: PlaceKind.pass,
    );
    special(
      travel,
      Icons.language_rounded,
      3,
      'Passeport',
      'Relier 2 pays en une balade',
      best(PlaceKind.country),
      2,
      unit: MedalUnit.country,
      place: PlaceKind.country,
    );

    const group = MedalCategory.crew;
    series(
      group,
      'Compagnons de route',
      Icons.groups_rounded,
      book.companions,
      const [
        (5, 'En bonne compagnie', 'Rouler avec 5 compagnons'),
        (10, 'Bande de potes', 'Rouler avec 10 compagnons'),
        (25, 'La grande famille', 'Rouler avec 25 compagnons'),
        (50, 'Tout le peloton', 'Rouler avec 50 compagnons'),
      ],
      unit: MedalUnit.rider,
    );
    series(
      group,
      'Sorties du club',
      Icons.handshake_rounded,
      club.length,
      const [
        (1, 'Dans la bande', 'Enregistrer une sortie du club'),
        (5, 'Rendez-vous au départ', 'Faire 5 sorties du club'),
        (25, 'Esprit d’équipe', 'Faire 25 sorties du club'),
        (100, 'Pilier du club', 'Faire 100 sorties du club'),
      ],
      unit: MedalUnit.outing,
    );
    series(
      group,
      'Sorties à étapes',
      Icons.alt_route_rounded,
      steps.values.where((n) => n > 1).length,
      const [
        (1, 'Deuxième étape', 'Enregistrer 2 étapes d’une sortie'),
        (3, 'De halte en halte', 'Faire 3 sorties à plusieurs étapes'),
        (10, 'La caravane', 'Faire 10 sorties à plusieurs étapes'),
        (25, 'Grande équipée', 'Faire 25 sorties à plusieurs étapes'),
      ],
      unit: MedalUnit.trip,
    );

    const calendar = MedalCategory.calendar;
    series(
      calendar,
      'Mois actifs',
      Icons.calendar_month_rounded,
      months.length,
      const [
        (3, 'Le bon rythme', 'Rouler sur 3 mois distincts'),
        (6, 'Au fil des mois', 'Rouler sur 6 mois distincts'),
        (12, 'Douze chapitres', 'Rouler sur 12 mois distincts'),
        (24, 'Calendrier rempli', 'Rouler sur 24 mois distincts'),
      ],
      unit: MedalUnit.month,
    );
    series(
      calendar,
      'Jours de la semaine',
      Icons.today_rounded,
      weekdays.length,
      const [
        (2, 'Changer de jour', 'Rouler 2 jours différents de la semaine'),
        (4, 'À chacun son jour', 'Rouler 4 jours différents de la semaine'),
        (6, 'Presque la semaine', 'Rouler 6 jours différents de la semaine'),
        (7, 'Du lundi au dimanche', 'Rouler chaque jour de la semaine'),
      ],
      unit: MedalUnit.weekday,
    );
    series(
      calendar,
      'Années de carnet',
      Icons.cake_outlined,
      book.years(now),
      const [
        (1, 'Premier anniversaire', 'Un an depuis la première balade'),
        (2, 'Deux bougies', '2 ans depuis la première balade'),
        (5, 'Beau millésime', '5 ans depuis la première balade'),
        (10, 'Une décennie', '10 ans depuis la première balade'),
      ],
      unit: MedalUnit.year,
    );
    special(
      calendar,
      Icons.wb_sunny_outlined,
      3,
      'Quatre saisons',
      'Rouler à chacune des 4 saisons',
      seasons.length,
      4,
      unit: MedalUnit.season,
    );

    const garage = MedalCategory.garage;
    series(
      garage,
      'Balades sur la même moto',
      Icons.two_wheeler_rounded,
      most(bikeRides.values.map((s) => s.length)),
      const [
        (1, 'En tandem', 'Associer une balade à une moto'),
        (10, 'Duo fidèle', 'Faire 10 balades sur la même moto'),
        (30, 'Inséparables', 'Faire 30 balades sur la même moto'),
        (100, 'Complices à vie', 'Faire 100 balades sur la même moto'),
      ],
      unit: MedalUnit.ride,
    );
    series(
      garage,
      'Kilomètres sur la même moto',
      Icons.speed_outlined,
      most(bikeDistance.values) ~/ 1000,
      const [
        (250, 'Bien en selle', '250 km sur une même moto'),
        (1500, 'À deux roues', '1 500 km sur une même moto'),
        (5000, 'Monture de confiance', '5 000 km sur une même moto'),
        (15000, 'La grande histoire', '15 000 km sur une même moto'),
      ],
      unit: MedalUnit.km,
    );
    special(
      garage,
      Icons.garage_rounded,
      1,
      'Clés en main',
      'Ajouter une moto au garage',
      book.bikes.length,
      1,
      unit: MedalUnit.bike,
    );
    special(
      garage,
      Icons.photo_camera_outlined,
      1,
      'Portrait de moto',
      'Ajouter une photo à une moto',
      book.bikes.where((b) => b.photo?.isNotEmpty == true).length,
      1,
      unit: MedalUnit.photo,
    );
    // Keep an archived bike's history. On a tie prefer the active bike.
    var serviceBike = book.active ?? book.available.firstOrNull;
    for (final bike in book.bikes) {
      if ((bike.services ?? 0) > (serviceBike?.services ?? 0)) {
        serviceBike = bike;
      }
    }
    final missingServices = book.bikes.any((b) => b.services == null);
    final services = serviceBike?.services ?? 0;
    special(
      garage,
      Icons.build_outlined,
      1,
      'Carnet d’entretien',
      'Ajouter une intervention ou un rappel',
      missingServices && services == 0 ? null : services,
      1,
      unit: MedalUnit.maintenance,
    );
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
