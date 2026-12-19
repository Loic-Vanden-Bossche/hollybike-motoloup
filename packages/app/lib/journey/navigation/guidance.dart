import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import 'guide_route.dart';
import 'guide_session.dart';
import 'guide_panel.dart';

GuideRoute _read(String raw) => GuideRoute.read(jsonDecode(raw));

GuideRoute _readLink(Map<String, dynamic> response) {
  final raw = jsonEncode({
    'type': 'Feature',
    'geometry': {'type': 'LineString', 'coordinates': response['shape']},
    'properties': {'junctions': response['junctions']},
  });
  return GuideRoute.read(jsonDecode(prepareReplay(raw)), connector: true);
}

Future<void> openGuidance(
  BuildContext context, {
  required String title,
  required Future<String?> track,
  Stream<Position>? positions,
  bool offline = false,
  Widget? banner,
}) async {
  final auth = context.read<AuthBloc>();
  final session = auth.state.authSession?.key;
  final origin = ModalRoute.of(context);
  final nav = Navigator.of(context);
  if (session == null) return;
  late final GuideRoute route;
  try {
    final raw = await track;
    if (raw == null) throw const FormatException();
    route = await compute(_read, raw);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tracé indisponible pour le guidage.')),
      );
    }
    return;
  }
  if (!context.mounted ||
      auth.state.authSession?.key != session ||
      origin?.isCurrent != true) {
    return;
  }
  final library = context.read<OfflineLibrary?>();
  final stream =
      positions ?? (library?.active == null ? null : library!.localPositions);
  final client = context.read<DioClient>();
  await nav.push<void>(
    MaterialPageRoute(
      builder: (_) => BlocListener<AuthBloc, AuthState>(
        bloc: auth,
        listenWhen: (_, state) => state.authSession?.key != session,
        listener: (_, _) {
          if (origin?.isActive == true) nav.popUntil((r) => r == origin);
        },
        child: GuidancePage(
          title: title,
          banner: banner,
          route: route,
          positions: stream,
          router: offline
              ? null
              : () => RoadbookService(client, session, 0, null),
        ),
      ),
    ),
  );
}

class GuidancePage extends StatefulWidget {
  final String title;
  final Widget? banner;
  final GuideRoute route;
  final Stream<Position>? positions;
  final RoadbookService Function()? router;
  const GuidancePage({
    super.key,
    required this.title,
    required this.route,
    this.positions,
    this.banner,
    this.router,
  });
  @override
  State<GuidancePage> createState() => _GuidancePageState();
}

class _GuidancePageState extends State<GuidancePage>
    with WidgetsBindingObserver {
  static const _voice = MethodChannel('com.hollybike/guidance');
  static const _display = MethodChannel('com.hollybike/ride_display');
  late final GuideSession _session = GuideSession(widget.route);
  RoadbookService? _router;
  StreamSubscription<Position>? _subscription;
  Timer? _timer;
  bool _active = false,
      _current = false,
      _foreground = true,
      _speaking = false,
      _preparing = false,
      _asking = false;
  bool? _sun;
  String? _issue;
  int _revision = 0;
  int get now => DateTime.now().millisecondsSinceEpoch;
  bool _valid(int version) => mounted && _active && version == _revision;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  Future<bool> _audio(String command, [String? text]) async {
    try {
      return await _voice.invokeMethod<bool>(command, text) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _awake(bool value) async {
    try {
      await _display.invokeMethod<void>('keepAwake', value);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  void _sync() {
    final running = _foreground && _current;
    if (_active == running) return;
    _active = running;
    _revision++;
    _timer?.cancel();
    _subscription?.cancel();
    _subscription = null;
    _session.cancel();
    unawaited(_awake(running));
    if (!running) {
      unawaited(_audio('stop'));
      return;
    }
    unawaited(_locate(_revision));
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_session.fix == null && _issue == null && timer.tick >= 18) {
        _lost('Signal GPS indisponible');
      }
      if (_session.fix != null && !_session.fresh(now) && _issue == null) {
        _lost('Signal GPS perdu');
      }
    });
  }

  void _lost(String reason) {
    if (!mounted || !_active) return;
    _session.cancel();
    unawaited(_audio('stop'));
    setState(() => _issue = reason);
  }

  Future<void> _locate(int version, {bool ask = false}) async {
    try {
      await _subscription?.cancel();
      if (!_valid(version)) return;
      var stream = widget.positions;
      if (stream == null) {
        if (!await Geolocator.isLocationServiceEnabled()) {
          if (_valid(version)) _lost('GPS désactivé');
          return;
        }
        var permission = await Geolocator.checkPermission();
        if (!_valid(version)) return;
        if (permission == LocationPermission.denied && !_asking) {
          _asking = true;
          try {
            permission = await Geolocator.requestPermission();
          } finally {
            _asking = false;
          }
        }
        if (!_valid(version)) return;
        if (permission != LocationPermission.always &&
            permission != LocationPermission.whileInUse) {
          _lost('Localisation non autorisée');
          if (ask) await Geolocator.openAppSettings();
          return;
        }
        stream = Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            forceLocationManager: true,
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
            intervalDuration: const Duration(seconds: 1),
          ),
        );
      }
      if (!_valid(version)) return;
      _subscription = stream.listen(
        (p) {
          if (!_valid(version)) return;
          final fix = GuideFix(
            Location(p.longitude, p.latitude),
            p.timestamp.millisecondsSinceEpoch,
            p.accuracy,
            p.speed,
            p.heading,
          );
          if (!_session.accept(fix, now)) {
            if (!_session.fresh(now)) _lost('GPS imprécis');
            return;
          }
          _issue = null;
          if (_speaking) {
            final message = _session.announcement();
            if (message != null) unawaited(_say(message, version));
          }
          final router = _router;
          if (router != null) {
            final request = _session.request(now);
            if (request != null) unawaited(_rejoin(router, request, version));
          }
          setState(() {});
        },
        onError: (_) {
          if (_valid(version)) _lost('GPS indisponible');
        },
        onDone: () {
          if (_valid(version)) _lost('Enregistrement interrompu');
        },
      );
    } catch (_) {
      if (_valid(version)) _lost('GPS indisponible');
    }
  }

  Future<void> _rejoin(
    RoadbookService service,
    ReturnRequest request,
    int version,
  ) async {
    GuideRoute? link;
    try {
      final result = await service.route(request.body);
      if (result['shape'] is List &&
          _valid(version) &&
          _session.pending == request) {
        link = await compute(_readLink, result);
      }
    } catch (_) {
      // Preserve the original, even on a timeout or malformed response.
    }
    if (!_valid(version) || service != _router || _session.pending != request) {
      return;
    }
    final installed = _session.install(request, link, now);
    setState(() {});
    if (_speaking && installed) {
      await _say(_session.announcement() ?? 'Liaison vers le tracé', version);
    }
  }

  Future<void> _toggleRejoin() async {
    if (_session.moving && _session.fresh(now)) return;
    if (_router != null) {
      _router!.close();
      _session.cancel();
      setState(() => _router = null);
      return;
    }
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: 'Rejoindre le tracé ?',
      message: 'En cas d’écart confirmé, HollyBike transmettra votre position et un point de retour au calculateur routier via votre serveur. Aucune diffusion au groupe. Une connexion est nécessaire. Ce choix vaut pour ce guidage.',
      confirmLabel: 'Activer',
    );
    if (!mounted || ok != true) return;
    setState(() => _router = widget.router?.call());
  }

  Future<void> _say(String text, int version) async {
    if (!await _audio('speak', text) && _valid(version) && _speaking) {
      setState(() => _speaking = false);
      _feedback('Sortie audio indisponible. Le guidage visuel reste actif.');
    }
  }

  void _feedback(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleVoice() async {
    if (_preparing) return;
    if (_speaking) {
      setState(() => _speaking = false);
      await _audio('stop');
      return;
    }
    setState(() => _preparing = true);
    final enabled = await _audio('prepare');
    if (!mounted) return;
    setState(() {
      _speaking = enabled;
      _preparing = false;
    });
    if (!enabled) {
      _feedback(
        'Voix indisponible. Installez une voix française hors connexion dans les réglages Android.',
      );
    } else if (_active) {
      final message = _issue == null && _session.fresh(now)
          ? _session.announcement()
          : null;
      await _say(message ?? 'Guidage vocal activé', _revision);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _revision++;
    _timer?.cancel();
    _subscription?.cancel();
    _router?.close();
    if (_active) unawaited(_awake(false));
    unawaited(_audio('release'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final day = _sun ?? (Theme.of(context).brightness == Brightness.light);
    return GuidePanel(
      title: widget.title,
      banner: widget.banner,
      session: _session,
      day: day,
      issue: _issue,
      now: now,
      voice: _speaking,
      preparing: _preparing,
      onVoice: _toggleVoice,
      recalculate: _router != null,
      onRecalculate: widget.router == null ? null : _toggleRejoin,
      onSun: () => setState(() => _sun = !day),
      retry: () => _locate(++_revision, ask: true),
    );
  }
}
