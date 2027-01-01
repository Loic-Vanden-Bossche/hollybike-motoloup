/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/association/club_studio.dart';
import 'package:hollybike/event/member/calendar.dart';
import 'package:hollybike/event/widgets/events_list/list_retry_tile.dart';
import 'package:hollybike/event/member/selection.dart';
import 'package:hollybike/event/trip/grand/grand_trip.dart';
import 'package:hollybike/journey/loops/workshop.dart' show LoopSeed;
import 'package:hollybike/season/season.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/journey/navigation/departure_access.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/search/bloc/recent_tools.dart';
import 'package:hollybike/search/widgets/gpx_export.dart';
import 'package:hollybike/solo/solo_plan.dart' show SoloMode;
import 'package:hollybike/event/widgets/event_preview_card/event_preview_card.dart';
import 'package:hollybike/event/widgets/event_preview_card/placeholder_event_preview_card.dart';
import 'package:hollybike/search/bloc/search_event.dart';
import 'package:hollybike/search/widgets/search_placeholder/empty_search_placeholder.dart';
import 'package:hollybike/search/widgets/search_directory.dart';
import 'package:hollybike/event/polls/poll_page.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/weather/widgets/radar_screen.dart';
import 'package:hollybike/journey/roadbook/roadbook_screen.dart';
import 'package:hollybike/notification/inbox_bell.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/profile/widgets/profile_modal/profile_modal.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/search/widgets/search_profile_card/placeholder_search_profile_card.dart';
import 'package:hollybike/search/widgets/search_profile_card/search_profile_card.dart';
import 'package:hollybike/shared/utils/add_separators.dart';
import 'package:hollybike/shared/widgets/bar/top_bar.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_search_input.dart';
import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';
import 'package:hollybike/ui/widgets/slivers/glass_sliver_headers.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';

import '../../app/app_router.gr.dart';
import '../../event/types/minimal_event.dart';
import '../bloc/search_bloc.dart';
import '../bloc/search_state.dart';

const _kSectionHeaderHeight = 52.0;

@RoutePage()
class SearchScreen extends StatelessWidget {
  const SearchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.select(
      (AuthBloc bloc) => bloc.state.authSession?.key,
    );
    return BlocProvider(
      key: ValueKey(session),
      create: (_) => RecentTools(session),
      child: _Explorer(session),
    );
  }
}

class _Explorer extends StatefulWidget {
  final SessionKey? session;
  const _Explorer(this.session);

  @override
  State<_Explorer> createState() => _ExplorerState();
}

class _ExplorerState extends State<_Explorer> {
  static const double _pageTriggerRatio = 0.78;
  static const double _horizontalInset = RideSpacing.inset;

  String? _lastSearch;
  late final ScrollController _verticalScrollController;
  late final ScrollController _horizontalScrollController;
  late final FocusNode focusNode;
  bool get _isSearchReset => (_lastSearch ?? '').trim().isEmpty;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final recent = context.watch<RecentTools>().state;
    final owner = context.select(
      (ProfileBloc bloc) => bloc.state.profilesLoad
          .whereType<ProfileLoadSuccessEvent>()
          .where((load) => load.session.key == session)
          .firstOrNull
          ?.profile,
    );
    final (offline, resume, hasHistory) = context.select((
      OfflineLibrary? library,
    ) {
      if (library == null ||
          library.closed ||
          library.session != session ||
          session == null) {
        return (false, false, false);
      }
      return (true, library.personal != null, library.hasPersonalHistory);
    });
    final actions = [
      for (final item in SearchDestination.values)
        if (switch (item) {
          SearchDestination.stations ||
          SearchDestination.radar => RideMap.supported,
          SearchDestination.loop ||
          SearchDestination.workshop => offline && !resume,
          SearchDestination.solo || SearchDestination.downloads => offline,
          SearchDestination.history => hasHistory,
          SearchDestination.gpx ||
          SearchDestination.journal ||
          SearchDestination.garage ||
          SearchDestination.badges => owner != null,
          _ => true,
        })
          if (_isSearchReset ||
              item.matches(_lastSearch!) ||
              (resume &&
                  item == SearchDestination.solo &&
                  (SearchDestination.loop.matches(_lastSearch!) ||
                      SearchDestination.workshop.matches(_lastSearch!))))
            item,
    ];
    final refreshTopInset =
        MediaQuery.paddingOf(context).top + Hud.appBarHeight;

    return Hud(
      appBar: TopBar(
        title: TopBarSearchInput(
          hint:
              MediaQuery.textScalerOf(context).scale(175) >
                  MediaQuery.sizeOf(context).width - 100
              ? 'Rechercher'
              : 'Sortie, membre, outil…',
          defaultValue: _lastSearch,
          focusNode: focusNode,
          onSearchRequested: _handleSearchRequest,
        ),
        useTitleContainer: false,
        noPadding: true,
      ),
      body: ThemedRefreshIndicator(
        onRefresh: _refreshCurrentSearch,
        edgeOffset: refreshTopInset,
        displacement: 28,
        child: BlocBuilder<SearchBloc, SearchState>(
          builder: (context, state) {
            final loading =
                !_isSearchReset &&
                (state.lastSearchQuery != _lastSearch ||
                    state.status == SearchStatus.fullLoading);
            final ready = !_isSearchReset && !loading;
            final empty = state.events.isEmpty && state.profiles.isEmpty;
            final unavailable =
                empty &&
                state.eventsProgress == SearchProgress.failed &&
                state.profilesProgress == SearchProgress.failed;
            return CustomScrollView(
              key: ValueKey(_lastSearch),
              controller: _verticalScrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverPersistentHeader(
                  pinned: true,
                  delegate: PinnedSpacerHeaderDelegate(
                    height: refreshTopInset + RideSpacing.small,
                  ),
                ),
                if (actions.isNotEmpty)
                  SliverToBoxAdapter(
                    child: SearchDirectory(
                      items: actions,
                      recent: recent,
                      filtered: !_isSearchReset,
                      resume: resume,
                      onSelected: (item) => _open(item, owner),
                    ),
                  ),
                if (loading)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(RideSpacing.inset),
                      child: LinearProgressIndicator(
                        semanticsLabel: 'Recherche en cours',
                      ),
                    ),
                  ),
                if (ready && unavailable)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(RideSpacing.inset),
                      child: EmptyStatePlaceholder(
                        icon: Icons.cloud_off_rounded,
                        title: 'Recherche indisponible',
                        subtitle: actions.isEmpty
                            ? 'Vérifiez votre connexion et relancez la recherche.'
                            : 'Les outils restent accessibles. Les profils et les sorties n’ont pas pu être chargés.',
                        onAction: _refreshCurrentSearch,
                        actionLabel: 'Réessayer',
                        actionIcon: Icons.refresh_rounded,
                      ),
                    ),
                  )
                else if (ready &&
                    empty &&
                    actions.isEmpty &&
                    state.status == SearchStatus.success)
                  SliverToBoxAdapter(
                    child: EmptySearchPlaceholder(lastSearch: _lastSearch),
                  ),
                if (ready) ..._renderProfilesList(state.profiles, state),
                if (ready &&
                    !unavailable &&
                    (state.profilesProgress == SearchProgress.failed ||
                        (state.profiles.isEmpty &&
                            state.profilesProgress == SearchProgress.loading)))
                  _sectionFeedback(
                    progress: state.profilesProgress,
                    title: state.profiles.isEmpty
                        ? 'Profils indisponibles'
                        : 'Autres profils indisponibles',
                    onRetry: () => context.read<SearchBloc>().add(
                      LoadProfilesSearchNextPage(retry: true),
                    ),
                  ),
                if (ready && state.profiles.isNotEmpty)
                  const SliverToBoxAdapter(
                    child: SizedBox(height: RideSpacing.gap),
                  ),
                if (ready && state.events.isNotEmpty)
                  ContentReveal.sliver(
                    key: const ValueKey('events'),
                    child: SliverMainAxisGroup(
                      slivers: [
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: GlassSectionHeaderDelegate(
                            title: 'Sorties du club',
                            badgeText: '${state.events.length}',
                            colorScheme: Theme.of(context).colorScheme,
                            height: _kSectionHeaderHeight,
                            baseHorizontalMargin: 16,
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _horizontalInset,
                          ),
                          sliver: SliverList.list(
                            children:
                                state.events
                                    .map<Widget>(
                                      (event) => EventPreviewCard(
                                        event: event,
                                        onTap: (uniqueKey) {
                                          _navigateToEventDetails(
                                            context,
                                            event,
                                            uniqueKey,
                                          );
                                        },
                                      ),
                                    )
                                    .toList() +
                                (state.eventsProgress == SearchProgress.loading
                                    ? [
                                        const PlaceholderEventPreviewCard(),
                                        const PlaceholderEventPreviewCard(),
                                        const PlaceholderEventPreviewCard(),
                                      ]
                                    : []),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (ready &&
                    !unavailable &&
                    (state.eventsProgress == SearchProgress.failed ||
                        (state.events.isEmpty &&
                            state.eventsProgress == SearchProgress.loading)))
                  _sectionFeedback(
                    progress: state.eventsProgress,
                    title: state.events.isEmpty
                        ? 'Sorties indisponibles'
                        : 'Autres sorties indisponibles',
                    onRetry: () => context.read<SearchBloc>().add(
                      LoadEventsSearchNextPage(retry: true),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height:
                        MediaQuery.paddingOf(context).bottom +
                        RideSpacing.inset,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      displayNavBar: true,
    );
  }

  @override
  void initState() {
    super.initState();
    // A previous Explorer (including another account) may have left results
    // in the app-wide search bloc. A new search view always starts clean.
    final search = context.read<SearchBloc>();
    if (search.state.lastSearchQuery != null) search.add(ResetSearch());
    focusNode = FocusNode();

    _verticalScrollController = ScrollController(keepScrollOffset: false);
    _verticalScrollController.addListener(() {
      if (!_verticalScrollController.hasClients) {
        return;
      }

      if (_isNearEnd(_verticalScrollController)) {
        final state = BlocProvider.of<SearchBloc>(context).state;
        if (state.events.isNotEmpty &&
            state.hasMoreEvents &&
            state.eventsProgress == SearchProgress.ready &&
            state.lastSearchQuery == _lastSearch) {
          BlocProvider.of<SearchBloc>(context).add(LoadEventsSearchNextPage());
        }
      }
    });

    _horizontalScrollController = ScrollController(keepScrollOffset: false);
    _horizontalScrollController.addListener(() {
      if (!_horizontalScrollController.hasClients) {
        return;
      }

      if (_isNearEnd(_horizontalScrollController)) {
        final state = BlocProvider.of<SearchBloc>(context).state;
        if (state.hasMoreProfiles &&
            state.profilesProgress == SearchProgress.ready &&
            state.lastSearchQuery == _lastSearch &&
            !_isSearchReset) {
          BlocProvider.of<SearchBloc>(context)
              .add(LoadProfilesSearchNextPage());
        }
      }
    });
  }

  @override
  void dispose() {
    focusNode.dispose();
    _verticalScrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  Widget _sectionFeedback({
    required SearchProgress progress,
    required String title,
    required VoidCallback onRetry,
  }) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: _horizontalInset),
      child: progress == SearchProgress.loading
          ? const LinearProgressIndicator(semanticsLabel: 'Recherche en cours')
          : ListRetryTile(message: title, onRetry: onRetry),
    ),
  );

  List<Widget> _renderProfilesList(
    List<MinimalUser> profiles,
    SearchState state,
  ) {
    if (profiles.isEmpty) return <Widget>[];
    final members = ClubScope.of(context)?.membersLabel ?? '';

    return <Widget>[
      ContentReveal.sliver(
        key: const ValueKey('profiles'),
        child: SliverMainAxisGroup(
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: GlassSectionHeaderDelegate(
                title: members.isEmpty ? 'Profils' : members,
                badgeText: '${profiles.length}',
                colorScheme: Theme.of(context).colorScheme,
                height: _kSectionHeaderHeight,
                baseHorizontalMargin: 16,
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: SearchProfileCard.cardHeight(context),
                child: ListView(
                  controller: _horizontalScrollController,
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children:
                      <Widget>[
                        const SizedBox.square(dimension: _horizontalInset),
                      ] +
                      addSeparators(
                        profiles
                                .map<Widget>(
                                  (profile) =>
                                      SearchProfileCard(profile: profile),
                                )
                                .toList() +
                            (state.profilesProgress == SearchProgress.loading
                                ? [
                                    const PlaceholderSearchProfileCard(),
                                    const PlaceholderSearchProfileCard(),
                                    const PlaceholderSearchProfileCard(),
                                  ]
                                : []),
                        const SizedBox.square(dimension: 8),
                      ) +
                      <Widget>[
                        const SizedBox.square(dimension: _horizontalInset),
                      ],
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  void _open(SearchDestination item, Profile? owner) {
    final session = widget.session;
    if (session == null ||
        context.read<AuthBloc>().state.authSession?.key != session) {
      return;
    }
    focusNode.unfocus();
    switch (item) {
      case SearchDestination.identity:
        ClubStudio.open(context);
      case SearchDestination.places:
        RoadbookScreen.clubMap(context);
      case SearchDestination.polls:
        PollEntry.open(context);
      case SearchDestination.filters:
        SelectionPage.open(context);
      case SearchDestination.calendar:
        SubscriptionPage.open(context);
      case SearchDestination.membership:
        MembershipPage.open(context);
      case SearchDestination.inbox:
        showInbox(context);
      case SearchDestination.solo:
      case SearchDestination.history:
        openPersonal(context, history: item == SearchDestination.history);
      case SearchDestination.loop:
        openPersonal(context, initialMode: SoloMode.loop);
      case SearchDestination.workshop:
        openPersonal(
          context,
          initialMode: SoloMode.loop,
          workshop: const LoopSeed(),
        );
      case SearchDestination.voyage:
        openSoloVoyage(context);
      case SearchDestination.season:
        openSeason(context);
      case SearchDestination.activities:
        openSeason(context, tab: 'Activités');
      case SearchDestination.sensors:
        openSeason(context, tab: 'Matériel');
      case SearchDestination.parts:
      case SearchDestination.climbs:
        openSeason(context, tab: item.label);
      case SearchDestination.sessions:
      case SearchDestination.seasonBook:
        openSeasonClub(context, tab: item.label);
      case SearchDestination.challenges:
        openSeasonClub(context, tab: 'Défis');
      case SearchDestination.intercom:
        showDepartureAudio(context);
      case SearchDestination.gpx:
        if (owner == null) return;
        showGpxExport(context, owner.toMinimalUser(), session);
      case SearchDestination.radar:
        openRadar(context, title: 'Observations récentes');
      case SearchDestination.stations:
        FuelButton.open(context);
      case SearchDestination.downloads:
        final library = context.read<OfflineLibrary?>();
        if (library == null || library.closed || library.session != session) {
          return;
        }
        openOffline(context, library);
      case SearchDestination.account:
        ProfileModal.show(context);
      case SearchDestination.journal:
      case SearchDestination.garage:
      case SearchDestination.badges:
        if (owner == null) return;
        RiderEntry.open(
          context,
          owner: owner.id,
          tab: switch (item) {
            SearchDestination.garage => RiderTab.garage,
            SearchDestination.badges => RiderTab.badges,
            _ => RiderTab.journal,
          },
        );
    }
    context.read<RecentTools>().record(item);
  }

  void _navigateToEventDetails(
    BuildContext context,
    MinimalEvent event,
    String uniqueKey,
  ) {
    context.router.push(
      EventDetailsRoute(event: event, animate: true, uniqueKey: uniqueKey),
    );
  }

  void _handleSearchRequest(String query) {
    final normalizedQuery = query.trim();
    final nextSearch = normalizedQuery.isEmpty ? null : normalizedQuery;

    if (nextSearch == _lastSearch) return;

    if (nextSearch != null) {
      _refreshSearch(context, nextSearch);
    } else {
      BlocProvider.of<SearchBloc>(context).add(ResetSearch());
    }
    setState(() => _lastSearch = nextSearch);
  }

  void _refreshSearch(BuildContext context, String query) {
    if (query.trim().isEmpty) return;
    BlocProvider.of<SearchBloc>(context)
        .add(RefreshSearch(query: query.trim()));
  }

  Future<void> _refreshCurrentSearch() async {
    final query = _lastSearch?.trim();
    if (query == null || query.isEmpty) return;
    final bloc = context.read<SearchBloc>();
    final completed = bloc.stream.firstWhere(
      (s) =>
          s.lastSearchQuery != query ||
          s.status == SearchStatus.success ||
          s.status == SearchStatus.error,
      orElse: () => bloc.state,
    );
    _refreshSearch(context, query);
    await completed;
  }

  bool _isNearEnd(ScrollController controller) {
    final position = controller.position;
    final trigger = position.maxScrollExtent * _pageTriggerRatio;
    return position.pixels > trigger;
  }
}
