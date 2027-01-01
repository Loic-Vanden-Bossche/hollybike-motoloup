/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import '../../screens/event_details_screen.dart' show EventDetailsTab;

import 'package:hollybike/journey/screens/ride_mode.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';

import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/journey/roadbook/cycle_places.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/map_surface.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_map_images/event_map_images_bloc.dart';
import 'package:hollybike/event/bloc/event_map_images/event_map_images_state.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';

import 'event_map_controls.dart';
import '../../types/event_details.dart';
import '../../types/event_status_state.dart';
import '../../group/ride_group_screen.dart';

import 'package:hollybike/weather/widgets/weather_forecast_card.dart';

class JourneyMap extends StatefulWidget {
  final TabController tabController;
  final int eventId;
  final int? stepId;
  final MinimalJourney? journey;
  final String? title;
  final bool showLivePositions;
  final bool isMapFullscreen;
  final VoidCallback onRequestFullscreen;
  final void Function() onMapLoaded;
  final void Function()? onMapInteractionStart;

  const JourneyMap({
    super.key,
    required this.tabController,
    required this.eventId,
    this.stepId,
    required this.journey,
    this.title,
    this.showLivePositions = true,
    required this.isMapFullscreen,
    required this.onRequestFullscreen,
    required this.onMapLoaded,
    this.onMapInteractionStart,
  });

  @override
  State<JourneyMap> createState() => _JourneyMapState();
}

class _JourneyMapState extends State<JourneyMap> {
  final _ride = GlobalKey<RideMapState>();
  bool _schematic = !RideMap.supported;
  bool _mapLoading = true;
  bool _pointerDown = false;
  bool _interactionDispatched = false;

  bool? _day;

  void _tools(EventDetails details, bool group, bool weather) {
    final positions = group ? context.read<UserPositionsBloc>() : null;
    showRideSheet<void>(
      context: context,
      builder: (context) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RideSheetHeader(
              title: details.event.name,
              icon: Icons.map_outlined,
            ),
            if (group)
              BlocProvider.value(
                value: positions!,
                child: RideGroupLink(
                  eventId: widget.eventId,
                  self: details.callerParticipation!.userId,
                  live: details.event.status == EventStatusState.now,
                ),
              ),
            if (weather) WeatherForecastCard(eventDetails: details),
          ],
        ),
      ),
    );
  }

  Future<void> _preloadFuel() async {
    if (!widget.showLivePositions) return;
    final raw = await _ride.currentState?.preparedTrack;
    if (!mounted || raw == null) return;
    final centers = FuelRepository.samples(jsonDecode(raw)['points'] as List);
    if (centers.isEmpty) return;
    final repository = FuelRepository(context.read<DioClient>());
    await repository.catalog(centers);
    repository.close();
  }

  void _selectPhoto(GeolocatedEventImage? image) {
    final ride = _ride.currentState;
    ride?.showPhoto(image);
    if (image != null) ride?.panPhoto(image);
  }

  Widget _mapWithControls(BuildContext context) {
    final file = widget.journey?.file;
    final details = context.watch<EventDetailsBloc>().state.eventDetails;
    final activity =
        details?.journeySteps
            .where((s) => s.id == widget.stepId)
            .firstOrNull
            ?.activity ??
        details?.activity ??
        'moto';
    final live = details == null ? null : RideStage.current(details);
    final open =
        details != null &&
        (details.event.status == EventStatusState.now ||
            details.event.status == EventStatusState.scheduled);
    final group = open && details.isParticipating;
    final weather = open && WeatherForecastCard.canShow(details);
    final title =
        widget.title ?? widget.journey?.readablePartialLocation ?? 'Itinéraire';
    final state = context.watch<EventMapImagesBloc>().state;
    final images = state is EventMapImagesLoaded
        ? state.images
        : const <GeolocatedEventImage>[];
    final day = _day ?? Theme.of(context).brightness == Brightness.light;
    return Theme(
      data: _day == null
          ? Theme.of(context)
          : HollyTheme.forClub(
              day ? Brightness.light : Brightness.dark,
              ClubScope.of(context),
            ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RideMap(
            key: _ride,
            fileUrl: file,
            title: title,
            event: true,
            images: images,
            positions: widget.showLivePositions
                ? context.read<UserPositionsBloc>()
                : null,
            onReady: () {
              setState(() {
                _mapLoading = false;
                _schematic = false;
              });
              widget.onMapLoaded();
              if (activity == 'moto') unawaited(_preloadFuel());
            },
            onFallback: () {
              setState(() {
                _schematic = true;
                _mapLoading = false;
              });
              widget.onMapLoaded();
            },
          ),
          Positioned.fill(
            child: EventMapControls(
              images: images,
              onTools: details != null && (weather || group)
                  ? () => _tools(details, group, weather)
                  : null,
              isMapFullscreen: widget.isMapFullscreen,
              onRequestFullscreen: widget.onRequestFullscreen,
              onSelectPhoto: _selectPhoto,
              onRide:
                  RideMap.supported &&
                      live != null &&
                      widget.stepId == live.stepId
                  ? () => RideMode.open(context)
                  : null,
              onReplay: file == null
                  ? null
                  : () => context.router.push(
                      UserJourneyMapRoute(
                        fileUrl: file,
                        title: title,
                        eventId: widget.eventId,
                        stepId: widget.stepId,
                      ),
                    ),
              onToggleTheme: () => setState(() => _day = !day),
              onRecenter: _schematic
                  ? null
                  : () => _ride.currentState?.recenter(),
              fuel: activity != 'moto' && file != null
                  ? IconButton.filledTonal(
                      tooltip: 'Ravitaillement vélo',
                      icon: const Icon(Icons.water_drop_outlined),
                      onPressed: () async {
                        final raw = await _ride.currentState?.preparedTrack;
                        if (raw == null || !context.mounted) return;
                        await openCyclePlaces(context, [
                          for (final p in jsonDecode(raw)['points'])
                            [
                              (p[0] as num).toDouble(),
                              (p[1] as num).toDouble(),
                            ],
                        ], activity: activity);
                      },
                    )
                  : activity == 'moto' && RideMap.supported
                  ? FuelButton(
                      stepId: live?.stepId == widget.stepId
                          ? widget.stepId
                          : null,
                      fileUrl: file,
                      title: title,
                      track: () =>
                          _ride.currentState?.preparedTrack ?? Future.value(),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return MapSurface(
      transition: widget.tabController.animation,
      target: EventDetailsTab.map.index.toDouble(),
      loading: _mapLoading,
      child: Listener(
        onPointerDown: (_) {
          _pointerDown = true;
          _interactionDispatched = false;
        },
        onPointerMove: (_) {
          if (_pointerDown && !_interactionDispatched) {
            _interactionDispatched = true;
            widget.onMapInteractionStart?.call();
          }
        },
        onPointerUp: (_) {
          _pointerDown = false;
          _interactionDispatched = false;
        },
        onPointerCancel: (_) {
          _pointerDown = false;
          _interactionDispatched = false;
        },
        child: _mapWithControls(context),
      ),
    );
  }
}
