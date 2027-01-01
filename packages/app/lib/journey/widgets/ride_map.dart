import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/journey/utils/replay_memories.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user_journey/screens/user_journey_map/journey_sketch.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// One local document for both event maps and recorded journeys.
/// Flutter owns network access to signed tracks, participant data and photos.
class RideMap extends StatefulWidget {
  const RideMap({
    super.key,
    required this.fileUrl,
    this.localGeoJson,
    required this.title,
    required this.onReady,
    required this.onFallback,
    this.event = false,
    this.live,
    this.onLiveAction,
    this.onFuelRoute,
    this.eventId,
    this.stepId,
    this.journeyId,
    this.onViewerChanged,
    this.positions,
    this.images = const [],
  });

  final String? fileUrl;
  final String? localGeoJson;
  final String title;
  final bool event;
  final RideStage? live;
  final ValueChanged<String>? onLiveAction;
  final Future<Map<String, dynamic>?> Function(Map<String, dynamic> trip)?
  onFuelRoute;
  final int? eventId;
  final int? stepId;
  final int? journeyId;
  final ValueChanged<bool>? onViewerChanged;
  final UserPositionsBloc? positions;
  final List<GeolocatedEventImage> images;
  final VoidCallback onReady;
  final VoidCallback onFallback;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  State<RideMap> createState() => RideMapState();
}

class RideMapState extends State<RideMap> with WidgetsBindingObserver {
  String get _url =>
      'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/${widget.live == null ? "index" : "live"}.html';
  static const _credits = {
    'https://openfreemap.org/',
    'https://openmaptiles.org/',
    'https://www.openstreetmap.org/copyright',
    'https://www.rainviewer.com/',
  };
  final _client = http.Client();
  final _avatars = <int, String>{};
  InAppWebViewController? _controller;
  StreamSubscription? _positions;
  Timer? _timeout;
  ReplayMemories? _memories;
  bool _ready = false;
  bool _started = false;
  bool _failed = false;
  Association? _club;
  late bool _day;
  ({MapPalette? light, MapPalette? dark})? _palettes;

  Map<String, Object?> get _mapTheme => {
    'day': _day,
    'light': ?_palettes?.light?.web,
    'dark': ?_palettes?.dark?.web,
  };
  int _selection = 0;
  late Future<String?> _source;
  late Future<String?> _track;
  List<double>? _selectedPhoto;
  Future<String?> get preparedTrack => _track;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
    if (_failed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFallback();
      });
    }
    _positions = widget.positions?.stream.listen((_) {
      if (_failed) {
        setState(() {});
      } else if (_ready && !_hidden) {
        _syncPeople();
      }
    });
  }

  void _syncPeople({bool initial = false}) {
    _send(widget.live == null ? 'syncEvent' : 'syncLivePeople', {
      'positions': _people(),
      if (initial && widget.live == null) 'photos': _photos(),
    });
  }

  Future<void> liveFix(Map<String, Object> fix) => _send('liveFix', fix);
  Future<void> liveRecording(Map<String, Object> stats) =>
      _send('syncRideRecording', stats);
  Future<void> liveIssue(String? message) => _send('liveIssue', message);
  Future<void> liveFuel(Map<String, Object?> data) =>
      _send('syncLiveFuel', data);
  Future<void> liveRadar(Map<String, Object>? value) =>
      _send('syncDriveRadar', value, optional: true);
  Future<void> liveActive(bool active) =>
      _send(active ? 'resumeRide' : 'suspendRide', null);

  // Read only on entry to the station map. No per-fix round trip or
  // persistent location history is needed to distinguish two loop passes.
  Future<double?> liveProgress() async {
    if (!_ready || _failed || widget.live?.free != false) return null;
    try {
      final value = await _controller?.evaluateJavascript(
        source: 'session?.read(Date.now()).onTrack ? session.meters : null',
      );
      if (value is num && value.isFinite && value >= 0) return value.toDouble();
    } catch (_) {
      // The station map can still acquire its own position after a reload.
    }
    return null;
  }

  void _start() {
    _started = false;
    _ready = false;
    _failed = !RideMap.supported;
    _source = _download();
    _track = _prepare(_source);
    if (!_failed) _timeout = Timer(const Duration(seconds: 22), _fallback);
  }

  Future<String?> _download() async {
    if (widget.localGeoJson != null) return widget.localGeoJson;
    final url = widget.fileUrl;
    if (url == null) return null;
    try {
      final response = await _client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return response.body;
    } catch (_) {
      // The sketch can still show live positions and photos.
    }
    return null;
  }

  Future<String?> _prepare(Future<String?> source) async {
    if (widget.fileUrl == null && widget.localGeoJson == null) {
      return '{"points":[],"metrics":[]}';
    }
    final raw = await source;
    if (raw == null) return null;
    try {
      return await compute(prepareReplay, raw);
    } catch (_) {
      // The Flutter sketch supports disconnected sections as well.
      return null;
    }
  }

  bool _hidden = false, _background = false, _covered = false;

  void _visibility() {
    if (!widget.event || widget.live != null || _failed) return;
    final hidden = _background || _covered;
    if (_hidden == hidden) return;
    _hidden = hidden;
    _updateSurface();
  }

  Future<void> _updateSurface() async {
    if (!_ready || _controller == null) return;
    try {
      if (_hidden) {
        await _controller!.pause();
      } else {
        await _controller!.resume();
        if (mounted && !_hidden) _syncPeople();
      }
    } catch (_) {
      // The WebView can be disposed while a sheet is being dismissed.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.event) {
      _covered =
          !TickerMode.valuesOf(context).enabled ||
          ModalRoute.isCurrentOf(context) == false;
      _visibility();
    }
    final theme = Theme.of(context);
    final day = theme.brightness == Brightness.light;
    final club = ClubScope.of(context);
    final changed = _palettes == null || _day != day;
    _day = day;

    // Replay has its own day/night toggle. Resolve both modes once per club,
    // without reloading tiles or forwarding any identity to the WebView.
    final previous = _palettes;
    if (club == null) {
      final current = mapPalette(theme.colorScheme);
      _palettes = (light: current, dark: current);
    } else if (_club != club) {
      MapPalette? resolve(Brightness value) =>
          mapPalette(HollyTheme.forClub(value, club).colorScheme);
      _palettes = (
        light: resolve(Brightness.light),
        dark: resolve(Brightness.dark),
      );
    }
    _club = club;
    if (_ready && (changed || previous != _palettes)) {
      _send('syncMapTheme', _mapTheme);
    }
  }

  @override
  void didUpdateWidget(RideMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ready && widget.live == null && oldWidget.images != widget.images) {
      _send('syncEvent', {'photos': _photos()});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _background = state != AppLifecycleState.resumed;
    _visibility();
    if (!widget.event && widget.live == null && _background) {
      _send('suspendRide', null);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timeout?.cancel();
    _positions?.cancel();
    _memories?.dispose();
    _client.close();
    _controller = null;
    super.dispose();
  }

  void _fallback() {
    if (!mounted || _failed) return;
    _timeout?.cancel();
    _controller = null;
    _memories?.dispose();
    _memories = null;
    _avatars.clear();
    setState(() {
      _failed = true;
      _ready = false;
    });
    widget.onFallback();
  }

  List<Map<String, Object>> _people() {
    final bloc = widget.positions;
    if (bloc == null) return [];
    final active = bloc.state.userPositions.map((p) => p.userId).toSet();
    _avatars.removeWhere((id, _) => !active.contains(id));
    return bloc.state.userPositions.map((p) {
      final user = bloc.getPositionUser(p);
      final picture = user is UserLoadSuccessEvent
          ? bloc.getUserPicture(user)
          : null;
      final data = <String, Object>{
        'id': p.userId,
        'name': user is UserLoadSuccessEvent ? user.user.username : 'Motard',
        'point': [p.longitude, p.latitude],
        'time': p.time.millisecondsSinceEpoch,
        'speed': p.speed,
        'hasImage': picture is UserPictureLoadSuccessEvent,
      };
      if (picture is UserPictureLoadSuccessEvent) {
        if (_avatars[p.userId] != picture.picturePath) {
          _avatars[p.userId] = picture.picturePath;
          data['image'] = base64Encode(picture.image);
        }
      } else {
        _avatars.remove(p.userId);
      }
      return data;
    }).toList();
  }

  List<double> _point(GeolocatedEventImage photo) => [
    photo.position.longitude,
    photo.position.latitude,
  ];
  List<List<double>> _photos() => widget.images.map(_point).toList();

  Future<void> showPhoto(GeolocatedEventImage? photo) async {
    final selection = ++_selection;
    if (_failed) {
      _selectedPhoto = photo == null ? null : _point(photo);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _failed) setState(() {});
      });
      return;
    }
    if (photo == null) {
      await _send('showPhoto', null);
      return;
    }
    final point = _point(photo);
    await _send('showPhoto', {'point': point});
    try {
      final response = await _client
          .get(Uri.parse(photo.url))
          .timeout(const Duration(seconds: 10));
      if (!mounted || selection != _selection || response.statusCode != 200) {
        return;
      }
      final codec = await ui.instantiateImageCodec(
        response.bodyBytes,
        targetWidth: 160,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (selection == _selection && data != null) {
            await _send('showPhoto', {
              'point': point,
              'image': base64Encode(data.buffer.asUint8List()),
            });
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      // Keep the position marker even if the image is unavailable.
    }
  }

  void _onMessage(String message) {
    if (message == 'ride-context-lost') return _fallback();
    if (!mounted || !_ready || _failed) return;
    if (widget.live != null && message.startsWith('live-ride:')) {
      widget.onLiveAction?.call(message.substring('live-ride:'.length));
    }
    if (widget.event) return;
    if (message == 'ride-viewer-open' || message == 'ride-viewer-closed') {
      widget.onViewerChanged?.call(message == 'ride-viewer-open');
    } else if (message.startsWith('ride-media:')) {
      _memories?.request(message.substring('ride-media:'.length));
    } else if (message == 'ride-immersion' &&
        _memories == null &&
        widget.eventId != null) {
      final memories = _memories = ReplayMemories(
        eventId: widget.eventId!,
        stepId: widget.stepId,
        journeyId: widget.journeyId,
        images: context.read<ImageRepository>(),
        participations: context
            .read<EventParticipationRepository>()
            .eventParticipationsApi,
        client: _client,
        send: (data) => _send('syncMemories', data, optional: true),
      );
      unawaited(
        _track.then((track) async {
          if (track != null && mounted) await memories.load(track);
        }),
      );
    }
  }

  Future<void> replayPhoto(int id) =>
      _send('replayPhoto', 'p$id', optional: true);

  Future<void> closeViewer() => _send('closeViewer', null, optional: true);

  Future<void> recenter() => _send('fit', null);

  Future<void> panPhoto(GeolocatedEventImage photo) =>
      _send('panPhoto', _point(photo));

  // Android wraps one platform controller separately for creation and load
  // callbacks. Only a different platform controller means a different map.
  bool _isCurrent(InAppWebViewController controller) =>
      identical(controller.platform, _controller?.platform);

  Future<void> _send(
    String function,
    Object? data, {
    bool optional = false,
  }) async {
    final controller = _controller;
    if (!_ready || controller == null) return;
    try {
      await controller.evaluateJavascript(
        source: '$function(${jsonEncode(data)})',
      );
    } catch (_) {
      if (!optional && _isCurrent(controller)) _fallback();
    }
  }

  Future<void> _open(InAppWebViewController controller, WebUri? url) async {
    if (url.toString() != _url || _started || !_isCurrent(controller)) return;
    _started = true;
    final track = await _track;
    if (!mounted || !_isCurrent(controller)) return;
    if (track == null) {
      _fallback();
      return;
    }
    final initialTheme = (_day, _palettes);
    final options = jsonEncode({
      'title': widget.title,
      if (widget.live case final live?) 'live': live.display,
      'memories': widget.eventId != null && !widget.event,
      'recording': widget.journeyId != null,
      ..._mapTheme,
      'reduced': MediaQuery.disableAnimationsOf(context),
      'event': widget.event
          ? {'positions': _people(), 'photos': _photos()}
          : null,
    });
    try {
      final ok = await controller.evaluateJavascript(
        source: 'openRide($track,$options)',
      );
      if (!_isCurrent(controller)) return;
      if (ok != true) {
        _fallback();
        return;
      }
      while (_isCurrent(controller)) {
        final ready = await controller.evaluateJavascript(source: 'ready');
        if (!_isCurrent(controller)) return;
        if (ready == true) {
          _ready = true;
          if (initialTheme != (_day, _palettes)) {
            _send('syncMapTheme', _mapTheme);
          }
          _timeout?.cancel();
          if (widget.event) {
            _syncPeople(initial: true);
          }
          if (_hidden) _updateSurface();
          widget.onReady();
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    } catch (_) {
      if (_isCurrent(controller)) _fallback();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return JourneySketch(
        key: ObjectKey(_source),
        source: _source,
        event: widget.event,
        photos: _photos(),
        selection: _selectedPhoto,
        riders: [
          if (widget.positions case final bloc?)
            for (final p in bloc.state.userPositions) [p.longitude, p.latitude],
        ],
        onRetry: () => setState(_start),
      );
    }
    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_url)),
      initialSettings: InAppWebViewSettings(
        webViewAssetLoader: WebViewAssetLoader(
          pathHandlers: [AssetsPathHandler(path: '/assets/')],
        ),
        // The local player stores just the Eco mode preference on this origin.
        domStorageEnabled: true,
        javaScriptBridgeEnabled:
            widget.live != null && widget.onFuelRoute != null,
        javaScriptBridgeOriginAllowList: {
          'https://appassets.androidplatform.net',
        },
        javaScriptBridgeForMainFrameOnly: true,
        javaScriptHandlersForMainFrameOnly: true,
        javaScriptHandlersOriginAllowList: {
          r'^https://appassets\.androidplatform\.net/?$',
        },
        allowFileAccess: false,
        allowContentAccess: false,
        useShouldOverrideUrlLoading: true,
        supportZoom: false,
        transparentBackground: true,
        disableContextMenu: true,
      ),
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      shouldOverrideUrlLoading: (_, action) async {
        final url = action.request.url.toString();
        if (url == _url) return NavigationActionPolicy.ALLOW;
        if (_credits.contains(url) && action.hasGesture == true) {
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        }
        return NavigationActionPolicy.CANCEL;
      },
      onWebViewCreated: (controller) {
        if (mounted && !_failed) _controller = controller;
        if (widget.live != null && widget.onFuelRoute != null) {
          controller.addJavaScriptHandler(
            handlerName: 'rideFuelRoute',
            callback: (JavaScriptHandlerFunctionData data) async {
              if (!_isCurrent(controller) ||
                  !data.isMainFrame ||
                  data.requestUrl.toString() != _url ||
                  data.args.length != 1 ||
                  data.args.first is! Map) {
                return null;
              }
              return widget.onFuelRoute?.call(
                Map<String, dynamic>.from(data.args.first),
              );
            },
          );
        }
      },
      onLoadStop: _open,
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame == true && _isCurrent(controller)) {
          _fallback();
        }
      },
      onConsoleMessage: (controller, message) {
        if (_isCurrent(controller)) _onMessage(message.message);
      },
    );
  }
}
