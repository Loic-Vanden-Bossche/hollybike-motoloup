import '../search_destination.dart';

import 'package:hollybike/association/club_scope.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

export '../search_destination.dart';

class SearchDirectory extends StatelessWidget {
  final List<SearchDestination> items;
  final ValueChanged<SearchDestination> onSelected;
  final List<SearchDestination> recent;
  final bool filtered;
  final bool resume;

  const SearchDirectory({
    super.key,
    required this.items,
    required this.onSelected,
    this.recent = const [],
    this.filtered = false,
    this.resume = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shortcuts = recent.where(items.contains);
    final customLabel = ClubScope.of(context)?.clubLabel ?? '';
    final clubLabel = customLabel.isEmpty ? 'Mon club' : customLabel;
    List<Widget> section(String title, List<SearchDestination> entries) {
      final rows = entries.where(items.contains);
      if (rows.isEmpty) return const [];
      return [
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 10),
          child: Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
        ),
        RideActions(
          children: [
            for (final item in rows)
              RideAction(
                icon: item.icon,
                label: resume && item == SearchDestination.solo
                    ? 'Reprendre ma balade'
                    : item.label,
                onTap: () => onSelected(item),
              ),
          ],
        ),
      ];
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: RideSpacing.inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (filtered)
            ...section('Dans l’application', items)
          else ...[
            if (shortcuts.isNotEmpty) ...[
              Semantics(
                header: true,
                child: Text(
                  'Outils récents',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: RideSpacing.small),
              Wrap(
                spacing: RideSpacing.small,
                runSpacing: 4,
                children: [
                  for (final tool in shortcuts)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(48, 48),
                      ),
                      icon: Icon(tool.icon, size: 18),
                      label: Text(switch (tool) {
                        SearchDestination.solo =>
                          resume ? 'Reprendre' : 'Partir rouler',
                        SearchDestination.loop => 'Boucle',
                        SearchDestination.gpx => 'GPX',
                        SearchDestination.intercom => 'Intercom',
                        SearchDestination.stations => 'Stations',
                        SearchDestination.downloads => 'Hors connexion',
                        SearchDestination.identity => clubLabel,
                        SearchDestination.polls => 'Sondages',
                        SearchDestination.history => 'Mes balades',
                        SearchDestination.journal => 'Carnet',
                        SearchDestination.garage => 'Garage',
                        SearchDestination.account => 'Réglages',
                        _ => tool.label,
                      }),
                      onPressed: () => onSelected(tool),
                    ),
                ],
              ),
              const SizedBox(height: RideSpacing.inset),
            ],
            if (items.contains(SearchDestination.places))
              _ClubMap(onTap: () => onSelected(SearchDestination.places)),
            ...section('En route', const [
              SearchDestination.solo,
              SearchDestination.loop,
              SearchDestination.intercom,
              SearchDestination.stations,
              SearchDestination.radar,
              SearchDestination.downloads,
            ]),
            ...section(clubLabel, const [
              SearchDestination.identity,
              SearchDestination.polls,
              SearchDestination.inbox,
            ]),
            ...section('Mon espace moto', const [
              SearchDestination.journal,
              SearchDestination.garage,
              SearchDestination.history,
              SearchDestination.gpx,
              SearchDestination.badges,
            ]),
            ...section('Préférences', const [SearchDestination.account]),
          ],
        ],
      ),
    );
  }
}

class _ClubMap extends StatelessWidget {
  final VoidCallback onTap;
  const _ClubMap({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final club = ClubScope.of(context);
    final custom = club?.custom == true;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      borderRadius: BorderRadius.circular(custom ? club!.radius : 20),
      clipBehavior: Clip.antiAlias,
      color: custom ? scheme.primaryContainer : const Color(0xff10242f),
      child: Stack(
        children: [
          if (!custom)
            Positioned.fill(
              child: FittedBox(
                fit: BoxFit.cover,
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: 360,
                  child: HomeLandscape(now: DateTime.now(), sky: Sky.clear),
                ),
              ),
            ),
          if (club?.cover case final url?)
            Positioned.fill(
              child: Image(
                image: CachedNetworkImageProvider(url),
                frameBuilder: fadeImageFrame,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          if (custom)
            const Positioned.fill(child: ColoredBox(color: Color(0xaa101112)))
          else
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xf2091a24),
                      Color(0xa3091a24),
                      Color(0x00091a24),
                    ],
                    stops: [0, .47, 1],
                  ),
                ),
              ),
            ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: [
                          if (club != null &&
                              (custom || club.logo(true) != null))
                            ClubLogo(club)
                          else
                            Icon(
                              Icons.map_outlined,
                              color: custom
                                  ? Colors.white
                                  : const Color(0xff55e1c3),
                            ),
                          Text(
                            SearchDestination.places.label,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: custom
                          ? scheme.secondaryFixed
                          : const Color(0xe6091a24),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: custom ? scheme.onSecondaryFixed : Colors.white,
                        size: 19,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
