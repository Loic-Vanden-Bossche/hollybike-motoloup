/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Lo�c Vanden Bossche
*/
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/events_bloc.dart';
import 'package:hollybike/event/widgets/events_list/events_list_placeholder.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';
import 'package:hollybike/theme/widgets/holly_mark.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';

import '../home/home_agenda.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../bloc/events_bloc/events_state.dart';
import '../bloc/events_bloc/future_events_bloc.dart';
import '../widgets/events_list/events_list.dart';

class EventsListFragment<T extends EventsBloc> extends StatefulWidget {
  final void Function() onNextPageRequested;
  final Future<void> Function() onRefreshRequested;
  final String placeholderText;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyActionPressed;
  final bool prioritizeUpcomingFirst;

  const EventsListFragment({
    super.key,
    required this.onNextPageRequested,
    required this.onRefreshRequested,
    required this.placeholderText,
    this.emptyActionLabel,
    this.onEmptyActionPressed,
    this.prioritizeUpcomingFirst = false,
  });

  @override
  State<EventsListFragment> createState() => _EventsListFragmentState<T>();
}

class _EventsListFragmentState<T extends EventsBloc>
    extends State<EventsListFragment> {
  @override
  void initState() {
    super.initState();

    widget.onRefreshRequested();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;

    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          // Switching accounts remounts this tab with a clean bloc.
          listenWhen: (previous, current) =>
              previous.authSession?.key == current.authSession?.key,
          listener: (context, state) {
            if (state is AuthConnected) {
              widget.onRefreshRequested();
            }
          },
        ),
        BlocListener<FutureEventsBloc, EventsState>(
          listener: (context, state) {
            if (state is EventCreationSuccess) {
              Future.delayed(const Duration(milliseconds: 200), () {
                if (mounted) widget.onRefreshRequested();
              });
            }
          },
        ),
      ],
      child: ThemedRefreshIndicator(
        onRefresh: widget.onRefreshRequested,
        edgeOffset: topInset,
        displacement: 28,
        child: BlocBuilder<T, EventsState>(
          builder: (context, state) {
            final isListVisible =
                state.events.isNotEmpty ||
                (widget.prioritizeUpcomingFirst &&
                    state.status == EventStatus.success);
            final viewKey = isListVisible
                ? 'list'
                : 'placeholder-${state.status.name}';
            final view = isListVisible
                ? EventsList(
                    hasMore: state.hasMore,
                    loading: state.status == EventStatus.loading,
                    failure: state.failure,
                    events: state.events,
                    onNextPageRequested: widget.onNextPageRequested,
                    onRefreshRequested: widget.onRefreshRequested,
                    prioritizeUpcomingFirst: widget.prioritizeUpcomingFirst,
                    discovery: T == FutureEventsBloc,
                    explore: widget.onEmptyActionPressed,
                  )
                : SafeArea(
                    top: false,
                    child: _buildPlaceholder(context, state),
                  );

            return AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                fit: StackFit.expand,
                children: [...previousChildren, ?currentChild],
              ),
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: KeyedSubtree(key: ValueKey(viewKey), child: view),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context, EventsState state) {
    final actions = widget.prioritizeUpcomingFirst || T == FutureEventsBloc
        ? agendaActions(
            context,
            club: T == FutureEventsBloc,
            offline: state.status == EventStatus.error,
          )
        : null;
    if (actions != null &&
        (state.status == EventStatus.error ||
            state.status == EventStatus.success)) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top + 8,
          16,
          RideSpacing.gap,
        ),
        children: [
          actions,
          const SizedBox(height: 16),
          EmptyStatePlaceholder(
            icon: state.status == EventStatus.error
                ? Icons.cloud_off_rounded
                : Icons.calendar_month_rounded,
            title: state.status == EventStatus.error
                ? 'Les sorties du club sont indisponibles'
                : widget.placeholderText,
            actionLabel: state.status == EventStatus.error
                ? 'Réessayer'
                : widget.emptyActionLabel,
            onAction: state.status == EventStatus.error
                ? widget.onRefreshRequested
                : widget.onEmptyActionPressed,
            actionIcon: state.status == EventStatus.error
                ? Icons.refresh_rounded
                : Icons.event_rounded,
          ),
        ],
      );
    }
    switch (state.status) {
      case EventStatus.loading:
        final club = ClubScope.brandedOf(context);
        return ScrollablePlaceholder(
          padding: MediaQuery.of(context).size.width * 0.2,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (club == null)
                  const HollyMark(size: 64)
                else
                  ClubLogo(club, size: 64),
                const SizedBox(height: 16),
                const SizedBox(
                  width: 84,
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Chargement des sorties',
                    borderRadius: BorderRadius.all(Radius.circular(4)),
                  ),
                ),
              ],
            ),
          ),
        );
      case EventStatus.error:
        return ScrollablePlaceholder(
          padding: RideSpacing.inset,
          child: EmptyStatePlaceholder(
            icon: Icons.cloud_off_rounded,
            title: 'Sorties indisponibles',
            actionLabel: 'Réessayer',
            onAction: widget.onRefreshRequested,
            actionIcon: Icons.refresh_rounded,
          ),
        );
      case EventStatus.success:
        return ScrollablePlaceholder(
          padding: MediaQuery.of(context).size.width * 0.08,
          child: EmptyStatePlaceholder(
            icon: Icons.calendar_month_rounded,
            title: widget.placeholderText,
            actionLabel: widget.emptyActionLabel,
            onAction: widget.onEmptyActionPressed,
            actionIcon: Icons.event_rounded,
          ),
        );
      default:
        return const SizedBox();
    }
  }
}
