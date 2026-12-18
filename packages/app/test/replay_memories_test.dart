import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/services/participation/event_participation_api.dart';
import 'package:hollybike/event/types/participation/event_caller_participation_step_journey.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/image/services/image_api.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/journey/utils/replay_memories.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

final _start = DateTime.utc(2026, 12, 17);
String _track([List<int> times = const [0, 60, 120]]) => jsonEncode({
  'type': 'Feature',
  'geometry': {
    'type': 'LineString',
    'coordinates': [
      [5, 45],
      [5.02, 45],
      [5, 45],
    ],
  },
  'properties': {
    'coordTimes': [
      for (final t in times) _start.add(Duration(seconds: t)).toIso8601String(),
    ],
  },
});

GeolocatedEventImage _photo(int id, double lat, int seconds) =>
    GeolocatedEventImage(
      id: id,
      key: 'photo',
      url: 'https://test.invalid/photo/$id',
      width: 42,
      height: 24,
      takenDateTime: _start.add(Duration(seconds: seconds)),
      position: Position(
        latitude: lat,
        longitude: 5.01,
        altitude: null,
        placeName: null,
        placeType: '',
        cityName: null,
        countryName: null,
        countyName: null,
        stateName: null,
      ),
    );

UserJourney _journey(int id, int step) => UserJourney.fromJson({
  'id': id,
  'file': 'https://test.invalid/track/$id',
  'event_id': 7,
  'step_id': step,
  'created_at': _start.toIso8601String(),
});

EventParticipation _rider(int id) => EventParticipation(
  user: MinimalUser.empty().copyWith(id: id, username: 'Rider $id'),
  isImagesPublic: true,
  role: EventRole.member,
  joinedDateTime: _start,
  journey: _journey(90, 9),
  stepJourneys: [
    EventCallerParticipationStepJourney(
      stepId: 2,
      journey: _journey(id, 2),
      hasRecordedPositions: false,
    ),
  ],
);

PaginatedList<T> _page<T>(int page, T item) => PaginatedList(
  page: page,
  perPage: 1,
  totalItems: 2,
  totalPages: 2,
  items: [item],
);

class _Riders extends Fake implements EventParticipationsApi {
  _Riders([this.total = 2]);
  final int total;

  @override
  Future<PaginatedList<EventParticipation>> getParticipations(
    int eventId,
    int page,
    int eventsPerPage,
  ) async => _page(
    page,
    _rider(page + 1),
  ).copyWith(totalPages: total, totalItems: total);
}

class _Images extends Fake implements ImageApi {
  @override
  Future<List<GeolocatedEventImage>> getGeolocatedEventImages(
    int eventId,
  ) async => [_photo(1, 45, 90)];

  @override
  Future<PaginatedList<EventImage>> getEventImages(
    int eventId,
    int page,
    int imagesPerPage,
  ) async => _page(
    page,
    EventImage(
      id: page + 1,
      url: 'https://test.invalid/photo/${page + 1}',
      key: 'k',
      width: 12,
      height: 12,
      size: 12,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'matches the right pass on a loop and keeps distant photos off the profile',
    () {
      final stops = photoStops((
        prepareReplay(_track()),
        [_photo(1, 45, 30), _photo(2, 45, 90), _photo(3, 46, 90)],
      ));
      expect(stops.keys, [1, 2]);
      expect(stops[1], closeTo(.25, .001));
      expect(stops[2], closeTo(.75, .001));
    },
  );

  test('incomplete or reversed clocks keep the route but never animate other riders', () {
    for (final t in [
      [0, 60],
      [0, 60, 30],
      [0, 0, 0],
    ]) {
      final track = _track(t);
      expect(jsonDecode(prepareReplay(track))['times'], isNull);
      expect(prepareCompanion(track), isEmpty);
    }
    expect(
      prepareCompanion(_track()).last[2],
      _start.millisecondsSinceEpoch + 120000,
    );
  });

  test(
    'step selection never borrows a different step or a legacy event recording',
    () {
      final rider = _rider(4);
      expect(recordedJourney(rider, 2)?.id, 4);
      expect(recordedJourney(rider, 2)?.eventId, 7);
      expect(recordedJourney(rider, 3), isNull);
      expect(recordedJourney(rider, null)?.id, 90);
    },
  );

  test('pages, merges and loads media on demand without leaking URLs or duplicating the lead', () async {
    final requests = <String>[];
    final messages = <Map<String, Object?>>[];
    final photo = Completer<void>();
    final loader = ReplayMemories(
      eventId: 7,
      stepId: 2,
      journeyId: 1,
      images: ImageRepository(imageApi: _Images()),
      participations: _Riders(),
      client: MockClient((req) async {
        requests.add(req.url.path);
        if (req.url.path.startsWith('/track/')) {
          return http.Response(_track(), 200);
        }
        return http.Response.bytes(
          img.encodeJpg(img.Image(width: 8, height: 5)),
          200,
        );
      }),
      send: (msg) async {
        messages.add(msg);
        if (msg['key'] == 'p2') photo.complete();
      },
    );
    await loader.load(prepareReplay(_track()));
    expect(requests, ['/track/2']);
    expect(
      messages.singleWhere((m) => m.containsKey('path'))['path'],
      hasLength(3),
    );
    final album =
        messages.singleWhere((m) => m.containsKey('photos'))['photos'] as List;
    expect(album, hasLength(2));
    expect(album.first['stop'], closeTo(.75, .001));
    expect(album.last['stop'], isNull);
    loader.request('p100');
    loader.request('https://test.invalid/other');
    loader.request('p2');
    loader.request('p2');
    await photo.future.timeout(const Duration(seconds: 5));
    expect(messages.last['image'], isNotNull);
    expect(jsonEncode(messages), isNot(contains('test.invalid')));
    loader.dispose();
    loader.request('p1');
    expect(requests, ['/track/2', '/photo/2']);
  });

  test('large groups fetch additional tracks only when selected, with two transfers maximum', () async {
    final requests = <String>[];
    final extra = Completer<void>();
    var inFlight = 0;
    var peak = 0;
    final loader = ReplayMemories(
      eventId: 7,
      stepId: 2,
      journeyId: null,
      images: ImageRepository(imageApi: _Images()),
      participations: _Riders(9),
      client: MockClient((req) async {
        requests.add(req.url.path);
        inFlight++;
        if (inFlight > peak) peak = inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 2));
        inFlight--;
        return http.Response(_track(), 200);
      }),
      send: (msg) async {
        if (msg['id'] == 9) extra.complete();
      },
    );
    await loader.load(prepareReplay(_track()));
    expect(requests, hasLength(6));
    expect(peak, 2);
    loader.request('t9');
    await extra.future.timeout(const Duration(seconds: 5));
    expect(requests.last, '/track/9');
    loader.dispose();
  });
}
