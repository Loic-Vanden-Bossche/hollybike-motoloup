import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/notification/background/app_notifications.dart';

import '../service/my_position_repository.dart';
import 'recording_progress.dart';
import 'service_guide.dart';
import 'service_journal.dart';

class LocationBackgroundRunner {
  static const _locChannelName = 'com.hollybike/location_service';
  static const _methodStart = 'start';
  static const _methodStop = 'stop';
  static const _methodPosition = 'position';
  static const _methodUpdateNotification = 'updateNotification';

  final MethodChannel _locChannel = const MethodChannel(_locChannelName);
  final MyPositionServiceRepository _positionRepository;
  final Future<void> Function() _prepare;
  final int Function() _elapsed;

  LocationBackgroundRunner({
    MyPositionServiceRepository? repository,
    Future<void> Function()? prepare,
    int Function()? elapsed,
  }) : _positionRepository = repository ?? MyPositionServiceRepository(),
       _prepare = prepare ?? AppNotifications.init,
       _elapsed = elapsed ?? _clock();

  static int Function() _clock() {
    final timer = Stopwatch()..start();
    return () => timer.elapsedMilliseconds;
  }

  StreamSubscription<Position>? _positionSubscription;
  Future<void> _operations = Future.value();
  int _generation = 0;
  ServiceJournal? _local;
  Future<void>? _pendingWrite;
  String? _guideId;
  ServiceGuide? _guide;
  Timer? _testDrive;
  bool get _hasOwner => _running || _local != null || _guideId != null;
  bool _retryingProvider = false;
  bool _running = false, _guiding = false, _fast = false, _writing = false;
  static const _recordInterval = Duration(seconds: 5);
  int? _lastWrite;
  RecordingProgress _progress = RecordingProgress();

  Future<void> initialize() async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    _locChannel.setMethodCallHandler(dispatch);
  }

  // Never overlap two Android providers. Invalidate callbacks immediately,
  // even when a previous initialization or stream cancellation is pending.
  Future<void> _enqueue(Future<void> Function() change) {
    final operation = _operations.then((_) => change());
    _operations = operation.catchError((Object _) {});
    return operation;
  }

  Future<Object?> dispatch(MethodCall call) async {
    if (call.method != 'takeGuide') {
      await handle(call);
      return null;
    }
    Map? transfer;
    await _enqueue(() async {
      final guide = _guide;
      if (guide == null || guide.id != call.arguments) return;
      transfer = guide.snapshot();
      guide.dispose();
      _guide = null;
    });
    return transfer;
  }

  Future<void> handle(MethodCall call) async {
    switch (call.method) {
      case 'startAutoGuide':
      case 'simulateGuide':
        await _enqueue(() async {
          final data = call.arguments as Map;
          final simulate = call.method == 'simulateGuide';
          if (_guideId != null || simulate && _hasOwner) {
            throw StateError('Navigation déjà active');
          }
          final guide = ServiceGuide(
            data['id'] as String,
            simulate ? {...data, 'simulation': true} : data,
            _post,
          );
          _retryingProvider = false;
          _guideId = guide.id;
          _guiding = true;
          _guide = guide;
          if (simulate) {
            // The host's AUTO_DRIVE mode bypasses the real provider. These
            // samples go only to the matcher, never to the journal or club.
            _testDrive = Timer.periodic(const Duration(seconds: 1), (timer) {
              if (guide != _guide || guide.session.arrived) {
                timer.cancel();
                return;
              }
              final route = guide.session.original;
              final at = ((timer.tick - 1) * 14.0).clamp(0.0, route.length);
              final point = route.point(at);
              guide.accept(
                Position(
                  latitude: point.y,
                  longitude: point.x,
                  timestamp: DateTime.now(),
                  accuracy: 3,
                  altitude: 0,
                  altitudeAccuracy: 0,
                  heading:
                      point.heading(
                        route.point((at + 12).clamp(0.0, route.length)),
                      ) %
                      360,
                  headingAccuracy: 0,
                  speed: at == route.length ? 0 : 14,
                  speedAccuracy: 0,
                ),
              );
            });
          } else if (_positionSubscription == null || !_fast) {
            await _listen(_generation);
          }
        });
      case 'beginGuide':
        await _enqueue(() async {
          _retryingProvider = false;
          _guideId = call.arguments as String;
          _guiding = true;
          if (_positionSubscription == null || !_fast) {
            await _listen(_generation);
          }
        });
      case 'detachGuide':
        await _enqueue(() async {
          final data = call.arguments as Map;
          if (_guideId != data['id'] || _guideId == null) return;
          _guide?.dispose();
          _guide = ServiceGuide(_guideId!, data, _post);
        });
      case 'guideAction':
        final data = call.arguments as Map;
        if (_guide?.id == data['id']) await _guide?.action(data['command']);
      case 'stopGuide':
        await _enqueue(() async {
          if (call.arguments != _guideId) return;
          _testDrive?.cancel();
          _testDrive = null;
          _guide?.dispose();
          _guide = null;
          _guideId = null;
          _guiding = false;
          if (_local == null) await _listen(_generation);
        });
      case 'localStart':
        await _enqueue(() async {
          if (_local != null || _running) {
            throw StateError('Journal déjà ouvert');
          }
          _local = await ServiceJournal.open(call.arguments);
          _resetProgress();
          if (_positionSubscription == null || !_fast) {
            await _listen(_generation);
          }
          _publishLocal(_local!);
          _local!.log.startMotion();
        });
      case 'localStop':
        await _enqueue(() async {
          if (_local?.id != call.arguments) return;
          final log = _local?.log;
          _local = null;
          await log?.stopMotion();
          if (_guideId == null) await _listen(_generation);
          await _pendingWrite;
          _resetProgress();
        });
      case 'stopShared':
        await _enqueue(() async {
          if (!_running) return;
          _running = false;
          if (_guideId == null) await _listen(_generation);
          await _positionRepository.dispose();
          _resetProgress();
        });
      case _methodStart:
        final args = _parseStartArgs(call.arguments);
        final generation = ++_generation;
        _guiding = args.guiding;
        await _enqueue(() => _startStream(args, generation));
      case 'guidance':
        _guiding = call.arguments == true;
        final generation = _generation;
        await _enqueue(() async {
          if (!_running || generation != _generation || _fast == _guiding) {
            return;
          }
          try {
            await _listen(generation);
          } catch (_) {
            _failed(generation);
          }
        });
      case _methodStop:
        _testDrive?.cancel();
        _testDrive = null;
        ++_generation;
        _guiding = false;
        _guideId = null;
        _guide?.dispose();
        _guide = null;
        await _enqueue(_stopStream);
      default:
        throw MissingPluginException('Unsupported method: ${call.method}');
    }
  }

  Future<void> _startStream(_StartArgs args, int generation) async {
    await _stopStream();
    if (generation != _generation) return;
    try {
      if (_guideId != null) await _listen(generation);
      await _prepare();
      if (generation != _generation) return;
      await _positionRepository.init(
        args.token,
        args.host,
        args.eventId,
        refreshToken: args.refreshToken,
        deviceId: args.deviceId,
      );
      _running = true;
      if (generation != _generation) return;
      if (!_positionRepository.recording) {
        throw StateError('Journal GPS indisponible');
      }
      if (_positionSubscription == null) await _listen(generation);
    } catch (_) {
      try {
        _running = false;
        await _positionRepository.dispose();
      } finally {
        if (generation == _generation &&
            _guideId != null &&
            _positionSubscription == null) {
          await _listen(generation);
        }
      }
      if (generation == _generation) rethrow;
    }
  }

  Future<void> _listen(int generation) async {
    final old = _positionSubscription;
    _positionSubscription = null;
    await old?.cancel();
    if (generation != _generation) return;
    if (!_hasOwner) return;
    _fast = _guiding || _local != null;
    final settings = AndroidSettings(
      // Use Android's provider even when the Play Services client is unavailable.
      forceLocationManager: true,
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      intervalDuration: _fast ? const Duration(seconds: 1) : _recordInterval,
    );
    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: settings).listen(
          (position) => _sample(position, generation),
          onError: (Object _) {
            // A temporary provider error can be followed by a valid fix. The
            // navigation watchdog independently expires the previous sample.
          },
          onDone: () => _failed(generation),
        );
  }

  void _sample(Position position, int generation) {
    if (generation != _generation) return;
    _retryingProvider = false;
    final guide = _guide;
    final local = _local;
    if (local != null) {
      unawaited(
        _post('localFix', {'id': local.id, 'position': position.toJson()}),
      );
    }
    if (guide != null) {
      guide.accept(position);
    } else if (_guiding) {
      // Local, high-frequency guidance must not wait for disk or the network.
      unawaited(
        _post('guideFix', {
          'lat': position.latitude,
          'lng': position.longitude,
          'ts': position.timestamp.millisecondsSinceEpoch,
          'accuracy': position.accuracy,
          'speed': position.speed,
          'heading': position.heading,
        }),
      );
    }

    if (local != null) {
      if (!_writing) {
        _writing = true;
        _pendingWrite = _recordLocal(local, position);
      }
      return;
    }
    if (!_running) return;

    // Keep the original shared cadence across stream restarts and batched fixes.
    // Use real elapsed time, not timestamps inside an Android location batch.
    final now = _elapsed();
    if (_writing ||
        _lastWrite != null &&
            now - _lastWrite! < _recordInterval.inMilliseconds) {
      return;
    }
    _lastWrite = now;
    _writing = true;
    unawaited(_record(position, generation));
  }

  void _publishLocal(ServiceJournal local) {
    final metrics = _progress.take(
      local.log.fixes,
      personalMeters: local.ride?.meters,
      breaks: local.breaks,
    );
    if (metrics != null) {
      unawaited(_post('localMetrics', {'id': local.id, ...metrics}));
    }
  }

  Future<void> _recordLocal(ServiceJournal local, Position position) async {
    try {
      if (await local.append(position)) {
        unawaited(
          _post('localWrite', {'id': local.id, 'fix': local.log.fixes.last}),
        );
        _publishLocal(local);
        if (local.log.full && local == _local) {
          _local = null;
          await local.log.stopMotion();
          // Use the existing terminal message so Android releases the service.
          await _post('localFailed', {'id': local.id, 'full': true});
        }
      }
    } catch (_) {
      if (local == _local) {
        _local = null;
        await local.log.stopMotion();
        unawaited(_post('localFailed', {'id': local.id}));
      } else {
        rethrow;
      }
    } finally {
      _writing = false;
    }
  }

  Future<void> _record(Position position, int generation) async {
    try {
      await _positionRepository.callback(position);
      // The guide can still own the same provider after sharing has ended.
      // A late journal callback must never reactivate that former owner.
      if (!_running || generation != _generation) return;
      if (!_positionRepository.recording) {
        _failed(generation);
        return;
      }

      final metrics = _progress.take(
        _positionRepository.recordedFixes,
        connected: _positionRepository.connected,
      );
      if (metrics != null) {
        unawaited(_post(_methodUpdateNotification, metrics));
      }
      unawaited(
        _post(_methodPosition, {
          'lat': position.latitude,
          'lng': position.longitude,
          'ts': position.timestamp.toIso8601String(),
          'accuracy': position.accuracy,
        }),
      );
    } catch (_) {
      if (_running) _failed(generation);
    } finally {
      if (generation == _generation) _writing = false;
    }
  }

  Future<void> _post(String method, [Map<String, Object>? data]) async {
    try {
      await _locChannel.invokeMethod<void>(method, data);
    } catch (_) {
      // An unavailable UI bridge must never interrupt the journal.
    }
  }

  void _failed(int generation) {
    if (generation != _generation) return;
    final failed = ++_generation;
    final local = _local;
    final wasShared = _running;
    unawaited(
      _enqueue(() async {
        try {
          await _stopStream();
        } catch (_) {
          // The UI receives the recording failure below, including flush errors.
        } finally {
          if (failed == _generation) {
            if (local != null) await _post('localFailed', {'id': local.id});
            if (wasShared) await _post('recordingFailed');
            final id = _guideId;
            if (id != null) {
              // A provider that keeps closing before its first sample must
              // not spin a hot restart loop with the screen off.
              if (_retryingProvider) {
                await _post('guideFinished', {'id': id});
              } else {
                _retryingProvider = true;
                try {
                  await _listen(failed);
                } catch (_) {
                  await _post('guideFinished', {'id': id});
                }
              }
            }
          }
        }
      }),
    );
  }

  void _resetProgress() {
    _progress = RecordingProgress();
    _lastWrite = null;
    _writing = false;
  }

  Future<void> _stopStream() async {
    final old = _positionSubscription;
    _positionSubscription = null;
    final log = _local?.log;
    _local = null;
    await log?.stopMotion();
    try {
      await old?.cancel();
      await _pendingWrite;
      _resetProgress();
    } finally {
      if (_running) {
        _running = false;
        await _positionRepository.dispose();
      }
    }
  }

  _StartArgs _parseStartArgs(dynamic arguments) {
    final map = arguments;
    if (map is! Map) {
      throw ArgumentError('Expected Map arguments for start');
    }

    final token = map['token']?.toString();
    final host = map['host']?.toString();
    final eventId = map['eventId']?.toString();
    final refreshToken = map['refreshToken']?.toString() ?? '';
    final deviceId = map['deviceId']?.toString() ?? '';

    if (_isBlank(token) || _isBlank(host) || _isBlank(eventId)) {
      throw ArgumentError('Missing token/host/eventId');
    }

    return _StartArgs(
      guiding: map['guiding'] == true,
      token: token!,
      host: host!,
      eventId: eventId!,
      refreshToken: refreshToken,
      deviceId: deviceId,
    );
  }

  bool _isBlank(String? value) => value == null || value.trim().isEmpty;
}

class _StartArgs {
  const _StartArgs({
    required this.guiding,
    required this.token,
    required this.host,
    required this.eventId,
    required this.refreshToken,
    required this.deviceId,
  });

  final bool guiding;
  final String token;
  final String host;
  final String eventId;
  final String refreshToken;
  final String deviceId;
}
