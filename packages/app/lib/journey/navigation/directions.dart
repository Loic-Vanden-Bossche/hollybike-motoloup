import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/group/crew_route.dart';
import 'package:hollybike/event/group/group_sheets.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/types/position.dart' as place;
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'departure_access.dart';
import 'guidance.dart';
import 'guide_route.dart';

enum _DirectionsAction { hollyBike, maps, waze, copy }

class RideDestination {
  final String title, label;
  final Location point;
  const RideDestination._(this.title, this.label, this.point);

  factory RideDestination.start(place.Position start) => RideDestination._(
    'Rejoindre le départ',
    [start.placeName, start.cityName].nonNulls
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty)
        .toSet()
        .join(' · '),
    Location(start.longitude, start.latitude),
  );

  static RideDestination? club(Map data) {
    final coords = data['point'];
    final name = data['name'];
    if (coords is! List ||
        coords.length != 2 ||
        name is! String ||
        name.trim().isEmpty ||
        name.length > 200) {
      return null;
    }
    try {
      return RideDestination._(
        'Rejoindre ce lieu',
        name.trim(),
        Location.read(coords),
      );
    } on FormatException {
      return null;
    }
  }

  String get coordinates => '${point.y},${point.x}';
  String get name => label.isEmpty ? coordinates : label;

  Future<void> open(
    BuildContext context, {
    VoidCallback? onArrival,
    String activity = 'moto',
  }) async {
    final target = coordinates;
    final auth = context.read<AuthBloc>();
    final session = auth.state.authSession?.key;
    final client = context.read<DioClient?>();
    final origin = ModalRoute.of(context);
    bool active() =>
        context.mounted &&
        origin?.isCurrent == true &&
        auth.state.authSession?.key == session;
    final selected = await showRideSheet<_DirectionsAction>(
      context: context,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: [
          RideSheetHeader(
            title: title,
            icon: Icons.flag_rounded,
            subtitle: name,
          ),
          if (session != null && client != null)
            RideSheetOption(
              icon: Icons.navigation_rounded,
              title: 'Guidage HollyBike',
              subtitle: activity == 'moto'
                  ? 'Itinéraire en ligne · Sans activer le partage'
                  : 'Vélo · Départ et arrivée transmis à BRouter via le serveur',
              onTap: () => Navigator.pop(sheet, _DirectionsAction.hollyBike),
            ),
          for (final (action, label, icon) in const [
            (_DirectionsAction.maps, 'Google Maps', Icons.directions_outlined),
            (_DirectionsAction.waze, 'Waze', Icons.navigation_outlined),
          ])
            if (activity == 'moto' || action != _DirectionsAction.waze)
              RideSheetOption(
                icon: icon,
                title: label,
                trailing: Icon(
                  Icons.open_in_new_rounded,
                  color: Theme.of(sheet).colorScheme.onPrimaryContainer,
                  size: 18,
                ),
                onTap: () => Navigator.pop(sheet, action),
              ),
          RideSheetOption(
            icon: Icons.copy_rounded,
            title: 'Copier les coordonnées',
            subtitle: target,
            onTap: () => Navigator.pop(sheet, _DirectionsAction.copy),
          ),
        ],
      ),
    );
    if (selected == null || !context.mounted || !active()) return;
    if (selected == _DirectionsAction.hollyBike &&
        session != null &&
        client != null) {
      if (!await ensureRideAccess(context) || !context.mounted || !active()) {
        return;
      }
      final fix = await showGroupSheet<Position>(
        context,
        SignalSheet.regroup(destination: name, approachTitle: title),
      );
      if (fix == null ||
          !context.mounted ||
          !active() ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final router = RoadbookService(client, session, 0, null);
      String? track;
      try {
        track = await showRideSheet<String>(
          context: context,
          builder: (_) => _Approach(
            destination: this,
            fix: fix,
            service: router,
            activity: activity,
          ),
        );
      } finally {
        router.close();
      }
      if (track != null &&
          context.mounted &&
          active() &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        // Deliberately omit event, crew and journal. This is a private approach.
        await openGuidance(
          context,
          title: name,
          activity: activity,
          track: Future.value(track),
          onArrival: onArrival,
        );
      }
      return;
    }
    String message;
    try {
      if (selected == _DirectionsAction.copy) {
        await Clipboard.setData(ClipboardData(text: target));
        message = 'Coordonnées copiées';
      } else {
        final uri = selected == _DirectionsAction.waze
            ? Uri.https('www.waze.com', '/ul', {
                'll': target,
                'navigate': 'yes',
              })
            : Uri.https('www.google.com', '/maps/dir/', {
                'api': '1',
                'destination': target,
                'travelmode': activity == 'moto' ? 'driving' : 'bicycling',
              });
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
        message = 'Impossible d’ouvrir l’itinéraire.';
      }
    } catch (_) {
      message = 'Action indisponible sur cet appareil.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

class _Approach extends StatefulWidget {
  final RideDestination destination;
  final String activity;
  final Position fix;
  final RoadbookService service;
  const _Approach({
    required this.destination,
    required this.activity,
    required this.fix,
    required this.service,
  });

  @override
  State<_Approach> createState() => _ApproachState();
}

class _ApproachState extends State<_Approach> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _calculate();
  }

  bool _current() {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return false;
    if (route.isCurrent) return true;
    // A deep link may cover the calculation. Never pop that page or
    // leave a spinner behind it once the calculation has finished.
    Navigator.of(context).removeRoute(route);
    return false;
  }

  Future<void> _calculate() async {
    final destination = widget.destination;
    try {
      final feature = await crewLeg(
        widget.fix,
        (
          name: destination.name,
          point: destination.point,
          finish: true,
          avoidHighways: false,
          avoidTolls: false,
        ),
        widget.service.route,
        activity: widget.activity,
      );
      if (!_current()) return;
      final track = await compute(prepareCrewLeg, feature);
      if (mounted && _current()) Navigator.pop(context, track);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is FormatException
              ? e.message
              : 'Calcul indisponible. Vérifiez votre connexion et réessayez.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        RideSheetHeader(
          title: _error == null ? 'Calcul du trajet…' : 'Guidage indisponible',
          subtitle: _error ?? widget.destination.name,
          icon: Icons.route_outlined,
        ),
        if (_error == null) const LinearProgressIndicator(),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_error == null ? 'Annuler' : 'Retour'),
        ),
      ],
    ),
  );
}
