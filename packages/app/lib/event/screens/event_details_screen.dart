/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/season/season.dart';

import 'dart:async';

import '../group/crew_watch.dart';
import '../group/ride_group.dart';
import '../../shared/http/dio_client.dart';
import '../../offline/entry.dart';
import '../../notification/background/notification_nav_intent.dart';
import '../../offline/library.dart';
import '../../journey/film/film_screen.dart';
import '../types/event_status_state.dart';
import '../../weather/types/weather_trip.dart';
import '../../weather/widgets/radar_screen.dart';
import '../../weather/widgets/weather_forecast_card.dart';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/event/fragments/details/event_details_images.dart';
import 'package:hollybike/event/fragments/details/event_details_infos.dart';
import 'package:hollybike/event/fragments/details/event_details_map.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/widgets/details/event_details_header.dart';
import 'package:hollybike/event/widgets/event_form/event_form_modal.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/ui/widgets/slivers/pinned_tab_header.dart';
import 'package:hollybike/ui/widgets/buttons/glass_fab.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/shared/widgets/bar/top_bar.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_action_container.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_action_icon.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_title.dart';
import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';

import '../../app/app_router.gr.dart';
import '../../image/bloc/image_list_state.dart';
import '../../image/services/image_repository.dart';
import '../../journey/screens/ride_mode.dart';
import '../../journey/type/ride_stage.dart';
import '../../journey/widgets/ride_map.dart';
import '../../positions/background/tracking_nav_intent.dart';
import '../../positions/bloc/my_position/my_position_bloc.dart';
import '../../positions/bloc/my_position/my_position_event.dart';
import '../../positions/bloc/user_positions/user_positions_bloc.dart';
import '../../shared/widgets/app_toast.dart';
import '../bloc/event_details_bloc/event_details_bloc.dart';
import '../bloc/event_details_bloc/event_details_event.dart';
import '../bloc/event_details_bloc/event_details_state.dart';
import '../bloc/event_images_bloc/event_images_bloc.dart';
import '../bloc/event_images_bloc/event_my_images_bloc.dart';
import '../bloc/event_map_images/event_map_images_bloc.dart';
import '../bloc/event_map_images/event_map_images_event.dart';
import '../fragments/details/event_details_my_images.dart';
import '../fragments/details/event_group_tab.dart';
import '../widgets/details/event_summary_card.dart';
import '../services/event/event_repository.dart';
import '../types/event_details.dart';
import '../widgets/details/event_details_actions_menu.dart';
import '../widgets/details/event_recovery.dart';
import '../waitlist/registration.dart';
import '../member/pairs.dart';
import '../widgets/images/show_event_images_picker.dart';

import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';

enum EventLanding {
  info,
  map,
  group,
  photos,
  ride,
  addPhotos,
  weather,
  radar,
  registration,
  welcome,
  saddles,
}

enum EventDetailsTab { info, map, group, photos }

const _mapFullscreenThreshold = 24.0;

class Args {
  final MinimalEvent? event;
  final bool animate;

  Args({required this.event, this.animate = true});
}

@RoutePage()
class EventDetailsScreen extends StatefulWidget implements AutoRouteWrapper {
  // A verified notification only supplies an id. Keep its destination while
  // loading, without manufacturing an event name, date or membership.
  final MinimalEvent? event;
  final int? notificationEventId;
  int get eventId => event?.id ?? notificationEventId!;
  final bool animate;
  final String uniqueKey;
  final EventLanding landing;
  final int? initialStepId;

  const EventDetailsScreen({
    super.key,
    required this.event,
    this.notificationEventId,
    this.animate = true,
    this.uniqueKey = "default",
    this.landing = EventLanding.info,
    this.initialStepId,
  }) : assert((event == null) != (notificationEventId == null));

  @override
  State<EventDetailsScreen> createState() => _EventDetailsScreenState();

  @override
  Widget wrappedRoute(context) {
    return BlocProvider(
      create: (context) => EventDetailsBloc(
        eventRepository: RepositoryProvider.of<EventRepository>(context),
        eventParticipationRepository:
            RepositoryProvider.of<EventParticipationRepository>(context),
        eventId: eventId,
      )..add(SubscribeToEvent(waitForRefresh: event == null)),
      child: this,
    );
  }
}

class _EventDetailsScreenState extends State<EventDetailsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: EventDetailsTab.values.length,
    animationDuration: const Duration(milliseconds: 220),
    vsync: this,
    initialIndex: currentTab.index,
  );

  late bool _animate = widget.animate;

  late final ScrollController _scrollController = ScrollController();
  final ValueNotifier<bool> _myImagesSelectionActive = ValueNotifier(false);
  bool _interceptBackOnMap = false;
  bool _mapFullscreen = false;

  // Set to true when the screen is opened via the "Terminer mon trajet"
  // notification action.  Cleared after the confirmation dialog is shown once.
  String? _pendingStopOwner;
  StreamSubscription<int>? _trackingNavSubscription;
  late int? _focusedMapStepId = widget.initialStepId;
  int _mapFocusRequestVersion = 0;

  late EventDetailsTab currentTab = switch (widget.landing) {
    EventLanding.map => EventDetailsTab.map,
    EventLanding.group || EventLanding.registration => EventDetailsTab.group,
    EventLanding.photos || EventLanding.addPhotos => EventDetailsTab.photos,
    _ => EventDetailsTab.info,
  };
  late bool _mine = widget.landing == EventLanding.addPhotos;
  bool _landingHandled = false;
  SessionKey? _session;

  // Wait for membership and the current stage to be confirmed. This context
  // is below the event's existing images and live positions providers.
  void _handleLanding(BuildContext inner, EventDetails details) {
    final opening = widget.key;
    if (_landingHandled ||
        (opening is! NoticeOpen &&
            widget.landing != EventLanding.registration &&
            widget.landing != EventLanding.welcome &&
            widget.landing != EventLanding.saddles &&
            widget.landing != EventLanding.weather &&
            widget.landing != EventLanding.radar &&
            widget.landing != EventLanding.ride &&
            widget.landing != EventLanding.addPhotos)) {
      return;
    }
    _landingHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !inner.mounted || ModalRoute.isCurrentOf(inner) != true) {
        return;
      }
      if (opening is NoticeOpen) {
        final session = inner.read<AuthBloc>().state.authSession?.key;
        if (opening.owner != session) return;
        opening.acknowledge(session);
      }
      if (widget.landing == EventLanding.registration) {
        RideRegistration.open(inner, details.event.id, fromOffer: true);
      } else if (widget.landing == EventLanding.welcome &&
          details.isParticipating &&
          (details.event.status == EventStatusState.scheduled ||
              details.event.status == EventStatusState.now)) {
        WelcomePage.open(inner, details.event.id, details.event.startDate);
      } else if (widget.landing == EventLanding.saddles) {
        RideRegistration.openSaddles(inner, details.event.id);
      } else if (widget.landing == EventLanding.weather) {
        WeatherForecastCard.open(inner, details);
      } else if (widget.landing == EventLanding.radar) {
        final trip = WeatherTrip(details);
        if (trip.visible) openEventRadar(inner, trip);
      } else if (widget.landing == EventLanding.ride) {
        if (RideMap.supported && RideStage.current(details) != null) {
          RideMode.open(inner);
        }
      } else if (widget.landing == EventLanding.addPhotos &&
          details.isParticipating) {
        showEventImagesPicker(inner, details.event.id);
      }
    });
  }

  @override
  void initState() {
    super.initState();

    _tabController.animation?.addListener(() {
      final newTab =
          EventDetailsTab.values[_tabController.indexIsChanging
              ? _tabController.index
              : _tabController.animation!.value.round()];

      if (currentTab != newTab) {
        setState(() {
          currentTab = newTab;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _syncBackInterception();
        });
      }
    });

    _scrollController.addListener(_syncBackInterception);
    _session = context.read<AuthBloc?>()?.state.authSession?.key;
    _refreshEventDetails();

    // If this screen was opened from the "Terminer mon trajet" notification
    // action, mark that we should auto-trigger the confirmation dialog once
    // the event details have finished loading.
    _pendingStopOwner = TrackingNavIntent.consumePendingTerminate(
      widget.eventId,
    );
    _trackingNavSubscription = TrackingNavIntent.stream.listen((eventId) {
      if (!mounted ||
          eventId != widget.eventId ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final owner = TrackingNavIntent.consumePendingTerminate(eventId);
      if (owner == null) return;

      final detailsState = context.read<EventDetailsBloc>().state;
      final details = detailsState.eventDetails;

      if (details != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _autoTriggerTerminate(context, details, owner);
        });
      } else {
        _pendingStopOwner = owner;
      }
    });
  }

  @override
  void dispose() {
    _trackingNavSubscription?.cancel();
    _tabController.dispose();
    _scrollController.dispose();
    _myImagesSelectionActive.dispose();
    super.dispose();
  }

  // Exchange the cover title and the toolbar title before the last line
  // passes behind the controls. Both layers follow the scroll in either direction.
  Widget _headerLayer(
    double topInset, {
    required bool collapsed,
    required Widget child,
  }) {
    return ListenableBuilder(
      listenable: _scrollController,
      child: child,
      builder: (context, child) {
        var progress = 0.0;
        if (_scrollController.hasClients &&
            _scrollController.position.hasContentDimensions &&
            _scrollController.offset > 0) {
          final remaining = _scrollController.position.extentAfter;
          progress = ((topInset + 60 - remaining) / 40).clamp(0.0, 1.0);
        }
        return Opacity(
          opacity: collapsed ? progress : 1 - progress,
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.select((AuthBloc? b) => b?.state.authSession?.key) !=
        _session) {
      return Scaffold(
        appBar: AppBar(title: const Text('Sortie')),
        body: const Center(child: Text('Compte modifié. Rouvrez la sortie.')),
      );
    }
    final statusBarInset = MediaQuery.viewPaddingOf(context).top;
    final pinnedTopOffset = statusBarInset + Hud.appBarHeight;

    return PopScope(
      canPop: !_interceptBackOnMap,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (!_interceptBackOnMap) return;
        await _moveHeaderTo(0);
      },
      child: BlocListener<EventDetailsBloc, EventDetailsState>(
        listener: (context, state) {
          // Auto-trigger terminate dialog once event details have loaded,
          // when the screen was opened from the notification action button.
          final owner = _pendingStopOwner;
          if (owner != null && state is EventDetailsLoadSuccess) {
            _pendingStopOwner = null;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                _autoTriggerTerminate(context, state.eventDetails, owner);
              }
            });
          }

          if (state is LeaveEventSuccess || state is LeaveEventFailure) {
            // Keep both outcomes readable, even when another toast is visible.
            final message = state is LeaveEventSuccess
                ? state.successMessage
                : (state as LeaveEventFailure).errorMessage;
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(message),
                  duration: const Duration(seconds: 6),
                  action: state is LeaveEventFailure
                      ? SnackBarAction(
                          label: 'Actualiser',
                          onPressed: () {
                            if (mounted) _refreshEventDetails();
                          },
                        )
                      : null,
                ),
              );
            return;
          }
          if (state is EventOperationFailure) {
            Toast.showErrorToast(context, state.errorMessage);
          } else if (state is EventDetailsLoadFailure &&
              state.eventDetails != null) {
            Toast.showErrorToast(context, state.errorMessage);
          } else if (state is DeleteEventFailure) {
            Toast.showErrorToast(context, state.errorMessage);
          }

          if (state is EventOperationSuccess) {
            Toast.showSuccessToast(context, state.successMessage);
          }

          if (state is DeleteEventSuccess) {
            Toast.showSuccessToast(context, "Sortie supprimée");

            setState(() {
              _animate = false;
            });

            context.router.removeWhere((route) {
              if (route.path == '/event-participations') {
                final eventId = route
                    .argsAs(
                      orElse: () => EventParticipationsRouteArgs(
                        eventDetails: EventDetails.empty(),
                        participationPreview: [],
                      ),
                    )
                    .eventDetails
                    .event
                    .id;

                return eventId == widget.eventId;
              }

              if (route.path == "/event-details") {
                final args = route.argsAs<EventDetailsRouteArgs>();
                return (args.event?.id ?? args.notificationEventId) ==
                    widget.eventId;
              }

              return false;
            });
          }
        },
        child: BlocBuilder<EventDetailsBloc, EventDetailsState>(
          builder: (context, state) {
            final preview =
                state.eventDetails?.event.toMinimalEvent() ?? widget.event;
            if (preview == null) {
              return Scaffold(
                appBar: AppBar(title: const Text('Sortie')),
                body: SafeArea(child: _tabTabContent()),
              );
            }
            return MultiBlocProvider(
              providers: [
                BlocProvider<EventImagesBloc>(
                  create: (context) => EventImagesBloc(
                    eventId: widget.eventId,
                    imageRepository: RepositoryProvider.of<ImageRepository>(
                      context,
                    ),
                  ),
                ),
                BlocProvider(
                  create: (context) => EventMyImagesBloc(
                    eventId: widget.eventId,
                    imageRepository: RepositoryProvider.of<ImageRepository>(
                      context,
                    ),
                    eventRepository: RepositoryProvider.of<EventRepository>(
                      context,
                    ),
                  ),
                ),
              ],
              child: Hud(
                topFadeController: _scrollController,
                appBar: TopBar(
                  prefix: TopBarActionIcon(
                    onPressed: _handleBackNavigation,
                    icon: Icons.arrow_back,
                  ),
                  title: _headerLayer(
                    pinnedTopOffset,
                    collapsed: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: TopBarTitle(preview.name),
                    ),
                  ),
                  useTitleContainer: false,
                  suffix: _renderActions(state),
                ),
                floatingActionButton: _getFloatingButton(),
                body: NestedScrollView(
                  controller: _scrollController,
                  headerSliverBuilder: (BuildContext context, bool _) {
                    return <Widget>[
                      SliverToBoxAdapter(
                        child: _headerLayer(
                          pinnedTopOffset,
                          collapsed: false,
                          child: EventDetailsHeader(
                            statusBarInset: statusBarInset,
                            event: preview,
                            animate: _animate,
                            uniqueKey: widget.uniqueKey,
                          ),
                        ),
                      ),
                      PinnedTabHeader(
                        topInset: pinnedTopOffset,
                        shieldContent: currentTab != EventDetailsTab.map,
                        hidden:
                            _mapFullscreen && currentTab == EventDetailsTab.map,
                        child: GlassTabBar(
                          controller: _tabController,
                          showCompactLabels: true,
                          compactIndex:
                              MediaQuery.sizeOf(context).width < 560 ||
                                  MediaQuery.textScalerOf(context).scale(14) >
                                      16
                              ? currentTab.index
                              : null,
                          margin: EdgeInsets.zero,
                          items: const [
                            GlassTabItem(
                              icon: Icons.info_rounded,
                              label: 'Aperçu',
                            ),
                            GlassTabItem(
                              icon: Icons.explore_rounded,
                              label: 'Carte',
                            ),
                            GlassTabItem(
                              icon: Icons.groups_rounded,
                              label: 'Groupe',
                            ),
                            GlassTabItem(
                              icon: Icons.photo_library_rounded,
                              label: 'Souvenirs',
                              shortLabel: 'Album',
                            ),
                          ],
                        ),
                      ),
                    ];
                  },
                  body: _tabTabContent(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _handleBackNavigation() async {
    if (_shouldScrollMapToTopFirst()) {
      await _moveHeaderTo(0);
      return;
    }

    if (!mounted) return;
    context.router.maybePop();
  }

  bool _shouldScrollMapToTopFirst() {
    if (currentTab != EventDetailsTab.map) return false;
    if (!_scrollController.hasClients) return false;
    return _scrollController.offset > 24;
  }

  void _syncBackInterception() {
    final shouldIntercept = _shouldScrollMapToTopFirst();
    final fullscreen = currentTab == EventDetailsTab.map && _isMapExpanded();
    if (mounted &&
        (shouldIntercept != _interceptBackOnMap ||
            fullscreen != _mapFullscreen)) {
      setState(() {
        _interceptBackOnMap = shouldIntercept;
        _mapFullscreen = fullscreen;
      });
    }
  }

  bool _isMapExpanded() {
    if (!_scrollController.hasClients || !mounted) return false;

    final statusBarInset = MediaQuery.viewPaddingOf(context).top;
    final topUiHeight = statusBarInset + Hud.appBarHeight;
    final triggerOffset =
        _scrollController.position.maxScrollExtent -
        topUiHeight +
        _mapFullscreenThreshold;

    return _scrollController.offset >= triggerOffset;
  }

  // ── Tab content ────────────────────────────────────────────────────────────

  Widget _tabTabContent() {
    return BlocBuilder<EventDetailsBloc, EventDetailsState>(
      builder: (context, state) {
        if (state.eventDetails == null && state is EventDetailsLoadFailure) {
          return EventRecovery(
            eventId: widget.eventId,
            onRetry: _refreshEventDetails,
          );
        }

        final details = state.eventDetails;
        final content = details == null
            ? const Center(child: CircularProgressIndicator())
            : BlocProvider(
                // Both the embedded map and Ride listen to the same event socket.
                // Create it lazily, only when either view is opened.
                key: ValueKey((
                  details.event.id,
                  details.isParticipating,
                  details.callerParticipation?.userId,
                )),
                create: (context) {
                  final events = context.read<EventDetailsBloc>();
                  final self = details.callerParticipation?.userId;
                  return UserPositionsBloc(
                    crew: self == null || !details.isParticipating
                        ? null
                        : CrewWatch(
                            RideGroupApi(
                              context.read<DioClient>(),
                              details.event.id,
                            ),
                            self,
                            () {
                              final active = events.state.eventDetails;
                              if (active == null ||
                                  active.callerParticipation?.userId != self ||
                                  active.event.id != details.event.id) {
                                return null;
                              }
                              return RideStage.current(active);
                            },
                          ),
                    authPersistence: context.read<AuthPersistence>(),
                    profileRepository: context.read<ProfileRepository>(),
                    canSeeUserPositions: details.isParticipating,
                  )..add(SubscribeToUserPositions(eventId: details.event.id));
                },
                child: Builder(
                  builder: (inner) {
                    _handleLanding(inner, details);
                    return BlocProvider(
                      create: (context) => EventMapImagesBloc(
                        eventId: details.event.id,
                        imageRepository: context.read<ImageRepository>(),
                      )..add(LoadEventMapImages()),
                      child: TabBarView(
                        controller: _tabController,
                        children: _getTabs(details),
                      ),
                    );
                  },
                ),
              );
        if (MediaQuery.disableAnimationsOf(context)) return content;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          child: content,
        );
      },
    );
  }

  EventDetails? _reportedDetails;
  EventSummaryRequest? _summary;

  void _viewMap(int stepId) {
    if (!mounted) return;
    setState(() {
      _focusedMapStepId = stepId;
      _mapFocusRequestVersion++;
    });
    _showTab(EventDetailsTab.map);
  }

  void _showTab(EventDetailsTab tab) {
    _tabController.animateTo(
      tab.index,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : null,
    );
  }

  List<Widget> _getTabs(EventDetails eventDetails) {
    if (!identical(eventDetails, _reportedDetails)) {
      _reportedDetails = eventDetails;
      _summary = eventDetails.event.status == EventStatusState.finished
          ? EventSummaryRequest(
              () => context.read<EventRepository>().eventApi.getSummary(
                eventDetails.event.id,
              ),
            )
          : null;
    }
    return [
      ThemedRefreshIndicator(
        onRefresh: _refreshEventDetails,
        child: EventDetailsInfos(
          eventDetails: eventDetails,
          summary: _summary,
          onGroup: () => _showTab(EventDetailsTab.group),
          onPhotos: () => _showTab(EventDetailsTab.photos),
          onViewOnMap: _viewMap,
        ),
      ),
      TickerMode(
        enabled: currentTab == EventDetailsTab.map,
        child: EventDetailsMap(
          tabController: _tabController,
          eventId: eventDetails.event.id,
          journeySteps: eventDetails.journeySteps,
          currentStepId: eventDetails.currentStepId,
          focusedStepId: _focusedMapStepId,
          focusRequestVersion: _mapFocusRequestVersion,
          onMapLoaded: _scrollMapToFullscreen,
          onMapInteractionStart: _scrollMapToFullscreen,
          isMapFullscreen: _mapFullscreen,
          onRequestFullscreen: _scrollMapToFullscreen,
        ),
      ),
      EventGroupTab(
        details: eventDetails,
        summary: _summary,
        active: currentTab == EventDetailsTab.group,
        onRefreshEvent: _refreshEventDetails,
        onMap: _viewMap,
        onPhotos: () {
          if (_mine) setState(() => _mine = false);
          _showTab(EventDetailsTab.photos);
        },
      ),
      Builder(
        builder: (context) {
          final joined = eventDetails.isParticipating;
          final header = !joined
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      if (eventDetails.event.status ==
                          EventStatusState.finished) ...[
                        RideFilmLink(event: eventDetails.event.id),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.auto_stories_outlined),
                          label: const Text('Récit de saison'),
                          onPressed: () => openSeasonClub(
                            context,
                            event: eventDetails.event.id,
                            tab: 'Récit de saison',
                          ),
                        ),
                      ],
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('Toutes', textAlign: TextAlign.center),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text(
                              'Les miennes',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                        selected: {_mine},
                        onSelectionChanged: (choice) =>
                            setState(() => _mine = choice.single),
                      ),
                    ],
                  ),
                );
          if (joined && _mine) {
            return BlocListener<EventMyImagesBloc, ImageListState>(
              listenWhen: (_, state) => state is ImageListOperationSuccess,
              listener: (_, _) => _reportedDetails = null,
              child: EventDetailsMyImages(
                header: header,
                scrollController: _scrollController,
                isParticipating: true,
                selectionNotifier: _myImagesSelectionActive,
                isImagesPublic:
                    eventDetails.callerParticipation!.isImagesPublic,
                eventId: eventDetails.event.id,
              ),
            );
          }
          return EventDetailsImages(
            header: header,
            scrollController: _scrollController,
            eventId: eventDetails.event.id,
            isParticipating: joined,
            onRegistration: eventDetails.canJoin
                ? () => RideRegistration.open(context, eventDetails.event.id)
                : null,
            onAddPhotos: () => _onAddPhotoFromAllPhotos(context),
          );
        },
      ),
    ];
  }

  double? _headerTarget;

  Future<void> _moveHeaderTo(double offset) async {
    if (!mounted || !_scrollController.hasClients || _headerTarget == offset) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _scrollController.jumpTo(offset);
      return;
    }
    _headerTarget = offset;
    try {
      await _scrollController.animateTo(
        offset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } finally {
      if (_headerTarget == offset) _headerTarget = null;
    }
  }

  void _scrollMapToFullscreen() {
    if (!mounted ||
        currentTab != EventDetailsTab.map ||
        !_scrollController.hasClients) {
      return;
    }

    final target = _scrollController.position.maxScrollExtent;
    final current = _scrollController.offset;

    if ((target - current).abs() < 24) return;

    _moveHeaderTo(target);
  }

  Future<void> _refreshEventDetails() {
    _reportedDetails = null;
    context.read<EventDetailsBloc>().add(LoadEventDetails());

    return context.read<EventDetailsBloc>().firstWhenNotLoading;
  }

  // Called once after the event details load when the screen was opened via
  // the "Terminer mon trajet" notification action.  Reuses the same
  // confirmation dialog and BLoC events as EventNowStatus / EventFinishedStatus.
  Future<void> _autoTriggerTerminate(
    BuildContext context,
    EventDetails? details,
    String owner,
  ) async {
    if (details == null) return;
    Future<bool> valid() async =>
        await TrackingNavIntent.canFinish(details.event.id, owner) &&
        context.mounted &&
        context.read<AuthBloc?>()?.state.authSession?.key == _session &&
        ModalRoute.of(context)?.isCurrent == true;
    if (!await valid() || !context.mounted) return;

    final canTerminate =
        details.callerParticipation?.journey == null &&
        details.callerParticipation?.hasRecordedPositions == true;
    final draft = context.read<OfflineLibrary?>()?.sharedDraft(
      details.event.id,
    );
    if (!canTerminate && draft == null) return;

    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: "Terminer mon trajet",
      message: "Êtes-vous sûr de vouloir terminer le parcours ? Vous ne pourrez plus partager votre position en temps réel.",
      cancelLabel: "Annuler",
      confirmLabel: "Terminer",
    );

    if (confirmed == true &&
        await valid() &&
        context.mounted &&
        identical(
          context.read<OfflineLibrary?>()?.sharedDraft(details.event.id),
          draft,
        )) {
      if (await finishJournal(
            context,
            details.event.id,
            draft == null ? details.currentStepId : draft.step,
          ) ||
          !context.mounted) {
        return;
      }
      context.read<EventDetailsBloc>().add(
        TerminateUserJourney(stepId: details.currentStepId),
      );
      context.read<MyPositionBloc>().add(
        DisableSendPositions(details.event.id),
      );
    }
  }

  Widget? _getFloatingButton() {
    switch (currentTab) {
      case EventDetailsTab.info:
      case EventDetailsTab.group:
        return null;
      case EventDetailsTab.photos:
        if (!_mine) return null;
        return ValueListenableBuilder<bool>(
          valueListenable: _myImagesSelectionActive,
          builder: (context, selectionActive, _) {
            if (selectionActive) return const SizedBox();

            return BlocBuilder<EventDetailsBloc, EventDetailsState>(
              builder: (context, state) {
                if (state is EventDetailsLoadFailure ||
                    state is EventDetailsLoadInProgress ||
                    state.eventDetails == null ||
                    state.eventDetails?.isParticipating == false) {
                  return const SizedBox();
                }

                final eventDetails = state.eventDetails!;

                return Builder(
                  builder: (providerContext) {
                    return GlassFab(
                      icon: Icons.add_a_photo_outlined,
                      label: 'Ajouter des photos',
                      onPressed: () => showEventImagesPicker(
                        providerContext,
                        eventDetails.event.id,
                        bloc: providerContext.read<EventMyImagesBloc>(),
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      case EventDetailsTab.map:
        return null;
    }
  }

  void _onAddPhotoFromAllPhotos(BuildContext providerContext) {
    final eventMyImagesBloc = providerContext.read<EventMyImagesBloc>();
    setState(() => _mine = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showEventImagesPicker(context, widget.eventId, bloc: eventMyImagesBloc);
    });
  }

  Widget? _renderActions(EventDetailsState state) {
    final event = state.eventDetails;

    if (event == null || state is EventDetailsLoadFailure) return null;

    return TopBarActionContainer(
      child: EventDetailsActionsMenu(
        eventId: event.event.id,
        tab: currentTab.name,
        step: _focusedMapStepId,
        eventName: event.event.name,
        status: event.event.status,
        isOwner: event.isOwner,
        isJoined: event.isParticipating,
        isOrganizer: event.isOrganizer,
        hasImage: event.event.image != null,
        onEdit: () => EventFormModal.edit(context, event.event),
      ),
    );
  }
}
