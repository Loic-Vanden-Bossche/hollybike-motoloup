import 'dart:async';

import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_event.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_state.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/profile/widgets/journey_outlines.dart';
import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../type/journey_order.dart';
import '../type/user_journey.dart';
import 'journey_history_card.dart';

class UserJourneyList extends StatefulWidget {
  final ProfileJourneysState state;
  final MinimalUser user;
  final bool isMe;
  final bool isNested;
  final JourneyOutlines? outlines;
  final ValueChanged<ProfileJourneysEvent> onAction;
  final ValueChanged<UserJourney>? onJourneySelected;

  const UserJourneyList({
    super.key,
    required this.state,
    required this.user,
    required this.isMe,
    required this.isNested,
    required this.outlines,
    required this.onAction,
    this.onJourneySelected,
  });

  @override
  State<UserJourneyList> createState() => _UserJourneyListState();
}

class _UserJourneyListState extends State<UserJourneyList> {
  late final _input = TextEditingController(text: widget.state.query);
  final _focus = FocusNode();
  late bool _searching = widget.state.query.isNotEmpty;
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  void _apply([JourneyOrder? selected]) {
    _typing?.cancel();
    final query = _input.text.trim();
    final order = selected ?? widget.state.order;
    if (query == widget.state.query && order == widget.state.order) return;
    widget.onAction(ChangeProfileJourneyView(query: query, order: order));
  }

  void _closeSearch() {
    _focus.unfocus();
    _input.clear();
    setState(() => _searching = false);
    _apply();
  }

  Future<void> _sort() async {
    _focus.unfocus();
    final value = await showModalBottomSheet<JourneyOrder>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => GlassBottomModal(
        maxContentHeight: MediaQuery.sizeOf(context).height * .8,
        child: Material(
          type: MaterialType.transparency,
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  'Trier les trajets',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final order in JourneyOrder.values)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  leading: Icon(order.icon),
                  selected: order == widget.state.order,
                  selectedColor: Theme.of(context).colorScheme.secondary,
                  selectedTileColor: Theme.of(context)
                      .colorScheme
                      .secondaryContainer,
                  trailing: order == widget.state.order
                      ? const Icon(Icons.check_rounded)
                      : null,
                  title: Text(order.description),
                  onTap: () => Navigator.pop(context, order),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted && value != null) _apply(value);
  }

  Widget _toolbar(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final order = widget.state.order;
    final total = widget.state.totalItems;
    final compact =
        MediaQuery.textScalerOf(context).scale(350) >
        MediaQuery.sizeOf(context).width;
    final sort = TextButton(
      onPressed: _sort,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.swap_vert_rounded, size: 20),
          if (!_searching && !compact) ...[
            const SizedBox(width: 4),
            Text(order.label),
            const Icon(Icons.expand_more_rounded, size: 16),
          ],
        ],
      ),
    );
    return Row(
      children: [
        Expanded(
          child: _searching
              ? TextField(
                  controller: _input,
                  focusNode: _focus,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _apply(),
                  onChanged: (value) {
                    _typing?.cancel();
                    if (value.trim().isEmpty) {
                      _apply();
                    } else {
                      _typing = Timer(
                        const Duration(milliseconds: 320),
                        _apply,
                      );
                    }
                  },
                  style: theme.textTheme.bodyMedium,
                  decoration: InputDecoration(
                    hintText: 'Trajet, sortie ou étape',
                    hintMaxLines: 1,
                    hintStyle: TextStyle(color: c.onPrimaryContainer),
                    prefixIcon: compact
                        ? null
                        : Icon(Icons.search_rounded, color: c.secondary),
                    isDense: true,
                    filled: true,
                    fillColor: c.primaryContainer,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: c.secondary),
                    ),
                  ),
                )
              : Text(
                  total == null
                      ? 'Trajets'
                      : '$total trajet${total == 1 ? '' : 's'}',
                  style: theme.textTheme.titleMedium,
                ),
        ),
        Tooltip(
          message: 'Trier les trajets · ${order.description}',
          child: sort,
        ),
        IconButton(
          tooltip: _searching ? 'Fermer la recherche' : 'Rechercher un trajet',
          onPressed: _searching
              ? _closeSearch
              : () => setState(() => _searching = true),
          icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
          color: c.secondary,
          style: IconButton.styleFrom(backgroundColor: c.secondaryContainer),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final rows = state.userJourneys;
    final failed = state.status == ProfileJourneysStatus.error;
    final loading = state.status == ProfileJourneysStatus.loading;
    final inset = widget.isNested ? RideSpacing.inset : 0.0;
    final bottom = MediaQuery.paddingOf(context).bottom + RideSpacing.inset;
    final list = CustomScrollView(
      primary: widget.isNested,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (widget.isNested)
          SliverOverlapInjector(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          ),
        if (_searching || rows.isNotEmpty || state.order != JourneyOrder.newest)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(inset, 4, inset, 4),
            sliver: SliverToBoxAdapter(child: _toolbar(context)),
          ),
        if (rows.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(inset, 12, inset, bottom),
            sliver: SliverToBoxAdapter(child: _empty(context, state)),
          )
        else ...[
          if (failed && state.refreshFailed)
            SliverToBoxAdapter(child: _retry(refresh: true)),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            sliver: SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final ride = rows[index];
                final date = ride.createdAt.toLocal();
                final previous = index == 0
                    ? null
                    : rows[index - 1].createdAt.toLocal();
                final month =
                    state.order.chronological &&
                    (previous?.month != date.month ||
                        previous?.year != date.year);
                final caption = month
                    ? capitalize(DateFormat('MMMM yyyy', 'fr_FR').format(date))
                    : index == 0 && !state.order.chronological
                    ? state.order.description
                    : null;
                return Column(
                  key: ValueKey(ride.id),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (caption != null) _Section(caption, first: index == 0),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: JourneyHistoryCard(
                        journey: ride,
                        user: widget.user,
                        outlines: widget.outlines,
                        order: state.order,
                        onSelected: widget.onJourneySelected,
                        onDeleted: () {
                          if (mounted) {
                            widget.onAction(RefreshProfileJourneys());
                          }
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (state.hasMore && !state.refreshFailed)
            SliverToBoxAdapter(
              child: failed
                  ? _retry(refresh: false)
                  : loading
                  ? const _Loading()
                  : Center(
                      child: TextButton.icon(
                        onPressed: () =>
                            widget.onAction(LoadProfileJourneysNextPage()),
                        icon: const Icon(Icons.expand_more_rounded),
                        label: const Text('Voir la suite'),
                      ),
                    ),
            ),
          if (widget.outlines != null)
            SliverToBoxAdapter(
              child: Text(
                'OpenFreeMap · © OpenMapTiles · © OpenStreetMap',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          SliverToBoxAdapter(child: SizedBox(height: bottom)),
        ],
      ],
    );
    // Keep the search field and existing results stable during pagination.
    return ContentReveal(ready: _searching || rows.isNotEmpty, child: list);
  }

  Widget _retry({required bool refresh}) => Center(
    child: TextButton.icon(
      onPressed: () => widget.onAction(
        refresh ? RefreshProfileJourneys() : LoadProfileJourneysNextPage(),
      ),
      icon: const Icon(Icons.refresh_rounded),
      label: Text(
        refresh ? 'Réessayer l’actualisation' : 'Réessayer de charger la suite',
      ),
    ),
  );

  Widget _empty(BuildContext context, ProfileJourneysState state) {
    if (state.status == ProfileJourneysStatus.error) {
      return EmptyStatePlaceholder(
        icon: Icons.cloud_off_rounded,
        title: 'Trajets indisponibles',
        actionLabel: 'Réessayer',
        actionIcon: Icons.refresh_rounded,
        onAction: () => widget.onAction(RefreshProfileJourneys()),
      );
    }
    if (state.status != ProfileJourneysStatus.success) return const _Loading();
    if (state.query.isNotEmpty) {
      return EmptyStatePlaceholder(
        icon: Icons.search_off_rounded,
        title: 'Aucun trajet trouvé',
        subtitle: 'Essayez un autre nom de sortie ou d’étape.',
        actionLabel: 'Voir tous les trajets',
        actionIcon: Icons.clear_rounded,
        onAction: _closeSearch,
      );
    }
    final own = widget.isMe && widget.onJourneySelected == null;
    return EmptyStatePlaceholder(
      icon: Icons.route_rounded,
      title: widget.isMe
          ? 'Aucun trajet de club enregistré'
          : 'Aucun trajet disponible pour ${widget.user.username}',
      subtitle: own
          ? 'Retrouvez aussi vos balades personnelles dans le carnet.'
          : null,
      actionLabel: own ? 'Ouvrir mon carnet' : null,
      actionIcon: Icons.auto_stories_outlined,
      onAction: own
          ? () => RiderEntry.open(context, owner: widget.user.id)
          : null,
    );
  }
}

class _Section extends StatelessWidget {
  final String label;
  final bool first;
  const _Section(this.label, {required this.first});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(top: first ? 4 : 12, bottom: 10),
      child: LayoutBuilder(
        builder: (_, box) => Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .92),
              child: Semantics(
                header: true,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: c.onPrimaryContainer),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Divider(color: c.outlineVariant.withValues(alpha: .44)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

extension on JourneyOrder {
  String get label => switch (this) {
    JourneyOrder.newest => 'Récents',
    JourneyOrder.oldest => 'Anciens',
    JourneyOrder.distance => 'Distance',
    JourneyOrder.duration => 'Durée',
    JourneyOrder.climb => 'Dénivelé',
  };
  String get description => switch (this) {
    JourneyOrder.newest => 'Plus récents',
    JourneyOrder.oldest => 'Plus anciens',
    JourneyOrder.distance => 'Distance décroissante',
    JourneyOrder.duration => 'Durée décroissante',
    JourneyOrder.climb => 'Dénivelé positif décroissant',
  };
  IconData get icon => switch (this) {
    JourneyOrder.newest => Icons.schedule_rounded,
    JourneyOrder.oldest => Icons.history_rounded,
    JourneyOrder.distance => Icons.route_rounded,
    JourneyOrder.duration => Icons.timer_outlined,
    JourneyOrder.climb => Icons.trending_up_rounded,
  };
}
