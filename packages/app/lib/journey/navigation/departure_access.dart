import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/notification/permission.dart';
import 'package:permission_handler/permission_handler.dart';

import 'guide_preferences.dart';

enum RideBlock {
  gps(
    'Activez la localisation du téléphone pour trouver votre position.',
    'Activer le GPS',
  ),
  location(
    'Autorisez la localisation pendant l’utilisation de HollyBike.',
    'Autoriser la localisation',
  ),
  locationSettings(
    'Dans Autorisations, accordez la localisation à HollyBike.',
    'Réglages de l’application',
  ),
  notification(
    'La notification permet de suivre le trajet même écran éteint.',
    'Autoriser les notifications',
  ),
  notificationSettings(
    'Activez les notifications de HollyBike pour garder le suivi écran éteint.',
    'Réglages de l’application',
  ),
  unavailable(
    'Impossible de vérifier les autorisations du téléphone.',
    'Réessayer',
  );

  final String description, action;
  const RideBlock(this.description, this.action);

  bool get external =>
      this == gps || this == locationSettings || this == notificationSettings;
}

/// Probe without prompting. Only the permission selected by the rider can
/// trigger an Android dialog. A route calculation needs no notification.
class RideAccess {
  const RideAccess();

  Future<RideBlock?> check({
    required bool notifications,
    RideBlock? ask,
  }) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return RideBlock.gps;
      final status = ask == RideBlock.location
          ? await Permission.locationWhenInUse.request()
          : await Permission.locationWhenInUse.status;
      if (!status.isGranted) {
        return status.isPermanentlyDenied || status.isRestricted
            ? RideBlock.locationSettings
            : RideBlock.location;
      }
      if (notifications) {
        final status = ask == RideBlock.notification
            ? await NotificationAccess.request()
            : await Permission.notification.status;
        if (!status.isGranted) {
          return status.isPermanentlyDenied || status.isRestricted
              ? RideBlock.notificationSettings
              : RideBlock.notification;
        }
      }
      return null;
    } catch (_) {
      return RideBlock.unavailable;
    }
  }

  Future<bool> open(RideBlock block) => block == RideBlock.gps
      ? Geolocator.openLocationSettings()
      : openAppSettings();
}

Future<bool> ensureRideAccess(
  BuildContext context, {
  bool recording = false,
  RideAccess? access,
}) async {
  // Local test hosts and injected GPS streams have no Android permissions.
  if (!Platform.isAndroid && access == null) return true;
  final probe = access ?? const RideAccess();
  final origin = ModalRoute.of(context);
  final block = await probe.check(notifications: recording);
  if (!context.mounted || origin?.isCurrent == false) return false;
  if (block == null) return true;
  final allowed = await showRideSheet<bool>(
    context: context,
    builder: (_) => _AccessSheet(probe, block, recording),
  );
  return allowed == true && context.mounted && origin?.isCurrent != false;
}

class _AccessSheet extends StatefulWidget {
  final RideAccess access;
  final RideBlock block;
  final bool notifications;
  const _AccessSheet(this.access, this.block, this.notifications);
  @override
  State<_AccessSheet> createState() => _AccessSheetState();
}

class _AccessSheetState extends State<_AccessSheet>
    with WidgetsBindingObserver {
  late RideBlock _block = widget.block;
  bool _checking = false, _inSettings = false, _failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_inSettings && state == AppLifecycleState.resumed) {
      _inSettings = false;
      unawaited(_check());
    }
  }

  Future<void> _act() async {
    if (!_block.external) return _check(ask: _block);
    _inSettings = true;
    try {
      if (await widget.access.open(_block)) return;
    } catch (_) {
      // Some Android variants don't expose a settings intent.
    }
    if (!mounted || !_inSettings) return;
    setState(() {
      _inSettings = false;
      _failed = true;
    });
  }

  Future<void> _check({RideBlock? ask}) async {
    if (_checking || ModalRoute.isCurrentOf(context) != true) return;
    setState(() => _checking = true);
    final next = await widget.access.check(
      notifications: widget.notifications,
      ask: ask,
    );
    if (!mounted) return;
    if (ModalRoute.isCurrentOf(context) != true) {
      setState(() => _checking = false);
      return;
    }
    if (next == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _checking = false;
        _failed = false;
        _block = next;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RideSheetHeader(
          title: 'Avant de continuer',
          subtitle: _block.description,
          icon:
              _block == RideBlock.notification ||
                  _block == RideBlock.notificationSettings
              ? Icons.notifications_outlined
              : Icons.my_location_rounded,
        ),
        FilledButton(
          onPressed: _checking ? null : _act,
          child: Text(_block.action),
        ),
        if (_failed) ...[
          const Text('Ouvrez les paramètres du téléphone puis revenez ici.'),
          TextButton(
            onPressed: _checking ? null : _check,
            child: const Text('Vérifier à nouveau'),
          ),
        ],
      ],
    ),
  );
}

enum _BackgroundStatus {
  unsupported('Écran éteint indisponible sur cet appareil'),
  disabled('Guidage écran éteint désactivé'),
  available('Guidage écran éteint disponible'),
  gps('Écran éteint · GPS désactivé'),
  location('Écran éteint · Localisation requise'),
  notification('Écran éteint · Notifications requises'),
  unknown('Écran éteint · À vérifier');

  final String label;
  const _BackgroundStatus(this.label);

  bool get configurable => this != unsupported && this != available;
}

Future<_BackgroundStatus> _backgroundStatus() async {
  if (!Platform.isAndroid) return _BackgroundStatus.unsupported;
  if (!(await readGuideOptions()).background) {
    return _BackgroundStatus.disabled;
  }
  return switch (await const RideAccess().check(notifications: true)) {
    null => _BackgroundStatus.available,
    RideBlock.gps => _BackgroundStatus.gps,
    RideBlock.location ||
    RideBlock.locationSettings => _BackgroundStatus.location,
    RideBlock.notification ||
    RideBlock.notificationSettings => _BackgroundStatus.notification,
    RideBlock.unavailable => _BackgroundStatus.unknown,
  };
}

class DepartureAudioCheck extends StatefulWidget {
  const DepartureAudioCheck({super.key});
  @override
  State<DepartureAudioCheck> createState() => _DepartureAudioCheckState();
}

class _DepartureAudioCheckState extends State<DepartureAudioCheck>
    with WidgetsBindingObserver {
  Future<_BackgroundStatus> _status = _backgroundStatus();

  void _refreshStatus() {
    final status = _backgroundStatus();
    setState(() {
      _status = status;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
    }
  }

  @override
  Widget build(BuildContext context) => RideAction(
    icon: Icons.headset_mic_outlined,
    label: 'Tester l’intercom',
    detail: FutureBuilder<_BackgroundStatus>(
      future: _status,
      builder: (_, state) =>
          Text(state.data?.label ?? 'Vérification du guidage…'),
    ),
    onTap: () async {
      await showDepartureAudio(context);
      if (mounted) _refreshStatus();
    },
  );
}

Future<void> showDepartureAudio(BuildContext context) =>
    showRideSheet<void>(context: context, builder: (_) => const _AudioSheet());

class _AudioSheet extends StatefulWidget {
  const _AudioSheet();
  @override
  State<_AudioSheet> createState() => _AudioSheetState();
}

class _AudioSheetState extends State<_AudioSheet> {
  static const _voice = MethodChannel('com.hollybike/guidance');
  bool _testing = false, _used = false, _checking = false;
  String? _result, _error;
  Future<_BackgroundStatus> _status = _backgroundStatus();

  @override
  void dispose() {
    if (_used) unawaited(_release());
    super.dispose();
  }

  Future<void> _release() async {
    try {
      await _voice.invokeMethod<void>('release');
    } on PlatformException {
      // The activity may have already stopped.
    } on MissingPluginException {
      // No audio device on this host.
    }
  }

  Future<void> _test() async {
    setState(() => _testing = _used = true);
    Object? result;
    try {
      final ready = await _voice.invokeMethod<bool>('prepare');
      if (!mounted) return;
      if (ModalRoute.isCurrentOf(context) != true) {
        setState(() => _testing = false);
        return;
      }
      if (ready == true) {
        result = await _voice.invokeMethod<Object>(
          'speak',
          'Test de guidage HollyBike. Bonne route !',
        );
      }
    } on PlatformException {
      // Keep visual guidance available when there is no local French voice.
    } on MissingPluginException {
      // No speech plugin on this device.
    }
    if (!mounted) return;
    setState(() {
      _testing = false;
      _result = switch (result) {
        true => 'Test envoyé. Si vous n’entendez rien, vérifiez le volume et la sortie Bluetooth.',
        'busy' => 'Audio occupé. Réessayez après votre appel.',
        _ => 'Voix indisponible. Vérifiez la synthèse vocale française hors ligne sur votre téléphone.',
      };
    });
  }

  Future<void> _enable() async {
    setState(() => _checking = true);
    final granted = await ensureRideAccess(context, recording: true);
    if (!mounted) return;
    final options = await readGuideOptions();
    final failed =
        granted &&
        !options.background &&
        !await saveGuideOptions(options.copyWith(background: true));
    if (mounted) {
      setState(() {
        _status = _backgroundStatus();
        _checking = false;
        _error = failed ? 'Impossible d’enregistrer ce réglage.' : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const RideSheetHeader(
          title: 'Voix et intercom',
          icon: Icons.headset_mic_outlined,
          subtitle: 'Connectez votre intercom. Le test utilise la sortie audio du téléphone, sans lancer le guidage.',
        ),
        FilledButton.icon(
          onPressed: _testing || _checking ? null : _test,
          icon: const Icon(Icons.volume_up_rounded),
          label: Text(_testing ? 'Préparation…' : 'Tester la voix'),
        ),
        if (_result != null) Semantics(liveRegion: true, child: Text(_result!)),
        const Divider(),
        FutureBuilder<_BackgroundStatus>(
          future: _status,
          builder: (_, state) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                state.data?.label ?? 'Vérification du guidage…',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (state.data?.configurable == true)
                OutlinedButton(
                  onPressed: _checking || _testing ? null : _enable,
                  child: const Text('Configurer le guidage écran éteint'),
                ),
            ],
          ),
        ),
        if (_error != null) Text(_error!),
        const Text(
          'Pendant le guidage, activez la voix pour entendre les indications. Le test ne change pas vos réglages audio.',
        ),
      ],
    ),
  );
}
