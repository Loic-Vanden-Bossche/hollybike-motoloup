/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Lo�c Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/events_bloc.dart';
import 'package:hollybike/event/widgets/events_list/events_list_placeholder.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';
import 'package:hollybike/theme/widgets/holly_mark.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:lottie/lottie.dart';
import 'package:hollybike/event/polls/poll_page.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/offline/library.dart';

import '../../auth/bloc/auth_bloc.dart';
import '../bloc/events_bloc/events_state.dart';
import '../bloc/events_bloc/future_events_bloc.dart';
import '../widgets/events_list/events_list.dart';

const _kTopBarContentHeight = 46.0;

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
    final topInset = MediaQuery.of(context).padding.top + _kTopBarContentHeight;

    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthConnected) {
              widget.onRefreshRequested();
            }
          },
        ),
        BlocListener<FutureEventsBloc, EventsState>(
          listener: (context, state) {
            if (state is EventCreationSuccess) {
              Future.delayed(
                const Duration(milliseconds: 200),
                widget.onRefreshRequested,
              );
            }
          },
        ),
      ],
      child: ThemedRefreshIndicator(
        onRefresh: widget.onRefreshRequested,
        edgeOffset: topInset,
        displacement: topInset + 28,
        child: BlocBuilder<T, EventsState>(
          builder: (context, state) {
            final isListVisible = state.events.isNotEmpty;
            final viewKey = isListVisible
                ? 'list'
                : 'placeholder-${state.status.name}';
            final view = isListVisible
                ? EventsList(
                    hasMore: state.hasMore,
                    events: state.events,
                    onNextPageRequested: widget.onNextPageRequested,
                    onRefreshRequested: widget.onRefreshRequested,
                    prioritizeUpcomingFirst: widget.prioritizeUpcomingFirst,
                    discovery: T == FutureEventsBloc,
                    explore: widget.onEmptyActionPressed,
                  )
                : _buildPlaceholder(context, state);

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
    final polls = T == FutureEventsBloc && context.read<DioClient?>() != null;
    final solo = (widget.prioritizeUpcomingFirst || T == FutureEventsBloc) &&
        context.read<OfflineLibrary?>()?.session != null;
    if ((solo || polls) &&
        (state.status == EventStatus.error ||
            state.status == EventStatus.success)) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top + _kTopBarContentHeight + 8,
          16,
          128,
        ),
        children: [
          if (polls) const PollEntry(),
          if (polls && solo) const SizedBox(height: 10),
          if (solo) const SoloEntry(),
          const SizedBox(height: 32),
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
        return ScrollablePlaceholder(
          padding: MediaQuery.of(context).size.width * 0.2,
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HollyMark(size: 64),
                SizedBox(height: 16),
                SizedBox(
                  width: 84,
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Chargement des évènements',
                    borderRadius: BorderRadius.all(Radius.circular(4)),
                  ),
                ),
              ],
            ),
          ),
        );
      case EventStatus.error:
        return ScrollablePlaceholder(
          padding: MediaQuery.of(context).size.width * 0.1,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Lottie.asset(
                fit: BoxFit.cover,
                'assets/lottie/lottie_calendar_error_animation.json',
                repeat: false,
              ),
              const SizedBox(height: 16),
              Text(
                'Une erreur est survenue lors du chargement des évènements',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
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
