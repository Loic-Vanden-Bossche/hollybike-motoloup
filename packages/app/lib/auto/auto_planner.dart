import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_notification.dart';
import 'package:hollybike/journey/navigation/guide_preferences.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auto_fuel.dart';
import 'auto_club.dart';
import 'auto_tracks.dart';

typedef _Route = ({
  GuideRoute route,
  String title,
  int? event,
  int? step,
  int? seconds,
  Pack? tiles,
});

class _Failure implements Exception {
  final String code;
  const _Failure(this.code);
}

/// This isolate has no UI, GPS subscription or journal. It hands a prepared
/// itinerary to the existing foreground service, which remains the only owner.
class AutoPlanner {
  static const _channel = MethodChannel('com.hollybike/auto_planner');
  final DioClient client;
  final Future<Directory> Function(SessionKey) directory;
  final Future<GuideOptions> Function() options;

  AutoPlanner(
    this.client, {
    this.directory = recordingRoot,
    this.options = _preferences,
  });

  static Future<GuideOptions> _preferences() async {
    // The phone may have changed privacy settings since the last calculation.
    await (await SharedPreferences.getInstance()).reload();
    return readGuideOptions();
  }

  static Future<void> start() async {
    DartPluginRegistrant.ensureInitialized();
    final auth = AuthPersistence.isolated(background: true);
    final client = DioClient(authPersistence: auth);
    client.dio.options
      ..followRedirects = false
      ..connectTimeout = const Duration(seconds: 8)
      ..sendTimeout = const Duration(seconds: 10);
    _channel.setMethodCallHandler(AutoPlanner(client).dispatch);
    await _channel.invokeMethod<void>('ready');
  }

  Future<SessionKey?> _account() async {
    try {
      return (await client.authPersistence?.currentSession)?.key;
    } catch (_) {
      // Only the foreground sign-in screen can offer session recovery.
      return null;
    }
  }

  Future<void> _verify(SessionKey owner) async {
    if (await _account() != owner) throw const _Failure('auth');
  }

  Future<Object?> dispatch(MethodCall call) async {
    try {
      final owner = await _account();
      if (call.method == 'check') {
        return owner == null ? null : accountFolder(owner);
      }
      if (owner == null) throw const _Failure('auth');
      final account = accountFolder(owner);
      final args = call.arguments as Map? ?? const {};
      if (args.containsKey('account') && args['account'] != account) {
        throw const _Failure('auth');
      }
      switch (call.method) {
        case 'fuel':
          final here = Location.read([args['fromLon'], args['fromLat']]);
          final nearby = await nearbyAutoFuel(
            client,
            owner,
            await directory(owner),
            here,
          );
          await _verify(owner);
          return nearby;
        case 'clubs':
          final clubs = await AutoClub(client, owner).current();
          await _verify(owner);
          return clubs;
        case 'list':
          final tracks = await autoTracks(await directory(owner), account);
          await _verify(owner);
          return [for (final track in tracks) track.summary];
        case 'plan':
          final prefs = await options();
          if (!prefs.background) throw const _Failure('background');
          if (args['club'] case final String key) {
            final event = int.parse(key);
            final leg = await AutoClub(client, owner).load(event);
            await _verify(owner);
            return _checkpoint(
              account,
              (
                route: leg.route,
                title: leg.stage.title,
                event: event,
                step: leg.stage.stepId,
                seconds: null,
                tiles: null,
              ),
              prefs,
              crewSelf: leg.stage.riderId,
            );
          }
          final ride = args.containsKey('key')
              ? await _local(owner, account, args['key'], prefs.autoMap)
              : await _calculate(owner, args);
          await _verify(owner);
          return _checkpoint(account, ride, prefs);
        default:
          throw MissingPluginException();
      }
    } on ClubSessionChanged {
      throw PlatformException(code: 'auth');
    } on NoActiveStage {
      throw PlatformException(code: 'stage');
    } on _Failure catch (failure) {
      throw PlatformException(code: failure.code);
    } on DioException {
      throw PlatformException(code: 'offline');
    } on MissingPluginException {
      rethrow;
    } catch (_) {
      // Never echo an HTTP request, a file name or a credential to the host.
      throw PlatformException(code: 'unavailable');
    }
  }

  Future<_Route> _local(
    SessionKey owner,
    String account,
    Object? key,
    bool map,
  ) async {
    if (key is! String || key.length != 64) throw const _Failure('unavailable');
    final tracks = await autoTracks(await directory(owner), account);
    final track = tracks.firstWhere((entry) => entry.key == key);
    return (
      route: await track.read(),
      title: track.title,
      event: track.pack.id,
      step: track.step['id'] as int?,
      seconds: null,
      // Only scan tile sizes for the chosen leg, never for the whole picker.
      tiles: map ? await Pack.open(track.pack.dir) : null,
    );
  }

  Future<_Route> _calculate(SessionKey owner, Map args) async {
    final from = Location.read([args['fromLon'], args['fromLat']]).coordinates;
    final profile = args['profile'] ?? 'fast';
    if (!const {'fast', 'winding', 'scenic'}.contains(profile)) {
      throw const _Failure('unavailable');
    }
    final service = RoadbookService(client, owner, 0, null);
    final planner = SoloPlanner(
      (body) async {
        await _verify(owner);
        // The service also supports the scenic variant on a single leg.
        if (profile == 'scenic' && !args.containsKey('loopKm')) {
          body['profile'] = 'scenic';
        }
        final leg = await service.route(body);
        if (leg['error'] != null && leg['unroutable'] != true) {
          await _verify(owner);
          throw const _Failure('offline');
        }
        return leg;
      },
      (centers) async {
        await _verify(owner);
        final stations = await client.dio.post<Map<String, dynamic>>(
          '/fuel/stations',
          data: {'centers': centers},
          options: Options(
            extra: {AuthInterceptor.sessionKey: owner},
            receiveTimeout: const Duration(seconds: 15),
          ),
        );
        return stations.data;
      },
    );
    try {
      final SoloPlan plan;
      if (args.containsKey('loopKm')) {
        final km = args['loopKm'] as int;
        final variant = args['variant'] as int? ?? 0;
        if (!const {40, 80, 120}.contains(km) || variant < 0 || variant > 3) {
          throw const _Failure('unavailable');
        }
        plan = await planner.loop(from, km, variant);
      } else {
        final to = Location.read([args['lon'], args['lat']]).coordinates;
        if (metersBetween(from, to) > 150000) throw const _Failure('too_far');
        final name = (args['label'] as String? ?? '').trim();
        plan = await planner.destination(
          from,
          to,
          name.isEmpty ? 'Destination' : name,
          options: SoloRouteOptions(
            winding: profile == 'winding',
            avoidHighways: args['avoidHighways'] as bool? ?? false,
            avoidTolls: args['avoidTolls'] as bool? ?? false,
          ),
        );
      }
      return (
        route: GuideRoute.read(jsonDecode(prepareReplay(plan.route))),
        title: plan.title,
        event: null,
        step: null,
        seconds: plan.seconds,
        tiles: null,
      );
    } finally {
      service.close();
    }
  }

  Map<String, Object?> _checkpoint(
    String account,
    _Route ride,
    GuideOptions options, {
    int? crewSelf,
  }) {
    final session = GuideSession(ride.route);
    final now = DateTime.now().millisecondsSinceEpoch;
    final online = ride.event == null || crewSelf != null;
    final frame = (GuideNotificationFrames()..project(true)).next(
      session,
      GuideScene.read(session, now),
      now,
      voice: false,
      discreet: options.discreet,
      force: true,
      online: online,
      autoMap: options.autoMap,
    );
    return {
      'account': account,
      'title': ride.title,
      'event': ?ride.event,
      'crewSelf': ?crewSelf,
      'crewEnabled': crewSelf != null,
      'step': ?ride.step,
      if (ride.tiles case final pack? when pack.id == ride.event)
        ...pack.projectedTiles,
      'online': online,
      'network': online,
      'meters': ride.route.length.round(),
      'seconds': ?ride.seconds,
      'frame': frame!,
      ...GuideTransfer().save(session, options, false),
    };
  }
}
