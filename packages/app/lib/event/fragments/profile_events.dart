/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/events_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/user_events_bloc.dart';
import 'package:hollybike/event/widgets/events_list/events_list_placeholder.dart';
import 'package:hollybike/event/widgets/events_list/events_sections_list.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';
import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/theme/spacing.dart';

import '../bloc/events_bloc/events_event.dart';
import '../bloc/events_bloc/events_state.dart';

class ProfileEvents extends StatefulWidget {
  final bool isMe;
  final String username;
  final ScrollController scrollController;

  const ProfileEvents({
    super.key,
    required this.isMe,
    required this.username,
    required this.scrollController,
  });

  @override
  State<ProfileEvents> createState() => _ProfileEventsState();
}

class _ProfileEventsState extends State<ProfileEvents> {
  @override
  void initState() {
    super.initState();
    _refreshEvents();
    widget.scrollController.addListener(_listenToScroll);
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_listenToScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemedRefreshIndicator(
      onRefresh: () => _refreshEvents(),
      child: BlocBuilder<UserEventsBloc, EventsState>(
        builder: (context, state) {
          if (state.events.isEmpty) {
            return _buildPlaceholder(context, state.status);
          }

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: EventsSectionsList(
              isNested: true,
              events: state.events,
              hasMore: state.hasMore,
              loading: state.status == EventStatus.loading,
              failure: state.failure,
              onNextPageRequested: _loadNextPage,
              onRefreshRequested: _refreshEvents,
              physics: const ClampingScrollPhysics(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context, EventStatus status) {
    switch (status) {
      case EventStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case EventStatus.error:
        return ScrollablePlaceholder(
          padding: RideSpacing.inset,
          child: EmptyStatePlaceholder(
            icon: Icons.cloud_off_rounded,
            title: 'Sorties indisponibles',
            onAction: _refreshEvents,
            actionLabel: 'Réessayer',
            actionIcon: Icons.refresh_rounded,
          ),
        );
      case EventStatus.success:
        return ScrollablePlaceholder(
          padding: RideSpacing.inset,
          child: EmptyStatePlaceholder(
            icon: Icons.calendar_month_rounded,
            title: widget.isMe
                ? 'Vous ne participez à aucune sortie'
                : '${widget.username} ne participe à aucune sortie',
            actionLabel: widget.isMe ? 'Voir les sorties' : null,
            actionIcon: Icons.explore_outlined,
            onAction: widget.isMe
                ? () => context.router.navigate(const EventsRoute())
                : null,
          ),
        );
      default:
        return const SizedBox();
    }
  }

  void _listenToScroll() {
    final state = context.read<UserEventsBloc>().state;
    if (!state.hasMore || state.status != EventStatus.success) return;
    final nextPageTrigger =
        0.8 * widget.scrollController.position.maxScrollExtent;

    if (widget.scrollController.position.pixels > nextPageTrigger) {
      _loadNextPage();
    }
  }

  void _loadNextPage() {
    context.read<UserEventsBloc>().add(LoadEventsNextPage());
  }

  Future<void> _refreshEvents() {
    context.read<UserEventsBloc>().add(RefreshUserEvents());

    return context.read<UserEventsBloc>().firstWhenNotLoading;
  }
}
