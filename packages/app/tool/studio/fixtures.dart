import 'dart:math' as math;

import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:hollybike/profile/rider/maintenance/maintenance.dart';
import 'package:hollybike/profile/rider/rider_service.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

final account = AuthSession(
  token: '',
  refreshToken: '',
  deviceId: 'studio',
  email: 'rider@example.invalid',
  host: 'https://demo.invalid',
);

// Read-only double. An unexpected call fails instead of contacting a server.
abstract class ReadOnly {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(invocation.memberName.toString());
}

class Members extends ReadOnly implements EventParticipationRepository {}

class Club extends ReadOnly implements EventApi {
  final DateTime now;
  Club(this.now);
  late final events = [
    for (final (i, name) in [
      'Le tour des Bauges',
      'Les balcons du lac',
      'Cap sur le Vercors',
      'La route des crêtes',
    ].indexed)
      MinimalEvent.empty().copyWith(
        id: i + 1,
        name: name,
        participantsCount: [12, 8, 16, 6][i],
        distance: [96500, 78200, 154000, 106000][i],
        owner: MinimalEvent.empty().owner.copyWith(id: 2, username: 'Camille'),
        image: 'http://127.0.0.1:8431/cover/$i',
        registration: EventRegistration.joined,
        startDate: DateTime(now.year, now.month, now.day + 2 + i * 7, 9, 30),
        endDate: DateTime(now.year, now.month, now.day + 2 + i * 7, 16),
      ),
  ];
  @override
  Future<PaginatedList<MinimalEvent>> getEvents(
    String? requestType,
    int page,
    int eventsPerPage, {
    int? userId,
    String? query,
  }) async {
    final rows = requestType == 'archived' ? <MinimalEvent>[] : events;
    return PaginatedList(
      page: page,
      perPage: eventsPerPage,
      totalPages: 1,
      totalItems: rows.length,
      items: rows,
    );
  }

  @override
  Future<EventDetails> getEventDetails(int eventId) async {
    final row = events.firstWhere((e) => e.id == eventId);
    final empty = EventDetails.empty();
    return empty.copyWith(
      event: empty.event.copyWith(
        id: row.id,
        name: row.name,
        owner: row.owner,
        startDate: row.startDate,
        endDate: row.endDate,
        distance: row.distance,
        participantsCount: row.participantsCount,
      ),
      callerParticipation: EventCallerParticipation(
        userId: 1,
        isImagesPublic: false,
        role: EventRole.member,
        joinedDateTime: now,
        journey: null,
        hasRecordedPositions: false,
      ),
    );
  }
}

// Synthetic Alpine club rides. The same geometry drives the atlas and odometer.
class AlpineRide {
  final int id;
  final String name;
  final List<Location> path = [];
  final List<double> at = [];
  AlpineRide(this.id, this.name, List<(double, double)> anchors) {
    final random = math.Random(1700 + id);
    void add(Location p) {
      at.add(path.isEmpty ? 0 : at.last + path.last.distance(p));
      path.add(p);
    }

    void bend(Location a, Location b, int depth) {
      if (depth == 0) {
        add(b);
        return;
      }
      final m = a.to(b, .5), k = (random.nextDouble() - .5) * .44;
      final pivot = Location(
        m.x + (b.y - a.y) * k / .71,
        m.y - (b.x - a.x) * k * .71,
      );
      bend(a, pivot, depth - 1);
      bend(pivot, b, depth - 1);
    }

    for (final (x, y) in anchors) {
      final point = Location(x, y);
      if (path.isEmpty) {
        add(point);
      } else {
        bend(path.last, point, 5);
      }
    }
  }
  int get meters => at.last.round();
  int get seconds => (meters / 13.2).round() + 960;
  DateTime get date => DateTime(2026, 9, 20 - (id - 1) * 7, 9, 30);
  int get ascent => [1320, 941, 1050, 890, 1640, 1270][id - 1];
  RiderJson get record => {
    'id': id,
    'event': 20 + id,
    'title': name,
    'bike': id < 5 ? 7 : 8,
    'date': date.millisecondsSinceEpoch,
    'meters': meters,
    'seconds': seconds,
    'ascent': ascent,
  };
  RiderJson get outline => {
    'id': id,
    'lines': [path.map((p) => p.coordinates).toList()],
  };
}

final rides = [
  AlpineRide(1, 'La traversée des Aravis', [
    (6.13, 45.90),
    (6.32, 45.89),
    (6.42, 45.91),
    (6.46, 45.872),
    (6.57, 45.82),
    (6.44, 45.75),
    (6.29, 45.75),
    (6.16, 45.84),
    (6.13, 45.90),
  ]),
  AlpineRide(2, 'Le tour du Bourget', [
    (5.92, 45.57),
    (5.89, 45.66),
    (5.83, 45.76),
    (5.86, 45.82),
    (5.96, 45.73),
    (5.92, 45.57),
  ]),
  AlpineRide(3, 'Le col du Granier', [
    (5.92, 45.57),
    (5.914, 45.48),
    (5.84, 45.36),
    (5.73, 45.45),
    (5.85, 45.53),
    (5.92, 45.57),
  ]),
  AlpineRide(4, 'Les rives du lac', [
    (6.13, 45.90),
    (6.22, 45.85),
    (6.24, 45.78),
    (6.36, 45.68),
    (6.17, 45.55),
    (6.04, 45.54),
    (5.92, 45.57),
  ]),
  AlpineRide(5, 'La route des cols', [
    (5.92, 45.57),
    (5.82, 45.36),
    (5.76, 45.27),
    (5.72, 45.19),
    (5.89, 45.18),
    (6.0, 45.35),
    (6.04, 45.54),
  ]),
  AlpineRide(6, 'Au cœur des Bauges', [
    (5.92, 45.57),
    (6.06, 45.64),
    (6.12, 45.71),
    (6.08, 45.80),
    (6.13, 45.90),
  ]),
];

class GarageData extends ReadOnly implements RiderSource {
  @override
  Future<Logbook> load([RiderJson? edit]) async => Logbook.fromJson({
    'owner': 1,
    'companions': 14,
    'bikes': [
      for (final (i, model) in ['Alpine 700', 'Rivage 500'].indexed)
        {
          'id': 7 + i,
          'active': i == 0,
          'services': 0,
          'spec': {
            'brand': 'Montis',
            'model': model,
            'cc': i == 0 ? 689 : 494,
            'year': 2024 - i * 2,
            'tankDl': i == 0 ? 160 : 145,
            'consumptionDl': i == 0 ? 44 : 38,
            'fuel': 'SP98',
          },
        },
    ],
    'records': rides.map((r) => r.record).toList(),
  });
  @override
  Future<List<RiderJson>> outlines(List<int> ids) async => [
    for (final r in rides)
      if (ids.contains(r.id)) r.outline,
  ];
  @override
  Future<MaintenanceBook?> maintenance([int? bike, RiderJson? change]) async =>
      MaintenanceBook.fromJson({
        'bike': bike ?? 7,
        'name': 'Montis Alpine 700',
        'revision': 0,
        'meters': 0,
        'rows': [],
      });
  @override
  void close() {}
}

class Reports extends ReadOnly implements UserJourneyRepository {
  final ride = rides.first;
  UserJourney get journey => UserJourney(
    id: ride.id,
    file: '',
    name: ride.name,
    avgSpeed: ride.meters / ride.seconds,
    totalDistance: ride.meters,
    minElevation: 448,
    maxElevation: 1486,
    totalElevationGain: ride.ascent.toDouble(),
    totalElevationLoss: ride.ascent.toDouble(),
    totalTime: ride.seconds,
    maxSpeed: 22,
    avgGForce: null,
    maxGForce: null,
    createdAt: ride.date,
    isBetterThan: null,
  );
  @override
  Future<List<RideSummary>> debrief(int id) async => [
    for (final (i, name) in ['Lou', 'Camille', 'Alex', 'Sacha'].indexed)
      RideSummary.read({
        'id': id + i,
        'name': name,
        'mine': i == 0,
        'distance': ride.meters + i * 32,
        'seconds': ride.seconds + 80 * i,
        'gain': ride.ascent + i * 4,
        'summit': 1486,
        'road': {
          'left': 69 + i,
          'right': 65,
          'hairpins': 9,
          'moving': ride.seconds - 960 + 80 * i,
          'stopped': 960,
          'unknown': 0,
          'pauses': 2,
          'sectors': [4, 8 + i, 11, 7, 16, 22, 12, 16, 6, 9, 15, 8],
        },
      }),
  ];
}

// The first 400 metres contain a junction, followed by switchbacks.
GuideRoute guideRoute() {
  final points = <List<double>>[];
  void add(Location p) {
    final last = points.lastOrNull;
    points.add([
      ...p.coordinates,
      last == null ? 0 : last.last + Location.read(last).distance(p),
    ]);
  }

  for (final (x, y) in [
    (0, 0),
    (0, 160),
    (0, 325),
    (77, 348),
    (110, 390),
    (115, 445),
    (60, 510),
    (-63, 567),
    (-76, 610),
    (45, 655),
    (125, 730),
    (185, 920),
  ]) {
    add(Location(6.13 + x / 77400, 45.9 + y / 111195));
  }
  for (final p in rides.first.path.skip(2)) {
    add(p);
  }
  return GuideRoute.read({
    'points': points,
    'navigation': {
      'marks': [
        {'at': points[2].last, 'road': 'Route du col'},
        {'at': points[8].last, 'road': 'Les lacets'},
      ],
    },
    'schedule': [
      {
        'meters': 18500,
        'pause': 15,
        'kind': 'view',
        'name': 'Belvédère du lac',
      },
      {'meters': points.last.last, 'kind': 'pause', 'name': 'Retour au lac'},
    ],
  });
}
