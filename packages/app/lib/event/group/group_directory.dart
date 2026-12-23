import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

import '../services/participation/event_participation_repository.dart';
import '../types/event_details.dart';
import '../types/event_status_state.dart';
import '../types/participation/event_participation.dart';
import '../types/participation/event_role.dart';
import '../widgets/event_loading_profile_picture.dart';

/// The event preview is immediately usable. Only an explicit expansion reads
/// more names, independently of the paged list on the management screen.
class GroupDirectory extends StatelessWidget {
  final EventDetails details;
  final VoidCallback onAll;
  final ValueChanged<EventParticipation> onMember;

  const GroupDirectory({
    super.key,
    required this.details,
    required this.onAll,
    required this.onMember,
  });

  @override
  Widget build(BuildContext context) {
    final session = context.select((AuthBloc? b) => b?.state.authSession?.key);
    // Drop the previous pages, query and in-flight response on refresh or
    // account switch, even when the new event has the same numeric id.
    return KeyedSubtree(
      key: ObjectKey(details),
      child: _Directory(key: ValueKey(session), tab: this),
    );
  }
}

class _Directory extends StatefulWidget {
  final GroupDirectory tab;
  const _Directory({super.key, required this.tab});

  @override
  State<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends State<_Directory> {
  static const _pageSize = 15;
  final _search = TextEditingController();
  EventDetails get details => widget.tab.details;
  late final _members = {
    for (final p in details.previewParticipants) p.user.id: p,
  };
  late int _total = details.previewParticipantsCount;
  late int? _nextPage = _members.length < _total ? 0 : null;
  int _shown = 5;
  bool _loading = false, _failed = false, _denied = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _more() async {
    if (_loading) return;
    if (_shown < _members.length) {
      setState(() => _shown += _pageSize);
      return;
    }
    final page = _nextPage;
    if (page == null) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final api = context
          .read<EventParticipationRepository>()
          .eventParticipationsApi;
      final data = await api.getParticipations(
        details.event.id,
        page,
        _pageSize,
      );
      if (!mounted) return;
      setState(() {
        // Page zero supersedes the preview. Someone may have left since the
        // details were loaded. Index by id across page boundaries as well.
        if (page == 0) _members.clear();
        for (final p in data.items) {
          _members[p.user.id] = p;
        }
        _shown = _members.length;
        _total = data.totalItems;
        _nextPage = page + 1 < data.totalPages && _shown < _total
            ? page + 1
            : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (error is DioException &&
            const {401, 403, 404}.contains(error.response?.statusCode)) {
          _denied = true;
          _members.clear();
          _nextPage = null;
        } else {
          _failed = true;
        }
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_denied) {
      return const Text(
        'Liste inaccessible. Faites glisser vers le bas pour actualiser la sortie.',
        textAlign: TextAlign.center,
      );
    }
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final more = _nextPage != null || _shown < _members.length;
    final searchable =
        !more && _members.length >= 10 && _members.length >= _total;
    final query = _search.text.trim().toLowerCase();
    final folded = foldSearch(query);
    final members = _members.values.take(_shown).where((p) {
      final name = p.user.username;
      return name.toLowerCase().contains(query) ||
          folded.isNotEmpty && foldSearch(name).contains(folded);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: RideSpacing.small,
                children: [
                  Text('Participants', style: theme.textTheme.titleMedium),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.secondaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      child: Text(
                        '$_total',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: c.secondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_total > 0 || details.isOrganizer)
              TextButton(
                onPressed: widget.tab.onAll,
                child: Text(_total > 0 ? 'Voir tout' : 'Gérer'),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Material(
          color: c.primaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: c.onPrimary.withValues(alpha: .09)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (searchable)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: c.primary,
                      border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'Rechercher',
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Effacer la recherche',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setState(_search.clear),
                            ),
                    ),
                  ),
                ),
              for (final (index, p) in members.indexed) ...[
                if (index > 0)
                  Divider(
                    height: 1,
                    indent: 66,
                    color: c.onPrimary.withValues(alpha: .08),
                  ),
                _member(context, p),
              ],
              if (members.isEmpty && !more || _failed)
                Padding(
                  padding: const EdgeInsets.all(RideSpacing.inset),
                  child: Text(
                    _failed
                        ? 'Impossible de charger la suite du groupe.'
                        : query.isNotEmpty
                        ? 'Aucun résultat pour ce nom.'
                        : 'Aucun participant inscrit.',
                    style: TextStyle(
                      color: _failed ? c.error : c.onPrimaryContainer,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              if (more)
                ColoredBox(
                  color: c.secondary.withValues(alpha: .06),
                  child: _loading
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: 'Chargement des participants',
                              ),
                            ),
                          ),
                        )
                      : TextButton.icon(
                          onPressed: _more,
                          icon: Icon(
                            _failed
                                ? Icons.refresh_rounded
                                : Icons.expand_more_rounded,
                          ),
                          label: Text(
                            _failed
                                ? 'Réessayer'
                                : members.isEmpty
                                ? 'Afficher la liste'
                                : 'Afficher la suite',
                          ),
                        ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _member(BuildContext context, EventParticipation p) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final me = p.user.id == details.callerParticipation?.userId;
    final organizer = p.role == EventRole.organizer;
    final hasRide =
        details.event.status == EventStatusState.finished &&
        (p.journey != null || p.stepJourneys.any((s) => s.journey != null));
    return InkWell(
      onTap: () => widget.tab.onMember(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          spacing: 10,
          children: [
            UserProfilePicture(
              url: p.user.profilePicture,
              profilePictureKey: p.user.profilePictureKey,
              radius: 21,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    p.user.username,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: c.onPrimary,
                    ),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 5,
                    children: [
                      if (me)
                        Text(
                          'Vous',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: c.secondary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      if (organizer)
                        Icon(Icons.star_rounded, size: 15, color: c.secondary),
                      Text(
                        p.roleName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: organizer ? c.secondary : c.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasRide)
              Icon(
                Icons.route_rounded,
                color: c.secondary,
                size: 20,
                semanticLabel: 'Trajet disponible',
              ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: c.onPrimaryContainer,
            ),
          ],
        ),
      ),
    );
  }
}
