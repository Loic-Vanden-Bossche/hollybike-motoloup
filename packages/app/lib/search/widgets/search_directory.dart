import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

enum SearchDestination {
  identity(
    'Identité du club',
    Icons.shield_outlined,
    'mon association logo identité présentation contact site couleurs personnaliser bannière branding',
  ),
  places(
    'Lieux et bonnes adresses du club',
    Icons.map_outlined,
    'carte lieux spots points interet restaurants pauses panoramas local siège principal localisation rendez-vous parking garage',
  ),
  polls(
    'Sondages du club',
    Icons.how_to_vote_outlined,
    'votes propositions dates choix',
  ),
  inbox(
    'Notifications',
    Icons.notifications_none_rounded,
    'alertes messages rappels boite reception',
  ),
  solo(
    'Partir rouler',
    Icons.two_wheeler_rounded,
    'balade personnelle solo enregistrement gps prive reprendre',
  ),
  radar(
    'Radar météo',
    Icons.radar_rounded,
    'précipitations pluie neige averses météo carte radar',
  ),
  stations(
    'Stations à proximité',
    Icons.local_gas_station_outlined,
    'essence carburant prix ravitaillement pompe gazole sp95 sp98',
  ),
  downloads(
    'Balades hors connexion',
    Icons.download_for_offline_outlined,
    'telecharger telechargements offline cartes synchronisation',
  ),
  journal(
    'Carnet de route',
    Icons.auto_stories_outlined,
    'mes routes historique statistiques trajets km kilometres cols voyages',
  ),
  garage(
    'Garage et entretien',
    Icons.two_wheeler_rounded,
    'motos revision factures compteur autonomie reservoir carburant consommation',
  ),
  history(
    'Mes balades privées',
    Icons.lock_outline_rounded,
    'historique trajets solo personnels sur ce telephone',
  ),
  badges(
    'Badges',
    Icons.workspace_premium_outlined,
    'accomplissements recompenses trophees',
  ),
  account(
    'Réglages et comptes',
    Icons.settings_outlined,
    'parametres preferences theme clair sombre deconnexion sessions profil',
  );

  final String label;
  final IconData icon;
  final String keywords;
  const SearchDestination(this.label, this.icon, this.keywords);

  bool matches(String query) {
    final terms = foldSearch(query);
    if (terms.length < 2) return false;
    final words = foldSearch('$label $keywords').split(' ');
    return terms
        .split(' ')
        .every((term) => words.any((word) => word.startsWith(term)));
  }
}

class SearchDirectory extends StatelessWidget {
  final List<SearchDestination> items;
  final ValueChanged<SearchDestination> onSelected;
  final bool filtered;
  final bool resume;

  const SearchDirectory({
    super.key,
    required this.items,
    required this.onSelected,
    this.filtered = false,
    this.resume = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
            if (items.contains(SearchDestination.places))
              _ClubMap(onTap: () => onSelected(SearchDestination.places)),
            ...section('En route', const [
              SearchDestination.solo,
              SearchDestination.stations,
              SearchDestination.radar,
              SearchDestination.downloads,
            ]),
            ...section('Mon club', const [
              SearchDestination.identity,
              SearchDestination.polls,
              SearchDestination.inbox,
            ]),
            ...section('Mon espace moto', const [
              SearchDestination.journal,
              SearchDestination.garage,
              SearchDestination.history,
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
    return Material(
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      color: const Color(0xff10242f),
      child: Stack(
        children: [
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
                          if (club != null && club.logo(true) != null)
                            ClubLogo(club)
                          else
                            const Icon(
                              Icons.map_outlined,
                              color: Color(0xff55e1c3),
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
                    const CircleAvatar(
                      radius: 17,
                      backgroundColor: Color(0xe6091a24),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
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
