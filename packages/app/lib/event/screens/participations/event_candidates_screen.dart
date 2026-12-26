/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_candidates_bloc/event_candidates_bloc.dart';
import 'package:hollybike/event/bloc/event_candidates_bloc/event_candidates_event.dart';
import 'package:hollybike/event/bloc/event_candidates_bloc/event_candidates_state.dart';
import 'package:hollybike/event/widgets/candidates/event_candidate_card.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';

import '../../services/event/event_repository.dart';
import '../../services/participation/event_participation_repository.dart';

import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_search_input.dart';

@RoutePage()
class EventCandidatesScreen extends StatefulWidget implements AutoRouteWrapper {
  final int eventId;

  const EventCandidatesScreen({super.key, required this.eventId});

  @override
  State<EventCandidatesScreen> createState() => _EventCandidatesScreenState();

  @override
  Widget wrappedRoute(context) {
    return BlocProvider<EventCandidatesBloc>(
      create: (context) => EventCandidatesBloc(
        eventId: eventId,
        eventParticipationsRepository:
            RepositoryProvider.of<EventParticipationRepository>(context),
        eventRepository: RepositoryProvider.of<EventRepository>(context),
      )..add(SubscribeToEventCandidates()),
      child: this,
    );
  }
}

class _EventCandidatesScreenState extends State<EventCandidatesScreen> {
  final _scroll = ScrollController();
  final _selected = <int>{};
  String _query = '';

  EventCandidatesBloc get _bloc => context.read<EventCandidatesBloc>();

  @override
  void initState() {
    super.initState();
    _bloc.add(RefreshEventCandidates(eventId: widget.eventId));
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 240 &&
          _bloc.state.status == EventCandidatesStatus.success &&
          _bloc.state.hasMore) {
        _loadNextPage();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toggle(int id) {
    FocusScope.of(context).unfocus();
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  void _add() {
    if (_selected.isEmpty ||
        _bloc.state.status == EventCandidatesStatus.loading) {
      return;
    }
    _bloc.add(
      AddCandidates(eventId: widget.eventId, userIds: _selected.toList()),
    );
  }

  void _loadNextPage() {
    _bloc.add(LoadEventCandidatesNextPage(eventId: widget.eventId));
  }

  void _search() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _bloc.add(SearchCandidates(eventId: widget.eventId, search: _query));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<EventCandidatesBloc, EventCandidatesState>(
      listener: (context, state) {
        if (state is EventAddCandidatesFailure) {
          Toast.showErrorToast(context, state.errorMessage);
        } else if (state is EventAddCandidatesSuccess) {
          Toast.showSuccessToast(
            context,
            _selected.length == 1
                ? 'Participant ajouté'
                : 'Participants ajoutés',
          );
          context.router.maybePop(true);
        } else if ((state is EventCandidatesPageLoadSuccess ||
                state is EventCandidatesPageLoadFailure) &&
            _query != state.search) {
          // A newer search was typed while the previous page was loading.
          _search();
        }
      },
      builder: (context, state) {
        final loading =
            state.status == EventCandidatesStatus.loading ||
            state.status == EventCandidatesStatus.initial;
        return EventWorkspace(
          title: 'Ajouter des membres',
          onBack: () => context.router.maybePop(),
          bottomBar: _selected.isEmpty
              ? null
              : FilledButton.icon(
                  onPressed: loading ? null : _add,
                  icon: const Icon(Icons.group_add_rounded),
                  label: Text('Ajouter (${_selected.length})'),
                ),
          body: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(RideSpacing.inset),
                sliver: SliverList.list(
                  children: [
                    TopBarSearchInput(
                      hint: 'Rechercher un membre',
                      inset: 0,
                      defaultValue: _query,
                      onSearchRequested: (query) {
                        if (_query == query) return;
                        setState(() => _query = query);
                        if (_bloc.state.status !=
                            EventCandidatesStatus.loading) {
                          _search();
                        }
                      },
                    ),
                    const SizedBox(height: RideSpacing.gap),
                    EventSectionTitle(
                      _selected.isEmpty
                          ? 'Membres du club'
                          : 'Sélection · ${_selected.length}',
                      trailing: _selected.isEmpty
                          ? const SizedBox(height: 48)
                          : IconButton(
                              tooltip: 'Effacer la sélection',
                              onPressed: loading
                                  ? null
                                  : () => setState(_selected.clear),
                              icon: const Icon(Icons.deselect_rounded),
                            ),
                    ),
                  ],
                ),
              ),
              if (state is EventCandidatesPageLoadFailure)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(RideSpacing.inset),
                    child: EmptyStatePlaceholder(
                      icon: Icons.cloud_off_rounded,
                      title: 'Membres indisponibles',
                      subtitle: state.errorMessage,
                      actionIcon: Icons.refresh_rounded,
                      actionLabel: 'Réessayer',
                      onAction: _search,
                    ),
                  ),
                )
              else ...[
                if (state.candidates.isEmpty && !loading)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(RideSpacing.inset),
                      child: EmptyStatePlaceholder(
                        icon: _query.isEmpty
                            ? Icons.groups_rounded
                            : Icons.person_search_rounded,
                        title: _query.isEmpty
                            ? 'Tous les membres sont inscrits'
                            : 'Aucun membre trouvé',
                        subtitle: _query.isEmpty
                            ? null
                            : 'Essayez un autre nom.',
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: RideSpacing.inset,
                  ),
                  sliver: SliverList.separated(
                    itemCount: state.candidates.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: RideSpacing.small),
                    itemBuilder: (_, index) {
                      final member = state.candidates[index];
                      return EventCandidateCard(
                        candidate: member,
                        alreadyParticipating: member.eventRole != null,
                        isSelected:
                            _selected.contains(member.id) ||
                            member.eventRole != null,
                        onTap: () {
                          if (state is! EventAddCandidatesInProgress) {
                            _toggle(member.id);
                          }
                        },
                      );
                    },
                  ),
                ),
                if (loading || state.hasMore)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(RideSpacing.inset),
                      child: loading
                          ? const Center(child: CircularProgressIndicator())
                          : OutlinedButton.icon(
                              onPressed: _loadNextPage,
                              icon: const Icon(Icons.expand_more_rounded),
                              label: const Text('Charger la suite'),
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
      },
    );
  }
}
