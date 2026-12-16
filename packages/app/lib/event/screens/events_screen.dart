/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Lo�c Vanden Bossche
*/
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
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
    return BlocProvider<FutureEventsBloc>(
      create:
          (context) => FutureEventsBloc(
            eventRepository: RepositoryProvider.of<EventRepository>(context),
          )..add(SubscribeToEvents()),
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
    return MultiBlocListener(
      listeners: [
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
                onShowGlobalEventsRequested:
                    () => _controller.animateTo(EventListTab.future.index),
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

          return Hud(
            appBar: TopBar(
              noPadding: true,
              useTitleContainer: false,
              title: GlassTabBar(
                controller: _controller,
                isScrollable: true,
                tabAlignment: TabAlignment.center,
                margin: const EdgeInsets.symmetric(horizontal: 24),
                tabBarPadding: const EdgeInsets.symmetric(horizontal: 8),
                items:
                    tabs
                        .map(
                          (tab) =>
                              GlassTabItem(icon: tab.icon, label: tab.title),
                        )
                        .toList(),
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
    _controller.dispose();
    super.dispose();

    _controller.animation?.removeListener(_updateTitle);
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
      setState(() {
        _currentTab = newTab;
      });
    }
  }
}
