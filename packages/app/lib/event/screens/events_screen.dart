/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Lo�c Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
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
import 'package:hollybike/shared/widgets/bar/top_bar.dart';
import 'package:hollybike/shared/widgets/bloc_provided_builder.dart';
import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';

import '../../app/app_router.gr.dart';
import '../../shared/types/tab_description.dart';
import '../../shared/widgets/app_toast.dart';
import '../bloc/events_bloc/events_event.dart';
import '../bloc/events_bloc/events_state.dart';
import '../bloc/events_bloc/future_events_bloc.dart';
import '../bloc/events_bloc/user_events_bloc.dart';
import '../fragments/archived_events.dart';
import '../services/event/event_repository.dart';
import '../widgets/add_event_floating_button.dart';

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
  bool _initialTabPending = true;

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<UserEventsBloc, EventsState>(
          listenWhen: (_, state) => state is EventPageLoadSuccess,
          listener: (context, state) {
            if (!_initialTabPending) return;
            _initialTabPending = false;
            if (state.events.isEmpty &&
                _controller.index == EventListTab.user.index &&
                !_controller.indexIsChanging &&
                _controller.offset == 0) {
              _controller.animateTo(EventListTab.future.index);
            }
          },
        ),
        BlocListener<FutureEventsBloc, EventsState>(
          listener: (context, state) {
            if (state is EventCreationSuccess) {
              Toast.showSuccessToast(context, 'évènement créé');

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
        ),
      ],
      child: BlocProvidedBuilder<ProfileBloc, ProfileState>(
        builder: (context, bloc, state) {
          final tabs = [
            TabDescription(
              title: 'Mes évènements',
              icon: Icons.event_available_rounded,
              fragment: UserEvents(
                onShowGlobalEventsRequested: () =>
                    _controller.animateTo(EventListTab.future.index),
              ),
            ),
            const TabDescription(
              title: 'Évènements',
              icon: Icons.event_rounded,
              fragment: FutureEvents(),
            ),
            const TabDescription(
              title: 'Archivés',
              icon: Icons.archive_outlined,
              fragment: ArchivedEvents(),
            ),
          ];

          final downloads = context.select<OfflineLibrary?, bool>(
            (l) =>
                l != null &&
                (l.packs.isNotEmpty ||
                    l.recordings.isNotEmpty ||
                    l.downloading != null),
          );
          final inbox = context.read<NotificationBloc?>() != null;
          final controls = (inbox ? 1 : 0) + (downloads ? 1 : 0);
          final shortTabs =
              MediaQuery.sizeOf(context).width - 176 - controls * 48 <
              MediaQuery.textScalerOf(context).scale(105);
          return Hud(
            appBar: TopBar(
              noPadding: true,
              prefix: inbox && downloads
                  ? const InboxBell(leading: true)
                  : null,
              suffix: downloads
                  ? const OfflineShortcut()
                  : inbox
                  ? const InboxBell(leading: false)
                  : null,
              useTitleContainer: false,
              title: GlassTabBar(
                controller: _controller,
                compactIndex:
                    MediaQuery.sizeOf(context).width - controls * 48 <
                        MediaQuery.textScalerOf(context).scale(520)
                    ? _currentTab
                    : null,
                margin: const EdgeInsets.symmetric(
                  horizontal: RideSpacing.inset,
                ),
                tabBarPadding: const EdgeInsets.symmetric(horizontal: 8),
                items: [
                  for (final (index, tab) in tabs.indexed)
                    GlassTabItem(
                      icon: tab.icon,
                      label: tab.title,
                      shortLabel: switch (EventListTab.values[index]) {
                        EventListTab.user => shortTabs ? 'Moi' : 'Mes sorties',
                        EventListTab.future => shortTabs ? 'Sorties' : null,
                        EventListTab.archived => null,
                      },
                    ),
                ],
              ),
            ),
            floatingActionButton: _getFloatingActionButton(),
            body: TabBarView(
              controller: _controller,
              children: tabs.map((tab) => tab.fragment).toList(),
            ),
            displayNavBar: true,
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

  Widget? _getFloatingActionButton() {
    if (_currentTab == EventListTab.archived.index) {
      return null;
    }

    return const AddEventFloatingButton();
  }

  void _updateTitle() {
    final newTab = _controller.animation!.value.round();

    if (_currentTab != newTab) {
      _initialTabPending = false;
      setState(() {
        _currentTab = newTab;
      });
    }
  }
}
