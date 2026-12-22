/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/widgets/events_list/events_list_placeholder.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_bloc.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_event.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_state.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/user_journey/widgets/user_journey_list.dart';

class ProfileJourneys extends StatefulWidget {
  final MinimalUser user;
  final bool isMe;
  final ScrollController scrollController;
  final bool isNested;
  final void Function(UserJourney)? onJourneySelected;

  const ProfileJourneys({
    super.key,
    required this.user,
    required this.isMe,
    required this.scrollController,
    this.isNested = true,
    this.onJourneySelected,
  });

  @override
  State<ProfileJourneys> createState() => _ProfileJourneysState();
}

class _ProfileJourneysState extends State<ProfileJourneys> {
  @override
  void initState() {
    super.initState();
    context.read<ProfileJourneysBloc>().add(RefreshProfileJourneys());

    widget.scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    var nextPageTrigger =
        0.8 * widget.scrollController.position.maxScrollExtent;

    if (widget.scrollController.position.pixels > nextPageTrigger) {
      context.read<ProfileJourneysBloc>().add(LoadProfileJourneysNextPage());
    }
  }

  Future<void> _onRefresh() {
    context.read<ProfileJourneysBloc>().add(RefreshProfileJourneys());

    return context.read<ProfileJourneysBloc>().firstWhenNotLoading;
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileJourneysBloc, ProfileJourneysState>(
      builder: (context, state) {
        final bottomPadding =
            RideSpacing.inset + MediaQuery.paddingOf(context).bottom;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ThemedRefreshIndicator(
            onRefresh: _onRefresh,
            child: _buildList(
              state.userJourneys,
              state.hasMore,
              state.status,
              bottomPadding,
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(
    List<UserJourney> userJourneys,
    bool hasMore,
    ProfileJourneysStatus status,
    double bottomPadding,
  ) {
    if (userJourneys.isEmpty) {
      return _buildPlaceholder(context, status);
    }

    return UserJourneyList(
      hasMore: hasMore,
      userJourneys: userJourneys,
      user: widget.user,
      isNested: widget.isNested,
      bottomPadding: bottomPadding,
      onJourneySelected: widget.onJourneySelected,
    );
  }

  Widget _buildPlaceholder(BuildContext context, ProfileJourneysStatus status) {
    switch (status) {
      case ProfileJourneysStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case ProfileJourneysStatus.error:
        return ScrollablePlaceholder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: RideSpacing.inset,
          child: EmptyStatePlaceholder(
            icon: Icons.cloud_off_rounded,
            title: 'Trajets indisponibles',
            actionLabel: 'Réessayer',
            actionIcon: Icons.refresh_rounded,
            onAction: _onRefresh,
          ),
        );
      case ProfileJourneysStatus.success:
        final own = widget.isMe && widget.onJourneySelected == null;
        return ScrollablePlaceholder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: RideSpacing.inset,
          child: EmptyStatePlaceholder(
            icon: Icons.route_rounded,
            title: widget.isMe
                ? 'Aucun trajet de club enregistré'
                : "${widget.user.username} n'a pas encore terminé de trajets",
            subtitle: own
                ? 'Retrouvez aussi vos balades personnelles dans le carnet.'
                : null,
            actionLabel: own ? 'Ouvrir mon carnet' : null,
            actionIcon: Icons.auto_stories_outlined,
            onAction: own
                ? () => RiderEntry.open(context, owner: widget.user.id)
                : null,
          ),
        );
      default:
        return const SizedBox();
    }
  }
}
