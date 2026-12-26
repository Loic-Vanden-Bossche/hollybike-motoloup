/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/slivers/pinned_tab_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/event/bloc/events_bloc/events_event.dart';
import 'package:hollybike/event/bloc/events_bloc/user_events_bloc.dart';
import 'package:hollybike/event/fragments/profile_events.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/bloc/profile_images_bloc/profile_images_bloc.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_bloc.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/profile/widgets/profile_banner/profile_banner.dart';
import 'package:hollybike/profile/widgets/profile_page/placeholder_profile_page.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';

import '../../widgets/profile_images.dart';
import '../../widgets/profile_journeys.dart';

class ProfilePage extends StatefulWidget {
  final int? id;
  final bool profileLoading;
  final MinimalUser? profile;
  final String? email;
  final Association? association;
  final bool isMe;
  final VoidCallback? onBack;
  final VoidCallback? onSettings;

  const ProfilePage({
    super.key,
    this.id,
    required this.profileLoading,
    required this.profile,
    this.email,
    required this.association,
    this.isMe = false,
    this.onBack,
    this.onSettings,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusBarInset = MediaQuery.viewPaddingOf(context).top;
    if (widget.profileLoading) {
      return PlaceholderProfilePage(loadingProfileId: widget.id);
    }

    if (widget.profile == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Impossible de charger le profil.',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () =>
                    context.read<ProfileBloc>().add(RetryProfileLoads()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 3,
      child: NestedScrollView(
        controller: _scrollController,
        headerSliverBuilder: (context, scrolled) => [
          // ── Profile hero banner ──────────────────────────────────────
          SliverToBoxAdapter(
            child: ContentReveal(
              animateOnMount: true,
              revision: widget.profile!.id,
              child: ProfileBanner(
                profile: widget.profile!,
                association: widget.association,
                email: widget.email,
                canEdit: widget.isMe,
                onBack: widget.onBack,
                onSettings: widget.onSettings,
              ),
            ),
          ),

          if (widget.isMe)
            SliverToBoxAdapter(child: RiderEntry(owner: widget.profile!.id)),

          // ── Pinned glass pill tab bar ────────────────────────────────
          PinnedTabHeader(
            topInset: statusBarInset,
            child: GlassTabBar(
              blur: false,
              compactIndex:
                  MediaQuery.sizeOf(context).width <
                      MediaQuery.textScalerOf(context).scale(440)
                  ? DefaultTabController.of(context).index
                  : null,
              margin: EdgeInsets.zero,
              items: [
                GlassTabItem(
                  icon: Icons.event_rounded,
                  label: 'Évènements',
                  shortLabel: MediaQuery.textScalerOf(context).scale(14) > 17
                      ? 'Sorties'
                      : null,
                ),
                const GlassTabItem(icon: Icons.image_rounded, label: 'Photos'),
                const GlassTabItem(icon: Icons.route_rounded, label: 'Trajets'),
              ],
            ),
          ),
        ],
        body: _tabBarContent(),
      ),
    );
  }

  Widget _tabBarContent() {
    final currentSession = context.read<ProfileBloc>().state.currentSession;

    final key = currentSession == null
        ? UniqueKey()
        : ValueKey((widget.profile!.id, currentSession.key));

    return MultiBlocProvider(
      providers: [
        BlocProvider<UserEventsBloc>(
          key: key,
          create: (context) => UserEventsBloc(
            userId: widget.profile!.id,
            eventRepository: RepositoryProvider.of<EventRepository>(context),
          )..add(SubscribeToEvents()),
        ),
        BlocProvider<ProfileImagesBloc>(
          key: key,
          create: (context) => ProfileImagesBloc(
            userId: widget.profile!.id,
            imageRepository: RepositoryProvider.of<ImageRepository>(context),
          ),
        ),
        BlocProvider(
          key: key,
          create: (context) => ProfileJourneysBloc(
            userId: widget.profile!.id,
            userJourneyRepository: RepositoryProvider.of<UserJourneyRepository>(
              context,
            ),
          ),
        ),
      ],
      child: BlocBuilder<ProfileBloc, ProfileState>(
        builder: (context, state) {
          final currentProfileEvent = context
              .read<ProfileBloc>()
              .currentProfile;

          final currentProfile = currentProfileEvent is ProfileLoadSuccessEvent
              ? currentProfileEvent.profile.toMinimalUser()
              : null;

          final isMe = currentProfile?.id == widget.profile?.id;

          return TabBarView(
            children: [
              ProfileEvents(
                isMe: isMe,
                username: widget.profile!.username,
                scrollController: _scrollController,
              ),
              ProfileImages(
                isMe: isMe,
                username: widget.profile!.username,
                scrollController: _scrollController,
              ),
              if (widget.isMe &&
                  isMe &&
                  currentSession != null &&
                  currentSession.key == state.currentSession?.key)
                RiderScreen.history(
                  key: ValueKey((widget.profile!.id, currentSession.key)),
                  owner: widget.profile!.id,
                  user: widget.profile,
                )
              else
                ProfileJourneys(
                  key: ValueKey((
                    widget.profile!.id,
                    currentSession?.key,
                    isMe,
                  )),
                  isMe: false,
                  user: widget.profile!,
                ),
            ],
          );
        },
      ),
    );
  }
}
