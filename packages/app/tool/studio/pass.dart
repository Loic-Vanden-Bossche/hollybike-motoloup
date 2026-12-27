import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:hollybike/event/services/participation/event_participation_api.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/image/services/image_api.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_state.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_receive_position.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/weather/services/route_weather.dart';

import 'fixtures.dart';

const local = 'http://127.0.0.1:8431';
const title = 'La route du Galibier';
const covers = ['galibier', 'grave', 'alpages', 'romanche'];
const riders = ['Lou', 'Maxime', 'Léa', 'Nora', 'Hugo', 'Jules'];
final start = DateTime.utc(2026, 7, 18, 7, 30);
const landmarks = [
  (0.0, 'Bourg-d’Oisans'),
  (13200.0, 'Lac du Chambon'),
  (29050.0, 'La Grave'),
  (39815.0, 'Col du Lautaret'),
  (47560.0, 'Tunnel du Galibier'),
  (55020.0, 'Plan Lachat'),
  (65162.0, 'Valloire'),
];

/// The route is a public road itinerary. No rider traces or photo metadata
/// are imported. The recording clock, rides and weather are synthesized here.
class Pass extends ReadOnly
    implements UserJourneyRepository, EventParticipationsApi, ImageApi {
  final List coordinates;
  final planned = Club(DateTime.now()).events.first.startDate;
  late final GuideRoute route;
  late final List<double> speed;
  late final List<int> elapsed;
  late final Map<String, dynamic> track;
  late final double turnAt;
  late final double guideStart;
  Pass(String raw) : coordinates = jsonDecode(raw) {
    final geo = {'type': 'LineString', 'coordinates': coordinates};
    track = jsonDecode(prepareReplay(jsonEncode(geo)));
    final points = track['points'] as List;
    double near(double x, double y) {
      final loc = Location(x, y);
      return (points.reduce(
                (a, b) =>
                    loc.distance(Location.read(a)) <
                        loc.distance(Location.read(b))
                    ? a
                    : b,
              )[2]
              as num)
          .toDouble();
    }

    turnAt = near(6.405248, 45.035505);
    guideStart = turnAt - 185;
    route = GuideRoute.read({
      ...track,
      'navigation': {
        'marks': [
          {'at': near(6.029587, 45.056285), 'road': 'Avenue de la République'},
          {'at': near(6.037762, 45.059055), 'road': 'D 1091', 'circle': true},
          {'at': turnAt, 'road': 'Route du Galibier'},
          {'at': near(6.421598, 45.160062), 'road': 'Valloire', 'circle': true},
        ],
      },
      'schedule': [
        {'meters': 29050, 'pause': 15, 'kind': 'view', 'name': 'La Grave'},
        {
          'meters': turnAt + 3250,
          'pause': 10,
          'kind': 'view',
          'name': 'Belvédère du Galibier',
        },
        {'meters': points.last[2], 'pause': 0, 'name': 'Valloire'},
      ],
    });
    speed = [];
    elapsed = [0];
    for (final (i, m) in route.distances.indexed) {
      final bend = turnDelta(heading(m - 25), heading(m + 25)).abs();
      final cruise = m < 1300 || m > 63400 || (m - 29050).abs() < 1100
          ? 8.5
          : m > turnAt
          ? 12.4
          : 16.5;
      final v = math.max(
        4.5,
        cruise + 1.4 * math.sin(m / 800) - math.min(10, bend * .14),
      );
      speed.add(v);
      if (i == 0) continue;
      final before = route.distances[i - 1];
      final pause = route.checkpoints
          .where((s) => s.at > before && s.at <= m)
          .fold(0, (sum, s) => sum + s.pause * 60000);
      elapsed.add(
        elapsed.last +
            ((m - before) * 2000 / (v + speed[i - 1])).round() +
            pause,
      );
    }
    // End on a whole minute so the GPX, weather and summary agree even
    // when their views round elapsed seconds in different directions.
    final total = elapsed.last;
    final rounded = (total / 60000).ceil() * 60000;
    for (var i = 1; i < elapsed.length; i++) {
      elapsed[i] = (elapsed[i] * rounded / total).round();
    }
  }
  double heading(double at) =>
      route
          .point(at.clamp(0, route.length - 20))
          .heading(route.point((at + 20).clamp(20, route.length))) %
      360;
  int index(double m) => route.segment(m.clamp(0, route.length));
  double altitude(double m) => (coordinates[index(m)][2] as num).toDouble();
  DateTime time(double m) =>
      start.add(Duration(milliseconds: elapsed[index(m)]));
  Position location(double m, [String? name]) {
    final p = route.point(m.clamp(0, route.length));
    return Position(
      latitude: p.y,
      longitude: p.x,
      altitude: altitude(m),
      placeName: name,
      placeType: 'viewpoint',
      cityName: name,
      countryName: 'France',
      countyName: null,
      stateName: 'Auvergne-Rhône-Alpes',
    );
  }

  Map<String, dynamic> get roadbook {
    final stops = [
      (0, 'Bourg-d’Oisans', 'via', 0),
      (index(29050), 'La Grave', 'pause', 15),
      (index(turnAt), 'Col du Lautaret', 'via', 0),
      (index(turnAt + 3250), 'Belvédère du Galibier', 'view', 10),
      (index(63900), 'Valloire', 'fuel', 0),
      (coordinates.length - 1, 'Place de la Mairie', 'via', 0),
    ];
    return {
      'version': 1,
      'doc': {
        'name': title,
        'profile': 'scenic',
        'start': planned.millisecondsSinceEpoch,
        'avoidHighways': true,
        'avoidTolls': true,
        'stops': [
          for (final (i, name, kind, pause) in stops)
            {
              'point': route.path[i].coordinates,
              'name': name,
              'kind': kind,
              'pause': pause,
            },
        ],
      },
      'sections': [
        for (int k = 1; k < stops.length; k++)
          {
            'end': stops[k].$1,
            'meters':
                route.distances[stops[k].$1] - route.distances[stops[k - 1].$1],
            'seconds':
                (elapsed[stops[k].$1] - elapsed[stops[k - 1].$1]) ~/ 1000 -
                stops[k - 1].$4 * 60,
          },
      ],
    };
  }

  // Companion traces differ in time, not by moving them off the road.
  String recording(int rider) {
    final delay = [0, -42, 34, -79, 68, 96][rider];
    return jsonEncode({
      'type': 'Feature',
      'geometry': {
        'type': 'LineString',
        'coordinates': [for (final p in route.path) p.coordinates],
      },
      'properties': {
        'rawAltitude': [for (final p in coordinates) p[2]],
        'roadbook': roadbook,
        'speed': speed,
        'coordTimes': [
          for (final ms in elapsed)
            start
                .add(
                  Duration(
                    milliseconds:
                        ms +
                        delay * 1000 +
                        (rider * 1250 * math.sin(ms / 210000)).round(),
                  ),
                )
                .toIso8601String(),
        ],
      },
    });
  }

  int get duration => elapsed.last ~/ 1000;
  UserJourney get journey => UserJourney(
    id: 31,
    file: '$local/trace/0',
    name: title,
    avgSpeed: route.length / duration,
    totalDistance: route.length.round(),
    minElevation: 716,
    maxElevation: 2631,
    totalElevationGain: 2096,
    totalElevationLoss: 1408,
    totalTime: duration,
    maxSpeed: speed.reduce(math.max),
    avgGForce: null,
    maxGForce: null,
    createdAt: start.toLocal(),
    eventId: 1,
    isBetterThan: null,
  );
  MinimalUser user(int i) => MinimalUser.empty().copyWith(
    id: i + 1,
    username: riders[i],
    profilePicture: '$local/avatar/$i',
  );
  @override
  Future<PaginatedList<EventParticipation>> getParticipations(
    int eventId,
    int page,
    int eventsPerPage,
  ) async => PaginatedList(
    page: page,
    perPage: eventsPerPage,
    totalPages: 1,
    totalItems: riders.length,
    items: [
      for (int i = 0; i < riders.length; i++)
        EventParticipation(
          user: user(i),
          role: i == 0 ? EventRole.organizer : EventRole.member,
          joinedDateTime: start.subtract(Duration(days: 10 - i)),
          journey: journey.copyWith(id: 31 + i, file: '$local/trace/$i'),
        ),
    ],
  );
  late final album = [
    // Keep the Galibier panorama for the still. The film follows two
    // separate photo stops on the approach to La Grave in the valley.
    for (final (i, m) in [(0, 45100.0), (1, 28700.0), (3, 23800.0)])
      GeolocatedEventImage(
        id: i + 1,
        key: covers[i],
        url: '$local/cover/$i',
        width: 1600,
        height: i == 1 ? 1200 : 1067,
        takenDateTime: time(m),
        position: location(m),
      ),
  ];
  @override
  Future<List<GeolocatedEventImage>> getGeolocatedEventImages(
    int eventId,
  ) async => album;
  @override
  Future<PaginatedList<EventImage>> getEventImages(
    int eventId,
    int page,
    int imagesPerPage,
  ) async => PaginatedList(
    page: page,
    perPage: imagesPerPage,
    totalItems: album.length,
    totalPages: 1,
    items: [
      for (final p in album)
        EventImage(
          id: p.id,
          key: p.key,
          url: p.url,
          size: 0,
          width: p.width,
          height: p.height,
        ),
    ],
  );
  Future<EventDetails> details() async {
    final e = await Club(DateTime.now()).getEventDetails(1);
    return e.copyWith(
      event: e.event.copyWith(
        status: EventStatusState.now,
        startDate: start.toLocal(),
        endDate: start.add(Duration(seconds: duration)).toLocal(),
        distance: journey.totalDistance,
        image: '$local/cover/0',
      ),
      currentJourney: MinimalJourney(
        id: 31,
        file: journey.file,
        start: location(0, 'Bourg-d’Oisans'),
        end: location(route.length, 'Valloire'),
        destination: location(turnAt, 'Col du Lautaret'),
        totalDistance: journey.totalDistance,
        minElevation: 716,
        maxElevation: 2631,
        totalElevationGain: 2096,
        totalElevationLoss: 1408,
      ),
      previewParticipants: (await getParticipations(1, 0, 6)).items,
      previewParticipantsCount: 6,
    );
  }

  Map<String, dynamic> forecastPlan() {
    final epoch = planned.millisecondsSinceEpoch ~/ 1000;
    final stops = <Map<String, dynamic>>[];
    for (final (i, (m, name)) in landmarks.indexed) {
      final metres = m.clamp(0.0, route.length);
      final p = route.point(metres);
      final hours = [for (int h = -4; h <= 8; h++) h];
      final weather = <String, dynamic>{
        'time': [for (final h in hours) epoch ~/ 3600 * 3600 + h * 3600],
        'temperature_2m': [
          for (final h in hours)
            (20.4 - (altitude(metres) - 700) * .0063 + .7 * h),
        ],
        'weather_code': [
          for (final h in hours)
            if (i >= 3 && h >= 4)
              61
            else if (i == 4)
              3
            else if (i == 0)
              0
            else
              i.isEven ? 1 : 2,
        ],
        'wind_speed_10m': [for (final h in hours) 7 + i * 2 + h],
        'wind_gusts_10m': [
          for (final h in hours) (i == 4 ? 41 : 15 + i * 3) + h,
        ],
        'precipitation_probability': [
          for (final h in hours)
            if (i >= 3 && h >= 4) 67 else if (h < 1) 3 else 3 + i * 4,
        ],
        'precipitation': [
          for (final h in hours)
            if (i >= 3 && h >= 4) 1.3 else 0,
        ],
        'is_day': [for (final _ in hours) 1],
      };
      stops.add({
        'point': p.coordinates,
        'name': name,
        'stage': 0,
        'meters': metres,
        'at': metres,
        'seconds': i == 6
            ? duration
            : (elapsed[index(metres)] / 60000).round() * 60,
        'hours': weather,
      });
    }
    return {
      'start': epoch,
      'title': title,
      'lines': [track['points']],
      'duration': duration,
      'distance': route.length,
      'timed': true,
      'timing': 'Roadbook · pauses comprises',
      'stops': stops,
    };
  }

  @override
  Future<List<RideSummary>> debrief(int id) async {
    final sectors = List.filled(12, 0);
    int left = 0, right = 0, pins = 0;
    for (final cue in route.cues) {
      if (!cue.estimated) continue;
      if (cue.direction.name.toLowerCase().contains('left')) {
        left++;
      } else {
        right++;
      }
      if (cue.direction.name.startsWith('sharp')) pins++;
      sectors[(cue.at / route.length * 12).floor()]++;
    }
    return [
      for (final (i, name) in riders.indexed)
        RideSummary.read({
          'id': id + i,
          'name': name,
          'mine': i == 0,
          'distance': route.length.round() + i * 19,
          'seconds': duration + i * 32,
          'gain': 2096 + i * 3,
          'summit': 2631,
          'road': {
            'left': left,
            'right': right + i,
            'hairpins': pins,
            'moving': duration - 1500 + 32 * i,
            'stopped': 1500,
            'unknown': 0,
            'pauses': 2,
            'sectors': [sectors.first + i, ...sectors.skip(1)],
          },
        }),
    ];
  }
}

class Crew extends ReadOnly implements UserPositionsBloc {
  final Pass pass;
  final List<List<int>> portraits;
  Crew(this.pass, this.portraits);
  // Positions span adjacent branches of two hairpins. The rider watching the
  // group stays parked, as Ride mode switches back to guidance when moving.
  static const starts = [40272, 40632, 41795, 41037, 41565, 40803];
  static const speeds = [0.0, 7.5, 8.2, 8.1, 10.2, 8.4];
  static double metres(int rider, double seconds) =>
      starts[rider] + speeds[rider] * seconds;

  final updates = StreamController<UserPositionsState>.broadcast();
  @override
  Stream<UserPositionsState> get stream => updates.stream;
  @override
  UserPositionsState state = const UserPositionsState();
  @override
  UserLoadSuccessEvent getPositionUser(WebsocketReceivePosition position) =>
      UserLoadSuccessEvent(
        observerSession: account,
        id: position.userId,
        user: pass.user(position.userId - 1),
      );
  @override
  UserPictureLoadSuccessEvent getUserPicture(UserLoadSuccessEvent user) =>
      UserPictureLoadSuccessEvent(
        picturePath: user.user.profilePicture!,
        image: portraits[user.id - 1],
      );
  void publish(double seconds) {
    state = UserPositionsState(
      status: UserPositionsStatus.success,
      userPositions: [
        for (int i = 0; i < riders.length; i++)
          WebsocketReceivePosition(
            type: 'position',
            latitude: pass.route.point(metres(i, seconds)).y,
            longitude: pass.route.point(metres(i, seconds)).x,
            altitude: pass.altitude(metres(i, seconds)),
            time: DateTime.now(),
            speed: speeds[i],
            userId: i + 1,
          ),
      ],
    );
    updates.add(state);
  }
}

class PassWeather extends ReadOnly implements RouteWeather {
  final Pass pass;
  PassWeather(this.pass);
  @override
  Future<Map<String, dynamic>> load(EventDetails details) async =>
      pass.forecastPlan();
  @override
  Stream<(int, String)> places(Map<String, dynamic> plan) =>
      const Stream.empty();
}

// The real guide requests its forecast at the phone's date. Use the same
// mountain conditions as the outing, translated onto today's UTC hours.
MockClient forecastClient() => MockClient((req) async {
  final query = req.url.queryParameters;
  final first =
      DateTime.parse('${query["start_date"]}T00:00:00Z')
          .millisecondsSinceEpoch ~/
      1000;
  final end =
      DateTime.parse('${query["end_date"]}T00:00:00Z').millisecondsSinceEpoch ~/
          1000 +
      86400;
  final times = [for (int t = first; t < end; t += 3600) t];
  return http.Response(
    jsonEncode([
      for (final (i, _) in query['latitude']!.split(',').indexed)
        {
          'hourly': {
            'time': times,
            'weather_code': List.filled(times.length, i == 0 ? 2 : 1),
            'temperature_2m': List.filled(
              times.length,
              [13, 11, 10, 12, 15, 17, 18][math.min(i, 6)],
            ),
            'wind_gusts_10m': List.filled(times.length, 31),
            'precipitation': List.filled(times.length, 0),
            'is_day': List.filled(times.length, 1),
          },
        },
    ]),
    200,
  );
});

class LocalBulletin extends ReadOnly implements RoadbookService {
  final int epoch;
  final Pass pass;
  LocalBulletin(this.pass, DateTime now)
    : epoch = now.millisecondsSinceEpoch ~/ 1000;
  @override
  Future<Map<String, dynamic>?> conditions() async => {
    'published': epoch - 300,
    'notices': [
      {
        'kind': 'works',
        'place': 'D 902 · Plan Lachat',
        'details': 'Alternat en journée',
        'start': epoch - 7200,
        'updated': epoch - 900,
        'end': epoch + 18000,
        'points': [pass.route.point(55020).coordinates],
      },
    ],
  };
  @override
  void close() {}
}
