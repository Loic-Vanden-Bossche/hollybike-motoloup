import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:http/http.dart' as http;

/// The picker exposes only current participations. Revalidate at selection:
/// the organizer can change stages, or the rider can leave the event.
class AutoClub {
  final DioClient client;
  final SessionKey owner;
  AutoClub(this.client, this.owner);

  Options get _options => Options(
    extra: {AuthInterceptor.sessionKey: owner},
    receiveTimeout: const Duration(seconds: 10),
  );

  Future<List<Map<String, String>>> current() async {
    final result = await client.dio.get<Map<String, dynamic>>(
      '/events/participating',
      queryParameters: {
        'page': 0,
        'per_page': 20,
        'sort': 'start_date_time.asc',
      },
      options: _options,
    );
    final events = result.data?['data'] as List;
    return [
      for (final event in events.whereType<Map>())
        if (event['status'] == 'Now' &&
            (event['activity'] ?? 'moto') == 'moto' &&
            (!event.containsKey('caller_registration') ||
                event['caller_registration'] == 'joined') &&
            event['id'] is int &&
            event['id'] > 0 &&
            event['name'] is String)
          {
            'key': event['id'].toString(),
            'title': event['name'] as String,
            'detail': 'Étape en cours · Groupe en direct',
          },
    ].take(6).toList();
  }

  Future<({GuideRoute route, RideStage stage})> load(int event) async {
    if (event <= 0) throw const FormatException();
    final response = await client.dio.get<Map<String, dynamic>>(
      '/events/$event/details',
      options: _options,
    );
    final details = EventDetails.fromJson(response.data!);
    final stage = RideStage.current(details);
    if (stage == null || details.activity != 'moto') {
      throw const NoActiveStage();
    }
    if (details.event.id != event) throw const FormatException();
    if ((await client.authPersistence?.currentSession)?.key != owner) {
      throw const ClubSessionChanged();
    }
    final uri = Uri.parse(stage.file);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw const FormatException();
    }
    // A signed track URL must never inherit HollyBike's authorization header.
    final httpClient = http.Client();
    try {
      final track = await _download(
        httpClient,
        uri,
      ).timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(prepareReplay(track)) as Map;
      decoded['schedule'] = stageSchedule(decoded['schedule'], stage.pauses);
      return (route: GuideRoute.read(decoded), stage: stage);
    } finally {
      httpClient.close();
    }
  }

  Future<String> _download(http.Client client, Uri uri) async {
    final result = await client.send(
      http.Request('GET', uri)..followRedirects = false,
    );
    if (result.statusCode != 200) throw const FormatException();
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in result.stream) {
      if (chunk.length + bytes.length > 12 * 1024 * 1024) {
        throw const FormatException();
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  }
}

class NoActiveStage implements Exception {
  const NoActiveStage();
}

class ClubSessionChanged implements Exception {
  const ClubSessionChanged();
}
