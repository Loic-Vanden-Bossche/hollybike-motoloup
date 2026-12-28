import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auto/auto_crew.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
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

  Future<void> open(BuildContext context) async {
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
    final outing = details;
    final board =
        outing != null &&
            outing.isOrganizer &&
            const {
              EventStatusState.scheduled,
              EventStatusState.now,
            }.contains(outing.event.status)
        ? OutingBoardApi(
            service.client,
            session,
            outing.event.id,
            outing.callerParticipation!.userId,
          )
        : null;
    AutoCrew? owned;
    int? ownedStep;
    CrewWatch? variantCrew(int? step) {
      final event = details;
      if (event == null ||
          !context.mounted ||
          auth.state.authSession?.key != session) {
        return null;
      }
      // Share the event screen's live stream if present. Direct links have
      // no event provider, so own a read-only watch for this screen only.
      final people = context.read<UserPositionsBloc?>();
      if (people == null) {
        if (owned != null) return ownedStep == step ? owned : null;
        ownedStep = step;
        return owned = AutoCrew.variant(service.client, session, event, step);
      }
      final crew = people.crew;
      if (people.isClosed ||
          !people.canSeeUserPositions ||
          crew == null ||
          crew.api.eventId != event.event.id ||
          crew.self != event.callerParticipation?.userId) {
        return null;
      }
      final current = crew.currentStage();
      return current != null && current.stepId == step ? crew : null;
    }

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
              event: details,
              board: board?.call,
              variantCrew: variantCrew,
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
      board?.close();
      owned?.dispose();
      public.close();
      service.close();
    }
  }

  @override
  Widget build(BuildContext context) => RideAction(
    icon: Icons.alt_route_rounded,
    label: 'Vérifier le parcours',
    detail: Text(
      details == null
          ? 'Routes et météo · Points du tracé envoyés à Open-Meteo'
          : 'Routes barrées, travaux et météo',
    ),
    onTap: () => open(context),
  );
}
