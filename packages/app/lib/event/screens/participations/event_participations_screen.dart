/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_bloc.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_event.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_state.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_search_input.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';

import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/loaders/themed_refresh_indicator.dart';
import '../../services/event/event_repository.dart';
import '../../member/club_page.dart';
import '../../member/discovery.dart';
import '../../services/participation/event_participation_repository.dart';
import '../../types/participation/event_participation.dart';
import '../../widgets/participations/event_participation_card.dart';

import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';

@RoutePage()
class EventParticipationsScreen extends StatefulWidget
    implements AutoRouteWrapper {
  final EventDetails eventDetails;
  final List<EventParticipation> participationPreview;
  final EventDetailsBloc? eventDetailsBloc;

  const EventParticipationsScreen({
    super.key,
    required this.eventDetails,
    required this.participationPreview,
    this.eventDetailsBloc,
  });

  @override
  State<EventParticipationsScreen> createState() =>
      _EventParticipationsScreenState();

  @override
  Widget wrappedRoute(context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<EventParticipationBloc>(
          create: (context) => EventParticipationBloc(
            eventId: eventDetails.event.id,
            eventParticipationsRepository:
                RepositoryProvider.of<EventParticipationRepository>(context),
            eventRepository: RepositoryProvider.of<EventRepository>(context),
          )..add(SubscribeToEventParticipations()),
        ),
        if (eventDetailsBloc != null)
          BlocProvider<EventDetailsBloc>.value(value: eventDetailsBloc!),
      ],
      child: this,
    );
  }
}

class _EventParticipationsScreenState extends State<EventParticipationsScreen> {
  final _scroll = ScrollController();
  String _query = '';
  EventParticipationBloc get _bloc => context.read<EventParticipationBloc>();

  @override
  void initState() {
    super.initState();
    _refreshParticipants();
    _scroll.addListener(_nearEnd);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _nearEnd() {
    if (_scroll.position.extentAfter < 240 &&
        _query.isEmpty &&
        _bloc.state.status == EventParticipationsStatus.success &&
        _bloc.state.hasMore) {
      _loadNextPage();
    }
  }

  void _loadNextPage() => _bloc.add(LoadEventParticipationsNextPage());

  Future<void> _refreshParticipants() async {
    if (_bloc.state.status == EventParticipationsStatus.loading) return;
    _bloc.add(
      RefreshEventParticipations(
        participationPreview: widget.participationPreview,
      ),
    );
    await _bloc.firstWhenNotLoading;
  }

  Future<void> _addParticipants() async {
    final added = await context.router.push<bool>(
      EventCandidatesRoute(eventId: widget.eventDetails.event.id),
    );
    if (added == true && mounted) {
      // The repository replaces the visible page when candidates are added.
      // Refresh its pagination cursor and the server count as well.
      setState(() => _query = '');
      if (_scroll.hasClients) _scroll.jumpTo(0);
      await _refreshParticipants();
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocListener<EventParticipationBloc, EventParticipationsState>(
        listener: (context, state) {
          if (state is EventParticipationsDeletionFailure) {
            Toast.showErrorToast(context, state.errorMessage);
          } else if (state is EventParticipationsOperationFailure) {
            Toast.showErrorToast(context, state.errorMessage);
          } else if (state is EventParticipationsOperationSuccess) {
            Toast.showSuccessToast(context, state.successMessage);
          } else if (state is EventParticipationsDeleted) {
            Toast.showSuccessToast(context, 'Participant retiré');
          }
        },
        child: EventWorkspace(
          title: 'Inscrits',
          onBack: () => context.router.maybePop(),
          bottomBar: widget.eventDetails.isOrganizer
              ? FilledButton.icon(
                  onPressed: _addParticipants,
                  icon: const Icon(Icons.group_add_rounded, size: 20),
                  label: const Text(
                    'Ajouter des membres',
                    textAlign: TextAlign.center,
                  ),
                )
              : null,
          body: ThemedRefreshIndicator(
            onRefresh: _refreshParticipants,
            child:
                BlocBuilder<EventParticipationBloc, EventParticipationsState>(
                  builder: _list,
                ),
          ),
        ),
      );

  Widget _list(BuildContext context, EventParticipationsState state) {
    final details = widget.eventDetails;
    final total = state.totalCount ?? details.previewParticipantsCount;
    final loading =
        state.status == EventParticipationsStatus.initial ||
        state.status == EventParticipationsStatus.loading;
    final query = _query.toLowerCase();
    final folded = foldSearch(query);
    final participants = query.isEmpty
        ? state.participants
        : state.participants.where((member) {
            final name = member.user.username;
            return name.toLowerCase().contains(query) ||
                folded.isNotEmpty && foldSearch(name).contains(folded);
          }).toList();
    final count = state.participants.length;
    final organizerCount = state.participants
        .where((p) => p.role == EventRole.organizer)
        .length;
    final summary = [
      '$total inscrit${total > 1 ? 's' : ''}',
      if (query.isNotEmpty)
        '${participants.length} résultat${participants.length > 1 ? 's' : ''}'
      else if (count > 0 && count < total)
        '$count affiché${count > 1 ? 's' : ''}'
      else if (organizerCount > 0)
        '$organizerCount organisateur${organizerCount > 1 ? 's' : ''}',
    ].join(' · ');
    final theme = Theme.of(context);
    return ContentReveal(
      ready: state.participants.isNotEmpty,
      child: CustomScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(RideSpacing.inset),
            sliver: SliverList.list(
              children: [
                EventPanel(
                  highlighted: true,
                  child: Row(
                    spacing: RideSpacing.gap,
                    children: [
                      Icon(
                        Icons.groups_rounded,
                        color: theme.colorScheme.secondary,
                        size: 30,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              details.event.name,
                              style: theme.textTheme.titleMedium,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              summary,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (details.isOrganizer)
                  TextButton.icon(
                    icon: const Icon(Icons.badge_outlined),
                    label: const Text('Demandes'),
                    onPressed: () async {
                      await openClubPage(
                        context,
                        (api) => DiscoveryRequests(
                          request: api.at('/events/${details.event.id}/access'),
                          name: details.event.name,
                          status: details.event.status,
                        ),
                      );
                      if (mounted) await _refreshParticipants();
                    },
                  ),
                if (total >= 6 || _query.isNotEmpty) ...[
                  const SizedBox(height: RideSpacing.gap),
                  TopBarSearchInput(
                    hint: 'Rechercher un inscrit',
                    inset: 0,
                    defaultValue: _query,
                    onSearchRequested: (value) =>
                        setState(() => _query = value),
                  ),
                ],
              ],
            ),
          ),
          if (state is EventParticipationsPageLoadFailure)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(RideSpacing.inset),
                child: EmptyStatePlaceholder(
                  icon: Icons.cloud_off_rounded,
                  title: 'Participants indisponibles',
                  subtitle: state.errorMessage,
                  actionIcon: Icons.refresh_rounded,
                  actionLabel: 'Réessayer',
                  onAction: state.nextPage == 0
                      ? _refreshParticipants
                      : _loadNextPage,
                ),
              ),
            )
          else ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: RideSpacing.inset,
              ),
              sliver: SliverList.separated(
                itemCount: participants.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: RideSpacing.small),
                itemBuilder: (_, index) {
                  final member = participants[index];
                  return EventParticipationCard(
                    key: ValueKey(member.user.id),
                    eventName: details.event.name,
                    eventId: details.event.id,
                    participation: member,
                    isOwner: details.event.owner.id == member.user.id,
                    isCurrentUser:
                        member.user.id == details.callerParticipation?.userId,
                    isCurrentUserOrganizer: details.isOrganizer,
                  );
                },
              ),
            ),
            if (!loading && participants.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(RideSpacing.inset),
                  child: query.isNotEmpty
                      ? Text(
                          state.hasMore
                              ? 'Aucun résultat parmi les $count premiers inscrits.'
                              : 'Aucun résultat pour ce nom.',
                          textAlign: TextAlign.center,
                        )
                      : EmptyStatePlaceholder(
                          icon: Icons.groups_rounded,
                          title: 'Aucun participant',
                          subtitle: details.isOrganizer
                              ? 'Invitez des membres à rejoindre cette sortie.'
                              : 'Les membres inscrits à cette sortie apparaîtront ici.',
                        ),
                ),
              ),
            if (loading || state.hasMore)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(RideSpacing.inset),
                  child: loading
                      ? const Center(child: CircularProgressIndicator())
                      : OutlinedButton.icon(
                          icon: const Icon(Icons.expand_more_rounded),
                          onPressed: _loadNextPage,
                          label: Text(
                            query.isEmpty
                                ? 'Charger la suite'
                                : 'Chercher dans la suite',
                          ),
                        ),
                ),
              ),
          ],
          const SliverToBoxAdapter(
            child: SizedBox(height: RideSpacing.section),
          ),
        ],
      ),
    );
  }
}
