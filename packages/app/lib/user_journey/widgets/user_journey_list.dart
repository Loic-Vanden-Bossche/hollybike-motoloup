/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_bloc.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/user_journey/widgets/user_journey_card.dart';
import 'package:hollybike/user_journey/widgets/user_journey_card_display_context.dart';

import '../../profile/bloc/profile_journeys_bloc/profile_journeys_event.dart';

class UserJourneyList extends StatelessWidget {
  final bool hasMore;
  final List<UserJourney> userJourneys;
  final MinimalUser user;
  final bool isNested;
  final double bottomPadding;
  final void Function(UserJourney)? onJourneySelected;

  const UserJourneyList({
    super.key,
    required this.hasMore,
    required this.userJourneys,
    required this.user,
    this.isNested = true,
    this.bottomPadding = 0,
    this.onJourneySelected,
  });

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        if (isNested)
          SliverOverlapInjector(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 16),
          sliver: SliverList.separated(
            itemBuilder: (context, index) {
              final journey = userJourneys[index];
              final scheme = Theme.of(context).colorScheme;

              final card = UserJourneyCard(
                showDate: true,
                journey: journey,
                color: scheme.secondary.withValues(alpha: 0.18),
                user: user,
                displayContext: UserJourneyCardDisplayContext.profile,
                onJourneySelected: onJourneySelected,
                onDeleted: () {
                  context.read<ProfileJourneysBloc>().add(
                    RefreshProfileJourneys(),
                  );
                },
              );
              if (index >= 4 || MediaQuery.disableAnimationsOf(context)) {
                return card;
              }
              return TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: card,
                builder: (context, value, child) => Transform.translate(
                  offset: Offset(0, 10 * (1 - value)),
                  child: Opacity(opacity: .45 + .55 * value, child: child),
                ),
              );
            },
            separatorBuilder: (context, index) => const SizedBox(height: 16),
            itemCount: userJourneys.length,
          ),
        ),
        if (hasMore)
          const SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16.0),
                child: CircularProgressIndicator(),
              ),
            ),
          ),
        if (bottomPadding > 0)
          SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
      ],
    );
  }
}
