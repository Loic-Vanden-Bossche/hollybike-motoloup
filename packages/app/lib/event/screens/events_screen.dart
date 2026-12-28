/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Lo�c Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/notification/bloc/notification_bloc.dart'
    show NotificationBloc;
import 'package:hollybike/notification/inbox_bell.dart';
import 'package:hollybike/offline/library.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/fragments/future_events.dart';
import 'package:hollybike/event/fragments/user_events.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/shared/widgets/bloc_provided_builder.dart';
import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';

import '../../app/app_router.gr.dart';
import '../../shared/types/tab_description.dart';
import '../../shared/widgets/app_toast.dart';
import '../bloc/events_bloc/events_event.dart';
import '../bloc/events_bloc/events_state.dart';
import '../bloc/events_bloc/future_events_bloc.dart';
import '../bloc/events_bloc/user_events_bloc.dart';
import '../fragments/archived_events.dart';
import '../services/event/event_repository.dart';
import '../widgets/add_event_button.dart';

enum EventListTab { user, future, archived }

@RoutePage()
class EventsScreen extends StatefulWidget implements AutoRouteWrapper {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();

  @override
  Widget wrappedRoute(context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) =>
              UserEventsBloc(eventRepository: context.read<EventRepository>())
                ..add(SubscribeToEvents()),
        ),
        BlocProvider(
          create: (context) =>
              FutureEventsBloc(eventRepository: context.read<EventRepository>())
                ..add(SubscribeToEvents()),
        ),
      ],
      child: this,
    );
  }
}

class _EventsScreenState extends State<EventsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;

  int _currentTab = EventListTab.user.index;

  @override
  Widget build(BuildContext context) {
    return BlocListener<FutureEventsBloc, EventsState>(
      listener: (context, state) {
        if (state is EventCreationSuccess) {
          Toast.showSuccessToast(context, 'Brouillon enregistré');

          Future.delayed(const Duration(milliseconds: 50), () {
            if (!context.mounted) return;
            context.router.push(
              EventDetailsRoute(
                event: state.createdEvent.toMinimalEvent(),
                animate: false,
              ),
            );
          });
        }

        if (state is EventCreationFailure) {
          Toast.showErrorToast(context, state.errorMessage);
        }
      },
      child: BlocProvidedBuilder<ProfileBloc, ProfileState>(
        builder: (context, bloc, state) {
          final club = ClubScope.customOf(context);
          final tabs = [
            TabDescription(
              title: 'Mes sorties',
              icon: Icons.event_available_rounded,
              fragment: UserEvents(
                onShowGlobalEventsRequested: () =>
                    _controller.animateTo(EventListTab.future.index),
              ),
            ),
            const TabDescription(
              title: 'Club',
              icon: Icons.event_rounded,
              fragment: FutureEvents(),
            ),
            const TabDescription(
              title: 'Archives',
              icon: Icons.archive_outlined,
              fragment: ArchivedEvents(),
            ),
          ];

          final downloads = context.select<OfflineLibrary?, bool>(
            (l) =>
                l != null &&
                (l.packs.isNotEmpty ||
                    l.dayPacks.isNotEmpty ||
                    l.recordings.isNotEmpty ||
                    l.downloading != null),
          );
          final inbox = context.read<NotificationBloc?>() != null;
          return Hud(
            displayNavBar: true,
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  // Keep all actions outside the scrolling content. The bell
                  // stays at the trailing edge when a download appears.
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: RideSpacing.inset,
                      end: inbox ? RideSpacing.small : RideSpacing.inset,
                      bottom: RideSpacing.small,
                    ),
                    child: SizedBox(
                      height: 48,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final actionSpace =
                              (downloads ? 48 + RideSpacing.small : 0) +
                              (inbox ? 48 + 2 * RideSpacing.small : 0);
                          // Leave room for the title and the scaled action label.
                          final compact =
                              club != null ||
                              constraints.maxWidth - actionSpace <
                                  MediaQuery.textScalerOf(context).scale(144) +
                                      56;
                          return Row(
                            spacing: RideSpacing.small,
                            children: [
                              if (club != null)
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    label: 'Agenda · ${club.name}',
                                    excludeSemantics: true,
                                    child: Row(
                                      spacing: 8,
                                      children: [
                                        ClubLogo(club, size: 40),
                                        Flexible(
                                          child: Text(
                                            club.roadbook
                                                ? club.name.toUpperCase()
                                                : club.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                Expanded(
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Semantics(
                                        header: true,
                                        child: Text(
                                          'Agenda',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (_currentTab != EventListTab.archived.index)
                                ContentReveal(
                                  animateOnMount: true,
                                  child: AddEventButton(compact: compact),
                                ),
                              if (downloads) const OfflineShortcut(),
                              if (inbox) const InboxBell(leading: false),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  GlassTabBar(
                    controller: _controller,
                    compactIndex:
                        MediaQuery.sizeOf(context).width <
                            MediaQuery.textScalerOf(context).scale(490)
                        ? _currentTab
                        : null,
                    showCompactLabels: true,
                    keepLabelsVisible: true,
                    margin: const EdgeInsets.symmetric(
                      horizontal: RideSpacing.inset,
                    ),
                    items: [
                      for (final tab in tabs)
                        GlassTabItem(icon: tab.icon, label: tab.title),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _controller,
                      children: tabs.map((tab) => tab.fragment).toList(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.animation?.removeListener(_updateTitle);
    _controller.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();

    _controller = TabController(length: 3, vsync: this);

    _currentTab = _controller.index;
    _controller.animation?.addListener(_updateTitle);
  }

  void _updateTitle() {
    final newTab = _controller.animation!.value.round();

    if (_currentTab != newTab) {
      setState(() {
        _currentTab = newTab;
      });
    }
  }
}
