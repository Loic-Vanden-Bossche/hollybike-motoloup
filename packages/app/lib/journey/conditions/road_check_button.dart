import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'detour.dart';
import 'road_check.dart';
import 'road_check_page.dart';

Data _solo(SoloPlan plan) => RouteWeather.singleTrack(
  jsonDecode(prepareReplay(plan.route)),
  plan.title,
  DateTime.now(),
  plan.seconds,
);

class RoadCheckButton extends StatelessWidget {
  final EventDetails? details;
  final SoloPlan? solo;
  const RoadCheckButton.event(EventDetails this.details, {super.key})
    : solo = null;
  const RoadCheckButton.personal(SoloPlan this.solo, {super.key})
    : details = null;

  Future<void> _open(BuildContext context) async {
    final auth = context.read<AuthBloc>();
    final session = auth.state.authSession?.key;
    if (session == null) return;
    final origin = ModalRoute.of(context);
    final nav = Navigator.of(context);
    final service = RoadbookService(
      context.read<DioClient>(),
      session,
      0,
      null,
    );
    final public = http.Client();
    final weather = RouteWeather(public);
    try {
      await nav.push<void>(
        MaterialPageRoute(
          builder: (_) => BlocListener<AuthBloc, AuthState>(
            bloc: auth,
            listenWhen: (_, state) => state.authSession?.key != session,
            listener: (_, _) {
              if (origin?.isActive == true) nav.popUntil((r) => r == origin);
            },
            child: RoadCheckPage(
              load: () async {
                final plan = solo == null
                    ? await weather.itinerary(details!, navigation: true)
                    : await compute(_solo, solo!);
                return inspectRoad(plan, weather, service.conditions);
              },
              detour: (report, alert) => findDetour(
                report,
                alert,
                service.route,
                weather,
                service.conditions,
              ),
            ),
          ),
        ),
      );
    } finally {
      public.close();
      service.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (details != null) {
      return RideAction(
        icon: Icons.alt_route_rounded,
        label: 'Vérifier le parcours',
        detail: const Text('Routes barrées, travaux et météo'),
        onTap: () => _open(context),
      );
    }
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.secondary.withValues(alpha: .26)),
      ),
      child: ListTile(
        onTap: () => _open(context),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Icon(Icons.alt_route_rounded, color: c.secondary),
        title: const Text(
          'Vérifier le parcours',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          'Routes et météo · Points du tracé envoyés à Open-Meteo',
          style: TextStyle(color: c.onPrimaryContainer, fontSize: 13),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: c.secondary),
      ),
    );
  }
}
