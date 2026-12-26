/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Lo�c Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/events_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/user_events_bloc.dart';

import '../bloc/events_bloc/events_event.dart';
import 'events_list_fragment.dart';

class UserEvents extends StatelessWidget {
  final VoidCallback? onShowGlobalEventsRequested;

  const UserEvents({super.key, this.onShowGlobalEventsRequested});

  @override
  Widget build(BuildContext context) {
    return EventsListFragment<UserEventsBloc>(
      onNextPageRequested: () => _loadNextPage(context),
      onRefreshRequested: () => _refreshEvents(context),
      placeholderText: 'Vous ne participez à aucune sortie',
      emptyActionLabel: 'Voir les sorties du club',
      onEmptyActionPressed: onShowGlobalEventsRequested,
      prioritizeUpcomingFirst: true,
    );
  }

  void _loadNextPage(BuildContext context) {
    context.read<UserEventsBloc>().add(LoadEventsNextPage());
  }

  Future<void> _refreshEvents(BuildContext context) {
    context.read<UserEventsBloc>().add(RefreshUserEvents());

    return context.read<UserEventsBloc>().firstWhenNotLoading;
  }
}
